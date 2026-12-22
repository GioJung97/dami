import AppKit
import Foundation
import DamiCore
import ServiceManagement

/// User preferences, persisted in UserDefaults.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum ShortcutMode: String, CaseIterable, Identifiable {
        case hold
        case holdOrDoubleTap
        var id: String { rawValue }
    }

    /// Which of the user's languages to listen for. `second` is the language picked in
    /// `secondLanguage`; without one, only `english` applies.
    enum LanguageMode: String, CaseIterable, Identifiable {
        case auto, english, second
        var id: String { rawValue }
    }

    /// Light or dark for Dami only, or follow the Mac (design spec D7).
    enum AppearanceMode: String, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    enum HUDPosition: String, CaseIterable, Identifiable {
        case bottomCenter, topCenter
        var id: String { rawValue }
        var label: String { self == .bottomCenter ? "Bottom center" : "Top center" }
    }

    /// Days to keep history. 0 = forever, -1 = don't keep.
    static let retentionChoices: [(days: Int, label: String)] = [(7, "7 days"), (30, "30 days"), (0, "Forever"), (-1, "Don't keep")]
    /// Days to keep saved recordings, separate from text. Forever is 100 years, not 0: pruning reads 0 as "older than now" and would
    /// delete every recording, in versions before 1.2.1 too.
    static let audioRetentionChoices: [(days: Int, label: String)] = [
        (7, "7 days"), (30, "30 days"), (90, "90 days"), (365, "1 year"), (36_500, "Forever"),
    ]

    private let defaults = UserDefaults.standard

    @Published var shortcut: Shortcut { didSet { save(shortcut, "shortcut") } }
    @Published var shortcutMode: ShortcutMode { didSet { defaults.set(shortcutMode.rawValue, forKey: "shortcutMode") } }
    @Published var language: LanguageMode { didSet { defaults.set(language.rawValue, forKey: "language") } }
    /// The language spoken next to English, or nil for English only.
    @Published var secondLanguage: SpokenLanguage? {
        didSet {
            defaults.set(secondLanguage?.code ?? "", forKey: "secondLanguage")
            if secondLanguage == nil { language = .english } else if oldValue == nil { language = .auto }
        }
    }
    @Published var keepEnglishTerms: Bool { didSet { defaults.set(keepEnglishTerms, forKey: "keepEnglishInKorean") } }
    @Published var cleanupMode: CleanupMode { didSet { defaults.set(cleanupMode.rawValue, forKey: "cleanupMode") } }
    /// The microphone to record from, by Core Audio UID. Nil follows the macOS default.
    @Published var inputDeviceUID: String? { didSet { defaults.set(inputDeviceUID, forKey: "inputDeviceUID") } }
    @Published var playSounds: Bool { didSet { defaults.set(playSounds, forKey: "playSounds") } }
    @Published var hudPosition: HUDPosition { didSet { defaults.set(hudPosition.rawValue, forKey: "hudPosition") } }
    /// The colour of the main action keys, the Ready dot and highlights (design spec D1). Look only.
    /// Paper, cards, ink and lines (design spec D6). Look only.
    @Published var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: "appearanceMode")
            applyAppearance()
        }
    }
    @Published var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    @Published var keyColor: KeyColor { didSet { defaults.set(keyColor.rawValue, forKey: "keyColor") } }
    @Published var retentionDays: Int { didSet { defaults.set(retentionDays, forKey: "retentionDays") } }
    @Published var audioRetentionDays: Int { didSet { defaults.set(audioRetentionDays, forKey: "audioRetentionDays") } }
    @Published var saveAudio: Bool { didSet { defaults.set(saveAudio, forKey: "saveAudio") } }
    /// Watch pasted text for a fix made in place (v0.3 M2). On by default; only the pasted text is kept, on this Mac.
    @Published var learnFromFixes: Bool { didSet { defaults.set(learnFromFixes, forKey: "learnFromFixes") } }
    /// Compare dictations with the prompts sent in Claude Code (v1.2 M3). Off by default: it reads `~/.claude`.
    @Published var learnFromClaudeCode: Bool { didSet { defaults.set(learnFromClaudeCode, forKey: "learnFromClaudeCode") } }
    @Published var paused = false
    @Published var hasCompletedOnboarding: Bool { didSet { defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") } }
    /// The setup step someone is on (`SetupStep`), so setup can continue after the app is reopened.
    @Published var setupStep: Int { didSet { defaults.set(setupStep, forKey: "setupStep") } }
    /// The quick tour has been shown once after setup. It can still be opened from Settings.
    @Published var tourShown: Bool { didSet { defaults.set(tourShown, forKey: "tourShown") } }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Dami: launch at login change failed: \(error.localizedDescription)")
            }
        }
    }

    private init() {
        shortcut = Self.load("shortcut") ?? .defaultDictation
        shortcutMode = ShortcutMode(rawValue: defaults.string(forKey: "shortcutMode") ?? "") ?? .hold
        // Before language choice existed, the second language was always Korean ("korean" mode).
        let savedMode = defaults.string(forKey: "language")
        let isOlderInstall = savedMode != nil || defaults.bool(forKey: "hasCompletedOnboarding")
        let second = SpokenLanguage.find(defaults.string(forKey: "secondLanguage") ?? (isOlderInstall ? "ko" : nil))
        secondLanguage = second
        language = second == nil ? .english : savedMode == "korean" ? .second : LanguageMode(rawValue: savedMode ?? "") ?? .auto
        keepEnglishTerms = defaults.object(forKey: "keepEnglishInKorean") as? Bool ?? true
        cleanupMode = CleanupMode(rawValue: defaults.string(forKey: "cleanupMode") ?? "") ?? .light
        inputDeviceUID = defaults.string(forKey: "inputDeviceUID")
        playSounds = defaults.object(forKey: "playSounds") as? Bool ?? true
        hudPosition = HUDPosition(rawValue: defaults.string(forKey: "hudPosition") ?? "") ?? .bottomCenter
        appearanceMode = AppearanceMode(rawValue: defaults.string(forKey: "appearanceMode") ?? "") ?? .system
        theme = AppTheme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .cream
        keyColor = KeyColor(rawValue: defaults.string(forKey: "keyColor") ?? "") ?? .orange
        retentionDays = defaults.object(forKey: "retentionDays") as? Int ?? 0
        audioRetentionDays = defaults.object(forKey: "audioRetentionDays") as? Int ?? 30
        saveAudio = defaults.bool(forKey: "saveAudio")
        learnFromFixes = defaults.object(forKey: "learnFromFixes") as? Bool ?? true
        learnFromClaudeCode = defaults.bool(forKey: "learnFromClaudeCode")
        hasCompletedOnboarding = defaults.bool(forKey: "hasCompletedOnboarding")
        setupStep = defaults.integer(forKey: "setupStep")
        tourShown = defaults.bool(forKey: "tourShown")
    }

    /// Applies `appearanceMode` to every window, the menu panel and the HUD. Nil follows the Mac.
    func applyAppearance() {
        switch appearanceMode {
        case .system: NSApplication.shared.appearance = nil
        case .light: NSApplication.shared.appearance = NSAppearance(named: .aqua)
        case .dark: NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        }
    }

    /// Display label for a mode: "Auto", "EN", or the second language's code.
    func label(for mode: LanguageMode) -> String {
        switch mode {
        case .auto: "Auto"
        case .english: "EN"
        case .second: secondLanguage?.label ?? "—"
        }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
