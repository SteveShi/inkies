import CryptoKit
import Foundation

nonisolated struct InkCompilationResult: Sendable, Equatable {
    let json: String?
    let issues: [InkIssue]
    let succeeded: Bool
    let rawError: String?
    let isExternalBackendFailure: Bool

    init(
        json: String?,
        issues: [InkIssue],
        succeeded: Bool,
        rawError: String?,
        isExternalBackendFailure: Bool = false
    ) {
        self.json = json
        self.issues = issues
        self.succeeded = succeeded
        self.rawError = rawError
        self.isExternalBackendFailure = isExternalBackendFailure
    }
}

nonisolated struct InkStoryStats: Sendable, Equatable {
    let words: Int
    let knots: Int
    let stitches: Int
    let functions: Int
    let choices: Int
    let gathers: Int
    let diverts: Int
    let characters: Int
    let lines: Int
}

nonisolated protocol InkCompilationBackend: Sendable {
    var cacheNamespace: String { get }
    func compile(_ inkCode: String, includedFiles: [String: String]) async throws -> InkCompilationResult
    func stats(_ inkCode: String, includedFiles: [String: String]) async -> InkStoryStats
}

// MARK: - Compilation Cache
actor CompilationCache {
    static let shared = CompilationCache()

    private var cache: [String: InkCompilationResult] = [:]
    private let maxCacheSize = 50
    private var accessOrder: [String] = []

    func get(for key: String) -> InkCompilationResult? {
        guard let entry = cache[key] else { return nil }
        updateAccessOrder(for: key)
        return entry
    }

    func set(_ result: InkCompilationResult, for key: String) {
        if cache.count >= maxCacheSize, !accessOrder.isEmpty {
            let oldest = accessOrder.removeFirst()
            cache.removeValue(forKey: oldest)
        }
        cache[key] = result
        updateAccessOrder(for: key)
    }

    func clearCache() {
        cache.removeAll()
        accessOrder.removeAll()
    }

    private func updateAccessOrder(for key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}

// MARK: - Ink Compiler Facade
actor InkCompiler {
    static let shared = InkCompiler()

    private let jsBackend = JSInkCompilerBackend()
    private let externalBackend = ExternalInklecateBackend()
    private var pendingCompilation: Task<InkCompilationResult, Error>?

    private func activeBackend() -> any InkCompilationBackend {
        switch CompilerSettingsStorage.backendMode {
        case .embeddedJS:
            return jsBackend
        case .externalInklecate:
            return externalBackend
        }
    }

    func clearCache() async {
        await CompilationCache.shared.clearCache()
    }

    func compile(
        _ inkCode: String,
        includedFiles: [String: String] = [:]
    ) async throws -> InkCompilationResult {
        let backend = activeBackend()
        let cacheKey = makeCacheKey(
            namespace: backend.cacheNamespace,
            inkCode: inkCode,
            includedFiles: includedFiles
        )
        if let cached = await CompilationCache.shared.get(for: cacheKey) {
            return cached
        }

        pendingCompilation?.cancel()

        let task = Task<InkCompilationResult, Error> {
            do {
                return try await backend.compile(inkCode, includedFiles: includedFiles)
            } catch let extErr as ExternalCompilerError {
                return InkCompilationResult(
                    json: nil,
                    issues: [],
                    succeeded: false,
                    rawError: extErr.localizedDescription,
                    isExternalBackendFailure: true
                )
            }
        }
        pendingCompilation = task

        let result = try await task.value
        if !result.isExternalBackendFailure {
            await CompilationCache.shared.set(result, for: cacheKey)
        }
        return result
    }

    func compileJSONOnly(
        _ inkCode: String,
        includedFiles: [String: String] = [:]
    ) async throws -> String {
        let result = try await compile(inkCode, includedFiles: includedFiles)
        if let json = result.json, result.succeeded {
            return json
        }
        let summary = result.issues
            .filter { $0.type == .error }
            .map { "Line \($0.lineNumber): \($0.message)" }
            .joined(separator: "\n")
        let fallback = result.rawError ?? "Ink compilation failed."
        throw NSError(
            domain: "InkCompiler",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: summary.isEmpty ? fallback : summary]
        )
    }

    func stats(
        _ inkCode: String,
        includedFiles: [String: String] = [:]
    ) async -> InkStoryStats {
        await activeBackend().stats(inkCode, includedFiles: includedFiles)
    }

    private func makeCacheKey(
        namespace: String,
        inkCode: String,
        includedFiles: [String: String]
    ) -> String {
        var hasher = SHA256()
        hasher.update(data: Data("\(namespace)\u{0}".utf8))
        hasher.update(data: Data(inkCode.utf8))
        for key in includedFiles.keys.sorted() {
            hasher.update(data: Data("\u{0}\(key)\u{0}".utf8))
            hasher.update(data: Data((includedFiles[key] ?? "").utf8))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func fallbackStats(
        inkCode: String,
        characters: Int,
        lines: Int
    ) -> InkStoryStats {
        let outline = InkOutlineParser.parse(inkCode)
        let knots = outline.filter { $0.kind == .knot }.count
        let stitches = outline.filter { $0.kind == .stitch }.count
        let functions = outline.filter { $0.kind == .function }.count
        let words = inkCode.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        return InkStoryStats(
            words: words,
            knots: knots,
            stitches: stitches,
            functions: functions,
            choices: 0,
            gathers: 0,
            diverts: 0,
            characters: characters,
            lines: lines
        )
    }

    nonisolated static func sanitizeIncludeFilename(_ rawTitle: String) -> String {
        let base = rawTitle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        guard !base.isEmpty else { return "" }
        return base.lowercased().hasSuffix(".ink") ? base : "\(base).ink"
    }

    nonisolated static func parseIssueLine(
        _ raw: String,
        mainFilename: String,
        fallbackType: InkIssue.IssueType? = nil
    ) -> InkIssue? {
        let firstLine = raw
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !firstLine.isEmpty else { return nil }

        let fullPattern = #"^(?:(ERROR|WARNING|TODO):\s*)?(?:'([^']*)'\s*)?(?:line\s+(\d+):\s*)?(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: fullPattern, options: []) else {
            return nil
        }

        let range = NSRange(firstLine.startIndex..., in: firstLine)
        guard let match = regex.firstMatch(in: firstLine, options: [], range: range),
              let msgRange = Range(match.range(at: 4), in: firstLine) else {
            return nil
        }

        let explicitType: InkIssue.IssueType? = {
            guard match.range(at: 1).location != NSNotFound,
                  let r = Range(match.range(at: 1), in: firstLine) else { return nil }
            switch String(firstLine[r]) {
            case "WARNING": return .warning
            case "TODO": return .todo
            default: return .error
            }
        }()

        guard let issueType = explicitType ?? fallbackType else {
            return nil
        }

        let rawFile: String? = {
            guard match.range(at: 2).location != NSNotFound,
                  let r = Range(match.range(at: 2), in: firstLine) else { return nil }
            let name = URL(fileURLWithPath: String(firstLine[r])).lastPathComponent
            return name == mainFilename ? nil : name
        }()

        let lineNumber: Int = {
            guard match.range(at: 3).location != NSNotFound,
                  let r = Range(match.range(at: 3), in: firstLine) else { return 1 }
            return max(1, Int(firstLine[r]) ?? 1)
        }()

        let message = String(firstLine[msgRange]).trimmingCharacters(in: .whitespaces)
        guard !message.isEmpty else { return nil }
        return InkIssue(type: issueType, lineNumber: lineNumber, message: message, filename: rawFile)
    }
}
