import AppKit
import SwiftUI

class LineNumberRulerView: NSRulerView, NSViewToolTipOwner {
    private let font: NSFont = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)

    var palette: EditorPalette = .light
    var issues: [InkIssue] = [] {
        didSet {
            rebuildToolTips()
        }
    }

    private var cachedNewlineOffsets: [Int] = []
    private var cachedTextLength: Int = -1
    private var cachedTextHash: Int = 0
    private var drawnIssueRects: [(rect: NSRect, issues: [InkIssue])] = []

    private func lineNumber(forCharIndex charIndex: Int) -> Int {
        var lo = 0
        var hi = cachedNewlineOffsets.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if cachedNewlineOffsets[mid] < charIndex {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo + 1
    }

    private func rebuildNewlineCacheIfNeeded(_ contents: NSString) {
        let length = contents.length
        let hash = (contents as String).hashValue
        if length == cachedTextLength && hash == cachedTextHash {
            return
        }
        var offsets: [Int] = []
        offsets.reserveCapacity(max(16, length / 40))
        for i in 0..<length {
            if contents.character(at: i) == 0x0A {
                offsets.append(i)
            }
        }
        cachedNewlineOffsets = offsets
        cachedTextLength = length
        cachedTextHash = hash
    }

    private func rebuildToolTips() {
        removeAllToolTips()
        for entry in drawnIssueRects {
            addToolTip(entry.rect, owner: self, userData: nil)
        }
    }

    // Never override NSRulerView.draw(_:) directly — it interferes with NSScrollView layout on macOS.
    override func drawHashMarksAndLabels(in rect: NSRect) {
        if !clipsToBounds {
            clipsToBounds = true
        }
        let clippedRect = rect.intersection(bounds)
        palette.gutterBackground.setFill()
        clippedRect.fill()

        palette.gutterDivider.setFill()
        NSRect(x: bounds.maxX - 1, y: clippedRect.minY, width: 1, height: clippedRect.height).fill()

        guard let textView = clientView as? NSTextView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else {
            return
        }

        drawnIssueRects.removeAll(keepingCapacity: true)

        let contentRect = textView.visibleRect
        let textRange = layoutManager.glyphRange(forBoundingRect: contentRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: textRange, actualGlyphRange: nil)

        let contents = textView.string as NSString
        rebuildNewlineCacheIfNeeded(contents)
        var lineCount = lineNumber(forCharIndex: charRange.location)

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: palette.gutterText,
        ]

        let issuesByLine = Dictionary(grouping: issues, by: \.lineNumber)

        var glyphIndex = textRange.location
        while glyphIndex < NSMaxRange(textRange) {
            let charIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)
            let lineRange = contents.lineRange(for: NSRange(location: charIndex, length: 0))
            let lineRect = layoutManager.lineFragmentUsedRect(forGlyphAt: glyphIndex, effectiveRange: nil)

            let y = lineRect.origin.y + textView.textContainerInset.height - contentRect.origin.y
            let label = "\(lineCount)" as NSString
            let labelSize = label.size(withAttributes: attributes)

            if let lineIssues = issuesByLine[lineCount], !lineIssues.isEmpty {
                let markerColor: NSColor
                if lineIssues.contains(where: { $0.type == .error }) {
                    markerColor = .systemRed
                } else if lineIssues.contains(where: { $0.type == .warning }) {
                    markerColor = .systemOrange
                } else {
                    markerColor = .systemTeal
                }
                markerColor.setFill()

                let markerSize: CGFloat = 7
                let markerRect = NSRect(
                    x: 6,
                    y: y + (lineRect.height - markerSize) / 2,
                    width: markerSize,
                    height: markerSize
                )
                NSBezierPath(ovalIn: markerRect).fill()

                let hitRect = NSRect(x: 0, y: y, width: ruleThickness, height: lineRect.height)
                drawnIssueRects.append((rect: hitRect, issues: lineIssues))
            }

            let labelRect = NSRect(
                x: ruleThickness - labelSize.width - 9,
                y: y + (lineRect.height - labelSize.height) / 2,
                width: labelSize.width,
                height: labelSize.height
            )
            label.draw(in: labelRect, withAttributes: attributes)

            lineCount += 1
            glyphIndex = NSMaxRange(
                layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            )
        }

        rebuildToolTips()
    }

    @objc func view(
        _ view: NSView,
        stringForToolTip tag: NSView.ToolTipTag,
        point: NSPoint,
        userData data: UnsafeMutableRawPointer?
    ) -> String {
        guard let entry = drawnIssueRects.first(where: { $0.rect.contains(point) }) else {
            return ""
        }
        return entry.issues
            .map { "[\($0.type.rawValue)] \($0.message)" }
            .joined(separator: "\n")
    }
}
