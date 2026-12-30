import Foundation

nonisolated struct InkIssue: Identifiable, Sendable, Equatable, Hashable {
    let type: IssueType
    let lineNumber: Int
    let message: String
    let filename: String?

    var id: String {
        "\(type.rawValue):\(filename ?? ""):\(lineNumber):\(message)"
    }

    nonisolated init(type: IssueType, lineNumber: Int, message: String, filename: String? = nil) {
        self.type = type
        self.lineNumber = lineNumber
        self.message = message
        self.filename = filename
    }

    enum IssueType: String, Sendable, Hashable {
        case error = "ERROR"
        case warning = "WARNING"
        case todo = "TODO"

        nonisolated var severityRank: Int {
            switch self {
            case .error: return 0
            case .warning: return 1
            case .todo: return 2
            }
        }
    }
}
