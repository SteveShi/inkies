//
//  inkiesApp.swift
//  inkies
//
//  Created by 石屿 on 2026/1/12.
//

import AppKit
import SwiftData
import SwiftUI

extension Notification.Name {
    static let inkiesAddItem = Notification.Name("inkies.AddItem")
    static let inkiesSaveProject = Notification.Name("inkies.SaveProject")
    static let inkiesFindInEditor = Notification.Name("inkies.FindInEditor")
    static let inkiesFindAndReplaceInEditor = Notification.Name("inkies.FindAndReplaceInEditor")
    static let inkiesGotoAnything = Notification.Name("inkies.GotoAnything")
    static let inkiesNextIssue = Notification.Name("inkies.NextIssue")
    static let inkiesShowWordCount = Notification.Name("inkies.ShowWordCount")
    static let inkiesInsertSnippet = Notification.Name("inkies.InsertSnippet")
    static let inkiesShowWhatsNew = Notification.Name("inkies.ShowWhatsNew")
    static let inkiesToggleInspector = Notification.Name("inkies.ToggleInspector")
    static let inkiesRestartStory = Notification.Name("inkies.RestartStory")
    static let inkiesStepBackStory = Notification.Name("inkies.StepBackStory")
    static let inkiesExportInk = Notification.Name("inkies.ExportInk")
    static let inkiesExportJSON = Notification.Name("inkies.ExportJSON")
    static let inkiesExportWeb = Notification.Name("inkies.ExportWeb")
    static let inkiesExportLibrary = Notification.Name("inkies.ExportLibrary")
    static let inkiesImportLibrary = Notification.Name("inkies.ImportLibrary")
    static let inkiesBackupNow = Notification.Name("inkies.BackupNow")
    static let inkiesSyncNow = Notification.Name("inkies.SyncNow")
    static let inkiesCompilerConfigChanged = Notification.Name("inkies.CompilerConfigChanged")
}

@main
struct inkiesApp: App {
    static var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
            DeletedDocumentTombstone.self,
        ])

        let fileManager = FileManager.default
        let appSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
        let storeFolderURL = appSupportURL.appendingPathComponent("inkies", isDirectory: true)
        try? fileManager.createDirectory(at: storeFolderURL, withIntermediateDirectories: true)

        let storeURL = storeFolderURL.appendingPathComponent("inkies.sqlite")
        let modelConfiguration = ModelConfiguration(schema: schema, url: storeURL)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("isTagsVisible") private var isTagsVisible = true
    @State private var appearanceController = AppAppearanceController()
    @State private var backupManager = LibraryBackupManager()
    @State private var folderSyncEngine = FolderSyncEngine()
    @State private var updater = SparkleUpdater()

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .environment(appearanceController)
                .environment(backupManager)
                .environment(folderSyncEngine)
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
        }
        .modelContainer(inkiesApp.sharedModelContainer)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                let context = inkiesApp.sharedModelContainer.mainContext
                try? context.save()
                _ = try? backupManager.performBackup(context: context, force: false, reason: .quit)
                folderSyncEngine.triggerSyncIfEnabled(context: context)
            }
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button(String(localized: "Check for Updates...")) {
                    updater.checkForUpdates()
                }
                .disabled(!updater.canCheckForUpdates)
            }

            CommandGroup(replacing: .newItem) {
                Button(String(localized: "New Ink File")) {
                    NotificationCenter.default.post(name: .inkiesAddItem, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }

            CommandGroup(replacing: .saveItem) {
                Button(String(localized: "Save Project")) {
                    NotificationCenter.default.post(name: .inkiesSaveProject, object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)

                Button(String(localized: "Close")) {
                    NSApplication.shared.keyWindow?.close()
                }
                .keyboardShortcut("w", modifiers: .command)
            }

            CommandGroup(after: .textEditing) {
                Divider()
                Button(String(localized: "Find in Story...")) {
                    NotificationCenter.default.post(name: .inkiesFindInEditor, object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)

                Button(String(localized: "Find and Replace...")) {
                    NotificationCenter.default.post(name: .inkiesFindAndReplaceInEditor, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .option])
            }

            CommandGroup(after: .toolbar) {
                Button(String(localized: "Toggle Inspector")) {
                    NotificationCenter.default.post(name: .inkiesToggleInspector, object: nil)
                }
                .keyboardShortcut("i", modifiers: [.command, .option])

                Picker(String(localized: "Appearance"), selection: $appearanceController.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.localizedName).tag(theme)
                    }
                }
            }

            CommandGroup(replacing: .importExport) {
                Section {
                    Button(String(localized: "Export Ink (.ink)")) {
                        NotificationCenter.default.post(name: .inkiesExportInk, object: nil)
                    }
                    .keyboardShortcut("e", modifiers: .command)

                    Button(String(localized: "Export JSON (.json)")) {
                        NotificationCenter.default.post(name: .inkiesExportJSON, object: nil)
                    }
                    .keyboardShortcut("j", modifiers: .command)

                    Button(String(localized: "Export Web (.html)")) {
                        NotificationCenter.default.post(name: .inkiesExportWeb, object: nil)
                    }
                    .keyboardShortcut("b", modifiers: .command)
                }

                Divider()

                Section {
                    Button(String(localized: "Export Library...")) {
                        NotificationCenter.default.post(name: .inkiesExportLibrary, object: nil)
                    }
                    .keyboardShortcut("e", modifiers: [.command, .shift])

                    Button(String(localized: "Import into Library...")) {
                        NotificationCenter.default.post(name: .inkiesImportLibrary, object: nil)
                    }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                }

                Divider()

                Section {
                    Button(String(localized: "Back Up Library Now")) {
                        NotificationCenter.default.post(name: .inkiesBackupNow, object: nil)
                    }

                    Button(String(localized: "Sync Library Now")) {
                        NotificationCenter.default.post(name: .inkiesSyncNow, object: nil)
                    }
                    .disabled(!folderSyncEngine.isEnabled)
                }
            }

            CommandMenu(String(localized: "Story")) {
                Button(String(localized: "Go to anything...")) {
                    NotificationCenter.default.post(name: .inkiesGotoAnything, object: nil)
                }
                .keyboardShortcut("p", modifiers: .command)

                Button(String(localized: "Next Issue")) {
                    NotificationCenter.default.post(name: .inkiesNextIssue, object: nil)
                }
                .keyboardShortcut(".", modifiers: .command)

                Divider()

                Button(String(localized: "Step Back")) {
                    NotificationCenter.default.post(name: .inkiesStepBackStory, object: nil)
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])

                Button(String(localized: "Restart Story")) {
                    NotificationCenter.default.post(name: .inkiesRestartStory, object: nil)
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                Toggle(String(localized: "Tags visible"), isOn: $isTagsVisible)

                Divider()

                Button(String(localized: "Word count and more")) {
                    NotificationCenter.default.post(name: .inkiesShowWordCount, object: nil)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }

            CommandMenu("Ink") {
                ForEach(InkSnippets.allCategories.indices, id: \.self) { index in
                    let category = InkSnippets.allCategories[index]
                    Menu(category.localizedName) {
                        ForEach(category.snippets.indices, id: \.self) { snippetIndex in
                            let snippet = category.snippets[snippetIndex]
                            Button(snippet.localizedName) {
                                NotificationCenter.default.post(
                                    name: .inkiesInsertSnippet,
                                    object: snippet.ink
                                )
                            }
                        }
                    }
                }
            }

            CommandGroup(replacing: .help) {
                Button(String(localized: "What's New in Inkies")) {
                    NotificationCenter.default.post(name: .inkiesShowWhatsNew, object: nil)
                }
            }
        }

        Settings {
            SettingsView()
                .environment(appearanceController)
                .environment(backupManager)
                .environment(folderSyncEngine)
                .modelContainer(inkiesApp.sharedModelContainer)
        }
    }
}

extension inkiesApp {
    @MainActor
    private func handleIncomingURL(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if ext == "inkiesbackup" || ext == "inkiesvault" {
            NotificationCenter.default.post(name: .inkiesImportLibrary, object: url)
            return
        }

        let context = inkiesApp.sharedModelContainer.mainContext

        do {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            let filename = url.deletingPathExtension().lastPathComponent
            let content = try String(contentsOf: url, encoding: .utf8)

            let newItem = Item(timestamp: Date(), title: filename, content: content)
            context.insert(newItem)
            try? context.save()
            folderSyncEngine.scheduleLocalChangeSync()
        } catch {
            print("Import error: \(error.localizedDescription)")
        }
    }
}
