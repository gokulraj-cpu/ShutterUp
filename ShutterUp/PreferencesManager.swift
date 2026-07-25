import Foundation
import AppKit

final class PreferencesManager {
    static let shared = PreferencesManager()
    private init() {}

    private let defaults        = UserDefaults.standard
    private let onboardingKey   = "hasCompletedOnboarding"
    private let nameboardKey    = "nameboardPath"
    private let colorKey        = "shutterColor"

    // MARK: - Onboarding

    var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: onboardingKey) }
        set { defaults.set(newValue, forKey: onboardingKey) }
    }

    // MARK: - Shutter color  ("red" | "blue" | "green" | "grey")

    var shutterColor: String {
        get { defaults.string(forKey: colorKey) ?? "red" }
        set { defaults.set(newValue, forKey: colorKey) }
    }

    // MARK: - App Support directory

    var appSupportURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        let dir  = base.appendingPathComponent("ShutterUp")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var savedNameboardURL: URL {
        appSupportURL.appendingPathComponent("nameboard.png")
    }

    // MARK: - Save nameboard

    func saveNameboard(from source: URL) throws {
        let dest = savedNameboardURL
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: source, to: dest)
        defaults.set(dest.path, forKey: nameboardKey)
    }

    // MARK: - Current nameboard URL (saved → bundle default)

    var currentNameboardURL: URL {
        if let path = defaults.string(forKey: nameboardKey),
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return Bundle.main.url(forResource: "nameboard", withExtension: "png")
            ?? URL(fileURLWithPath: "")
    }

    // MARK: - Base-64 data URL for WKWebView injection

    var currentNameboardDataURL: String {
        dataURL(for: currentNameboardURL)
    }

    func dataURL(for fileURL: URL) -> String {
        guard let data = try? Data(contentsOf: fileURL) else { return "" }
        return "data:image/png;base64," + data.base64EncodedString()
    }

    // MARK: - Reset

    func resetOnboarding() {
        defaults.removeObject(forKey: onboardingKey)
        defaults.removeObject(forKey: nameboardKey)
        defaults.removeObject(forKey: colorKey)
    }
}
