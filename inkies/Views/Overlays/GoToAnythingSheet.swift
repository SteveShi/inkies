import SwiftUI

struct GoToAnythingSheet: View {
    let items: [Item]
    let currentOutline: [InkOutlineItem]
    let onSelectDocument: (Item) -> Void
    let onSelectOutline: (InkOutlineItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var isFocused: Bool

    private var filteredOutline: [InkOutlineItem] {
        guard !query.isEmpty else { return currentOutline }
        return currentOutline.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.path.localizedCaseInsensitiveContains(query)
        }
    }

    private var filteredDocuments: [Item] {
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(String(localized: "Go to knot, stitch, function, or document..."), text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isFocused)
                    .onSubmit(selectFirstMatch)

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            Divider()

            if filteredOutline.isEmpty && filteredDocuments.isEmpty {
                ContentUnavailableView(
                    String(localized: "No Matches"),
                    systemImage: "magnifyingglass",
                    description: Text(String(localized: "Try another knot name or document title."))
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    if !filteredOutline.isEmpty {
                        Section(String(localized: "Symbols in Current Document")) {
                            ForEach(filteredOutline) { symbol in
                                Button {
                                    onSelectOutline(symbol)
                                    dismiss()
                                } label: {
                                    HStack {
                                        Image(systemName: symbolIcon(for: symbol.kind))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 18)
                                        Text(symbol.displaySignature)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Text(String(localized: "Line \(symbol.lineNumber)"))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !filteredDocuments.isEmpty {
                        Section(String(localized: "Documents")) {
                            ForEach(filteredDocuments) { doc in
                                Button {
                                    onSelectDocument(doc)
                                    dismiss()
                                } label: {
                                    HStack {
                                        Image(systemName: "doc.text")
                                            .foregroundStyle(.secondary)
                                            .frame(width: 18)
                                        Text(doc.title.isEmpty ? String(localized: "Untitled") : doc.title)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(width: 520, height: 380)
        .onAppear {
            isFocused = true
        }
        .onExitCommand {
            dismiss()
        }
    }

    private func selectFirstMatch() {
        if let firstSymbol = filteredOutline.first {
            onSelectOutline(firstSymbol)
            dismiss()
        } else if let firstDoc = filteredDocuments.first {
            onSelectDocument(firstDoc)
            dismiss()
        }
    }

    private func symbolIcon(for kind: InkOutlineItem.Kind) -> String {
        switch kind {
        case .knot: return "bookmark.fill"
        case .stitch: return "arrow.turn.down.right"
        case .function: return "function"
        }
    }
}
