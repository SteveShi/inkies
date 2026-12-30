import Foundation

nonisolated enum CompilerBackendMode: String, CaseIterable, Identifiable, Sendable {
    case embeddedJS = "embeddedJS"
    case externalInklecate = "externalInklecate"

    var id: String { rawValue }
}

nonisolated struct ResolvedExternalCompiler: Sendable {
    let url: URL
    let isSecurityScoped: Bool
}

nonisolated enum ExternalCompilerError: LocalizedError, Sendable {
    case notConfigured
    case missingOrNotExecutable(String)
    case smokeTestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return String(localized: "No local inklecate executable is configured.")
        case .missingOrNotExecutable(let path):
            return String(localized: "Local inklecate not found or not executable: \(path)")
        case .smokeTestFailed(let detail):
            return String(localized: "Local inklecate smoke test failed: \(detail)")
        }
    }
}

nonisolated enum CompilerSettingsStorage {
    static let backendModeKey = "compilerBackendMode"
    static let externalPathKey = "externalInklecatePath"
    static let externalBookmarkKey = "externalInklecateBookmark"

    static var backendMode: CompilerBackendMode {
        get {
            let raw = UserDefaults.standard.string(forKey: backendModeKey)
            return raw.flatMap(CompilerBackendMode.init(rawValue:)) ?? .embeddedJS
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: backendModeKey)
        }
    }

    static var externalInklecatePath: String {
        get { UserDefaults.standard.string(forKey: externalPathKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: externalPathKey) }
    }

    static func saveExternalURL(_ url: URL) {
        externalInklecatePath = url.path
        if let bookmark = try? url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(bookmark, forKey: externalBookmarkKey)
        } else if let bookmark = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(bookmark, forKey: externalBookmarkKey)
        }
    }

    static func clearExternalURL() {
        UserDefaults.standard.removeObject(forKey: externalPathKey)
        UserDefaults.standard.removeObject(forKey: externalBookmarkKey)
    }

    static func resolveExternalURL() -> ResolvedExternalCompiler? {
        if let data = UserDefaults.standard.data(forKey: externalBookmarkKey) {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                if isStale {
                    saveExternalURL(url)
                }
                return ResolvedExternalCompiler(url: url, isSecurityScoped: true)
            }
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                return ResolvedExternalCompiler(url: url, isSecurityScoped: false)
            }
        }

        let path = externalInklecatePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { return nil }
        return ResolvedExternalCompiler(url: URL(fileURLWithPath: path), isSecurityScoped: false)
    }

    static func detectCandidateInklecatePaths() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/inklecate",
            "/usr/local/bin/inklecate",
            "/Applications/Inky.app/Contents/Resources/app.asar.unpacked/main-process/ink/inklecate_mac",
            "\(home)/.local/bin/inklecate",
        ]
        return candidates.filter { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
