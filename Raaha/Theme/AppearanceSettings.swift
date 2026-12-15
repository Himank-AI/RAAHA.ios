import Observation
import SwiftUI
import UIKit

/// Persistence keys and first-launch seeding for light/dark appearance.
enum AppearanceSettings {
    static let storageKey = "isDarkMode"

    static var defaultIsDark: Bool {
        UITraitCollection.current.userInterfaceStyle == .dark
    }

    static func registerDefaultIfNeeded() {
        UserDefaults.standard.register(defaults: [storageKey: defaultIsDark])
    }
}

/// Central observable appearance state. Profile toggles this; the app root
/// applies `.preferredColorScheme` so every screen updates immediately.
@Observable
final class AppearanceController {
    var isDarkMode: Bool {
        didSet {
            guard oldValue != isDarkMode else { return }
            UserDefaults.standard.set(isDarkMode, forKey: AppearanceSettings.storageKey)
        }
    }

    var preferredColorScheme: ColorScheme {
        isDarkMode ? .dark : .light
    }

    init(
        userDefaults: UserDefaults = .standard,
        registerDefaults: Bool = true
    ) {
        if registerDefaults {
            AppearanceSettings.registerDefaultIfNeeded()
        }
        self.isDarkMode = userDefaults.bool(forKey: AppearanceSettings.storageKey)
    }
}
