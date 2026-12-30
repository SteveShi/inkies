---
id: hig-liquid-glass-and-ink21-parity
title: "Adopt Apple HIG, macOS 26 Liquid Glass, WCAG AA+ themes, and full Ink 1.1+ / Inky parity"
category: decision
status: active
tags: [ui, hig, liquid-glass, ink-engine]
created: "2026-12-30T21:03:43"
updated: "2026-12-30T21:03:43"
---

<!-- compiled_truth -->
- **Deployment & Liquid Glass**: Keep `deploymentTarget: 14.6` while progressively enabling macOS 26 native Liquid Glass APIs (`GlassEffectContainer`, `.glassEffect`, `ToolbarSpacer(.fixed)`, `.buttonStyle(.glass/.glassProminent)`) via `#available(macOS 26, *)` in `LiquidGlassModifiers.swift`, falling back to `.regularMaterial` / `.borderedProminent` on macOS 14.6–15. Glass is strictly restricted to navigation and floating control layers (toolbar, editor/preview floating capsules), never content text.
- **Compiler & Library INCLUDE**: Use a single `inklecate -j -c -o` pass to capture compiled JSON and structured `ERROR`/`WARNING`/`TODO` diagnostics simultaneously, and `inklecate -j -s` for official story statistics. Sibling SwiftData documents are materialized into the per-compile temporary directory so library-internal `INCLUDE` works without changing the SwiftData schema.
- **Incremental Preview & External Stubs**: Load the WKWebView preview shell once and apply story updates, theme switches, tag visibility, and `ChoosePathString` jumps over the JS bridge without full-page reloads. Enable `allowExternalFunctionFallbacks = true` and automatically stub unbound `EXTERNAL` calls with a non-fatal warning banner so preview never crashes.
- **Theme & Contrast Contract**: `AppTheme` supports `.system`, `.light`, and `.dark`, backed by `EditorPalette` tokens verified >= 4.5:1 (min 5.03:1 across 46 pairs) for editor, gutter, syntax highlighting, and preview CSS.
- **AppKit Guardrail**: On macOS 14+, `NSView.clipsToBounds` defaults to `false`; `LineNumberRulerView` must set `clipsToBounds = true` and only fill `rect.intersection(bounds)` inside `drawHashMarksAndLabels(in:)` (never override `draw(_:)`) to avoid painting over the sibling `NSTextView`.


## Timeline

- time: 2026-12-30T21:03:43
  kind: decision
  summary: "Created this page: Adopt Apple HIG, macOS 26 Liquid Glass, WCAG AA+ themes, and full Ink 1.1+ / Inky parity"
  source: ui-redesign-2026
  affects: [hig-liquid-glass-and-ink21-parity]

- time: 2026-12-30T21:03:43
  kind: decision
  summary: "Recorded finalized UI architecture, Liquid Glass availability strategy, single-pass inklecate -j -c pipeline, and WCAG palette contract"
  source: ui-redesign-2026
  affects: [hig-liquid-glass-and-ink21-parity]
