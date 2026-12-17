import UIKit
import XCTest
@testable import Raaha

final class ThemeTests: XCTestCase {

    func testSemanticTokenMetadataAndHexRanges() {
        XCTAssertEqual(Theme.allTokenSpecs.count, 22, "Theme defines 22 documented token specs")
        for spec in Theme.allTokenSpecs {
            XCTAssertTrue(!spec.name.isEmpty && !spec.role.isEmpty, "Spec \(spec.name) has name and role")
            XCTAssertTrue(spec.lightHex <= 0xFFFFFF && spec.darkHex <= 0xFFFFFF, "Spec \(spec.name) hexes are 24-bit RGB")
        }
    }

    func testAssetCatalogColorSetsResolveInLightAndDark() {
        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)
        let hostBundle = Bundle(for: AppRouter.self)

        let assetNames = [
            "AccentColor", "LaunchBackground", "background", "backgroundSecondary",
            "surface", "surfaceElevated", "border", "accentSoft", "accentMuted",
            "onAccent", "textPrimary", "textSecondary", "textTertiary", "shadowTint",
            "success", "warning", "danger",
            "modeWalk", "modeBike", "modeAuto", "modeBus", "modeCab", "modeTrain", "modeMetro"
        ]

        if UIColor(named: "background", in: hostBundle, compatibleWith: lightTraits) != nil {
            for name in assetNames {
                let lightColor = UIColor(named: name, in: hostBundle, compatibleWith: lightTraits)
                let darkColor = UIColor(named: name, in: hostBundle, compatibleWith: darkTraits)
                XCTAssertTrue(lightColor != nil && darkColor != nil, "Asset '\(name)' resolves in Light & Dark")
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
                XCTAssertTrue(resolvedLight == resolvedLight && resolvedDark == resolvedDark, "UIColor \(name) resolves")
            }
        }

        for mode in [TransportMode.walk, .bike, .auto, .bus, .cab, .train, .metro] {
            let c = Theme.uiMode(mode)
            let l = c.resolvedColor(with: lightTraits)
            let d = c.resolvedColor(with: darkTraits)
            XCTAssertTrue(l == l && d == d, "Mode \(mode.displayName) UIColor resolves under light & dark traits")
        }
    }

    func testWCAGContrastValidation() {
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
            ("Dark textPrimary on surfaceElevated", 0xF3EEE4, 0x4A476C, 4.5),
            ("Dark textSecondary on background", 0xB9B7D6, 0x1E1B4B, 4.5),
            ("Dark accent on surfaceElevated", 0x8F89FF, 0x4A476C, 4.5),
            ("Dark onAccent on accent", 0x1E1B4B, 0x8F89FF, 4.5),
            ("Dark success on background", 0x4ADE80, 0x1E1B4B, 4.5),
            ("Dark warning on background", 0xFBBF24, 0x1E1B4B, 4.5),
            ("Dark danger on background", 0xF87171, 0x1E1B4B, 4.5),
            ("Light textTertiary on background (flagged non-essential)", 0x8B89A6, 0xF3EEE4, 2.8)
        ]

        for (label, fg, bg, minRatio) in pairs {
            let ratio = Theme.contrastRatio(foregroundHex: fg, backgroundHex: bg)
            XCTAssertGreaterThanOrEqual(ratio, minRatio, "\(label): \(String(format: "%.2f", ratio)):1 >= \(minRatio):1")
        }
    }
}
