import Foundation

actor ExternalInklecateBackend: InkCompilationBackend {
    private var currentProcess: Process?

    nonisolated var cacheNamespace: String {
        guard let resolved = CompilerSettingsStorage.resolveExternalURL() else {
            return "external:unconfigured"
        }
        let path = resolved.url.path
        let mtime = (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)?
            .timeIntervalSince1970 ?? 0
        return "external:\(path):\(Int(mtime))"
    }

    func compile(
        _ inkCode: String,
        includedFiles: [String: String]
    ) async throws -> InkCompilationResult {
        if let existing = currentProcess, existing.isRunning {
            existing.terminate()
        }

        guard let resolved = CompilerSettingsStorage.resolveExternalURL() else {
            throw ExternalCompilerError.notConfigured
        }

        let accessing = resolved.isSecurityScoped ? resolved.url.startAccessingSecurityScopedResource() : false
        defer {
            if accessing {
                resolved.url.stopAccessingSecurityScopedResource()
            }
        }

        let compilerPath = resolved.url.path
        guard FileManager.default.isExecutableFile(atPath: compilerPath) else {
            throw ExternalCompilerError.missingOrNotExecutable(compilerPath)
        }

        let workDir = try prepareWorkspace(inkCode: inkCode, includedFiles: includedFiles)
        defer { try? FileManager.default.removeItem(at: workDir) }

        let mainFile = workDir.appendingPathComponent("__main__.ink")
        let outJsonFile = workDir.appendingPathComponent("__out__.json")

        let output = try await executeProcess(
            compilerURL: resolved.url,
            arguments: ["-j", "-c", "-o", outJsonFile.path, mainFile.path],
            trackAsPrimary: true
        )

        var rawIssueStrings: [String] = []
        var reportedSuccess: Bool?

        for obj in Self.extractJSONObjects(from: output.stdout) {
            if let success = obj["compile-success"] as? Bool {
                reportedSuccess = success
            }
            if let list = obj["issues"] as? [String] {
                rawIssueStrings.append(contentsOf: list)
            }
        }

        var parsedIssues = rawIssueStrings.compactMap {
            InkCompiler.parseIssueLine($0, mainFilename: "__main__.ink")
        }

        if parsedIssues.isEmpty && output.exitCode != 0 {
            let combined = (output.stdout + "\n" + output.stderr)
                .components(separatedBy: .newlines)
            for line in combined {
                if let issue = InkCompiler.parseIssueLine(line, mainFilename: "__main__.ink") {
                    parsedIssues.append(issue)
                }
            }
        }

        parsedIssues.sort { lhs, rhs in
            if lhs.type.severityRank != rhs.type.severityRank {
                return lhs.type.severityRank < rhs.type.severityRank
            }
            return lhs.lineNumber < rhs.lineNumber
        }

        let succeeded = (reportedSuccess ?? (output.exitCode == 0))
            && output.exitCode == 0
            && FileManager.default.fileExists(atPath: outJsonFile.path)

        var jsonString: String?
        if succeeded {
            let data = try Data(contentsOf: outJsonFile)
            jsonString = String(data: data, encoding: .utf8)
        }

        let rawError: String? = succeeded
            ? nil
            : [output.stderr, output.stdout]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")

        return InkCompilationResult(
            json: jsonString,
            issues: parsedIssues,
            succeeded: succeeded,
            rawError: rawError,
            isExternalBackendFailure: false
        )
    }

    func stats(
        _ inkCode: String,
        includedFiles: [String: String]
    ) async -> InkStoryStats {
        let characters = inkCode.count
        let lines = inkCode.isEmpty ? 0 : inkCode.components(separatedBy: .newlines).count

        guard let resolved = CompilerSettingsStorage.resolveExternalURL() else {
            return InkCompiler.fallbackStats(inkCode: inkCode, characters: characters, lines: lines)
        }

        let accessing = resolved.isSecurityScoped ? resolved.url.startAccessingSecurityScopedResource() : false
        defer {
            if accessing {
                resolved.url.stopAccessingSecurityScopedResource()
            }
        }

        guard FileManager.default.isExecutableFile(atPath: resolved.url.path) else {
            return InkCompiler.fallbackStats(inkCode: inkCode, characters: characters, lines: lines)
        }

        do {
            let workDir = try prepareWorkspace(inkCode: inkCode, includedFiles: includedFiles)
            defer { try? FileManager.default.removeItem(at: workDir) }

            let mainFile = workDir.appendingPathComponent("__main__.ink")
            let output = try await executeProcess(
                compilerURL: resolved.url,
                arguments: ["-j", "-s", mainFile.path],
                trackAsPrimary: false
            )

            for object in Self.extractJSONObjects(from: output.stdout) {
                if let statsDict = object["stats"] as? [String: Any] {
                    return InkStoryStats(
                        words: (statsDict["words"] as? Int) ?? 0,
                        knots: (statsDict["knots"] as? Int) ?? 0,
                        stitches: (statsDict["stitches"] as? Int) ?? 0,
                        functions: (statsDict["functions"] as? Int) ?? 0,
                        choices: (statsDict["choices"] as? Int) ?? 0,
                        gathers: (statsDict["gathers"] as? Int) ?? 0,
                        diverts: (statsDict["diverts"] as? Int) ?? 0,
                        characters: characters,
                        lines: lines
                    )
                }
            }
        } catch {
            // Fall through to lightweight static stats when external binary fails.
        }

        return InkCompiler.fallbackStats(inkCode: inkCode, characters: characters, lines: lines)
    }

    static func validateExecutable(at url: URL) async -> Result<String, Error> {
        guard FileManager.default.isExecutableFile(atPath: url.path) else {
            return .failure(ExternalCompilerError.missingOrNotExecutable(url.path))
        }

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkies_smoke_\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: workDir) }

            let inkFile = workDir.appendingPathComponent("smoke.ink")
            let outFile = workDir.appendingPathComponent("smoke.json")
            try "Hello, Inkies.\n-> END\n".write(to: inkFile, atomically: true, encoding: .utf8)

            let output = try await runOneShotProcess(
                compilerURL: url,
                arguments: ["-j", "-c", "-o", outFile.path, inkFile.path]
            )
            guard output.exitCode == 0, FileManager.default.fileExists(atPath: outFile.path) else {
                let msg = [output.stderr, output.stdout]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")
                return .failure(ExternalCompilerError.smokeTestFailed(msg.isEmpty ? "Exit code \(output.exitCode)" : msg))
            }

            let data = try Data(contentsOf: outFile)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let inkVersion = json["inkVersion"] as? Int else {
                return .failure(ExternalCompilerError.smokeTestFailed("Output is not valid Ink JSON."))
            }

            return .success("inkVersion \(inkVersion)")
        } catch {
            return .failure(ExternalCompilerError.smokeTestFailed(error.localizedDescription))
        }
    }

    private func prepareWorkspace(
        inkCode: String,
        includedFiles: [String: String]
    ) throws -> URL {
        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkies_compile_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        for (rawName, content) in includedFiles {
            let sanitized = InkCompiler.sanitizeIncludeFilename(rawName)
            guard !sanitized.isEmpty, sanitized != "__main__.ink" else { continue }
            let targetURL = workDir.appendingPathComponent(sanitized)
            try? content.write(to: targetURL, atomically: true, encoding: .utf8)
        }

        let mainFile = workDir.appendingPathComponent("__main__.ink")
        try inkCode.write(to: mainFile, atomically: true, encoding: .utf8)
        return workDir
    }

    private func executeProcess(
        compilerURL: URL,
        arguments: [String],
        trackAsPrimary: Bool
    ) async throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = compilerURL
        process.arguments = arguments
        process.currentDirectoryURL = compilerURL.deletingLastPathComponent()

        if trackAsPrimary {
            currentProcess = process
        }

        return try await Self.runConfiguredProcess(process)
    }

    private static func runOneShotProcess(
        compilerURL: URL,
        arguments: [String]
    ) async throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = compilerURL
        process.arguments = arguments
        process.currentDirectoryURL = compilerURL.deletingLastPathComponent()
        return try await runConfiguredProcess(process)
    }

    private static func runConfiguredProcess(
        _ process: Process
    ) async throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        let outputBuffer = PipeBuffer()
        let errorBuffer = PipeBuffer()
        outputPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            } else {
                outputBuffer.append(data)
            }
        }
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            } else {
                errorBuffer.append(data)
            }
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { finishedProcess in
                    outputPipe.fileHandleForReading.readabilityHandler = nil
                    errorPipe.fileHandleForReading.readabilityHandler = nil
                    let outStr = String(data: outputBuffer.snapshot(), encoding: .utf8) ?? ""
                    let errStr = String(data: errorBuffer.snapshot(), encoding: .utf8) ?? ""
                    continuation.resume(returning: (finishedProcess.terminationStatus, outStr, errStr))
                }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            if process.isRunning {
                process.terminate()
            }
        }
    }

    /// Splits concatenated JSON objects emitted by `inklecate -j`.
    nonisolated static func extractJSONObjects(from text: String) -> [[String: Any]] {
        var results: [[String: Any]] = []
        var depth = 0
        var inString = false
        var escaped = false
        var objectStart: String.Index?

        var idx = text.startIndex
        while idx < text.endIndex {
            let ch = text[idx]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else {
                if ch == "\"" {
                    inString = true
                } else if ch == "{" {
                    if depth == 0 {
                        objectStart = idx
                    }
                    depth += 1
                } else if ch == "}" {
                    depth -= 1
                    if depth == 0, let start = objectStart {
                        let slice = String(text[start...idx])
                        if let data = slice.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                            results.append(obj)
                        }
                        objectStart = nil
                    } else if depth < 0 {
                        depth = 0
                        objectStart = nil
                    }
                }
            }
            idx = text.index(after: idx)
        }
        return results
    }
}

private final class PipeBuffer: @unchecked Sendable {
    nonisolated(unsafe) private var data = Data()
    private let lock = NSLock()

    nonisolated func append(_ chunk: Data) {
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    nonisolated func snapshot() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}
