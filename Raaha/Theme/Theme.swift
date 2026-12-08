import SwiftUI

// MARK: - Indigo & Sunset Semantic Tokens

enum Theme {
    static let background = Color("background")
    static let surface = Color("surface")
    static let surfaceElevated = Color("surfaceElevated")
    static let textPrimary = Color("textPrimary")
    static let textSecondary = Color("textSecondary")
    static let divider = Color("divider")
    static let accentStart = Color("accentStart")
    static let accentEnd = Color("accentEnd")
    static let onAccent = Color("onAccent")
    static let iconTint = Color("iconTint")
    static let statusOnTime = Color("statusOnTime")
    static let statusDelay = Color("statusDelay")
    static let statusError = Color("statusError")

    static let accentGradient = LinearGradient(
        colors: [accentStart, accentEnd],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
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

// MARK: - Gradients

extension LinearGradient {
    static let raahaScreen = LinearGradient(
        colors: [
            Theme.background,
            Theme.surfaceElevated.opacity(0.65),
            Theme.background
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    static let raahaHero = LinearGradient(
        colors: [
            Theme.surfaceElevated,
            Theme.surface
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let raahaBanner = LinearGradient(
        colors: [Theme.surfaceElevated, Theme.surface],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let raahaNavy = LinearGradient(
        colors: [Theme.surface, Theme.surfaceElevated.opacity(0.75)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let raahaNavyGlow = LinearGradient(
        colors: [Theme.surfaceElevated.opacity(0.85), Theme.surface],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let raahaPill = Theme.accentGradient

    static let glassRim = LinearGradient(
        colors: [
            Theme.divider,
            Theme.divider.opacity(0.45)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Surfaces

extension View {
    /// Elevated glass card surface adapted for light and dark Indigo & Sunset modes.
    func navyCard(
        radius: CGFloat = 24,
        gradient: LinearGradient = .raahaNavy
    ) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface.opacity(0.82))
                    .background(
                        .regularMaterial,
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.divider, lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(0.10), radius: 14, x: 0, y: 6)
    }

    /// Lighter frosted card surface.
    func lightCard(radius: CGFloat = 22) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface.opacity(0.88))
                    .background(
                        .regularMaterial,
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.divider, lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 5)
    }

    /// Floating glass capsule for tab bars and pill controls.
    @ViewBuilder
    func glassCapsule() -> some View {
        self
            .background(
                Capsule()
                    .fill(Theme.surfaceElevated.opacity(0.86))
                    .background(.regularMaterial, in: Capsule())
            )
            .overlay(
                Capsule()
                    .stroke(Theme.divider, lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(0.12), radius: 16, x: 0, y: 8)
    }

    /// Screen background with subtle Indigo & Sunset ambient depth.
    func raahaScreenBackground() -> some View {
        self.background(RaahaScreenBackground())
    }
}

// MARK: - Indigo & Sunset Screen Background

struct RaahaScreenBackground: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                Theme.background

                // Subtle top-right sunset glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.accentEnd.opacity(0.14),
                                Theme.accentStart.opacity(0.06),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: w * 0.65
                        )
                    )
                    .frame(width: w * 1.0, height: w * 1.0)
                    .position(x: w * 0.88, y: h * 0.14)
                    .blur(radius: 65)

                // Soft lower-left elevated indigo glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.surfaceElevated.opacity(0.65),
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
