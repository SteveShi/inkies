import AppKit
import SwiftUI

/// Single source of truth for macOS appearance sync.
/// Drives `NSApplication.shared.appearance` and observes `effectiveAppearance` via KVO
/// so system Light <-> Dark transitions immediately refresh AppKit, SwiftUI, and WKWebView.
@Observable
@MainActor
final class AppAppearanceController {
    var theme: AppTheme {
        didSet {
            guard oldValue != theme else { return }
            UserDefaults.standard.set(theme.rawValue, forKey: "appTheme")
            applyAppearance()
        }
    }

    private(set) var resolvedColorScheme: ColorScheme = .light

    private var appearanceObservation: NSKeyValueObservation?
    private var defaultsObserver: NSObjectProtocol?
    private var distributedThemeObserver: NSObjectProtocol?

    init() {
        let saved = UserDefaults.standard.string(forKey: "appTheme")
            .flatMap(AppTheme.init(rawValue:)) ?? .system
        self.theme = saved
        applyAppearance()
        startObserving()
    }

    func applyAppearance() {
        switch theme {
        case .system:
            NSApplication.shared.appearance = nil
        case .light:
            NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        }
        syncResolvedScheme()
    }

    private func startObserving() {
        appearanceObservation = NSApplication.shared.observe(
            \.effectiveAppearance,
            options: [.initial, .new]
        ) { [weak self] _, _ in
            Task { @MainActor in
                self?.syncResolvedScheme()
            }
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let stored = UserDefaults.standard.string(forKey: "appTheme")
                    .flatMap(AppTheme.init(rawValue:)) ?? .system
                if self.theme != stored {
                    self.theme = stored
                }
            }
        }

        distributedThemeObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(50))
                self?.syncResolvedScheme()
            }
        }
    }

    private func syncResolvedScheme() {
        let effective: ColorScheme
        switch theme {
        case .light:
            effective = .light
        case .dark:
            effective = .dark
        case .system:
            let match = NSApplication.shared.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            effective = (match == .darkAqua) ? .dark : .light
        }
        if resolvedColorScheme != effective {
            resolvedColorScheme = effective
        }
    }
}
