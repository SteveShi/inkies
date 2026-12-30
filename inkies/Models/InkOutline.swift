import Foundation

struct InkOutlineItem: Identifiable, Sendable, Equatable, Hashable {
    enum Kind: String, Sendable, Hashable {
        case knot
        case stitch
        case function
    }

    let kind: Kind
    let name: String
    let path: String
    let parameters: String?
    let lineNumber: Int

    var id: String {
        "\(kind.rawValue):\(path):\(lineNumber)"
    }

    var displaySignature: String {
        if let parameters, !parameters.isEmpty {
            return "\(name)(\(parameters))"
        }
        return name
    }
}

nonisolated enum InkOutlineParser {
    private static let knotRegex = try? NSRegularExpression(
        pattern: #"^\s*={2,}\s*(?:(function)\s+)?([\p{L}\p{N}_]+)(?:\s*\(([^)]*)\))?\s*=*\s*(?://.*)?$"#,
        options: []
    )
    private static let stitchRegex = try? NSRegularExpression(
        pattern: #"^\s*=\s*([\p{L}\p{N}_]+)(?:\s*\(([^)]*)\))?\s*(?://.*)?$"#,
        options: []
    )

    static func parse(_ text: String) -> [InkOutlineItem] {
        var items: [InkOutlineItem] = []
        var currentKnot: String?
        var inBlockComment = false

        let lines = text.components(separatedBy: .newlines)
        for (index, rawLine) in lines.enumerated() {
            let lineNumber = index + 1
            let line = stripBlockCommentState(from: rawLine, inBlockComment: &inBlockComment)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("//") else { continue }

            let nsRange = NSRange(line.startIndex..., in: line)

            if let match = knotRegex?.firstMatch(in: line, options: [], range: nsRange),
               let nameRange = Range(match.range(at: 2), in: line) {
                let isFunction = match.range(at: 1).location != NSNotFound
                let name = String(line[nameRange])
                let params: String? = {
                    guard match.range(at: 3).location != NSNotFound,
                          let r = Range(match.range(at: 3), in: line) else { return nil }
                    return String(line[r]).trimmingCharacters(in: .whitespaces)
                }()

                if !isFunction {
                    currentKnot = name
                }

                items.append(
                    InkOutlineItem(
                        kind: isFunction ? .function : .knot,
                        name: name,
                        path: name,
                        parameters: params,
                        lineNumber: lineNumber
                    )
                )
                continue
            }

            if !trimmed.hasPrefix("=="),
               let match = stitchRegex?.firstMatch(in: line, options: [], range: nsRange),
               let nameRange = Range(match.range(at: 1), in: line) {
                let name = String(line[nameRange])
                let params: String? = {
                    guard match.range(at: 2).location != NSNotFound,
                          let r = Range(match.range(at: 2), in: line) else { return nil }
                    return String(line[r]).trimmingCharacters(in: .whitespaces)
                }()
                let path = currentKnot.map { "\($0).\(name)" } ?? name
                items.append(
                    InkOutlineItem(
                        kind: .stitch,
                        name: name,
                        path: path,
                        parameters: params,
                        lineNumber: lineNumber
                    )
                )
            }
        }
        return items
    }

    private static func stripBlockCommentState(from line: String, inBlockComment: inout Bool) -> String {
        var result = ""
        var i = line.startIndex

        while i < line.endIndex {
            let next = line.index(after: i)
            if inBlockComment {
                if line[i] == "*", next < line.endIndex, line[next] == "/" {
                    inBlockComment = false
                    i = line.index(after: next)
                } else {
                    i = next
                }
            } else {
                if line[i] == "/", next < line.endIndex, line[next] == "*" {
                    inBlockComment = true
                    i = line.index(after: next)
                } else {
                    result.append(line[i])
                    i = next
                }
            }
        }
        return result
    }
}
