import SwiftUI

enum InspectorTab: String, CaseIterable, Identifiable {
    case issues
    case outline
    case variables

    var id: String { rawValue }

    var title: String {
        switch self {
        case .issues: return String(localized: "Issues")
        case .outline: return String(localized: "Outline")
        case .variables: return String(localized: "Variables")
        }
    }

    var systemImage: String {
        switch self {
        case .issues: return "exclamationmark.triangle"
        case .outline: return "list.bullet.indent"
        case .variables: return "slider.horizontal.3"
        }
    }
}

struct InkInspectorView: View {
    @Binding var selectedTab: InspectorTab
    let issues: [InkIssue]
    let runtimeIssues: [InkRuntimeIssue]
    let outline: [InkOutlineItem]
    let variables: [InkVariableSnapshot]
    let activeStartPath: String
    let onSelectLine: (Int) -> Void
    let onPlayFromPath: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Picker(String(localized: "Inspector Section"), selection: $selectedTab) {
                ForEach(InspectorTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            Group {
                switch selectedTab {
                case .issues:
                    IssuesListTab(
                        issues: issues,
                        runtimeIssues: runtimeIssues,
                        onSelectLine: onSelectLine
                    )
                case .outline:
                    OutlineListTab(
                        outline: outline,
                        activeStartPath: activeStartPath,
                        onSelectLine: onSelectLine,
                        onPlayFromPath: onPlayFromPath
                    )
                case .variables:
                    VariablesListTab(variables: variables)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct IssuesListTab: View {
    let issues: [InkIssue]
    let runtimeIssues: [InkRuntimeIssue]
    let onSelectLine: (Int) -> Void

    var body: some View {
        if issues.isEmpty && runtimeIssues.isEmpty {
            ContentUnavailableView(
                String(localized: "No Issues"),
                systemImage: "checkmark.circle",
                description: Text(String(localized: "Your Ink script compiled cleanly."))
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                if !runtimeIssues.isEmpty {
                    Section(String(localized: "Runtime")) {
                        ForEach(runtimeIssues) { issue in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: issue.isError ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(issue.isError ? .red : .orange)
                                    .padding(.top, 2)
                                Text(issue.message)
                                    .font(.callout)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if !issues.isEmpty {
                    Section(String(localized: "Compiler")) {
                        ForEach(issues) { issue in
                            Button {
                                onSelectLine(issue.lineNumber)
                            } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: iconName(for: issue.type))
                                        .foregroundStyle(iconColor(for: issue.type))
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(issue.message)
                                            .font(.callout)
                                            .foregroundStyle(.primary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        HStack(spacing: 6) {
                                            Text(String(localized: "Line \(issue.lineNumber)"))
                                            if let filename = issue.filename {
                                                Text("· \(filename)")
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    private func iconName(for type: InkIssue.IssueType) -> String {
        switch type {
        case .error: return "xmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .todo: return "checklist"
        }
    }

    private func iconColor(for type: InkIssue.IssueType) -> Color {
        switch type {
        case .error: return .red
        case .warning: return .orange
        case .todo: return .teal
        }
    }
}

private struct OutlineListTab: View {
    let outline: [InkOutlineItem]
    let activeStartPath: String
    let onSelectLine: (Int) -> Void
    let onPlayFromPath: (String) -> Void

    var body: some View {
        if outline.isEmpty {
            ContentUnavailableView(
                String(localized: "No Outline Symbols"),
                systemImage: "list.bullet.indent",
                description: Text(String(localized: "Add knots (=== name ===), stitches (= name), or functions to navigate quickly."))
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(outline) { item in
                HStack(spacing: 8) {
                    Button {
                        onSelectLine(item.lineNumber)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: symbolName(for: item.kind))
                                .font(.caption)
                                .foregroundStyle(symbolColor(for: item.kind))
                                .frame(width: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.displaySignature)
                                    .font(item.kind == .knot ? .callout.weight(.semibold) : .callout)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(String(localized: "Line \(item.lineNumber)"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, item.kind == .stitch ? 14 : 0)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if item.kind != .function {
                        Button {
                            onPlayFromPath(item.path)
                        } label: {
                            Image(systemName: activeStartPath == item.path ? "play.circle.fill" : "play.circle")
                                .foregroundStyle(activeStartPath == item.path ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "Play from \(item.path)"))
                    }
                }
                .padding(.vertical, 2)
            }
            .listStyle(.inset)
        }
    }

    private func symbolName(for kind: InkOutlineItem.Kind) -> String {
        switch kind {
        case .knot: return "bookmark.fill"
        case .stitch: return "arrow.turn.down.right"
        case .function: return "function"
        }
    }

    private func symbolColor(for kind: InkOutlineItem.Kind) -> Color {
        switch kind {
        case .knot: return .purple
        case .stitch: return .blue
        case .function: return .orange
        }
    }
}

private struct VariablesListTab: View {
    let variables: [InkVariableSnapshot]

    var body: some View {
        if variables.isEmpty {
            ContentUnavailableView(
                String(localized: "No Variables"),
                systemImage: "slider.horizontal.3",
                description: Text(String(localized: "Global VAR and LIST values will appear here live while playing your story."))
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(variables) { variable in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(variable.name)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text(variable.value)
                        .font(.system(.callout, design: .monospaced))
                        .fontWeight(variable.changed ? .semibold : .regular)
                        .foregroundStyle(variable.changed ? Color.accentColor : Color.secondary)
                        .multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 2)
            }
            .listStyle(.inset)
        }
    }
}
