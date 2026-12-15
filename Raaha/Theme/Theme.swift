import SwiftUI
import UIKit

/// Single source of truth for Raaha's Warm Beige & Deep Indigo theme across Light, Dark, and High-Contrast modes.
/// All colors resolve dynamically from `Assets.xcassets` Color Sets with `Any`, `Dark`, and `High Contrast` slots.
/// Dark mode is the role-inverted counterpart of light mode (beige ↔ deep indigo), not a separate visual theme.
enum Theme {

    // MARK: - Core Semantic Tokens (SwiftUI Color)

    static let background = Color("background")
    static let backgroundSecondary = Color("backgroundSecondary")
    static let surface = Color("surface")
    static let surfaceElevated = Color("surfaceElevated")
    static let border = Color("border")

    static let accent = Color("AccentColor")
    static let accentSoft = Color("accentSoft")
    static let accentMuted = Color("accentMuted")
    static let onAccent = Color("onAccent")

    static let textPrimary = Color("textPrimary")
    static let textSecondary = Color("textSecondary")
    static let textTertiary = Color("textTertiary")
    static let shadowTint = Color("shadowTint")

    // MARK: - Status Semantics (Green / Amber / Red tuned for beige & deep indigo)

    static let success = Color("success")
    static let warning = Color("warning")
    static let danger = Color("danger")

    // MARK: - Transport Mode Tokens

    static func mode(_ mode: TransportMode) -> Color {
        Color(modeAssetName(for: mode))
    }

    // MARK: - UIKit UIColor Counterparts

    static let uiBackground = namedUIColor("background")
    static let uiBackgroundSecondary = namedUIColor("backgroundSecondary")
    static let uiSurface = namedUIColor("surface")
    static let uiSurfaceElevated = namedUIColor("surfaceElevated")
    static let uiBorder = namedUIColor("border")

    static let uiAccent = namedUIColor("AccentColor")
    static let uiAccentSoft = namedUIColor("accentSoft")
    static let uiAccentMuted = namedUIColor("accentMuted")
    static let uiOnAccent = namedUIColor("onAccent")

    static let uiTextPrimary = namedUIColor("textPrimary")
    static let uiTextSecondary = namedUIColor("textSecondary")
    static let uiTextTertiary = namedUIColor("textTertiary")
    static let uiShadowTint = namedUIColor("shadowTint")

    static let uiSuccess = namedUIColor("success")
    static let uiWarning = namedUIColor("warning")
    static let uiDanger = namedUIColor("danger")

    static func uiMode(_ mode: TransportMode) -> UIColor {
        namedUIColor(modeAssetName(for: mode))
    }

    private static func namedUIColor(_ name: String) -> UIColor {
        UIColor(named: name) ?? .clear
    }

    private static func modeAssetName(for mode: TransportMode) -> String {
        switch mode {
        case .walk: return "modeWalk"
        case .bike: return "modeBike"
        case .auto: return "modeAuto"
        case .bus: return "modeBus"
        case .cab, .car: return "modeCab"
        case .train: return "modeTrain"
        case .metro: return "modeMetro"
        }
    }

    // MARK: - Token Metadata & Contrast Helpers (Single Source of Truth for Hex Values & Auditing)

    struct TokenSpec: Identifiable {
        let id: String
        let name: String
        let role: String
        let lightHex: UInt32
        let darkHex: UInt32
        let lightAlpha: Double
        let darkAlpha: Double
        let isDerivedLight: Bool
        let isDerivedDark: Bool
        let pairedBackgroundLight: UInt32?
        let pairedBackgroundDark: UInt32?
        let color: Color

        init(
            name: String,
            role: String,
            lightHex: UInt32,
            darkHex: UInt32,
            lightAlpha: Double = 1.0,
            darkAlpha: Double = 1.0,
            isDerivedLight: Bool = false,
            isDerivedDark: Bool = false,
            pairedBackgroundLight: UInt32? = nil,
            pairedBackgroundDark: UInt32? = nil,
            color: Color
        ) {
            self.id = name
            self.name = name
            self.role = role
            self.lightHex = lightHex
            self.darkHex = darkHex
            self.lightAlpha = lightAlpha
            self.darkAlpha = darkAlpha
            self.isDerivedLight = isDerivedLight
            self.isDerivedDark = isDerivedDark
            self.pairedBackgroundLight = pairedBackgroundLight
            self.pairedBackgroundDark = pairedBackgroundDark
            self.color = color
        }

        var lightHexString: String {
            let base = String(format: "#%06X", lightHex)
            return lightAlpha < 1.0 ? "\(base) @ \(Int((lightAlpha * 100).rounded()))%" : base
        }

        var darkHexString: String {
            let base = String(format: "#%06X", darkHex)
            return darkAlpha < 1.0 ? "\(base) @ \(Int((darkAlpha * 100).rounded()))%" : base
        }

        var lightContrastRatio: Double? {
            guard let bg = pairedBackgroundLight else { return nil }
            return Theme.contrastRatio(foregroundHex: lightHex, backgroundHex: bg)
        }

        var darkContrastRatio: Double? {
            guard let bg = pairedBackgroundDark else { return nil }
            return Theme.contrastRatio(foregroundHex: darkHex, backgroundHex: bg)
        }
    }

    /// Dark values are the role-inverted counterparts of light (beige ↔ deep indigo),
    /// keeping the same visual hierarchy rather than an independently designed dark theme.
    static let allTokenSpecs: [TokenSpec] = [
        TokenSpec(name: "background", role: "Primary background", lightHex: 0xF3EEE4, darkHex: 0x1E1B4B, pairedBackgroundLight: 0x1E1B4B, pairedBackgroundDark: 0xF3EEE4, color: background),
        TokenSpec(name: "backgroundSecondary", role: "Secondary background", lightHex: 0xF9F6F0, darkHex: 0x322F5A, isDerivedDark: true, pairedBackgroundLight: 0x1E1B4B, pairedBackgroundDark: 0xF3EEE4, color: backgroundSecondary),
        TokenSpec(name: "surface", role: "Card surface", lightHex: 0xF9F6F0, darkHex: 0x3D3A62, isDerivedDark: true, pairedBackgroundLight: 0x1E1B4B, pairedBackgroundDark: 0xF3EEE4, color: surface),
        TokenSpec(name: "surfaceElevated", role: "Elevated / inputs", lightHex: 0xE5DCCB, darkHex: 0x4A476C, pairedBackgroundLight: 0x1E1B4B, pairedBackgroundDark: 0xF3EEE4, color: surfaceElevated),
        TokenSpec(name: "border", role: "Divider / border", lightHex: 0xEBE4D6, darkHex: 0x5B5879, isDerivedDark: true, color: border),
        TokenSpec(name: "accent", role: "Primary accent (Indigo)", lightHex: 0x4338CA, darkHex: 0x8F89FF, isDerivedDark: true, pairedBackgroundLight: 0xF3EEE4, pairedBackgroundDark: 0x1E1B4B, color: accent),
        TokenSpec(name: "accentSoft", role: "Soft indigo fill", lightHex: 0x4338CA, darkHex: 0x8F89FF, lightAlpha: 0.12, darkAlpha: 0.16, isDerivedDark: true, color: accentSoft),
        TokenSpec(name: "accentMuted", role: "Slate / muted indigo", lightHex: 0x6366A0, darkHex: 0x9FA2DC, isDerivedDark: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x4A476C, color: accentMuted),
        TokenSpec(name: "onAccent", role: "Text on accent", lightHex: 0xF9F6F0, darkHex: 0x1E1B4B, isDerivedLight: true, isDerivedDark: true, pairedBackgroundLight: 0x4338CA, pairedBackgroundDark: 0x8F89FF, color: onAccent),
        TokenSpec(name: "textPrimary", role: "Primary text", lightHex: 0x1E1B4B, darkHex: 0xF3EEE4, isDerivedDark: true, pairedBackgroundLight: 0xF3EEE4, pairedBackgroundDark: 0x1E1B4B, color: textPrimary),
        TokenSpec(name: "textSecondary", role: "Secondary text", lightHex: 0x5B5A7A, darkHex: 0xB9B7D6, isDerivedDark: true, pairedBackgroundLight: 0xF3EEE4, pairedBackgroundDark: 0x1E1B4B, color: textSecondary),
        TokenSpec(name: "textTertiary", role: "Tertiary text (non-essential)", lightHex: 0x8B89A6, darkHex: 0x9E9AA7, isDerivedDark: true, pairedBackgroundLight: 0xF3EEE4, pairedBackgroundDark: 0x1E1B4B, color: textTertiary),
        TokenSpec(name: "success", role: "Arrived / on time", lightHex: 0x166534, darkHex: 0x4ADE80, isDerivedLight: true, isDerivedDark: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: success),
        TokenSpec(name: "warning", role: "Delay / warning", lightHex: 0x92400E, darkHex: 0xFBBF24, isDerivedLight: true, isDerivedDark: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: warning),
        TokenSpec(name: "danger", role: "Error / missed", lightHex: 0xB91C1C, darkHex: 0xF87171, isDerivedLight: true, isDerivedDark: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: danger),
        TokenSpec(name: "modeWalk", role: "Mode: Walk", lightHex: 0x2D6A5B, darkHex: 0x4F8A7A, isDerivedLight: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.walk)),
        TokenSpec(name: "modeBike", role: "Mode: Bike", lightHex: 0x484B85, darkHex: 0x6366A0, isDerivedLight: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.bike)),
        TokenSpec(name: "modeAuto", role: "Mode: Auto", lightHex: 0x7D5E14, darkHex: 0xC4A35A, isDerivedLight: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.auto)),
        TokenSpec(name: "modeBus", role: "Mode: Bus", lightHex: 0x355980, darkHex: 0x5B7FA6, isDerivedLight: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.bus)),
        TokenSpec(name: "modeCab", role: "Mode: Cab", lightHex: 0x5B4B7A, darkHex: 0x7A6A9A, isDerivedLight: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.cab)),
        TokenSpec(name: "modeTrain", role: "Mode: Train", lightHex: 0x324673, darkHex: 0x4A5F8C, isDerivedLight: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.train)),
        TokenSpec(name: "modeMetro", role: "Mode: Metro", lightHex: 0x4338CA, darkHex: 0x8F89FF, isDerivedLight: true, isDerivedDark: true, pairedBackgroundLight: 0xF9F6F0, pairedBackgroundDark: 0x1E1B4B, color: mode(.metro))
    ]

    static func relativeLuminance(hex: UInt32) -> Double {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    static func contrastRatio(foregroundHex: UInt32, backgroundHex: UInt32) -> Double {
        let l1 = relativeLuminance(hex: foregroundHex)
        let l2 = relativeLuminance(hex: backgroundHex)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}

// MARK: - Typography (SF Pro via the system font, Dynamic Type text styles)

extension Font {
    static let raahaLargeTitle = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let raahaTitle = Font.system(.title, design: .rounded).weight(.bold)
    static let raahaTitle2 = Font.system(.title2, design: .rounded).weight(.bold)
    static let raahaTitle3 = Font.system(.title3, design: .rounded).weight(.semibold)
    static let raahaHeadline = Font.system(.headline).weight(.semibold)
    static let raahaBody = Font.system(.body)
    static let raahaSubheadline = Font.system(.subheadline)
    static let raahaSubheadlineMedium = Font.system(.subheadline).weight(.medium)
    static let raahaFootnote = Font.system(.footnote)
    static let raahaFootnoteSemibold = Font.system(.footnote).weight(.semibold)
    static let raahaCaption = Font.system(.caption)
    static let raahaCaption2 = Font.system(.caption2)
}

// MARK: - Gradients (Warm Beige & Soft Indigo Only)

extension LinearGradient {
    static let raahaScreen = LinearGradient(
        colors: [Theme.backgroundSecondary, Theme.background],
        startPoint: .top,
        endPoint: .bottom
    )

    static let raahaHero = LinearGradient(
        colors: [Theme.surface, Theme.backgroundSecondary],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let raahaBanner = LinearGradient(
        colors: [Theme.surfaceElevated, Theme.surface],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let raahaNavy = LinearGradient(
        colors: [Theme.surface, Theme.backgroundSecondary],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let raahaNavyGlow = LinearGradient(
        colors: [Theme.surfaceElevated, Theme.surface],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let glassRim = LinearGradient(
        colors: [Theme.border, Theme.border.opacity(0.5)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Surfaces

extension View {
    func navyCard(
        radius: CGFloat = 24,
        gradient: LinearGradient = .raahaNavy
    ) -> some View {
        modifier(RaahaSurfaceCardModifier(radius: radius, fill: Theme.surface, shadowOpacity: 0.08, shadowRadius: 14, shadowY: 6))
    }

    func lightCard(radius: CGFloat = 22) -> some View {
        modifier(RaahaSurfaceCardModifier(radius: radius, fill: Theme.surface, shadowOpacity: 0.07, shadowRadius: 12, shadowY: 5))
    }

    func glassCapsule() -> some View {
        modifier(RaahaGlassCapsuleModifier())
    }

    func raahaScreenBackground() -> some View {
        self.background(RaahaScreenBackground())
    }
}

private struct RaahaSurfaceCardModifier: ViewModifier {
    let radius: CGFloat
    let fill: Color
    let shadowOpacity: Double
    let shadowRadius: CGFloat
    let shadowY: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if reduceTransparency {
                    shape.fill(fill)
                } else {
                    shape
                        .fill(fill.opacity(0.90))
                        .background(.regularMaterial, in: shape)
                }
            }
            .overlay(shape.stroke(Theme.border, lineWidth: 1))
            .shadow(color: Theme.shadowTint.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: shadowY)
    }
}

private struct RaahaGlassCapsuleModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    Capsule().fill(Theme.surfaceElevated)
                } else {
                    Capsule()
                        .fill(Theme.surfaceElevated.opacity(0.88))
                        .background(.regularMaterial, in: Capsule())
                }
            }
            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
            .shadow(color: Theme.shadowTint.opacity(0.10), radius: 16, x: 0, y: 8)
    }
}

// MARK: - Beige & Indigo Ambient Screen Background

struct RaahaScreenBackground: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                LinearGradient.raahaScreen

                // Subtle top-right indigo depth wash
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.accentSoft,
                                Theme.accentSoft.opacity(0.35),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: w * 0.65
                        )
                    )
                    .frame(width: w, height: w)
                    .position(x: w * 0.88, y: h * 0.14)
                    .blur(radius: 65)

                // Soft lower-left elevated beige/indigo wash
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.surfaceElevated.opacity(0.55),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 20,
                            endRadius: w * 0.60
                        )
                    )
                    .frame(width: w * 0.95, height: w * 0.95)
                    .position(x: w * 0.16, y: h * 0.78)
                    .blur(radius: 70)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
