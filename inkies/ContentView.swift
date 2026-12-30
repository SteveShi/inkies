import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.openSettings) private var openSettings
    @Query(sort: \Item.timestamp, order: .reverse) private var items: [Item]

    @AppStorage("appTheme") private var appTheme: AppTheme = .system
    @AppStorage("isAutoRenderEnabled") private var isAutoRenderEnabled = true
    @AppStorage("isTagsVisible") private var isTagsVisible = true
    @AppStorage("lastSeenWhatsNewVersion") private var lastSeenVersion = ""

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var selection: Item?
    @State private var searchText = ""

    // Sheets & Alerts
    @State private var showingWhatsNew = false
    @State private var showingGoToAnything = false
    @State private var showingRenameAlert = false
    @State private var itemToRename: Item?
    @State private var renameTitle = ""

    // Inspector
    @State private var showingInspector = false
    @State private var inspectorTab: InspectorTab = .issues
    @State private var nextIssueCursor = 0

    // Export
    @State private var showingExport = false
    @State private var exportType: UTType = .ink
    @State private var exportDocument: InkExportDocument?
    @State private var showingExportError = false
    @State private var exportErrorMessage = ""

    // Stats
    @State private var showingWordCount = false
    @State private var storyStats: InkStoryStats?

    // Editor & Preview Runtime
    @State private var editorHandler = EditorActionHandler()
    @State private var webViewHandler = WebViewActionHandler()
    @State private var inkIssues: [InkIssue] = []
    @State private var outlineItems: [InkOutlineItem] = []
    @State private var externalBackendError: String?
    @State private var isCompiling = false
    @State private var hasRenderedSuccessForDocument = false
    @State private var lastCompiledContent = ""
    @State private var debounceTask: Task<Void, Never>?
    @State private var compilationTask: Task<Void, Never>?

    private var effectiveColorScheme: ColorScheme {
        appTheme.resolvedColorScheme(system: systemColorScheme)
    }

    private var filteredItems: [Item] {
        guard !searchText.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.content.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var errorCount: Int {
        inkIssues.filter { $0.type == .error }.count
            + webViewHandler.runtimeIssues.filter(\.isError).count
    }

    private var warningCount: Int {
        inkIssues.filter { $0.type == .warning }.count
            + webViewHandler.runtimeIssues.filter { !$0.isError }.count
    }

    private var todoCount: Int {
        inkIssues.filter { $0.type == .todo }.count
    }

    private var playableOutlineNodes: [InkOutlineItem] {
        outlineItems.filter { $0.kind != .function }
    }

    var body: some View {
        splitWorkspaceView
            .modifier(notificationBindings)
            .modifier(presentationBindings)
    }

    private var splitWorkspaceView: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarView
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
                .searchable(text: $searchText, placement: .sidebar, prompt: String(localized: "Filter stories"))
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: addItem) {
                            Label(String(localized: "New Ink File"), systemImage: "square.and.pencil")
                        }
                        .help(String(localized: "New Ink File (⌘N)"))
                    }
                }
        } content: {
            editorColumnView
                .navigationSplitViewColumnWidth(min: 320, ideal: 460, max: .infinity)
        } detail: {
            previewColumnView
                .navigationSplitViewColumnWidth(min: 320, ideal: 440, max: .infinity)
                .toolbar {
                    detailToolbar
                }
        }
        .navigationSplitViewStyle(.balanced)
        .inspector(isPresented: $showingInspector) {
            InkInspectorView(
                selectedTab: $inspectorTab,
                issues: inkIssues,
                runtimeIssues: webViewHandler.runtimeIssues,
                outline: outlineItems,
                variables: webViewHandler.variables,
                activeStartPath: webViewHandler.currentStartPath,
                onSelectLine: { line in
                    editorHandler.scrollToLine(line)
                },
                onPlayFromPath: { path in
                    webViewHandler.jumpToPath(path)
                }
            )
            .inspectorColumnWidth(min: 240, ideal: 280, max: 360)
        }
        .onAppear(perform: handleAppear)
        .onChange(of: selection) { _, newValue in
            handleSelectionChange(newValue)
        }
        .onChange(of: isAutoRenderEnabled) { _, newValue in
            if newValue, let item = selection {
                compileContent(item.content, preserveProgress: true)
            }
        }
        .onChange(of: selection?.content) { _, newValue in
            handleContentEdit(newValue)
        }
    }

    private var notificationBindings: ContentNotificationBindings {
        ContentNotificationBindings(
            onAddItem: addItem,
            onSaveProject: { try? modelContext.save() },
            onFindInEditor: { editorHandler.showFindBar(replace: false) },
            onFindAndReplace: { editorHandler.showFindBar(replace: true) },
            onGotoAnything: { showingGoToAnything = true },
            onNextIssue: jumpToNextIssue,
            onShowWordCount: requestStoryStats,
            onInsertSnippet: { snippet in
                if selection == nil { addItem() }
                editorHandler.insertSnippet(snippet)
            },
            onShowWhatsNew: { showingWhatsNew = true },
            onToggleInspector: { showingInspector.toggle() },
            onRestartStory: { webViewHandler.restart() },
            onStepBackStory: {
                if webViewHandler.canUndo { webViewHandler.undo() }
            },
            onExportInk: {
                if let item = selection { prepareExportInk(item) }
            },
            onExportJSON: {
                if let item = selection { Task { await prepareExportJson(item) } }
            },
            onExportWeb: {
                if let item = selection { Task { await prepareExportWeb(item) } }
            },
            onCompilerConfigChanged: {
                externalBackendError = nil
                if let item = selection {
                    compileContent(item.content, preserveProgress: true)
                }
            }
        )
    }

    private var presentationBindings: ContentPresentationBindings {
        ContentPresentationBindings(
            showingWhatsNew: $showingWhatsNew,
            showingGoToAnything: $showingGoToAnything,
            showingRenameAlert: $showingRenameAlert,
            renameTitle: $renameTitle,
            showingExport: $showingExport,
            exportDocument: exportDocument,
            exportType: exportType,
            defaultExportFilename: defaultExportFilename,
            showingExportError: $showingExportError,
            exportErrorMessage: exportErrorMessage,
            showingWordCount: $showingWordCount,
            statsAlertMessage: statsAlertMessage,
            items: items,
            outlineItems: outlineItems,
            onSelectDocument: { selection = $0 },
            onSelectOutline: { editorHandler.scrollToLine($0.lineNumber) },
            onConfirmRename: {
                if let item = itemToRename {
                    item.title = renameTitle
                    item.timestamp = Date()
                    try? modelContext.save()
                }
            }
        )
    }

    // MARK: - Subviews

    private var sidebarView: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label(String(localized: "No Stories Yet"), systemImage: "doc.text")
                } description: {
                    Text(String(localized: "Create a new Ink file or open a sample story."))
                } actions: {
                    Button(String(localized: "New Ink File"), action: addItem)
                        .inkiesGlassProminentButtonStyle()
                }
            } else {
                List(selection: $selection) {
                    ForEach(filteredItems) { item in
                        NavigationLink(value: item) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title.isEmpty ? String(localized: "Untitled") : item.title)
                                    .font(.body)
                                    .lineLimit(1)
                                Text(item.timestamp, format: .dateTime.month().day().hour().minute())
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .contextMenu {
                            Button(String(localized: "Rename")) {
                                itemToRename = item
                                renameTitle = item.title
                                showingRenameAlert = true
                            }
                            Button(String(localized: "Delete"), role: .destructive) {
                                deleteItem(item)
                            }
                            Divider()
                            Menu(String(localized: "Export...")) {
                                Button(String(localized: "Export Ink (.ink)")) { prepareExportInk(item) }
                                Button(String(localized: "Export JSON (.json)")) {
                                    Task { await prepareExportJson(item) }
                                }
                                Button(String(localized: "Export Web (.html)")) {
                                    Task { await prepareExportWeb(item) }
                                }
                            }
                        }
                    }
                    .onDelete(perform: deleteItems)
                }
                .listStyle(.sidebar)
            }
        }
    }

    @ViewBuilder
    private var editorColumnView: some View {
        if let item = selection {
            EditorSurfaceView(
                item: item,
                colorScheme: effectiveColorScheme,
                issues: inkIssues,
                editorHandler: editorHandler,
                isAutoRenderEnabled: $isAutoRenderEnabled,
                isCompiling: isCompiling,
                errorCount: errorCount,
                warningCount: warningCount,
                todoCount: todoCount,
                externalBackendError: externalBackendError,
                onCompileNow: {
                    compileContent(item.content, preserveProgress: true)
                },
                onOpenIssues: {
                    inspectorTab = .issues
                    showingInspector = true
                },
                onSwitchToBuiltInCompiler: switchToBuiltInCompiler,
                onOpenCompilerSettings: { openSettings() }
            )
        } else {
            ContentUnavailableView {
                Label(String(localized: "No Story Selected"), systemImage: "doc.plaintext")
            } description: {
                Text(String(localized: "Select a story from the sidebar, create a new one, or load an example."))
            } actions: {
                HStack(spacing: 12) {
                    Button(String(localized: "New Ink File"), action: addItem)
                        .inkiesGlassProminentButtonStyle()
                    Button(String(localized: "Load Sample Story"), action: createSampleStory)
                        .inkiesGlassButtonStyle()
                }
            }
        }
    }

    @ViewBuilder
    private var previewColumnView: some View {
        let previewBg = effectiveColorScheme == .dark
            ? Color(red: 0.110, green: 0.110, blue: 0.118)
            : Color(red: 0.980, green: 0.976, blue: 0.965)

        if selection != nil {
            WebView(
                colorScheme: effectiveColorScheme,
                tagsVisible: isTagsVisible,
                actionHandler: webViewHandler
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
            .background(previewBg)
            .overlay(alignment: .bottom) {
                PreviewControlBar(
                    isTagsVisible: $isTagsVisible,
                    currentStartPath: webViewHandler.currentStartPath,
                    playableNodes: playableOutlineNodes,
                    statusNote: webViewHandler.statusNote,
                    onSelectStartPath: { path in
                        webViewHandler.jumpToPath(path)
                    }
                )
            }
        } else {
            ContentUnavailableView(
                String(localized: "Story Preview"),
                systemImage: "book.pages",
                description: Text(String(localized: "Your interactive story preview will appear here."))
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(previewBg)
        }
    }

    // MARK: - HIG Detail Toolbar (3 clear semantic groups with Liquid Glass ToolbarSpacer)

    @ToolbarContentBuilder
    private var detailToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button(action: { webViewHandler.undo() }) {
                Label(String(localized: "Step Back"), systemImage: "backward.frame")
            }
            .help(String(localized: "Return to previous choice (⌥⌘←)"))
            .disabled(selection == nil || !webViewHandler.canUndo)

            Button(action: { webViewHandler.restart() }) {
                Label(String(localized: "Restart Story"), systemImage: "arrow.counterclockwise")
            }
            .help(String(localized: "Restart story (⌘R)"))
            .disabled(selection == nil)
        }

        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Picker(String(localized: "Appearance"), selection: $appTheme) {
                    ForEach(AppTheme.allCases) { theme in
                        Label(theme.localizedName, systemImage: theme.symbolName)
                            .tag(theme)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label(appTheme.localizedName, systemImage: appTheme.symbolName)
            }
            .help(String(localized: "Switch Light, Dark, or System Appearance"))

            Menu {
                Button(String(localized: "Export Ink (.ink)")) {
                    if let item = selection { prepareExportInk(item) }
                }
                Button(String(localized: "Export JSON (.json)")) {
                    if let item = selection { Task { await prepareExportJson(item) } }
                }
                Button(String(localized: "Export Web (.html)")) {
                    if let item = selection { Task { await prepareExportWeb(item) } }
                }
            } label: {
                Label(String(localized: "Export"), systemImage: "square.and.arrow.up")
            }
            .help(String(localized: "Export Story"))
            .disabled(selection == nil)
        }

        if #available(macOS 26, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                showingInspector.toggle()
            } label: {
                Label(String(localized: "Toggle Inspector"), systemImage: "sidebar.trailing")
            }
            .badge(errorCount > 0 ? errorCount : 0)
            .help(String(localized: "Show Issues, Outline, and Variables (⌥⌘I)"))
        }
    }

    // MARK: - Lifecycle & Compilation

    private func handleAppear() {
        if selection == nil, let first = items.first {
            selection = first
        }
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        if lastSeenVersion != currentVersion {
            lastSeenVersion = currentVersion
            showingWhatsNew = true
        }
    }

    private func handleSelectionChange(_ newValue: Item?) {
        debounceTask?.cancel()
        compilationTask?.cancel()
        webViewHandler.resetDocumentSession()
        hasRenderedSuccessForDocument = false
        nextIssueCursor = 0

        if let newItem = newValue {
            outlineItems = InkOutlineParser.parse(newItem.content)
            if newItem.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                inkIssues = []
                lastCompiledContent = ""
                webViewHandler.showEmptyState()
            } else {
                compileContent(newItem.content, preserveProgress: false)
            }
        } else {
            inkIssues = []
            outlineItems = []
            lastCompiledContent = ""
        }
    }

    private func handleContentEdit(_ newValue: String?) {
        guard let content = newValue else { return }
        outlineItems = InkOutlineParser.parse(content)

        guard isAutoRenderEnabled, content != lastCompiledContent else { return }
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            if !Task.isCancelled {
                compileContent(content, preserveProgress: true)
            }
        }
    }

    private func siblingIncludedFiles(excluding current: Item?) -> [String: String] {
        var map: [String: String] = [:]
        for doc in items where doc.id != current?.id {
            let name = doc.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            map[name] = doc.content
        }
        return map
    }

    private func compileContent(_ content: String, preserveProgress: Bool) {
        lastCompiledContent = content
        compilationTask?.cancel()

        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            inkIssues = []
            isCompiling = false
            webViewHandler.showEmptyState()
            return
        }

        let includes = siblingIncludedFiles(excluding: selection)
        isCompiling = true

        compilationTask = Task {
            do {
                let result = try await InkCompiler.shared.compile(content, includedFiles: includes)
                guard !Task.isCancelled else { return }

                isCompiling = false
                inkIssues = result.issues
                externalBackendError = result.isExternalBackendFailure ? result.rawError : nil

                if let json = result.json, result.succeeded {
                    hasRenderedSuccessForDocument = true
                    webViewHandler.update(json: json, preserveProgress: preserveProgress)
                } else if result.isExternalBackendFailure {
                    webViewHandler.showCompilerError(
                        result.rawError ?? String(localized: "Local inklecate failed to run.")
                    )
                } else if !hasRenderedSuccessForDocument {
                    let message = result.issues
                        .filter { $0.type == .error }
                        .map { "Line \($0.lineNumber): \($0.message)" }
                        .joined(separator: "\n")
                    webViewHandler.showCompilerError(
                        message.isEmpty ? (result.rawError ?? String(localized: "Compilation failed.")) : message
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                isCompiling = false
                if !hasRenderedSuccessForDocument {
                    webViewHandler.showCompilerError(error.localizedDescription)
                }
            }
        }
    }

    private func switchToBuiltInCompiler() {
        CompilerSettingsStorage.backendMode = .embeddedJS
        externalBackendError = nil
        Task {
            await InkCompiler.shared.clearCache()
            if let item = selection {
                compileContent(item.content, preserveProgress: true)
            }
        }
    }

    private func jumpToNextIssue() {
        guard !inkIssues.isEmpty else { return }
        inspectorTab = .issues
        if !showingInspector {
            showingInspector = true
        }
        let target = inkIssues[nextIssueCursor % inkIssues.count]
        nextIssueCursor = (nextIssueCursor + 1) % inkIssues.count
        editorHandler.scrollToLine(target.lineNumber)
    }

    private func requestStoryStats() {
        guard let item = selection else { return }
        let content = item.content
        let includes = siblingIncludedFiles(excluding: item)
        Task {
            storyStats = await InkCompiler.shared.stats(content, includedFiles: includes)
            showingWordCount = true
        }
    }

    private var statsAlertMessage: String {
        guard let stats = storyStats else { return "" }
        return """
        \(String(localized: "Words")): \(stats.words)
        \(String(localized: "Characters")): \(stats.characters)
        \(String(localized: "Lines")): \(stats.lines)
        \(String(localized: "Knots")): \(stats.knots)
        \(String(localized: "Stitches")): \(stats.stitches)
        \(String(localized: "Functions")): \(stats.functions)
        \(String(localized: "Choices")): \(stats.choices)
        \(String(localized: "Gathers")): \(stats.gathers)
        \(String(localized: "Diverts")): \(stats.diverts)
        """
    }

    // MARK: - Document & Export Actions

    private var defaultExportFilename: String {
        let base = selection?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch exportType {
        case .ink: return base.isEmpty ? "Story" : base
        case .json: return base.isEmpty ? "story" : base
        case .html: return base.isEmpty ? "index" : base
        default: return "file"
        }
    }

    private func prepareExportInk(_ item: Item) {
        exportType = .ink
        exportDocument = InkExportDocument(content: item.content, utType: .ink)
        showingExport = true
    }

    private func prepareExportJson(_ item: Item) async {
        do {
            let json = try await InkCompiler.shared.compileJSONOnly(
                item.content,
                includedFiles: siblingIncludedFiles(excluding: item)
            )
            exportType = .json
            exportDocument = InkExportDocument(content: json, utType: .json)
            showingExport = true
        } catch {
            exportErrorMessage = error.localizedDescription
            showingExportError = true
        }
    }

    private func prepareExportWeb(_ item: Item) async {
        do {
            let json = try await InkCompiler.shared.compileJSONOnly(
                item.content,
                includedFiles: siblingIncludedFiles(excluding: item)
            )
            let html = generateExportHTML(
                for: json,
                colorScheme: effectiveColorScheme,
                title: item.title.isEmpty ? "Ink Story" : item.title
            )
            exportType = .html
            exportDocument = InkExportDocument(content: html, utType: .html)
            showingExport = true
        } catch {
            exportErrorMessage = error.localizedDescription
            showingExportError = true
        }
    }

    private func addItem() {
        withAnimation {
            let newItem = Item(
                timestamp: Date(),
                title: String(localized: "New Document"),
                content: ""
            )
            modelContext.insert(newItem)
            selection = newItem
            try? modelContext.save()
        }
    }

    private func createSampleStory() {
        let sample = InkSnippet.fromFile(name: "The Intercept", filename: "theintercept")
        withAnimation {
            let newItem = Item(
                timestamp: Date(),
                title: "The Intercept",
                content: sample.ink
            )
            modelContext.insert(newItem)
            selection = newItem
            try? modelContext.save()
        }
    }

    private func deleteItem(_ item: Item) {
        if selection?.id == item.id {
            selection = nil
        }
        modelContext.delete(item)
        try? modelContext.save()
    }

    private func deleteItems(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                let item = filteredItems[index]
                if selection?.id == item.id {
                    selection = nil
                }
                modelContext.delete(item)
            }
            try? modelContext.save()
        }
    }
}

private struct EditorSurfaceView: View {
    @Bindable var item: Item
    let colorScheme: ColorScheme
    let issues: [InkIssue]
    let editorHandler: EditorActionHandler
    @Binding var isAutoRenderEnabled: Bool
    let isCompiling: Bool
    let errorCount: Int
    let warningCount: Int
    let todoCount: Int
    let externalBackendError: String?
    let onCompileNow: () -> Void
    let onOpenIssues: () -> Void
    let onSwitchToBuiltInCompiler: () -> Void
    let onOpenCompilerSettings: () -> Void

    var body: some View {
        InkTextView(
            text: $item.content,
            colorScheme: colorScheme,
            issues: issues,
            actionHandler: editorHandler
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .layoutPriority(1)
        .navigationTitle(item.title.isEmpty ? String(localized: "Untitled") : item.title)
        .overlay(alignment: .top) {
            if let externalBackendError {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(externalBackendError)
                        .font(.caption)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(String(localized: "Use Built-in"), action: onSwitchToBuiltInCompiler)
                        .controlSize(.small)
                    Button(String(localized: "Settings..."), action: onOpenCompilerSettings)
                        .controlSize(.small)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .inkiesGlassCard(cornerRadius: 12)
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            EditorStatusBar(
                isAutoRenderEnabled: $isAutoRenderEnabled,
                isCompiling: isCompiling,
                errorCount: errorCount,
                warningCount: warningCount,
                todoCount: todoCount,
                cursorLine: editorHandler.cursorLine,
                cursorColumn: editorHandler.cursorColumn,
                onCompileNow: onCompileNow,
                onOpenIssues: onOpenIssues
            )
        }
    }
}

private struct ContentNotificationBindings: ViewModifier {
    let onAddItem: () -> Void
    let onSaveProject: () -> Void
    let onFindInEditor: () -> Void
    let onFindAndReplace: () -> Void
    let onGotoAnything: () -> Void
    let onNextIssue: () -> Void
    let onShowWordCount: () -> Void
    let onInsertSnippet: (String) -> Void
    let onShowWhatsNew: () -> Void
    let onToggleInspector: () -> Void
    let onRestartStory: () -> Void
    let onStepBackStory: () -> Void
    let onExportInk: () -> Void
    let onExportJSON: () -> Void
    let onExportWeb: () -> Void
    let onCompilerConfigChanged: () -> Void

    func body(content: Content) -> some View {
        content
            .modifier(primaryGroup)
            .modifier(secondaryGroup)
    }

    private var primaryGroup: PrimaryNotificationGroup {
        PrimaryNotificationGroup(
            onAddItem: onAddItem,
            onSaveProject: onSaveProject,
            onFindInEditor: onFindInEditor,
            onFindAndReplace: onFindAndReplace,
            onGotoAnything: onGotoAnything,
            onNextIssue: onNextIssue,
            onShowWordCount: onShowWordCount,
            onInsertSnippet: onInsertSnippet
        )
    }

    private var secondaryGroup: SecondaryNotificationGroup {
        SecondaryNotificationGroup(
            onShowWhatsNew: onShowWhatsNew,
            onToggleInspector: onToggleInspector,
            onRestartStory: onRestartStory,
            onStepBackStory: onStepBackStory,
            onExportInk: onExportInk,
            onExportJSON: onExportJSON,
            onExportWeb: onExportWeb,
            onCompilerConfigChanged: onCompilerConfigChanged
        )
    }
}

private struct PrimaryNotificationGroup: ViewModifier {
    let onAddItem: () -> Void
    let onSaveProject: () -> Void
    let onFindInEditor: () -> Void
    let onFindAndReplace: () -> Void
    let onGotoAnything: () -> Void
    let onNextIssue: () -> Void
    let onShowWordCount: () -> Void
    let onInsertSnippet: (String) -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .inkiesAddItem)) { _ in onAddItem() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesSaveProject)) { _ in onSaveProject() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesFindInEditor)) { _ in onFindInEditor() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesFindAndReplaceInEditor)) { _ in onFindAndReplace() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesGotoAnything)) { _ in onGotoAnything() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesNextIssue)) { _ in onNextIssue() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesShowWordCount)) { _ in onShowWordCount() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesInsertSnippet)) { notification in
                if let snippet = notification.object as? String {
                    onInsertSnippet(snippet)
                }
            }
    }
}

private struct SecondaryNotificationGroup: ViewModifier {
    let onShowWhatsNew: () -> Void
    let onToggleInspector: () -> Void
    let onRestartStory: () -> Void
    let onStepBackStory: () -> Void
    let onExportInk: () -> Void
    let onExportJSON: () -> Void
    let onExportWeb: () -> Void
    let onCompilerConfigChanged: () -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .inkiesShowWhatsNew)) { _ in onShowWhatsNew() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesToggleInspector)) { _ in onToggleInspector() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesRestartStory)) { _ in onRestartStory() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesStepBackStory)) { _ in onStepBackStory() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesExportInk)) { _ in onExportInk() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesExportJSON)) { _ in onExportJSON() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesExportWeb)) { _ in onExportWeb() }
            .onReceive(NotificationCenter.default.publisher(for: .inkiesCompilerConfigChanged)) { _ in onCompilerConfigChanged() }
    }
}

private struct ContentPresentationBindings: ViewModifier {
    @Binding var showingWhatsNew: Bool
    @Binding var showingGoToAnything: Bool
    @Binding var showingRenameAlert: Bool
    @Binding var renameTitle: String
    @Binding var showingExport: Bool
    let exportDocument: InkExportDocument?
    let exportType: UTType
    let defaultExportFilename: String
    @Binding var showingExportError: Bool
    let exportErrorMessage: String
    @Binding var showingWordCount: Bool
    let statsAlertMessage: String
    let items: [Item]
    let outlineItems: [InkOutlineItem]
    let onSelectDocument: (Item) -> Void
    let onSelectOutline: (InkOutlineItem) -> Void
    let onConfirmRename: () -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showingWhatsNew) {
                WhatsNewSheetView()
            }
            .sheet(isPresented: $showingGoToAnything) {
                GoToAnythingSheet(
                    items: items,
                    currentOutline: outlineItems,
                    onSelectDocument: onSelectDocument,
                    onSelectOutline: onSelectOutline
                )
            }
            .alert(String(localized: "Rename Document"), isPresented: $showingRenameAlert) {
                TextField(String(localized: "New Title"), text: $renameTitle)
                Button(String(localized: "Rename"), action: onConfirmRename)
                Button(String(localized: "Cancel"), role: .cancel) {}
            }
            .fileExporter(
                isPresented: $showingExport,
                document: exportDocument,
                contentType: exportType,
                defaultFilename: defaultExportFilename
            ) { _ in }
            .alert(String(localized: "Export Failed"), isPresented: $showingExportError) {
                Button(String(localized: "OK")) {}
            } message: {
                Text(exportErrorMessage)
            }
            .alert(String(localized: "Document Statistics"), isPresented: $showingWordCount) {
                Button(String(localized: "OK")) {}
            } message: {
                Text(statsAlertMessage)
            }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Item.self, inMemory: true)
}
