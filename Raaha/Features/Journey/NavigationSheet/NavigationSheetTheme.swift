import SwiftUI

/// Layout metrics and typography for the multimodal navigation bottom sheet.
/// All colors resolve directly from the centralized `Theme` source of truth (zero hex values).
enum NavigationSheetTheme {

    // MARK: - Spacing & Radii

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 20
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let sheetTop: CGFloat = 28
        static let card: CGFloat = 24
        static let subcard: CGFloat = 18
        static let badge: CGFloat = 14
        static let pill: CGFloat = 999
    }

    enum Border {
        static let hairline: CGFloat = 1
    }

    // MARK: - Surface Palette (Forwarded to Theme)

    static let cardSurface = Theme.surface
    static let sheetTopSurface = Theme.surface
    static let sheetBottomSurface = Theme.background
    static let neutralSurface = Theme.surfaceElevated

    /// Neutral beige/soft-indigo radial stage behind untinted vehicle artwork.
    static let artworkStageStart = Theme.backgroundSecondary
    static let artworkStageEnd = Theme.accentSoft
    static let groundShadow = Theme.shadowTint.opacity(0.24)

    // MARK: - Indigo Accent & Semantic Variants

    static let accent = Theme.accent
    static let accentTint = Theme.accentSoft
    static let accentTintStrong = Theme.border
    static let textOnTint = Theme.accent
    static let onAccent = Theme.onAccent

    // MARK: - Typography Palette

    static let textPrimary = Theme.textPrimary
    static let textSecondary = Theme.textSecondary
    static let textTertiary = Theme.textTertiary

    // MARK: - Hairlines & Shadows

    static let cardBorder = Theme.border
    static let cardOuterStroke = Theme.border
    static let divider = Theme.border
    static let cardShadow = Theme.shadowTint.opacity(0.08)
    static let sheetShadow = Theme.shadowTint.opacity(0.16)

    // MARK: - Status Semantics (Green / Red)

    static let semanticSuccess = Theme.success
    static let semanticSuccessTint = Theme.success.opacity(0.14)
    static let semanticAlert = Theme.danger
    static let semanticAlertTint = Theme.danger.opacity(0.14)

    // MARK: - Typography (SF Pro + Dynamic Type)

    enum Typography {
        static let heroMode = Font.system(.title, design: .default).weight(.bold)
        static let cardTitle = Font.system(.title3, design: .default).weight(.bold)
        static let sectionTitle = Font.system(.headline, design: .default).weight(.semibold)
        static let subtitle = Font.system(.subheadline, design: .default).weight(.medium)
        static let body = Font.system(.body, design: .default)
        static let footnote = Font.system(.footnote, design: .default).weight(.medium)
        static let caption = Font.system(.caption, design: .default).weight(.semibold)
        static let micro = Font.system(.caption2, design: .default).weight(.semibold)
    }

    // MARK: - Gradients

    static var sheetBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [sheetTopSurface, sheetBottomSurface],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static var topWarmTintGradient: LinearGradient {
        LinearGradient(
            colors: [accentTint.opacity(0.55), Color.clear],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static var artworkRadialGlow: RadialGradient {
        RadialGradient(
            colors: [artworkStageEnd, artworkStageStart, Color.clear],
            center: .center,
            startRadius: 6,
            endRadius: 96
        )
    }
}
