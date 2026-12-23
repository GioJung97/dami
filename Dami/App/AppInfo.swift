import AppKit
import Foundation

/// This build's version, as shown in Settings and stored with each dictation.
enum AppInfo {
    private static let info = Bundle.main.infoDictionary ?? [:]
    /// `MARKETING_VERSION`, e.g. "1.2.1".
    static let version = info["CFBundleShortVersionString"] as? String ?? "?"
    /// `CURRENT_PROJECT_VERSION`, e.g. "7".
    static let build = info["CFBundleVersion"] as? String ?? "?"
    /// "1.2.1 (7)": what each dictation records, so a saved recording can be traced to the build that made it.
    static var versionText: String { "\(version) (\(build))" }

    static let releasesURL = URL(string: "https://github.com/GioJung97/dami/releases")!

    /// Opens the releases page in the browser. Dami itself doesn't go online for this.
    static func openReleases() { NSWorkspace.shared.open(releasesURL) }
}
