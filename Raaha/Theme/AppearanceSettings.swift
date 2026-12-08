import SwiftUI
import UIKit

/// Persists the user's light/dark appearance preference and seeds it from the
/// device's current system appearance on first launch.
enum AppearanceSettings {
    static let storageKey = "isDarkMode"

    static var defaultIsDark: Bool {
        UITraitCollection.current.userInterfaceStyle == .dark
    }

    static func registerDefaultIfNeeded() {
        UserDefaults.standard.register(defaults: [storageKey: defaultIsDark])
    }
}

