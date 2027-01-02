import Foundation
import SwiftUI

func getInkScript() -> String {
    if let path = Bundle.main.path(forResource: "ink.min", ofType: "js", inDirectory: "Scripts"),
       let content = try? String(contentsOfFile: path, encoding: .utf8) {
        return "<script>\(content)</script>"
    }
    return "<script>console.error('local ink.min.js NOT found in bundle');</script>"
}

private func sharedPreviewCSS() -> String {
    let light = EditorPalette.light
    let dark = EditorPalette.dark

    return """
    :root {
        color-scheme: light dark;
    }

    body[data-theme="light"] {
        --bg: \(light.previewBackgroundHex);
        --text: \(light.previewTextHex);
        --text-secondary: \(light.previewSecondaryTextHex);
        --accent: \(light.previewAccentHex);
        --choice-bg: \(light.previewChoiceBackgroundCSS);
        --choice-border: \(light.previewChoiceBorderCSS);
        --choice-hover-bg: \(light.previewChoiceHoverBackgroundCSS);
        --tag-text: \(light.previewTagTextHex);
        --tag-bg: \(light.previewTagBackgroundHex);
        --err-text: \(light.previewErrorTextHex);
        --err-bg: \(light.previewErrorBackgroundHex);
        --err-border: \(light.previewErrorBorderHex);
        --warn-text: \(light.previewWarningTextHex);
        --warn-bg: \(light.previewWarningBackgroundHex);
        --warn-border: \(light.previewWarningBorderHex);
        --divider: rgba(29, 29, 31, 0.10);
    }

    body[data-theme="dark"] {
        --bg: \(dark.previewBackgroundHex);
        --text: \(dark.previewTextHex);
        --text-secondary: \(dark.previewSecondaryTextHex);
        --accent: \(dark.previewAccentHex);
        --choice-bg: \(dark.previewChoiceBackgroundCSS);
        --choice-border: \(dark.previewChoiceBorderCSS);
        --choice-hover-bg: \(dark.previewChoiceHoverBackgroundCSS);
        --tag-text: \(dark.previewTagTextHex);
        --tag-bg: \(dark.previewTagBackgroundHex);
        --err-text: \(dark.previewErrorTextHex);
        --err-bg: \(dark.previewErrorBackgroundHex);
        --err-border: \(dark.previewErrorBorderHex);
        --warn-text: \(dark.previewWarningTextHex);
        --warn-bg: \(dark.previewWarningBackgroundHex);
        --warn-border: \(dark.previewWarningBorderHex);
        --divider: rgba(234, 234, 240, 0.12);
    }

    * { box-sizing: border-box; }

    html {
        scroll-padding-bottom: 36px;
    }

    body {
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
        font-size: 15.5px;
        line-height: 1.72;
        color: var(--text);
        background-color: var(--bg);
        margin: 0;
        padding: 0;
        -webkit-font-smoothing: antialiased;
        transition: background-color 0.18s ease, color 0.18s ease;
    }

    #outer-container {
        max-width: 660px;
        margin: 0 auto;
        padding: 36px 28px 48px 28px;
    }

    #runtime-banner {
        display: none;
        margin-bottom: 20px;
        padding: 12px 14px;
        border-radius: 10px;
        font-size: 13px;
        line-height: 1.5;
        border: 1px solid var(--warn-border);
        background: var(--warn-bg);
        color: var(--warn-text);
    }

    #runtime-banner.is-error {
        border-color: var(--err-border);
        background: var(--err-bg);
        color: var(--err-text);
    }

    #runtime-banner.visible {
        display: block;
    }

    #story-header {
        text-align: center;
        margin-bottom: 28px;
        padding-bottom: 18px;
        border-bottom: 1px solid var(--divider);
    }

    #story-header:empty {
        display: none;
        margin: 0;
        padding: 0;
        border: none;
    }

    h1 {
        font-size: 2em;
        font-weight: 700;
        letter-spacing: -0.02em;
        margin: 0 0 6px 0;
        color: var(--text);
        text-align: center;
    }

    .byline {
        font-size: 0.92em;
        font-weight: 500;
        color: var(--text-secondary);
        margin: 0;
        text-align: center;
    }

    .story-block {
        margin-bottom: 1.25em;
        animation: fadein 0.28s ease-out;
    }

    p {
        margin: 0;
        color: var(--text);
    }

    @keyframes fadein {
        from { opacity: 0; transform: translateY(4px); }
        to { opacity: 1; transform: translateY(0); }
    }

    .tag-list {
        display: flex;
        flex-wrap: wrap;
        gap: 6px;
        margin-top: 6px;
    }

    body[data-tags-visible="false"] .tag-list {
        display: none;
    }

    .tag-pill {
        display: inline-flex;
        align-items: center;
        padding: 2px 8px;
        border-radius: 999px;
        background: var(--tag-bg);
        color: var(--tag-text);
        font-family: ui-monospace, "SF Mono", Menlo, monospace;
        font-size: 11.5px;
        font-weight: 500;
        line-height: 1.4;
    }

    .choices-container {
        margin-top: 24px;
        display: flex;
        flex-direction: column;
        align-items: center;
        gap: 10px;
    }

    .choice {
        display: inline-flex;
        flex-direction: column;
        align-items: center;
        max-width: 100%;
        padding: 10px 20px;
        background: var(--choice-bg);
        border: 1px solid var(--choice-border);
        border-radius: 14px;
        color: var(--accent);
        text-decoration: none;
        text-align: center;
        cursor: pointer;
        font-size: 0.96em;
        font-weight: 500;
        transition: background-color 0.16s ease, border-color 0.16s ease, transform 0.14s ease;
    }

    .choice:hover {
        background: var(--choice-hover-bg);
        border-color: var(--accent);
        transform: translateY(-1px);
    }

    .choice:active {
        transform: translateY(0);
    }

    .choice .tag-list {
        justify-content: center;
        margin-top: 5px;
    }

    img {
        max-width: 100%;
        border-radius: 10px;
        margin: 18px auto;
        display: block;
    }

    .end-marker {
        text-align: center;
        color: var(--text-secondary);
        margin-top: 48px;
        padding-top: 16px;
        border-top: 1px solid var(--divider);
        font-style: italic;
        font-size: 0.92em;
        letter-spacing: 0.18em;
        font-variant: small-caps;
    }

    .empty-state {
        text-align: center;
        color: var(--text-secondary);
        margin-top: 96px;
        font-size: 0.96em;
    }

    .error-card {
        color: var(--err-text);
        background: var(--err-bg);
        border: 1px solid var(--err-border);
        border-radius: 12px;
        padding: 16px 18px;
        margin-top: 16px;
    }

    .error-card pre {
        white-space: pre-wrap;
        word-break: break-word;
        font-family: ui-monospace, "SF Mono", Menlo, monospace;
        font-size: 12.5px;
        margin: 8px 0 0 0;
    }

    /* Official Inky Helper Classes */
    .italic { font-style: italic; }
    .bold { font-weight: 700; }
    .centered { text-align: center; }
    .right { text-align: right; }
    .large { font-size: 1.28em; }
    .small { font-size: 0.86em; }
    .hide { display: none; }
    """
}

/// Persistent preview shell loaded once into WKWebView; receives incremental JS Bridge commands.
func generatePreviewShellHTML(colorScheme: ColorScheme, tagsVisible: Bool) -> String {
    let inkScriptTag = getInkScript()
    let themeAttr = colorScheme == .dark ? "dark" : "light"
    let tagsAttr = tagsVisible ? "true" : "false"

    return """
    <!doctype html>
    <html lang="en">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>Inkies Preview</title>
        \(inkScriptTag)
        <style>
        \(sharedPreviewCSS())
        </style>
    </head>
    <body data-theme="\(themeAttr)" data-tags-visible="\(tagsAttr)">
        <div id="outer-container">
            <div id="runtime-banner"></div>
            <div id="story-header"></div>
            <div id="story"></div>
        </div>
        <script>
        (function() {
            var currentJSONString = "";
            var story = null;
            var startPath = "";
            var choiceHistory = [];
            var storyLog = [];
            var runtimeIssues = [];
            var statusNote = null;

            var headerEl = document.getElementById('story-header');
            var storyEl = document.getElementById('story');
            var bannerEl = document.getElementById('runtime-banner');

            function postBridge(payload) {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.inkiesBridge) {
                    window.webkit.messageHandlers.inkiesBridge.postMessage(payload);
                }
            }

            function formatInkValue(val) {
                if (val === null || val === undefined) return "null";
                if (val instanceof Map) {
                    var items = [];
                    val.forEach(function(_, k) {
                        try {
                            var parsed = JSON.parse(k);
                            items.push(parsed.itemName || String(k));
                        } catch (_) {
                            items.push(String(k));
                        }
                    });
                    return "(" + items.join(", ") + ")";
                }
                if (typeof val === "object") {
                    if (val._componentsString) return "-> " + val._componentsString;
                    try { return JSON.stringify(val); } catch (_) { return String(val); }
                }
                return String(val);
            }

            function collectVariables() {
                if (!story || !story.variablesState) return [];
                var list = [];
                try {
                    var keys = Object.keys(story.variablesState);
                    keys.sort();
                    keys.forEach(function(key) {
                        var value = story.variablesState[key];
                        list.push({ name: key, value: formatInkValue(value) });
                    });
                } catch (_) {}
                return list;
            }

            function emitState() {
                postBridge({
                    action: "stateChanged",
                    canUndo: choiceHistory.length > 0,
                    choiceCount: choiceHistory.length,
                    startPath: startPath,
                    variables: collectVariables(),
                    runtimeIssues: runtimeIssues.slice(0, 20),
                    statusNote: statusNote
                });
            }

            function renderBanner() {
                if (runtimeIssues.length === 0) {
                    bannerEl.className = "";
                    bannerEl.textContent = "";
                    return;
                }
                var hasError = runtimeIssues.some(function(item) { return item.isError; });
                bannerEl.className = hasError ? "visible is-error" : "visible";
                bannerEl.innerHTML = "";
                runtimeIssues.forEach(function(item) {
                    var row = document.createElement('div');
                    row.textContent = (item.isError ? "Runtime Error: " : "Warning: ") + item.message;
                    bannerEl.appendChild(row);
                });
            }

            function clearDOM() {
                storyEl.innerHTML = "";
            }

            function renderHeaderFromGlobalTags() {
                headerEl.innerHTML = "";
                if (!story || !story.globalTags) return;
                var titleText = null;
                var authorText = null;

                story.globalTags.forEach(function(raw) {
                    var tag = raw.trim();
                    var upper = tag.toUpperCase();
                    if (upper.startsWith("TITLE:")) {
                        titleText = tag.substring(6).trim();
                    } else if (upper.startsWith("AUTHOR:")) {
                        authorText = tag.substring(7).trim();
                    }
                });

                if (titleText) {
                    var h1 = document.createElement('h1');
                    h1.textContent = titleText;
                    headerEl.appendChild(h1);
                }
                if (authorText) {
                    var by = document.createElement('p');
                    by.className = 'byline';
                    by.textContent = authorText;
                    headerEl.appendChild(by);
                }
            }

            function createTagListElement(tags) {
                var visibleTags = tags.filter(function(raw) {
                    var upper = raw.trim().toUpperCase();
                    if (!upper) return false;
                    return !(
                        upper === "CLEAR" ||
                        upper === "RESTART" ||
                        upper.startsWith("CLASS:") ||
                        upper.startsWith("IMAGE:") ||
                        upper.startsWith("TITLE:") ||
                        upper.startsWith("AUTHOR:") ||
                        upper.startsWith("THEME:")
                    );
                });
                if (visibleTags.length === 0) return null;
                var wrap = document.createElement('div');
                wrap.className = 'tag-list';
                visibleTags.forEach(function(raw) {
                    var pill = document.createElement('span');
                    pill.className = 'tag-pill';
                    pill.textContent = "# " + raw.trim();
                    wrap.appendChild(pill);
                });
                return wrap;
            }

            function renderEntry(entry) {
                var trimmed = (entry.text || "").trim();
                var tags = entry.tags || [];
                if (trimmed.length === 0 && tags.length === 0) return;

                var extraClasses = [];
                var images = [];
                var inlineTitle = null;

                tags.forEach(function(raw) {
                    var tag = raw.trim();
                    var upper = tag.toUpperCase();
                    if (upper === "CLEAR") {
                        clearDOM();
                    } else if (upper === "RESTART") {
                        setTimeout(function() { window.restartStory(); }, 0);
                    } else if (upper.startsWith("TITLE:")) {
                        inlineTitle = tag.substring(6).trim();
                    } else if (upper.startsWith("CLASS:")) {
                        tag.substring(6).trim().split(/\\s+/).forEach(function(c) {
                            if (c) extraClasses.push(c.toLowerCase());
                        });
                    } else if (upper.startsWith("IMAGE:")) {
                        var src = tag.substring(6).trim();
                        if (src) images.push(src);
                    }
                });

                if (inlineTitle && headerEl.childElementCount === 0) {
                    var h1 = document.createElement('h1');
                    h1.textContent = inlineTitle;
                    storyEl.appendChild(h1);
                }

                images.forEach(function(src) {
                    var img = document.createElement('img');
                    img.src = src;
                    storyEl.appendChild(img);
                });

                var tagListEl = createTagListElement(tags);
                if (trimmed.length > 0 || tagListEl) {
                    var block = document.createElement('div');
                    block.className = 'story-block';
                    if (trimmed.length > 0) {
                        var p = document.createElement('p');
                        extraClasses.forEach(function(c) { p.classList.add(c); });
                        p.textContent = trimmed;
                        block.appendChild(p);
                    }
                    if (tagListEl) {
                        block.appendChild(tagListEl);
                    }
                    storyEl.appendChild(block);
                }
            }

            function renderChoicesAndEnding() {
                var existingChoices = storyEl.querySelectorAll('.choices-container, .end-marker');
                existingChoices.forEach(function(node) { node.remove(); });

                if (!story) return;

                if (story.currentChoices && story.currentChoices.length > 0) {
                    var container = document.createElement('div');
                    container.className = 'choices-container';

                    story.currentChoices.forEach(function(choice) {
                        var btn = document.createElement('a');
                        btn.className = 'choice';
                        btn.setAttribute('role', 'button');
                        btn.tabIndex = 0;

                        var labelSpan = document.createElement('span');
                        labelSpan.textContent = choice.text;
                        btn.appendChild(labelSpan);

                        if (choice.tags && choice.tags.length > 0) {
                            var choiceTagsEl = createTagListElement(choice.tags);
                            if (choiceTagsEl) btn.appendChild(choiceTagsEl);
                        }

                        btn.onclick = function() {
                            makeChoice(choice.index);
                        };
                        btn.onkeydown = function(ev) {
                            if (ev.key === 'Enter' || ev.key === ' ') {
                                ev.preventDefault();
                                makeChoice(choice.index);
                            }
                        };
                        container.appendChild(btn);
                    });

                    storyEl.appendChild(container);
                } else {
                    var end = document.createElement('div');
                    end.className = 'end-marker';
                    end.textContent = "— End —";
                    storyEl.appendChild(end);
                }
            }

            function drainRuntimeDiagnostics() {
                if (!story) return;
                if (story.currentErrors && story.currentErrors.length > 0) {
                    story.currentErrors.forEach(function(err) {
                        runtimeIssues.push({ isError: true, message: err });
                    });
                }
                if (story.currentWarnings && story.currentWarnings.length > 0) {
                    story.currentWarnings.forEach(function(warn) {
                        runtimeIssues.push({ isError: false, message: warn });
                    });
                }
            }

            function stepForward(renderIncrementally) {
                while (story && story.canContinue) {
                    var text = story.Continue();
                    var tags = story.currentTags ? story.currentTags.slice() : [];
                    var entry = { text: text, tags: tags };
                    storyLog.push(entry);
                    if (renderIncrementally) {
                        renderEntry(entry);
                    }
                }
                drainRuntimeDiagnostics();
            }

            function makeChoice(index) {
                if (!story) return;
                statusNote = null;
                try {
                    choiceHistory.push(index);
                    story.ChooseChoiceIndex(index);
                    stepForward(true);
                    renderChoicesAndEnding();
                    renderBanner();
                    emitState();

                    var lastChild = storyEl.lastElementChild;
                    if (lastChild) {
                        lastChild.scrollIntoView({ behavior: 'smooth', block: 'end' });
                    }
                } catch (e) {
                    runtimeIssues.push({ isError: true, message: String(e) });
                    renderBanner();
                    emitState();
                }
            }

            function collectExternalNames(node, outSet) {
                if (!node || typeof node !== 'object') return;
                if (Array.isArray(node)) {
                    for (var i = 0; i < node.length; i++) collectExternalNames(node[i], outSet);
                    return;
                }
                if (typeof node["x()"] === 'string') {
                    outSet.add(node["x()"]);
                }
                Object.keys(node).forEach(function(k) {
                    collectExternalNames(node[k], outSet);
                });
            }

            function bindMissingExternalStubs(storyInstance, storyData) {
                var names = new Set();
                collectExternalNames(storyData, names);
                var named = storyInstance.mainContentContainer && storyInstance.mainContentContainer.namedContent;
                names.forEach(function(fnName) {
                    var hasFallback = named && typeof named.has === 'function' ? named.has(fnName) : false;
                    if (!hasFallback) {
                        storyInstance.BindExternalFunction(fnName, function() {
                            runtimeIssues.push({
                                isError: false,
                                message: "EXTERNAL '" + fnName + "' used a preview stub (no fallback Ink function)."
                            });
                            return "";
                        }, true);
                    }
                });
            }

            function instantiateAndReplay(jsonString, targetHistory, targetStartPath) {
                runtimeIssues = [];
                storyLog = [];
                choiceHistory = [];
                statusNote = null;

                var storyData = (typeof jsonString === 'string') ? JSON.parse(jsonString) : jsonString;
                story = new inkjs.Story(storyData);
                story.allowExternalFunctionFallbacks = true;
                bindMissingExternalStubs(story, storyData);
                story.onError = function(msg, type) {
                    // inkjs ErrorType: 0 = Author, 1 = Warning, 2 = Error
                    runtimeIssues.push({ isError: type !== 1, message: msg });
                };

                renderHeaderFromGlobalTags();
                clearDOM();

                if (targetStartPath && targetStartPath.length > 0) {
                    try {
                        story.ChoosePathString(targetStartPath);
                        startPath = targetStartPath;
                    } catch (e) {
                        startPath = "";
                        statusNote = "Start path unavailable; reset to beginning.";
                    }
                } else {
                    startPath = "";
                }

                stepForward(false);

                for (var i = 0; i < targetHistory.length; i++) {
                    var idx = targetHistory[i];
                    if (story.currentChoices && idx >= 0 && idx < story.currentChoices.length) {
                        story.ChooseChoiceIndex(idx);
                        choiceHistory.push(idx);
                        stepForward(false);
                    } else {
                        statusNote = "Story structure changed; rewound to last valid branch.";
                        break;
                    }
                }

                storyLog.forEach(renderEntry);
                renderChoicesAndEnding();
                renderBanner();
                emitState();
            }

            window.updateStory = function(jsonString, preserveProgress) {
                if (!jsonString || !jsonString.trim().startsWith('{')) return;
                currentJSONString = jsonString;
                var prevHistory = preserveProgress ? choiceHistory.slice() : [];
                var prevStartPath = preserveProgress ? startPath : "";
                try {
                    instantiateAndReplay(currentJSONString, prevHistory, prevStartPath);
                } catch (e) {
                    try {
                        instantiateAndReplay(currentJSONString, [], "");
                        statusNote = "Story structure changed; reset to beginning.";
                        emitState();
                    } catch (innerErr) {
                        window.showCompilerError(String(innerErr));
                    }
                }
            };

            window.restartStory = function() {
                if (!currentJSONString) return;
                try {
                    instantiateAndReplay(currentJSONString, [], startPath);
                    window.scrollTo({ top: 0, behavior: 'smooth' });
                } catch (e) {
                    window.showCompilerError(String(e));
                }
            };

            window.undoStory = function() {
                if (!currentJSONString || choiceHistory.length === 0) return;
                var target = choiceHistory.slice(0, choiceHistory.length - 1);
                try {
                    instantiateAndReplay(currentJSONString, target, startPath);
                    var lastChild = storyEl.lastElementChild;
                    if (lastChild) {
                        lastChild.scrollIntoView({ behavior: 'smooth', block: 'end' });
                    }
                } catch (e) {
                    window.showCompilerError(String(e));
                }
            };

            window.jumpToPath = function(path) {
                startPath = path || "";
                if (!currentJSONString) {
                    emitState();
                    return;
                }
                try {
                    instantiateAndReplay(currentJSONString, [], startPath);
                    window.scrollTo({ top: 0, behavior: 'smooth' });
                } catch (e) {
                    window.showCompilerError(String(e));
                }
            };

            window.setTheme = function(theme) {
                document.body.dataset.theme = (theme === "dark") ? "dark" : "light";
            };

            window.setTagsVisible = function(visible) {
                document.body.dataset.tagsVisible = visible ? "true" : "false";
            };

            window.showCompilerError = function(msg) {
                headerEl.innerHTML = "";
                bannerEl.className = "";
                bannerEl.textContent = "";
                storyEl.innerHTML = "";

                var card = document.createElement('div');
                card.className = 'error-card';
                var title = document.createElement('strong');
                title.textContent = "Compilation Error";
                var pre = document.createElement('pre');
                pre.textContent = msg || "Unknown error";
                card.appendChild(title);
                card.appendChild(pre);
                storyEl.appendChild(card);
            };

            window.showEmptyState = function(message) {
                currentJSONString = "";
                story = null;
                choiceHistory = [];
                storyLog = [];
                runtimeIssues = [];
                startPath = "";
                headerEl.innerHTML = "";
                bannerEl.className = "";
                bannerEl.textContent = "";
                storyEl.innerHTML = "";

                var p = document.createElement('p');
                p.className = 'empty-state';
                p.textContent = message || "Start writing your Ink story.";
                storyEl.appendChild(p);
                emitState();
            };

            window.showEmptyState("Start writing your Ink story.");
            postBridge({ action: "ready" });
        })();
        </script>
    </body>
    </html>
    """
}

/// Standalone self-contained HTML export aligned with the official Inky web template.
func generateExportHTML(for inkJSON: String, colorScheme: ColorScheme, title: String) -> String {
    let safeData = (try? JSONSerialization.data(withJSONObject: [inkJSON])) ?? Data()
    let safeArrayStr = String(data: safeData, encoding: .utf8) ?? "[\"\"]"
    let escapedTitle = title
        .replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
    let themeAttr = colorScheme == .dark ? "dark" : "light"
    let inkScriptTag = getInkScript()

    return """
    <!doctype html>
    <html lang="en">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>\(escapedTitle)</title>
        \(inkScriptTag)
        <style>
        \(sharedPreviewCSS())
        #controls {
            position: fixed;
            top: 14px;
            right: 18px;
            display: flex;
            gap: 8px;
            z-index: 10;
        }
        #controls button {
            padding: 6px 12px;
            border-radius: 999px;
            border: 1px solid var(--choice-border);
            background: var(--choice-bg);
            color: var(--accent);
            font-size: 12.5px;
            font-weight: 500;
            cursor: pointer;
        }
        </style>
    </head>
    <body data-theme="\(themeAttr)" data-tags-visible="false">
        <div id="controls">
            <button id="btn-theme" type="button">Theme</button>
            <button id="btn-restart" type="button">Restart</button>
        </div>
        <div id="outer-container">
            <div id="story-header"></div>
            <div id="story"></div>
        </div>
        <script>
        (function() {
            var rawStory = (\(safeArrayStr))[0];
            var storyData = JSON.parse(rawStory);
            var story = null;
            var headerEl = document.getElementById('story-header');
            var storyEl = document.getElementById('story');

            function start() {
                story = new inkjs.Story(storyData);
                story.allowExternalFunctionFallbacks = true;
                headerEl.innerHTML = "";
                storyEl.innerHTML = "";
                (story.globalTags || []).forEach(function(raw) {
                    var t = raw.trim(), u = t.toUpperCase();
                    if (u.startsWith("TITLE:")) {
                        var h1 = document.createElement('h1'); h1.textContent = t.substring(6).trim(); headerEl.appendChild(h1);
                    } else if (u.startsWith("AUTHOR:")) {
                        var by = document.createElement('p'); by.className = 'byline'; by.textContent = t.substring(7).trim(); headerEl.appendChild(by);
                    }
                });
                continueStory();
            }

            function continueStory() {
                storyEl.querySelectorAll('.choices-container, .end-marker').forEach(function(n) { n.remove(); });
                while (story.canContinue) {
                    var text = story.Continue().trim();
                    var tags = story.currentTags || [];
                    var classes = [];
                    tags.forEach(function(raw) {
                        var t = raw.trim(), u = t.toUpperCase();
                        if (u === "CLEAR") storyEl.innerHTML = "";
                        else if (u === "RESTART") { start(); return; }
                        else if (u.startsWith("CLASS:")) t.substring(6).trim().split(/\\s+/).forEach(function(c) { if (c) classes.push(c.toLowerCase()); });
                        else if (u.startsWith("IMAGE:")) { var img = document.createElement('img'); img.src = t.substring(6).trim(); storyEl.appendChild(img); }
                    });
                    if (text) {
                        var block = document.createElement('div');
                        block.className = 'story-block';
                        var p = document.createElement('p');
                        classes.forEach(function(c) { p.classList.add(c); });
                        p.textContent = text;
                        block.appendChild(p);
                        storyEl.appendChild(block);
                    }
                }
                if (story.currentChoices.length > 0) {
                    var box = document.createElement('div');
                    box.className = 'choices-container';
                    story.currentChoices.forEach(function(c) {
                        var a = document.createElement('a');
                        a.className = 'choice';
                        a.textContent = c.text;
                        a.onclick = function() { story.ChooseChoiceIndex(c.index); continueStory(); };
                        box.appendChild(a);
                    });
                    storyEl.appendChild(box);
                } else {
                    var end = document.createElement('div');
                    end.className = 'end-marker';
                    end.textContent = "— End —";
                    storyEl.appendChild(end);
                }
                if (storyEl.lastElementChild) storyEl.lastElementChild.scrollIntoView({ behavior: 'smooth', block: 'end' });
            }

            document.getElementById('btn-restart').onclick = start;
            document.getElementById('btn-theme').onclick = function() {
                document.body.dataset.theme = document.body.dataset.theme === "dark" ? "light" : "dark";
            };
            start();
        })();
        </script>
    </body>
    </html>
    """
}
