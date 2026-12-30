---
id: ink-full-js-compiler-migration
title: "Migrate default Ink compiler from bundled inklecate (131 MB) to in-process JavaScriptCore ink-full.js with optional local inklecate"
category: decision
status: active
tags: [compiler, inkjs, javascriptcore, release, entitlements]
created: "2026-12-30T21:18:05"
updated: "2026-12-30T21:18:05"
---

<!-- compiled_truth -->
- **Default In-Process Compiler**: Replaced the 131 MB bundled `.NET` `inklecate` binary with offline `inkjs@2.4.1` (`ink-full.js`, 243 KB) running in-process via `JavaScriptCore` (`JSInkCompilerBackend`) on a dedicated serial queue (`com.steveshi.inkies.jsc-compiler`), synced with `ink.min.js` (125 KB) for `WKWebView` preview. Release `.app` size dropped from ~141 MB to 10 MB; `theintercept.ink` (14,728 words) hot compilation improved from 230.3 ms to 55.9 ms (4.1x faster).
- **Dual-Backend Strategy**: `InkCompiler` routes through `InkCompilationBackend` between default `JSInkCompilerBackend` and optional `ExternalInklecateBackend` configured in native macOS `Settings` (`Cmd+,`) with Security-Scoped Bookmarks, standard-path auto-detection, smoke-test validation, cache-namespace isolation, and explicit failure fallback banner.
- **API Reality (`inkjs@2.4.1`)**: `compiler.GenerateStats()` is an instance method on `inkjs.Compiler` (must be invoked after `compiler.Compile()`, wrapped in `try/catch` because `Compile()` throws `"Compilation failed."` when `errors.length > 0` while `errorHandler` has already recorded structured issues).
- **Entitlements Guardrail**: Removed CoreCLR-only `com.apple.security.cs.allow-unsigned-executable-memory`, kept `allow-jit` for JSC performance, and **must keep `com.apple.security.cs.disable-library-validation`** for ad-hoc `--options=runtime` Release builds in `.github/workflows/release.yml`, otherwise `dyld` rejects `Sparkle.framework` at launch due to mismatched Team IDs (`rc=134`).


## Timeline

- time: 2026-12-30T21:18:05
  kind: decision
  summary: "Created this page: Migrate default Ink compiler from bundled inklecate (131 MB) to in-process JavaScriptCore ink-full.js with optional local inklecate"
  source: ink-full-js-migration-2026
  affects: [ink-full-js-compiler-migration]

- time: 2026-12-30T21:18:05
  kind: decision
  summary: "Completed migration to inkjs@2.4.1 ink-full.js in-process compiler, optional local inklecate Settings UI, and Sparkle ad-hoc Hardened Runtime entitlements verification"
  source: ink-full-js-migration-2026
  affects: [ink-full-js-compiler-migration]
