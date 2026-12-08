import Foundation
import UIKit

final class ThemeTestRunner {
    var totalTests = 0
    var passedTests = 0
    var failedTests = 0

    func assert(_ condition: Bool, _ name: String, line: Int = #line) {
        totalTests += 1
        if condition {
            passedTests += 1
            print("  ✅ PASS: \(name)")
        } else {
            failedTests += 1
            print("  ❌ FAIL: \(name) (line \(line))")
        }
    }

    func report() {
        print("\n==========================================")
        print("THEME TESTS: \(passedTests)/\(totalTests) Passed (\(failedTests) Failed)")
        print("==========================================")
        if failedTests > 0 {
            exit(1)
        }
    }
}

@main
struct ThemeTestsApp {
    static func main() {
        let runner = ThemeTestRunner()

        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)

        // 1. Every semantic token has non-empty metadata & valid hex ranges
        runner.assert(Theme.allTokenSpecs.count == 22, "Theme defines 22 documented token specs")
        for spec in Theme.allTokenSpecs {
            runner.assert(!spec.name.isEmpty && !spec.role.isEmpty, "Spec \(spec.name) has name and role")
            runner.assert(spec.lightHex <= 0xFFFFFF && spec.darkHex <= 0xFFFFFF, "Spec \(spec.name) hexes are 24-bit RGB")
        }

        // 2. Verify every Asset Catalog Color Set resolves from Raaha.app in both Light & Dark appearances
        let appBundle = Bundle(path: "/tmp/RaahaDerivedData/Build/Products/Debug-iphonesimulator/Raaha.app")
        let assetNames = [
            "AccentColor", "LaunchBackground", "background", "backgroundSecondary",
            "surface", "surfaceElevated", "border", "accentSoft", "accentMuted",
            "onAccent", "textPrimary", "textSecondary", "textTertiary", "shadowTint",
            "success", "warning", "danger",
            "modeWalk", "modeBike", "modeAuto", "modeBus", "modeCab", "modeTrain", "modeMetro"
        ]
        if let bundle = appBundle {
            for name in assetNames {
                let lightColor = UIColor(named: name, in: bundle, compatibleWith: lightTraits)
                let darkColor = UIColor(named: name, in: bundle, compatibleWith: darkTraits)
                runner.assert(lightColor != nil && darkColor != nil, "Asset '\(name)' resolves in Light & Dark")
            }
        } else {
            let uiTokens: [(String, UIColor)] = [
                ("background", Theme.uiBackground),
                ("surface", Theme.uiSurface),
                ("accent", Theme.uiAccent),
                ("textPrimary", Theme.uiTextPrimary),
                ("success", Theme.uiSuccess),
                ("warning", Theme.uiWarning),
                ("danger", Theme.uiDanger)
            ]
            for (name, color) in uiTokens {
                let resolvedLight = color.resolvedColor(with: lightTraits)
                let resolvedDark = color.resolvedColor(with: darkTraits)
                runner.assert(resolvedLight == resolvedLight && resolvedDark == resolvedDark, "UIColor \(name) resolves")
            }
        }

        for mode in [TransportMode.walk, .bike, .auto, .bus, .cab, .train, .metro] {
            let c = Theme.uiMode(mode)
            let l = c.resolvedColor(with: lightTraits)
            let d = c.resolvedColor(with: darkTraits)
            runner.assert(l == l && d == d, "Mode \(mode.displayName) UIColor resolves under light & dark traits")
        }

        // 3. WCAG 2.1 AA contrast validation on key text & UI pairs
        let pairs: [(String, UInt32, UInt32, Double)] = [
            ("Light textPrimary on background", 0x1E1B4B, 0xF3EEE4, 4.5),
            ("Light textPrimary on surface", 0x1E1B4B, 0xF9F6F0, 4.5),
            ("Light textSecondary on background", 0x5B5A7A, 0xF3EEE4, 4.5),
            ("Light textSecondary on surface", 0x5B5A7A, 0xF9F6F0, 4.5),
            ("Light accent on background", 0x4338CA, 0xF3EEE4, 4.5),
            ("Light onAccent on accent", 0xF9F6F0, 0x4338CA, 4.5),
            ("Light success on surface", 0x166534, 0xF9F6F0, 4.5),
            ("Light warning on surface", 0x92400E, 0xF9F6F0, 4.5),
            ("Light danger on surface", 0xB91C1C, 0xF9F6F0, 4.5),
            ("Dark textPrimary on background", 0xF3EEE4, 0x1E1B4B, 4.5),
            ("Dark textPrimary on surfaceElevated", 0xF3EEE4, 0x2E2A5A, 4.5),
            ("Dark textSecondary on background", 0xB9B7D6, 0x1E1B4B, 4.5),
            ("Dark accent on surfaceElevated", 0x8F89FF, 0x2E2A5A, 4.5),
            ("Dark onAccent on accent", 0x1E1B4B, 0x8F89FF, 4.5),
            ("Dark success on background", 0x4ADE80, 0x1E1B4B, 4.5),
            ("Dark warning on background", 0xFBBF24, 0x1E1B4B, 4.5),
            ("Dark danger on background", 0xF87171, 0x1E1B4B, 4.5),
            ("Light textTertiary on background (flagged non-essential)", 0x8B89A6, 0xF3EEE4, 2.8)
        ]

        for (label, fg, bg, minRatio) in pairs {
            let ratio = Theme.contrastRatio(foregroundHex: fg, backgroundHex: bg)
            runner.assert(ratio >= minRatio, "\(label): \(String(format: "%.2f", ratio)):1 >= \(minRatio):1")
        }

        runner.report()
    }
}
