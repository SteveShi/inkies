import Foundation
import JavaScriptCore

nonisolated final class JSInkCompilerBackend: InkCompilationBackend, @unchecked Sendable {
    let cacheNamespace = "js:inkjs-2.4.1"

    private let queue = DispatchQueue(label: "com.steveshi.inkies.jsc-compiler", qos: .userInitiated)
    private let generationLock = NSLock()
    private var latestGeneration: UInt64 = 0

    // Accessed exclusively on `queue`.
    private var vm: JSVirtualMachine?
    private var context: JSContext?
    private var lastJSException: String?

    private static let bridgeScript = """
    (function() {
        if (typeof globalThis.console === 'undefined') {
            globalThis.console = { log: function(){}, warn: function(){}, error: function(){} };
        }

        globalThis.__inkiesCompile = function(mainSource, mainFilename, includedMap, countAllVisits, computeStats) {
            var issues = [];
            var errorHandler = function(message, errorType) {
                issues.push({
                    type: typeof errorType === 'number' ? errorType : 2,
                    message: String(message)
                });
            };

            var fileMap = {};
            if (includedMap && typeof includedMap === 'object') {
                Object.keys(includedMap).forEach(function(k) {
                    fileMap[k] = String(includedMap[k]);
                });
            }
            fileMap[mainFilename] = String(mainSource);

            var lowerMap = {};
            Object.keys(fileMap).forEach(function(k) {
                lowerMap[k.toLowerCase()] = k;
            });

            var includeLoads = 0;
            var MAX_INCLUDE_LOADS = 256;

            var fileHandler = {
                ResolveInkFilename: function(includeName) {
                    var req = String(includeName || '');
                    if (Object.prototype.hasOwnProperty.call(fileMap, req)) return req;
                    var withExt = req.toLowerCase().endsWith('.ink') ? req : (req + '.ink');
                    if (Object.prototype.hasOwnProperty.call(fileMap, withExt)) return withExt;
                    if (lowerMap[req.toLowerCase()]) return lowerMap[req.toLowerCase()];
                    if (lowerMap[withExt.toLowerCase()]) return lowerMap[withExt.toLowerCase()];
                    var base = req.split(/[\\\\/]/).pop() || req;
                    var baseExt = base.toLowerCase().endsWith('.ink') ? base : (base + '.ink');
                    if (lowerMap[base.toLowerCase()]) return lowerMap[base.toLowerCase()];
                    if (lowerMap[baseExt.toLowerCase()]) return lowerMap[baseExt.toLowerCase()];
                    return req;
                },
                LoadInkFileContents: function(fullFilename) {
                    includeLoads += 1;
                    if (includeLoads > MAX_INCLUDE_LOADS) {
                        throw new Error('Include limit exceeded (possible recursive INCLUDE).');
                    }
                    var key = String(fullFilename || '');
                    if (Object.prototype.hasOwnProperty.call(fileMap, key)) {
                        return fileMap[key];
                    }
                    throw new Error("Could not find included file '" + key + "'");
                }
            };

            var json = null;
            var stats = null;
            var rawError = null;

            try {
                var options = new inkjs.CompilerOptions(
                    mainFilename,
                    [],
                    Boolean(countAllVisits),
                    errorHandler,
                    fileHandler
                );
                var compiler = new inkjs.Compiler(String(mainSource), options);

                try {
                    var story = compiler.Compile();
                    if (!computeStats && story) {
                        json = story.ToJson();
                    }
                } catch (compileErr) {
                    rawError = String(compileErr && compileErr.message ? compileErr.message : compileErr);
                }

                if (computeStats) {
                    try {
                        stats = compiler.GenerateStats();
                    } catch (_) {
                        stats = null;
                    }
                }
            } catch (outerErr) {
                rawError = String(outerErr && outerErr.message ? outerErr.message : outerErr);
            }

            var hasError = issues.some(function(item) { return item.type === 2; });
            return JSON.stringify({
                succeeded: computeStats ? !hasError : (Boolean(json) && !hasError),
                json: json,
                issues: issues,
                stats: stats,
                rawError: hasError ? null : rawError
            });
        };
    })();
    """

    func compile(
        _ inkCode: String,
        includedFiles: [String: String]
    ) async throws -> InkCompilationResult {
        let generation = nextGeneration()
        let normalizedIncludes = Self.normalizeIncludedFiles(includedFiles)

        return try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                if self.isSuperseded(generation) {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                do {
                    let payload = try self.invokeBridge(
                        inkCode: inkCode,
                        includedFiles: normalizedIncludes,
                        computeStats: false
                    )
                    continuation.resume(returning: Self.decodeCompilationResult(from: payload))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stats(
        _ inkCode: String,
        includedFiles: [String: String]
    ) async -> InkStoryStats {
        let characters = inkCode.count
        let lines = inkCode.isEmpty ? 0 : inkCode.components(separatedBy: .newlines).count
        let normalizedIncludes = Self.normalizeIncludedFiles(includedFiles)

        let computed: InkStoryStats? = await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                guard let payload = try? self.invokeBridge(
                    inkCode: inkCode,
                    includedFiles: normalizedIncludes,
                    computeStats: true
                ),
                      let statsDict = payload["stats"] as? [String: Any] else {
                    continuation.resume(returning: nil)
                    return
                }

                let stats = InkStoryStats(
                    words: (statsDict["words"] as? Int) ?? 0,
                    knots: (statsDict["knots"] as? Int) ?? 0,
                    stitches: (statsDict["stitches"] as? Int) ?? 0,
                    functions: (statsDict["functions"] as? Int) ?? 0,
                    choices: (statsDict["choices"] as? Int) ?? 0,
                    gathers: (statsDict["gathers"] as? Int) ?? 0,
                    diverts: max(0, (statsDict["diverts"] as? Int) ?? 0),
                    characters: characters,
                    lines: lines
                )
                continuation.resume(returning: stats)
            }
        }

        return computed ?? InkCompiler.fallbackStats(inkCode: inkCode, characters: characters, lines: lines)
    }

    // MARK: - Private JSC Lifecycle (queue-isolated)

    private func ensureContext() throws -> JSContext {
        if let existing = context {
            return existing
        }

        guard let scriptPath = Bundle.main.path(forResource: "ink-full", ofType: "js", inDirectory: "Scripts"),
              let inkFullSource = try? String(contentsOfFile: scriptPath, encoding: .utf8) else {
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "ink-full.js not found in application bundle."]
            )
        }

        let machine = JSVirtualMachine()
        guard let ctx = JSContext(virtualMachine: machine) else {
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create JavaScriptCore context."]
            )
        }

        ctx.exceptionHandler = { [weak self] _, exception in
            self?.lastJSException = exception?.toString() ?? "Unknown JavaScript exception"
        }

        lastJSException = nil
        ctx.evaluateScript(inkFullSource, withSourceURL: URL(fileURLWithPath: scriptPath))
        if let exc = lastJSException {
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "Failed to load ink-full.js: \(exc)"]
            )
        }

        ctx.evaluateScript(Self.bridgeScript)
        if let exc = lastJSException {
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "Failed to initialize JS compiler bridge: \(exc)"]
            )
        }

        vm = machine
        context = ctx
        return ctx
    }

    private func invokeBridge(
        inkCode: String,
        includedFiles: [String: String],
        computeStats: Bool
    ) throws -> [String: Any] {
        let ctx = try ensureContext()
        lastJSException = nil

        guard let fn = ctx.objectForKeyedSubscript("__inkiesCompile"), !fn.isUndefined else {
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "__inkiesCompile bridge function is unavailable."]
            )
        }

        let resultValue = fn.call(withArguments: [
            inkCode,
            "__main__.ink",
            includedFiles,
            true,
            computeStats,
        ])

        if let exc = lastJSException {
            lastJSException = nil
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "JavaScript compiler exception: \(exc)"]
            )
        }

        guard let jsonString = resultValue?.toString(),
              let data = jsonString.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(
                domain: "JSInkCompilerBackend",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "Invalid response from JS Ink compiler."]
            )
        }

        return dict
    }

    private static func decodeCompilationResult(from payload: [String: Any]) -> InkCompilationResult {
        let succeeded = (payload["succeeded"] as? Bool) ?? false
        let json = payload["json"] as? String
        let rawError = payload["rawError"] as? String
        let rawIssues = (payload["issues"] as? [[String: Any]]) ?? []

        var parsedIssues: [InkIssue] = []
        for entry in rawIssues {
            let message = (entry["message"] as? String) ?? ""
            let errorTypeCode = (entry["type"] as? Int) ?? 2
            let defaultType: InkIssue.IssueType
            switch errorTypeCode {
            case 0: defaultType = .todo
            case 1: defaultType = .warning
            default: defaultType = .error
            }

            if let parsed = InkCompiler.parseIssueLine(
                message,
                mainFilename: "__main__.ink",
                fallbackType: defaultType
            ) {
                parsedIssues.append(parsed)
            }
        }

        parsedIssues.sort { lhs, rhs in
            if lhs.type.severityRank != rhs.type.severityRank {
                return lhs.type.severityRank < rhs.type.severityRank
            }
            return lhs.lineNumber < rhs.lineNumber
        }

        return InkCompilationResult(
            json: json,
            issues: parsedIssues,
            succeeded: succeeded,
            rawError: rawError,
            isExternalBackendFailure: false
        )
    }

    private static func normalizeIncludedFiles(_ raw: [String: String]) -> [String: String] {
        var result: [String: String] = [:]
        for (title, content) in raw {
            let sanitized = InkCompiler.sanitizeIncludeFilename(title)
            guard !sanitized.isEmpty, sanitized != "__main__.ink" else { continue }
            result[sanitized] = content
        }
        return result
    }

    private func nextGeneration() -> UInt64 {
        generationLock.lock()
        defer { generationLock.unlock() }
        latestGeneration &+= 1
        return latestGeneration
    }

    private func isSuperseded(_ generation: UInt64) -> Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return generation != latestGeneration
    }
}
