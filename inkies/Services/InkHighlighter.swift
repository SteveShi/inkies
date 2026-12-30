import AppKit
import SwiftUI

enum InkHighlighter {
    private enum TokenRole {
        case heading
        case choice
        case choiceBracket
        case gather
        case divert
        case glue
        case logicLine
        case keyword
        case builtin
        case interpolation
        case label
        case tag
        case string
        case comment
        case todo
    }

    private struct Rule {
        let regex: NSRegularExpression
        let role: TokenRole
        let bold: Bool
        let italic: Bool
    }

    private static let baseFont: NSFont = .monospacedSystemFont(ofSize: 13.5, weight: .regular)
    private static let boldFont: NSFont = .monospacedSystemFont(ofSize: 13.5, weight: .semibold)
    private static let italicFont: NSFont = {
        let descriptor = baseFont.fontDescriptor.withSymbolicTraits(.italic)
        return NSFont(descriptor: descriptor, size: 13.5) ?? baseFont
    }()

    // Ordered from base layers to highest-precedence overrides (strings -> comments -> TODO).
    private static let rules: [Rule] = {
        let definitions: [(String, TokenRole, Bool, Bool)] = [
            // 1. Structure: Knots, Functions, Stitches (with optional parameters & Unicode names)
            (#"^\s*={2,}\s*(?:function\s+)?[\p{L}\p{N}_]+(?:\s*\([^)\n]*\))?\s*=*"#, .heading, true, false),
            (#"^\s*=(?!=)\s*[\p{L}\p{N}_]+(?:\s*\([^)\n]*\))?"#, .heading, true, false),

            // 2. Logic lines (~ ...)
            (#"^\s*~[^\n]*"#, .logicLine, false, false),

            // 3. Choices (* / + including space-separated nested markers like * * * and fallback * ->)
            (#"^\s*(?:[\*\+]\s*)+"#, .choice, true, false),
            // Choice suppression brackets [ ... ] on choice lines (group 1)
            (#"^\s*(?:[\*\+]\s*)+[^\[\n]*(\[[^\]\n]*\])"#, .choiceBracket, false, false),

            // 4. Gathers (- / - - excluding -> and --)
            (#"^\s*(?:-(?![->=])\s*)+"#, .gather, true, false),

            // 5. Choice & Gather labels: (label_name) (group 1)
            (#"(?:[\*\+\-])\s*(\([\p{L}_][\p{L}\p{N}_]*\))"#, .label, false, false),

            // 6. Diversions, Tunnels & Threads
            (#"->->(?:\s*[\p{L}\p{N}_]+(?:\.[\p{L}\p{N}_]+)*)?"#, .divert, true, false),
            (#"->\s*[\p{L}\p{N}_]+(?:\.[\p{L}\p{N}_]+)*(?:\s*\([^)\n]*\))?(?:\s*->)?"#, .divert, true, false),
            (#"->(?=\s|$)"#, .divert, true, false),
            (#"<-\s*[\p{L}\p{N}_]+(?:\.[\p{L}\p{N}_]+)*(?:\s*\([^)\n]*\))?"#, .divert, true, false),
            (#"<-"#, .divert, true, false),

            // 7. Glue
            (#"<>"#, .glue, true, false),

            // 8. Inline logic, sequences ({&...|...}, {~...|...}, {!...|...}), and interpolations
            (#"(?<!\\)\{(?:[^{}\n]|(?<!\\)\\[{}])*\}"#, .interpolation, false, false),
            // Multi-line logic branch markers (- else: / - value:)
            (#"^\s*-\s*else\s*:"#, .keyword, true, false),

            // 9. Keywords & list operators
            (#"\b(VAR|CONST|LIST|temp|INCLUDE|EXTERNAL|END|DONE|START|true|false|not|and|or|mod|ref|return|else|has|hasnt|function)\b"#, .keyword, true, false),
            (#"(?<!\w)(\?!|\?)(?!\w)"#, .keyword, true, false),

            // 10. Built-in Ink functions
            (#"\b(RANDOM|SEED_RANDOM|CHOICE_COUNT|TURNS|TURNS_SINCE|READ_COUNT|LIST_COUNT|LIST_MIN|LIST_MAX|LIST_ALL|LIST_INVERT|LIST_RANGE|LIST_RANDOM|LIST_VALUE|INT|FLOOR|CEILING|FLOAT|POW)\b"#, .builtin, true, false),

            // 11. Tags (ignoring escaped \#; preserves dynamic {expr} visibility below)
            (#"(?<!\\)#[^\n]*"#, .tag, false, false),

            // 12. Strings (supports escaped quotes \")
            (#""(?:[^"\\\n]|\\.)*""#, .string, false, false),

            // 13. Comments (ignore :// inside URLs)
            (#"(?<!:)//[^\n]*"#, .comment, false, true),
            (#"/\*[\s\S]*?\*/"#, .comment, false, true),

            // 14. TODO markers (official Ink TODO lines and // TODO comments)
            (#"^\s*TODO:[^\n]*"#, .todo, true, false),
            (#"//\s*TODO:[^\n]*"#, .todo, true, false),
        ]

        return definitions.compactMap { pattern, role, bold, italic in
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else {
                return nil
            }
            return Rule(regex: regex, role: role, bold: bold, italic: italic)
        }
    }()

    static func highlight(_ text: String, colorScheme: ColorScheme) -> NSAttributedString {
        let palette = EditorPalette.resolved(for: colorScheme)
        let attributedString = NSMutableAttributedString(string: text)
        let fullRange = NSRange(text.startIndex..., in: text)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 3

        attributedString.addAttributes(
            [
                .font: baseFont,
                .foregroundColor: palette.editorText,
                .paragraphStyle: paragraphStyle,
            ],
            range: fullRange
        )

        for rule in rules {
            let color = color(for: rule.role, in: palette)
            let font: NSFont = rule.bold ? boldFont : (rule.italic ? italicFont : baseFont)

            rule.regex.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
                guard let match else { return }
                let targetRange: NSRange
                if (rule.role == .choiceBracket || rule.role == .label),
                   match.numberOfRanges > 1,
                   match.range(at: 1).location != NSNotFound {
                    targetRange = match.range(at: 1)
                } else {
                    targetRange = match.range
                }
                guard targetRange.location != NSNotFound, targetRange.length > 0 else { return }
                attributedString.addAttribute(.foregroundColor, value: color, range: targetRange)
                attributedString.addAttribute(.font, value: font, range: targetRange)
            }
        }

        return attributedString
    }

    private static func color(for role: TokenRole, in palette: EditorPalette) -> NSColor {
        switch role {
        case .heading: return palette.syntaxHeading
        case .choice: return palette.syntaxChoice
        case .choiceBracket: return palette.syntaxChoiceBracket
        case .gather: return palette.syntaxGather
        case .divert: return palette.syntaxDivert
        case .glue: return palette.syntaxGlue
        case .logicLine: return palette.syntaxLogicLine
        case .keyword: return palette.syntaxKeyword
        case .builtin: return palette.syntaxBuiltin
        case .interpolation: return palette.syntaxInterpolation
        case .label: return palette.syntaxLabel
        case .tag: return palette.syntaxTag
        case .string: return palette.syntaxString
        case .comment: return palette.syntaxComment
        case .todo: return palette.syntaxTodo
        }
    }
}
