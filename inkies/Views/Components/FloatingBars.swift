import SwiftUI

private enum FloatingCapsuleMetrics {
    static let height: CGFloat = 28
    static let horizontalPadding: CGFloat = 11
}

struct EditorStatusBar: View {
    @Binding var isAutoRenderEnabled: Bool
    let isCompiling: Bool
    let errorCount: Int
    let warningCount: Int
    let todoCount: Int
    let cursorLine: Int
    let cursorColumn: Int
    let onCompileNow: () -> Void
    let onOpenIssues: () -> Void

    var body: some View {
        InkiesGlassContainer(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Button {
                        isAutoRenderEnabled.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isAutoRenderEnabled ? "bolt.fill" : "bolt.slash")
                                .foregroundStyle(isAutoRenderEnabled ? Color.accentColor : Color.secondary)
                            Text(isAutoRenderEnabled ? String(localized: "Live") : String(localized: "Paused"))
                                .font(.caption.weight(.medium))
                        }
                    }
                    .buttonStyle(.plain)
                    .help(isAutoRenderEnabled ? String(localized: "Pause live compilation") : String(localized: "Resume live compilation"))

                    if !isAutoRenderEnabled {
                        Divider()
                            .frame(height: 12)
                        Button {
                            onCompileNow()
                        } label: {
                            Label(String(localized: "Compile"), systemImage: "play.fill")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "Compile and refresh preview"))
                    } else if isCompiling {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                .padding(.horizontal, FloatingCapsuleMetrics.horizontalPadding)
                .frame(height: FloatingCapsuleMetrics.height)
                .inkiesGlassCapsule(interactive: true)

                Button(action: onOpenIssues) {
                    HStack(spacing: 8) {
                        issueBadge(count: errorCount, icon: "xmark.circle.fill", color: errorCount > 0 ? .red : .secondary)
                        issueBadge(count: warningCount, icon: "exclamationmark.triangle.fill", color: warningCount > 0 ? .orange : .secondary)
                        if todoCount > 0 {
                            issueBadge(count: todoCount, icon: "checklist", color: .teal)
                        }
                    }
                    .padding(.horizontal, FloatingCapsuleMetrics.horizontalPadding)
                    .frame(height: FloatingCapsuleMetrics.height)
                }
                .buttonStyle(.plain)
                .inkiesGlassCapsule(interactive: true)
                .help(String(localized: "Show Issues in Inspector"))

                Spacer(minLength: 0)

                Text("Ln \(cursorLine), Col \(cursorColumn)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, FloatingCapsuleMetrics.horizontalPadding)
                    .frame(height: FloatingCapsuleMetrics.height)
                    .inkiesGlassCapsule()
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }

    private func issueBadge(count: Int, icon: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(color)
            Text("\(count)")
                .font(.system(.caption, design: .monospaced).weight(count > 0 ? .semibold : .regular))
                .foregroundStyle(count > 0 ? .primary : .secondary)
        }
    }
}

struct PreviewControlBar: View {
    @Binding var isTagsVisible: Bool
    let currentStartPath: String
    let playableNodes: [InkOutlineItem]
    let statusNote: String?
    let onSelectStartPath: (String) -> Void

    var body: some View {
        InkiesGlassContainer(spacing: 8) {
            HStack(spacing: 8) {
                Menu {
                    Button {
                        onSelectStartPath("")
                    } label: {
                        HStack {
                            Text(String(localized: "Start of Story"))
                            if currentStartPath.isEmpty {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    if !playableNodes.isEmpty {
                        Divider()
                        ForEach(playableNodes) { node in
                            Button {
                                onSelectStartPath(node.path)
                            } label: {
                                HStack {
                                    Text(node.kind == .stitch ? "  ↳ \(node.path)" : node.path)
                                    if currentStartPath == node.path {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "flag")
                            .font(.caption)
                        Text(currentStartPath.isEmpty ? String(localized: "Start") : currentStartPath)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, FloatingCapsuleMetrics.horizontalPadding)
                .frame(height: FloatingCapsuleMetrics.height)
                .inkiesGlassCapsule(interactive: true)
                .help(String(localized: "Choose starting knot or stitch"))

                Button {
                    isTagsVisible.toggle()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "number")
                            .font(.caption)
                            .foregroundStyle(isTagsVisible ? Color.accentColor : Color.secondary)
                        Text(String(localized: "Tags"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(isTagsVisible ? .primary : .secondary)
                    }
                    .padding(.horizontal, FloatingCapsuleMetrics.horizontalPadding)
                    .frame(height: FloatingCapsuleMetrics.height)
                }
                .buttonStyle(.plain)
                .inkiesGlassCapsule(interactive: true)
                .help(isTagsVisible ? String(localized: "Hide Ink tags in preview") : String(localized: "Show Ink tags in preview"))

                Spacer(minLength: 0)

                if let statusNote, !statusNote.isEmpty {
                    Text(statusNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, FloatingCapsuleMetrics.horizontalPadding)
                        .frame(height: FloatingCapsuleMetrics.height)
                        .inkiesGlassCapsule()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }
}
