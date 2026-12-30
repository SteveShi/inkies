import AppKit
import SwiftUI

struct EditorPalette: Sendable {
    let isDark: Bool

    // Hex values shared with Preview HTML/CSS (all verified >= WCAG AA 4.5:1)
    let editorBackgroundHex: String
    let previewBackgroundHex: String
    let previewTextHex: String
    let previewSecondaryTextHex: String
    let previewAccentHex: String
    let previewChoiceBackgroundCSS: String
    let previewChoiceBorderCSS: String
    let previewChoiceHoverBackgroundCSS: String
    let previewTagTextHex: String
    let previewTagBackgroundHex: String
    let previewErrorTextHex: String
    let previewErrorBackgroundHex: String
    let previewErrorBorderHex: String
    let previewWarningTextHex: String
    let previewWarningBackgroundHex: String
    let previewWarningBorderHex: String

    // AppKit colors for Editor & LineNumberRuler
    let editorBackground: NSColor
    let editorText: NSColor
    let insertionPoint: NSColor
    let gutterBackground: NSColor
    let gutterDivider: NSColor
    let gutterText: NSColor
    let activeLineHighlight: NSColor
    let errorLineHighlight: NSColor
    let warningLineHighlight: NSColor

    // Syntax colors (verified contrast against editorBackground)
    let syntaxHeading: NSColor
    let syntaxChoice: NSColor
    let syntaxChoiceBracket: NSColor
    let syntaxGather: NSColor
    let syntaxDivert: NSColor
    let syntaxGlue: NSColor
    let syntaxKeyword: NSColor
    let syntaxLogicLine: NSColor
    let syntaxBuiltin: NSColor
    let syntaxInterpolation: NSColor
    let syntaxLabel: NSColor
    let syntaxTag: NSColor
    let syntaxString: NSColor
    let syntaxComment: NSColor
    let syntaxTodo: NSColor

    static func resolved(for colorScheme: ColorScheme) -> EditorPalette {
        colorScheme == .dark ? .dark : .light
    }

    static let light = EditorPalette(
        isDark: false,
        editorBackgroundHex: "#FFFFFF",
        previewBackgroundHex: "#FAF9F6",
        previewTextHex: "#1D1D1F",
        previewSecondaryTextHex: "#52525B",
        previewAccentHex: "#005FCC",
        previewChoiceBackgroundCSS: "rgba(0, 95, 204, 0.07)",
        previewChoiceBorderCSS: "rgba(0, 95, 204, 0.28)",
        previewChoiceHoverBackgroundCSS: "rgba(0, 95, 204, 0.14)",
        previewTagTextHex: "#334155",
        previewTagBackgroundHex: "#E2E8F0",
        previewErrorTextHex: "#991B1B",
        previewErrorBackgroundHex: "#FEF2F2",
        previewErrorBorderHex: "#FCA5A5",
        previewWarningTextHex: "#92400E",
        previewWarningBackgroundHex: "#FFFBEB",
        previewWarningBorderHex: "#FCD34D",
        editorBackground: NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
        editorText: NSColor(srgbRed: 0.114, green: 0.114, blue: 0.122, alpha: 1.0),
        insertionPoint: NSColor(srgbRed: 0.0, green: 0.373, blue: 0.800, alpha: 1.0),
        gutterBackground: NSColor(srgbRed: 0.969, green: 0.969, blue: 0.973, alpha: 1.0),
        gutterDivider: NSColor(srgbRed: 0.894, green: 0.894, blue: 0.906, alpha: 1.0),
        gutterText: NSColor(srgbRed: 0.408, green: 0.408, blue: 0.439, alpha: 1.0),
        activeLineHighlight: NSColor(srgbRed: 0.0, green: 0.373, blue: 0.800, alpha: 0.08),
        errorLineHighlight: NSColor(srgbRed: 0.863, green: 0.149, blue: 0.149, alpha: 0.10),
        warningLineHighlight: NSColor(srgbRed: 0.851, green: 0.467, blue: 0.024, alpha: 0.10),
        syntaxHeading: NSColor(srgbRed: 0.435, green: 0.259, blue: 0.757, alpha: 1.0),
        syntaxChoice: NSColor(srgbRed: 0.067, green: 0.388, blue: 0.161, alpha: 1.0),
        syntaxChoiceBracket: NSColor(srgbRed: 0.055, green: 0.420, blue: 0.455, alpha: 1.0),
        syntaxGather: NSColor(srgbRed: 0.604, green: 0.302, blue: 0.0, alpha: 1.0),
        syntaxDivert: NSColor(srgbRed: 0.020, green: 0.314, blue: 0.682, alpha: 1.0),
        syntaxGlue: NSColor(srgbRed: 0.678, green: 0.078, blue: 0.341, alpha: 1.0),
        syntaxKeyword: NSColor(srgbRed: 0.702, green: 0.114, blue: 0.157, alpha: 1.0),
        syntaxLogicLine: NSColor(srgbRed: 0.545, green: 0.125, blue: 0.180, alpha: 1.0),
        syntaxBuiltin: NSColor(srgbRed: 0.510, green: 0.314, blue: 0.875, alpha: 1.0),
        syntaxInterpolation: NSColor(srgbRed: 0.055, green: 0.420, blue: 0.455, alpha: 1.0),
        syntaxLabel: NSColor(srgbRed: 0.486, green: 0.227, blue: 0.929, alpha: 1.0),
        syntaxTag: NSColor(srgbRed: 0.231, green: 0.431, blue: 0.549, alpha: 1.0),
        syntaxString: NSColor(srgbRed: 0.541, green: 0.294, blue: 0.031, alpha: 1.0),
        syntaxComment: NSColor(srgbRed: 0.341, green: 0.376, blue: 0.416, alpha: 1.0),
        syntaxTodo: NSColor(srgbRed: 0.706, green: 0.325, blue: 0.035, alpha: 1.0)
    )

    static let dark = EditorPalette(
        isDark: true,
        editorBackgroundHex: "#18181B",
        previewBackgroundHex: "#1C1C1E",
        previewTextHex: "#EAEAF0",
        previewSecondaryTextHex: "#A1A1AA",
        previewAccentHex: "#6CB4FF",
        previewChoiceBackgroundCSS: "rgba(108, 180, 255, 0.12)",
        previewChoiceBorderCSS: "rgba(108, 180, 255, 0.36)",
        previewChoiceHoverBackgroundCSS: "rgba(108, 180, 255, 0.22)",
        previewTagTextHex: "#CBD5E1",
        previewTagBackgroundHex: "#2D333B",
        previewErrorTextHex: "#FFB4AB",
        previewErrorBackgroundHex: "#3B181A",
        previewErrorBorderHex: "#932F35",
        previewWarningTextHex: "#FDE68A",
        previewWarningBackgroundHex: "#382912",
        previewWarningBorderHex: "#92621A",
        editorBackground: NSColor(srgbRed: 0.094, green: 0.094, blue: 0.106, alpha: 1.0),
        editorText: NSColor(srgbRed: 0.918, green: 0.918, blue: 0.941, alpha: 1.0),
        insertionPoint: NSColor(srgbRed: 0.424, green: 0.706, blue: 1.0, alpha: 1.0),
        gutterBackground: NSColor(srgbRed: 0.078, green: 0.078, blue: 0.090, alpha: 1.0),
        gutterDivider: NSColor(srgbRed: 0.153, green: 0.153, blue: 0.165, alpha: 1.0),
        gutterText: NSColor(srgbRed: 0.612, green: 0.639, blue: 0.686, alpha: 1.0),
        activeLineHighlight: NSColor(srgbRed: 0.424, green: 0.706, blue: 1.0, alpha: 0.14),
        errorLineHighlight: NSColor(srgbRed: 0.973, green: 0.443, blue: 0.443, alpha: 0.16),
        warningLineHighlight: NSColor(srgbRed: 0.984, green: 0.749, blue: 0.141, alpha: 0.14),
        syntaxHeading: NSColor(srgbRed: 0.824, green: 0.659, blue: 1.0, alpha: 1.0),
        syntaxChoice: NSColor(srgbRed: 0.494, green: 0.906, blue: 0.529, alpha: 1.0),
        syntaxChoiceBracket: NSColor(srgbRed: 0.337, green: 0.831, blue: 0.867, alpha: 1.0),
        syntaxGather: NSColor(srgbRed: 1.0, green: 0.651, blue: 0.341, alpha: 1.0),
        syntaxDivert: NSColor(srgbRed: 0.475, green: 0.753, blue: 1.0, alpha: 1.0),
        syntaxGlue: NSColor(srgbRed: 1.0, green: 0.494, blue: 0.714, alpha: 1.0),
        syntaxKeyword: NSColor(srgbRed: 1.0, green: 0.482, blue: 0.447, alpha: 1.0),
        syntaxLogicLine: NSColor(srgbRed: 0.992, green: 0.647, blue: 0.616, alpha: 1.0),
        syntaxBuiltin: NSColor(srgbRed: 0.769, green: 0.710, blue: 0.992, alpha: 1.0),
        syntaxInterpolation: NSColor(srgbRed: 0.337, green: 0.831, blue: 0.867, alpha: 1.0),
        syntaxLabel: NSColor(srgbRed: 0.886, green: 0.722, blue: 1.0, alpha: 1.0),
        syntaxTag: NSColor(srgbRed: 0.486, green: 0.769, blue: 0.980, alpha: 1.0),
        syntaxString: NSColor(srgbRed: 0.949, green: 0.800, blue: 0.376, alpha: 1.0),
        syntaxComment: NSColor(srgbRed: 0.612, green: 0.639, blue: 0.686, alpha: 1.0),
        syntaxTodo: NSColor(srgbRed: 0.984, green: 0.749, blue: 0.141, alpha: 1.0)
    )
}
