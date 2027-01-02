import AppKit
import SwiftUI

@Observable
@MainActor
final class EditorActionHandler {
    weak var textView: NSTextView?
    var cursorLine: Int = 1
    var cursorColumn: Int = 1

    func scrollToLine(_ line: Int) {
        guard let textView else { return }
        let targetLine = max(1, line)
        let nsText = textView.string as NSString
        var currentLine = 1
        var index = 0

        while currentLine < targetLine && index < nsText.length {
            let lineRange = nsText.lineRange(for: NSRange(location: index, length: 0))
            index = NSMaxRange(lineRange)
            currentLine += 1
        }

        let clampedIndex = min(index, nsText.length)
        let targetRange = nsText.lineRange(for: NSRange(location: clampedIndex, length: 0))

        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: targetRange.location, length: 0))
        textView.scrollRangeToVisible(targetRange)
        textView.showFindIndicator(for: targetRange)
        updateCursorPosition(in: textView)
    }

    func insertSnippet(_ snippet: String) {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let range = textView.selectedRange()
        textView.insertText(snippet, replacementRange: range)
    }

    func showFindBar(replace: Bool = false) {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let menuItem = NSMenuItem()
        menuItem.tag = replace
            ? Int(NSTextFinder.Action.showReplaceInterface.rawValue)
            : Int(NSTextFinder.Action.showFindInterface.rawValue)
        textView.performFindPanelAction(menuItem)
    }

    func updateCursorPosition(in textView: NSTextView) {
        let nsText = textView.string as NSString
        let location = min(textView.selectedRange().location, nsText.length)
        var line = 1
        var lastNewline = -1
        for i in 0..<location {
            if nsText.character(at: i) == 0x0A {
                line += 1
                lastNewline = i
            }
        }
        let col = location - lastNewline
        if cursorLine != line { cursorLine = line }
        if cursorColumn != col { cursorColumn = col }
    }
}

struct InkTextView: NSViewRepresentable {
    @Binding var text: String
    var colorScheme: ColorScheme
    var issues: [InkIssue] = []
    var actionHandler: EditorActionHandler

    func makeNSView(context: Context) -> NSScrollView {
        let palette = EditorPalette.resolved(for: colorScheme)

        let scrollView = NSTextView.scrollableTextView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = true
        scrollView.backgroundColor = palette.editorBackground
        scrollView.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)

        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true

        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }

        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: max(scrollView.contentSize.width, 320),
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainerInset = NSSize(width: 14, height: 18)

        textView.allowsUndo = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true

        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.font = .monospacedSystemFont(ofSize: 13.5, weight: .regular)

        textView.drawsBackground = true
        textView.backgroundColor = palette.editorBackground
        textView.insertionPointColor = palette.insertionPoint
        textView.textColor = palette.editorText
        textView.typingAttributes = [
            .font: NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular),
            .foregroundColor: palette.editorText,
        ]

        textView.delegate = context.coordinator
        actionHandler.textView = textView

        let ruler = LineNumberRulerView(scrollView: scrollView, orientation: .verticalRuler)
        ruler.clientView = textView
        ruler.ruleThickness = 48
        ruler.palette = palette
        ruler.issues = issues
        scrollView.verticalRulerView = ruler

        let attributed = InkHighlighter.highlight(text, colorScheme: colorScheme)
        textView.textStorage?.setAttributedString(attributed)
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        context.coordinator.lastColorScheme = colorScheme
        context.coordinator.registerScrollObserver(for: scrollView, ruler: ruler)
        actionHandler.updateCursorPosition(in: textView)

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else { return }
        context.coordinator.parent = self
        actionHandler.textView = textView

        let palette = EditorPalette.resolved(for: colorScheme)
        let themeChanged = context.coordinator.lastColorScheme != colorScheme

        if textView.string != text {
            let selectedRange = textView.selectedRange()
            let attributed = InkHighlighter.highlight(text, colorScheme: colorScheme)
            textView.textStorage?.setAttributedString(attributed)
            let safeLocation = min(selectedRange.location, (text as NSString).length)
            textView.setSelectedRange(NSRange(location: safeLocation, length: 0))
            actionHandler.updateCursorPosition(in: textView)
        }

        if themeChanged {
            context.coordinator.lastColorScheme = colorScheme
            nsView.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
            nsView.backgroundColor = palette.editorBackground
            textView.backgroundColor = palette.editorBackground
            textView.insertionPointColor = palette.insertionPoint
            textView.textColor = palette.editorText
            textView.typingAttributes = [
                .font: NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular),
                .foregroundColor: palette.editorText,
            ]

            let highlighted = InkHighlighter.highlight(textView.string, colorScheme: colorScheme)
            context.coordinator.applyAttributes(from: highlighted, to: textView)
            textView.needsDisplay = true
            nsView.needsDisplay = true
        }

        if let ruler = nsView.verticalRulerView as? LineNumberRulerView {
            var needsRedraw = false
            if ruler.palette.isDark != palette.isDark {
                ruler.palette = palette
                needsRedraw = true
            }
            if ruler.issues != issues {
                ruler.issues = issues
                needsRedraw = true
            }
            if needsRedraw {
                ruler.needsDisplay = true
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: InkTextView
        var lastColorScheme: ColorScheme = .light
        private var highlightWorkItem: DispatchWorkItem?
        nonisolated(unsafe) private var scrollObserver: NSObjectProtocol?

        init(_ parent: InkTextView) {
            self.parent = parent
        }

        deinit {
            if let scrollObserver {
                NotificationCenter.default.removeObserver(scrollObserver)
            }
        }

        func registerScrollObserver(for scrollView: NSScrollView, ruler: LineNumberRulerView) {
            scrollView.contentView.postsBoundsChangedNotifications = true
            scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak ruler] _ in
                Task { @MainActor in
                    ruler?.needsDisplay = true
                }
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let newText = textView.string
            parent.text = newText
            parent.actionHandler.updateCursorPosition(in: textView)

            if let ruler = textView.enclosingScrollView?.verticalRulerView {
                ruler.needsDisplay = true
            }

            highlightWorkItem?.cancel()
            let scheme = parent.colorScheme
            let workItem = DispatchWorkItem { [weak self, weak textView] in
                guard let self, let textView else { return }
                let current = textView.string
                let highlighted = InkHighlighter.highlight(current, colorScheme: scheme)
                self.applyAttributes(from: highlighted, to: textView)
            }
            highlightWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.actionHandler.updateCursorPosition(in: textView)
        }

        /// Re-applies syntax attributes without mutating characters so undo stack and caret stay intact.
        func applyAttributes(from highlighted: NSAttributedString, to textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            let storageLength = storage.length
            guard highlighted.length == storageLength, storageLength > 0 else { return }

            textView.undoManager?.disableUndoRegistration()
            storage.beginEditing()
            let fullRange = NSRange(location: 0, length: storageLength)
            storage.setAttributes([:], range: fullRange)
            highlighted.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
                storage.addAttributes(attrs, range: range)
            }
            storage.endEditing()
            textView.undoManager?.enableUndoRegistration()
        }
    }
}
