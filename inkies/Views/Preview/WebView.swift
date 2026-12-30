import SwiftUI
import WebKit

struct InkVariableSnapshot: Identifiable, Equatable, Sendable {
    var id: String { name }
    let name: String
    let value: String
    let changed: Bool
}

struct InkRuntimeIssue: Identifiable, Equatable, Sendable {
    let id = UUID()
    let isError: Bool
    let message: String

    static func == (lhs: InkRuntimeIssue, rhs: InkRuntimeIssue) -> Bool {
        lhs.isError == rhs.isError && lhs.message == rhs.message
    }
}

@Observable
@MainActor
final class WebViewActionHandler {
    weak var webView: WKWebView?
    var isReady = false
    var canUndo = false
    var choiceCount = 0
    var currentStartPath = ""
    var variables: [InkVariableSnapshot] = []
    var runtimeIssues: [InkRuntimeIssue] = []
    var statusNote: String?

    private var previousVariables: [String: String] = [:]
    private var pendingCommands: [() -> Void] = []

    func markReady() {
        isReady = true
        let queued = pendingCommands
        pendingCommands.removeAll()
        for command in queued {
            command()
        }
    }

    func update(json: String, preserveProgress: Bool = true) {
        runOrQueue { [weak self] in
            guard let self, let encoded = Self.jsStringLiteral(json) else { return }
            let preserve = preserveProgress ? "true" : "false"
            self.webView?.evaluateJavaScript("window.updateStory(\(encoded), \(preserve))")
        }
    }

    func showCompilerError(_ message: String) {
        runOrQueue { [weak self] in
            guard let self, let encoded = Self.jsStringLiteral(message) else { return }
            self.webView?.evaluateJavaScript("window.showCompilerError(\(encoded))")
        }
    }

    func showEmptyState(_ message: String = String(localized: "Start writing your Ink story.")) {
        runOrQueue { [weak self] in
            guard let self, let encoded = Self.jsStringLiteral(message) else { return }
            self.webView?.evaluateJavaScript("window.showEmptyState(\(encoded))")
        }
    }

    func restart() {
        runOrQueue { [weak self] in
            self?.webView?.evaluateJavaScript("window.restartStory()")
        }
    }

    func undo() {
        runOrQueue { [weak self] in
            self?.webView?.evaluateJavaScript("window.undoStory()")
        }
    }

    func jumpToPath(_ path: String) {
        currentStartPath = path
        runOrQueue { [weak self] in
            guard let self, let encoded = Self.jsStringLiteral(path) else { return }
            self.webView?.evaluateJavaScript("window.jumpToPath(\(encoded))")
        }
    }

    func setTheme(_ colorScheme: ColorScheme) {
        let mode = colorScheme == .dark ? "dark" : "light"
        runOrQueue { [weak self] in
            self?.webView?.evaluateJavaScript("window.setTheme(\"\(mode)\")")
        }
    }

    func setTagsVisible(_ visible: Bool) {
        let flag = visible ? "true" : "false"
        runOrQueue { [weak self] in
            self?.webView?.evaluateJavaScript("window.setTagsVisible(\(flag))")
        }
    }

    func resetDocumentSession() {
        previousVariables = [:]
        variables = []
        runtimeIssues = []
        canUndo = false
        choiceCount = 0
        currentStartPath = ""
        statusNote = nil
    }

    func applyBridgeState(_ body: [String: Any]) {
        canUndo = (body["canUndo"] as? Bool) ?? false
        choiceCount = (body["choiceCount"] as? Int) ?? 0
        currentStartPath = (body["startPath"] as? String) ?? ""
        statusNote = body["statusNote"] as? String

        if let rawVars = body["variables"] as? [[String: Any]] {
            var nextMap: [String: String] = [:]
            var snapshots: [InkVariableSnapshot] = []
            for item in rawVars {
                guard let name = item["name"] as? String,
                      let value = item["value"] as? String else { continue }
                nextMap[name] = value
                let changed = previousVariables[name] != nil && previousVariables[name] != value
                snapshots.append(InkVariableSnapshot(name: name, value: value, changed: changed))
            }
            previousVariables = nextMap
            variables = snapshots
        }

        if let rawIssues = body["runtimeIssues"] as? [[String: Any]] {
            runtimeIssues = rawIssues.compactMap { dict in
                guard let message = dict["message"] as? String else { return nil }
                let isError = (dict["isError"] as? Bool) ?? true
                return InkRuntimeIssue(isError: isError, message: message)
            }
        }
    }

    private func runOrQueue(_ block: @escaping () -> Void) {
        if isReady, webView != nil {
            block()
        } else {
            pendingCommands.append(block)
        }
    }

    private static func jsStringLiteral(_ value: String) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let arrayStr = String(data: data, encoding: .utf8),
              arrayStr.count >= 2 else {
            return nil
        }
        return String(arrayStr.dropFirst().dropLast())
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

struct WebView: NSViewRepresentable {
    var colorScheme: ColorScheme
    var tagsVisible: Bool
    var actionHandler: WebViewActionHandler

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        config.userContentController.add(
            WeakScriptMessageHandler(delegate: context.coordinator),
            name: "inkiesBridge"
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        actionHandler.webView = webView
        context.coordinator.lastColorScheme = colorScheme
        context.coordinator.lastTagsVisible = tagsVisible

        let shellHTML = generatePreviewShellHTML(colorScheme: colorScheme, tagsVisible: tagsVisible)
        webView.loadHTMLString(shellHTML, baseURL: Bundle.main.bundleURL)
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        actionHandler.webView = nsView

        if context.coordinator.lastColorScheme != colorScheme {
            context.coordinator.lastColorScheme = colorScheme
            actionHandler.setTheme(colorScheme)
        }
        if context.coordinator.lastTagsVisible != tagsVisible {
            context.coordinator.lastTagsVisible = tagsVisible
            actionHandler.setTagsVisible(tagsVisible)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(actionHandler: actionHandler)
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let actionHandler: WebViewActionHandler
        var lastColorScheme: ColorScheme = .light
        var lastTagsVisible: Bool = true

        init(actionHandler: WebViewActionHandler) {
            self.actionHandler = actionHandler
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "inkiesBridge",
                  let body = message.body as? [String: Any],
                  let action = body["action"] as? String else {
                return
            }

            Task { @MainActor in
                switch action {
                case "ready":
                    actionHandler.markReady()
                case "stateChanged":
                    actionHandler.applyBridgeState(body)
                default:
                    break
                }
            }
        }
    }
}
