import CommonCrypto
import CryptoKit
import Foundation
import Security

nonisolated enum CryptoPayloadKind: String, Codable, Sendable {
    case library
    case document
    case keyCheck
}

nonisolated struct CryptoEnvelopeHeader: Codable, Sendable {
    let version: Int
    let kdf: String
    let iterations: Int
    let cipher: String
    let compression: String
    let saltBase64: String
    let payloadKind: CryptoPayloadKind
}

nonisolated enum CryptoEnvelope {
    static let magic = Data("INKVLT01".utf8)
    static let defaultIterations = 600_000

    private static let currentVersion = 1
    private static let kdfIdentifier = "PBKDF2-HMAC-SHA256"
    private static let cipherIdentifier = "AES-256-GCM"
    private static let compressionIdentifier = "zlib"
    private static let keyByteCount = 32
    private static let headerLengthByteCount = 4

    static func isEncryptedData(_ data: Data) -> Bool {
        data.count >= magic.count && data.prefix(magic.count) == magic
    }

    static func randomSalt(count: Int = 32) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        guard status == errSecSuccess else {
            throw LibraryError.keyDerivationFailed
        }
        return Data(bytes)
    }

    static func deriveKey(
        passphrase: String,
        salt: Data,
        iterations: Int = defaultIterations
    ) throws -> SymmetricKey {
        guard !passphrase.isEmpty else { throw LibraryError.emptyPassphrase }
        guard !salt.isEmpty, iterations > 0 else { throw LibraryError.keyDerivationFailed }

        var derived = [UInt8](repeating: 0, count: keyByteCount)
        let passphraseBytes = Array(passphrase.utf8)
        let saltBytes = [UInt8](salt)

        let status = passphraseBytes.withUnsafeBufferPointer { passphraseBuffer in
            saltBytes.withUnsafeBufferPointer { saltBuffer in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    UnsafeRawPointer(passphraseBuffer.baseAddress)?.assumingMemoryBound(to: Int8.self),
                    passphraseBuffer.count,
                    saltBuffer.baseAddress,
                    saltBuffer.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    &derived,
                    derived.count
                )
            }
        }

        guard status == kCCSuccess else { throw LibraryError.keyDerivationFailed }
        return SymmetricKey(data: Data(derived))
    }

    static func compress(_ data: Data) throws -> Data {
        do {
            return try (data as NSData).compressed(using: .zlib) as Data
        } catch {
            throw LibraryError.compressionFailed
        }
    }

    static func decompress(_ data: Data) throws -> Data {
        do {
            return try (data as NSData).decompressed(using: .zlib) as Data
        } catch {
            throw LibraryError.compressionFailed
        }
    }

    static func seal(
        plaintext: Data,
        passphrase: String,
        payloadKind: CryptoPayloadKind,
        salt: Data? = nil,
        iterations: Int = defaultIterations
    ) throws -> Data {
        guard !passphrase.isEmpty else { throw LibraryError.emptyPassphrase }
        let resolvedSalt = try salt ?? randomSalt()
        let key = try deriveKey(passphrase: passphrase, salt: resolvedSalt, iterations: iterations)
        return try seal(
            plaintext: plaintext,
            key: key,
            salt: resolvedSalt,
            payloadKind: payloadKind,
            iterations: iterations
        )
    }

    static func seal(
        plaintext: Data,
        key: SymmetricKey,
        salt: Data,
        payloadKind: CryptoPayloadKind,
        iterations: Int = defaultIterations
    ) throws -> Data {
        guard !salt.isEmpty else { throw LibraryError.keyDerivationFailed }

        let header = CryptoEnvelopeHeader(
            version: currentVersion,
            kdf: kdfIdentifier,
            iterations: iterations,
            cipher: cipherIdentifier,
            compression: compressionIdentifier,
            saltBase64: salt.base64EncodedString(),
            payloadKind: payloadKind
        )

        let headerData: Data
        do {
            headerData = try JSONEncoder().encode(header)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }

        let compressed = try compress(plaintext)
        let sealedBox: AES.GCM.SealedBox
        do {
            sealedBox = try AES.GCM.seal(compressed, using: key, authenticating: headerData)
        } catch {
            throw LibraryError.ioFailure(error.localizedDescription)
        }
        guard let combined = sealedBox.combined else {
            throw LibraryError.ioFailure(String(localized: "Failed to assemble the encrypted payload."))
        }

        var frame = Data()
        frame.append(magic)
        frame.append(bigEndianBytes(of: UInt32(headerData.count)))
        frame.append(headerData)
        frame.append(combined)
        return frame
    }

    static func inspectHeader(from data: Data) throws -> CryptoEnvelopeHeader {
        let (header, _, _) = try parseFrame(data)
        return header
    }

    static func open(data: Data, passphrase: String) throws -> (header: CryptoEnvelopeHeader, plaintext: Data) {
        guard !passphrase.isEmpty else { throw LibraryError.emptyPassphrase }
        let (header, headerData, payload) = try parseFrame(data)
        let key = try deriveKey(
            passphrase: passphrase,
            salt: try decodeSalt(from: header),
            iterations: header.iterations
        )
        let plaintext = try decrypt(payload: payload, headerData: headerData, key: key)
        return (header, plaintext)
    }

    static func open(data: Data, key: SymmetricKey) throws -> (header: CryptoEnvelopeHeader, plaintext: Data) {
        let (header, headerData, payload) = try parseFrame(data)
        let plaintext = try decrypt(payload: payload, headerData: headerData, key: key)
        return (header, plaintext)
    }

    // MARK: - Frame Helpers

    private static func bigEndianBytes(of value: UInt32) -> Data {
        var bigEndian = value.bigEndian
        return Data(bytes: &bigEndian, count: MemoryLayout<UInt32>.size)
    }

    private static func decodeSalt(from header: CryptoEnvelopeHeader) throws -> Data {
        guard let salt = Data(base64Encoded: header.saltBase64), !salt.isEmpty else {
            throw LibraryError.invalidFormat
        }
        return salt
    }

    private static func parseFrame(_ data: Data) throws -> (
        header: CryptoEnvelopeHeader,
        headerData: Data,
        payload: Data
    ) {
        guard isEncryptedData(data) else { throw LibraryError.invalidFormat }
        let headerStart = magic.count
        let lengthEnd = headerStart + headerLengthByteCount
        guard data.count >= lengthEnd else { throw LibraryError.invalidFormat }

        let headerLength = data[headerStart..<lengthEnd].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let headerEnd = lengthEnd + Int(headerLength)
        guard headerLength > 0, data.count > headerEnd else { throw LibraryError.invalidFormat }

        let headerData = data.subdata(in: lengthEnd..<headerEnd)
        let header: CryptoEnvelopeHeader
        do {
            header = try JSONDecoder().decode(CryptoEnvelopeHeader.self, from: headerData)
        } catch {
            throw LibraryError.invalidFormat
        }
        guard header.version == currentVersion else {
            throw LibraryError.unsupportedVersion(header.version)
        }

        let payload = data.subdata(in: headerEnd..<data.count)
        return (header, headerData, payload)
    }

    private static func decrypt(payload: Data, headerData: Data, key: SymmetricKey) throws -> Data {
        let compressed: Data
        do {
            let sealedBox = try AES.GCM.SealedBox(combined: payload)
            compressed = try AES.GCM.open(sealedBox, using: key, authenticating: headerData)
        } catch {
            throw LibraryError.wrongPassphraseOrCorrupted
        }
        return try decompress(compressed)
    }
}

nonisolated enum LibraryKeychainStore {
    static let service = "listentotherain.inkies.library"

    enum Account: String, Sendable {
        case backupPassphrase = "backup-passphrase"
        case syncPassphrase = "sync-passphrase"
    }

    static func save(passphrase: String, for account: Account) throws {
        let data = Data(passphrase.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        if updateStatus != errSecItemNotFound {
            throw LibraryError.ioFailure(SecCopyErrorMessageString(updateStatus, nil) as String? ?? "\(updateStatus)")
        }

        var addQuery = query
        addQuery.merge(attributes) { _, new in new }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw LibraryError.ioFailure(SecCopyErrorMessageString(addStatus, nil) as String? ?? "\(addStatus)")
        }
    }

    static func load(for account: Account) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(for account: Account) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
        ]
        SecItemDelete(query as CFDictionary)
    }

    static func hasPassphrase(for account: Account) -> Bool {
        load(for: account).map { !$0.isEmpty } ?? false
    }
}
