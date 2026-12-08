import SwiftUI

struct IconPin: View {
    var size: CGFloat = 16

    var body: some View {
        Image("icon_pin")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

// MARK: - Buttons

struct PillButtonStyle: ButtonStyle {
    enum Kind { case light, dark, accent }
    var kind: Kind = .light

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.raahaHeadline)
            .foregroundStyle(textColor)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(surface)
            .overlay(
                Capsule()
                    .stroke(strokeColor, lineWidth: 1)
            )
            .clipShape(Capsule())
            .shadow(color: shadowColor, radius: 12, x: 0, y: 6)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }

    private var textColor: Color {
        switch kind {
        case .light, .accent: return Theme.onAccent
        case .dark: return Theme.textPrimary
        }
    }

    private var strokeColor: Color {
        switch kind {
        case .light, .accent: return Theme.onAccent.opacity(0.12)
        case .dark: return Theme.border
        }
    }

    private var shadowColor: Color {
        switch kind {
        case .light, .accent: return Theme.accent.opacity(0.28)
        case .dark: return Theme.shadowTint.opacity(0.12)
        }
    }

    @ViewBuilder
    private var surface: some View {
        switch kind {
        case .light, .accent:
            Theme.accentGradient
        case .dark:
            Capsule()
                .fill(Theme.surfaceElevated.opacity(0.88))
                .background(.regularMaterial, in: Capsule())
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pillLight: PillButtonStyle { PillButtonStyle(kind: .light) }
    static var pillDark: PillButtonStyle { PillButtonStyle(kind: .dark) }
    static var pillAccent: PillButtonStyle { PillButtonStyle(kind: .accent) }
}

/// Tactile spring button style for cards and list items.
struct TactileButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.98
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

/// Label for dark pills that carry a trailing chevron ("Save Trip ›").
struct ChevronLabel: View {
    let title: String

    var body: some View {
        ZStack(alignment: .trailing) {
            Text(title).frame(maxWidth: .infinity)
            Image(systemName: "chevron.right")
                .font(.raahaFootnoteSemibold)
                .padding(.trailing, 22)
        }
    }
}

// MARK: - Small building blocks

/// A circular badge with a dedicated transport glyph and mode-tinted circular background.
struct ModeBadge: View {
    let mode: TransportMode
    var size: CGFloat = 40
    var fill: Color? = nil
    var tint: Color? = nil

    var body: some View {
        let badgeTint = tint ?? mode.color
        let badgeFill = fill ?? mode.tintedBackground

        ZStack {
            Circle()
                .fill(badgeFill)
                .background(.regularMaterial, in: Circle())
                .overlay(
                    Circle()
                        .stroke(tint != nil ? Theme.border : mode.strokeColor, lineWidth: 1)
                )
                .shadow(color: (tint != nil ? Theme.shadowTint : mode.color).opacity(0.14), radius: 6, x: 0, y: 3)

            ModeGlyph(mode: mode)
                .foregroundStyle(badgeTint)
                .frame(width: size * 0.5, height: size * 0.5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Resizable, template-tinted glyph for a transport mode.
/// Train, Metro, Bike and Auto always render their bundled artwork; SF Symbols are only for the rest.
struct ModeGlyph: View {
    let mode: TransportMode

    var body: some View {
        if let asset = mode.customAssetName {
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: mode.symbolName)
                .resizable()
                .scaledToFit()
        }
    }
}

struct TimeChip: View {
    let text: String
    var fill: Color = Theme.surfaceElevated.opacity(0.88)
    var tint: Color = Theme.textPrimary

    var body: some View {
        Text(text)
            .font(.raahaFootnoteSemibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(fill)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Theme.border, lineWidth: 0.8)
                    )
            )
            .shadow(color: Theme.shadowTint.opacity(0.08), radius: 4, x: 0, y: 2)
    }
}

struct SectionHeader: View {
    let title: String
    var action: String? = "See all"
    var showsChevron = false
    var onAction: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.raahaHeadline)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if let action {
                Button {
                    onAction?()
                } label: {
                    HStack(spacing: 2) {
                        Text(action)
                        if showsChevron { Image(systemName: "chevron.right").font(.raahaCaption2) }
                    }
                    .font(.raahaSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .disabled(onAction == nil)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Image that fills a fixed-height slot without disturbing layout.
struct FillImage: View {
    let name: String
    var height: CGFloat? = nil

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay {
                Image(name)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

struct RouteBadge: View {
    let kind: RouteKind

    var body: some View {
        HStack(spacing: 5) {
            Group {
                switch kind {
                case .fastest:     Image(systemName: "bolt.fill")
                case .cheapest:    Image(systemName: "indianrupeesign")
                case .comfortable: Image(systemName: "sparkles")
                }
            }
            .font(.system(size: 11, weight: .bold))
            .frame(width: 12, height: 12)
            .foregroundStyle(badgeIconTint(for: kind))

            Text(kind.title)
                .font(.raahaFootnoteSemibold)
                .foregroundStyle(kind.badgeText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(kind.badgeFill)
                .overlay(Capsule().stroke(Theme.border, lineWidth: 0.8))
        )
    }

    private func badgeIconTint(for kind: RouteKind) -> Color {
        switch kind {
        case .fastest:     return Theme.accent
        case .cheapest:    return Theme.success
        case .comfortable: return Theme.accentMuted
        }
    }
}

struct LightingTag: View {
    let lighting: Lighting

    var body: some View {
        let lit = lighting == .wellLit
        HStack(spacing: 4) {
            Image(systemName: lit ? "lightbulb.fill" : "lightbulb.slash")
            Text(lit ? "Well lit" : "Not well lit")
        }
        .font(.raahaCaption2)
        .foregroundStyle(lit ? Theme.success : Theme.danger)
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill((lit ? Theme.success : Theme.danger).opacity(0.15))
                .overlay(Capsule().stroke((lit ? Theme.success : Theme.danger).opacity(0.35), lineWidth: 0.8))
        )
    }
}

struct DashedVLine: View {
    var color: Color = Theme.textSecondary.opacity(0.45)
    var lineWidth: CGFloat = 1.5
    var dash: [CGFloat] = [3, 3]
    var lineCap: CGLineCap = .butt

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: proxy.size.width / 2, y: 0))
                path.addLine(to: CGPoint(x: proxy.size.width / 2, y: proxy.size.height))
            }
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: lineCap, dash: dash))
        }
        .frame(width: max(2, lineWidth + 1))
    }
}

struct HairlineDivider: View {
    var color: Color = Theme.border

    var body: some View {
        Rectangle().fill(color).frame(height: 1)
    }
}

// MARK: - Slide to Start Live Journey Slider Button

struct SlideToStartJourneyButton: View {
    var title: String = "Start Live Journey"
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var dragOffset: CGFloat = 0
    @State private var isDragging: Bool = false
    @State private var hasTriggered: Bool = false

    private let height: CGFloat = 62
    private let knobSize: CGFloat = 52
    private let padding: CGFloat = 5

    var body: some View {
        GeometryReader { proxy in
            let trackWidth = proxy.size.width
            let maxDrag = max(0, trackWidth - knobSize - (padding * 2))
            let progress = maxDrag > 0 ? (dragOffset / maxDrag) : 0
            let textOpacity = max(0.0, 1.0 - Double(progress) * 1.6)

            ZStack(alignment: .leading) {
                // 1. Frosted Glass Capsule Track
                Capsule()
                    .fill(.regularMaterial)
                    .overlay(
                        Capsule()
                            .fill(Theme.surface.opacity(colorScheme == .dark ? 0.84 : 0.88))
                    )
                    .overlay(alignment: .leading) {
                        Circle()
                            .fill(Theme.accentSoft)
                            .frame(width: 96, height: 96)
                            .offset(x: -10)
                            .blur(radius: 22)
                            .allowsHitTesting(false)
                    }
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(Theme.border, lineWidth: 1.1)
                    )
                    .shadow(
                        color: Theme.shadowTint.opacity(colorScheme == .dark ? 0.36 : 0.09),
                        radius: 18,
                        x: 0,
                        y: 8
                    )
                    .shadow(
                        color: Theme.shadowTint.opacity(colorScheme == .dark ? 0.16 : 0.04),
                        radius: 4,
                        x: 0,
                        y: 2
                    )

                // 2. Active fill highlight behind the knob as it slides
                Capsule()
                    .fill(Theme.accentSoft)
                    .frame(width: max(knobSize + padding * 2, dragOffset + knobSize + padding * 2))
                    .opacity(dragOffset > 2 ? 1 : 0)

                // 3. Center Label & Trailing Chevrons
                ZStack {
                    Text(title)
                        .font(.system(size: 16.5, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, knobSize + padding + 14)

                    HStack {
                        Spacer()
                        // Three progressive trailing chevrons (>>>)
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(trailingChevronColor(step: 0))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(trailingChevronColor(step: 1))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(trailingChevronColor(step: 2))
                        }
                        .padding(.trailing, 20)
                    }
                }
                .opacity(textOpacity)

                // 4. Draggable Circular Knob with Chevron
                ZStack {
                    Circle()
                        .fill(
                            progress > 0.85
                                ? LinearGradient(
                                    colors: [Theme.success, Theme.success],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : Theme.accentGradient
                        )
                        .frame(width: knobSize, height: knobSize)
                        .overlay(
                            Circle()
                                .strokeBorder(Theme.border, lineWidth: 1)
                        )
                        .shadow(color: Theme.accent.opacity(colorScheme == .dark ? 0.40 : 0.28), radius: 10, x: 0, y: 4)

                    Image(systemName: progress > 0.85 ? "checkmark" : "chevron.right")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .contentTransition(.symbolEffect(.replace))
                }
                .offset(x: padding + dragOffset)
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            guard !hasTriggered else { return }
                            isDragging = true
                            dragOffset = min(max(0, value.translation.width), maxDrag)
                        }
                        .onEnded { _ in
                            guard !hasTriggered else { return }
                            isDragging = false
                            if dragOffset >= maxDrag * 0.70 {
                                triggerComplete(maxDrag: maxDrag)
                            } else {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                                    dragOffset = 0
                                }
                            }
                        }
                )
            }
            .frame(height: height)
            .contentShape(Capsule())
            .onTapGesture {
                guard !hasTriggered, !isDragging else { return }
                triggerComplete(maxDrag: maxDrag)
            }
        }
        .frame(height: height)
        .sensoryFeedback(.success, trigger: hasTriggered) { _, newValue in newValue == true }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityHint("Tap or slide right to start live journey")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            action()
        }
    }

    private func triggerComplete(maxDrag: CGFloat) {
        hasTriggered = true
        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
            dragOffset = maxDrag
        }
        action()

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            hasTriggered = false
            withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
                dragOffset = 0
            }
        }
    }

    private func trailingChevronColor(step: Int) -> Color {
        switch step {
        case 0: return Theme.textTertiary
        case 1: return Theme.textSecondary
        default: return Theme.accent
        }
    }
}
