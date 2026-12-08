import SwiftUI

// MARK: - Glass Card Modifier

struct NavigationGlassCardModifier: ViewModifier {
    let radius: CGFloat
    var isEmphasized: Bool = false

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? Theme.surface : NavigationSheetTheme.cardSurface)
                    if isEmphasized {
                        shape.fill(
                            RadialGradient(
                                colors: [
                                    NavigationSheetTheme.accentTint.opacity(0.75),
                                    Color.clear
                                ],
                                center: .topTrailing,
                                startRadius: 0,
                                endRadius: 240
                            )
                        )
                    }
                }
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(NavigationSheetTheme.cardBorder, lineWidth: NavigationSheetTheme.Border.hairline)
            )
            .shadow(color: NavigationSheetTheme.cardShadow, radius: 10, x: 0, y: 4)
    }
}

extension View {
    /// Applies consistent rounded `.continuous` card chrome with hairline rim and soft ambient shadow.
    func navigationCard(radius: CGFloat = NavigationSheetTheme.Radius.card, emphasized: Bool = false) -> some View {
        modifier(NavigationGlassCardModifier(radius: radius, isEmphasized: emphasized))
    }
}

// MARK: - Pressable Button Style

struct NavigationPressableStyle: ButtonStyle {
    init() {}

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

// MARK: - Live Pulsing Dot

/// Pulsing status indicator dot that pauses cleanly when Reduce Motion is enabled.
struct LiveDot: View {
    let color: Color
    var size: CGFloat = 7

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    init(color: Color, size: CGFloat = 7) {
        self.color = color
        self.size = size
    }

    var body: some View {
        ZStack {
            if !reduceMotion {
                Circle()
                    .stroke(color.opacity(0.55), lineWidth: 1.2)
                    .scaleEffect(isPulsing ? 2.2 : 1.0)
                    .opacity(isPulsing ? 0 : 0.85)
            }
            Circle()
                .fill(color)
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Mode Chip

/// Compact pill identifying any transport mode by SF Symbol and canonical name.
struct ModeChip: View {
    let mode: TransportMode

    init(mode: TransportMode) {
        self.mode = mode
    }

    var body: some View {
        let modeColor = Theme.mode(mode)
        return HStack(spacing: NavigationSheetTheme.Spacing.xxs) {
            Image(systemName: mode.navSymbolName)
                .font(NavigationSheetTheme.Typography.micro)
            Text(mode.displayName)
                .font(NavigationSheetTheme.Typography.caption)
        }
        .foregroundStyle(modeColor)
        .padding(.horizontal, NavigationSheetTheme.Spacing.xs + 2)
        .padding(.vertical, NavigationSheetTheme.Spacing.xxs + 1)
        .background(
            Capsule()
                .fill(modeColor.opacity(0.14))
        )
        .overlay(
            Capsule()
                .strokeBorder(modeColor.opacity(0.28), lineWidth: NavigationSheetTheme.Border.hairline)
        )
    }
}

// MARK: - Status Chip

/// Lifecycle status pill with strictly semantic coloring (coral active/waiting, green arriving/done, red missed/delay).
struct StatusChip: View {
    enum Tone {
        case active
        case success
        case alert
        case neutral
    }

    let title: String
    let tone: Tone
    var showsLiveDot: Bool = false

    init(title: String, tone: Tone, showsLiveDot: Bool = false) {
        self.title = title
        self.tone = tone
        self.showsLiveDot = showsLiveDot
    }

    init(state: LegLifecycleState, isRerouting: Bool = false) {
        if isRerouting {
            self.title = String(localized: "Rerouting")
            self.tone = .alert
            self.showsLiveDot = true
        } else {
            self.title = state.chipTitle
            switch state {
            case .active, .boarding:
                self.tone = .active
                self.showsLiveDot = true
            case .waiting, .upcoming:
                self.tone = .neutral
                self.showsLiveDot = false
            case .arriving, .completed:
                self.tone = .success
                self.showsLiveDot = state == .arriving
            case .missed:
                self.tone = .alert
                self.showsLiveDot = false
            }
        }
    }

    private var foreground: Color {
        switch tone {
        case .active: return NavigationSheetTheme.textOnTint
        case .success: return NavigationSheetTheme.semanticSuccess
        case .alert: return NavigationSheetTheme.semanticAlert
        case .neutral: return NavigationSheetTheme.textSecondary
        }
    }

    private var background: Color {
        switch tone {
        case .active: return NavigationSheetTheme.accentTint
        case .success: return NavigationSheetTheme.semanticSuccessTint
        case .alert: return NavigationSheetTheme.semanticAlertTint
        case .neutral: return NavigationSheetTheme.neutralSurface
        }
    }

    private var dotColor: Color {
        switch tone {
        case .active: return NavigationSheetTheme.accent
        case .success: return NavigationSheetTheme.semanticSuccess
        case .alert: return NavigationSheetTheme.semanticAlert
        case .neutral: return NavigationSheetTheme.textSecondary
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            if showsLiveDot {
                LiveDot(color: dotColor)
            }
            Text(title)
                .font(NavigationSheetTheme.Typography.caption)
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, NavigationSheetTheme.Spacing.sm)
        .padding(.vertical, NavigationSheetTheme.Spacing.xxs + 2)
        .background(Capsule().fill(background))
        .overlay(
            Capsule()
                .strokeBorder(foreground.opacity(0.18), lineWidth: NavigationSheetTheme.Border.hairline)
        )
    }
}

// MARK: - Time Chip

/// Monospaced duration or ETA pill for consistent numeric alignment.
struct SheetTimeChip: View {
    let text: String
    var systemImage: String? = "clock.fill"
    var tone: StatusChip.Tone = .neutral

    init(text: String, systemImage: String? = "clock.fill", tone: StatusChip.Tone = .neutral) {
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
    }

    private var foreground: Color {
        switch tone {
        case .active: return NavigationSheetTheme.textOnTint
        case .success: return NavigationSheetTheme.semanticSuccess
        case .alert: return NavigationSheetTheme.semanticAlert
        case .neutral: return NavigationSheetTheme.textPrimary
        }
    }

    private var background: Color {
        switch tone {
        case .active: return NavigationSheetTheme.accentTint
        case .success: return NavigationSheetTheme.semanticSuccessTint
        case .alert: return NavigationSheetTheme.semanticAlertTint
        case .neutral: return NavigationSheetTheme.neutralSurface
        }
    }

    var body: some View {
        HStack(spacing: NavigationSheetTheme.Spacing.xxs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(NavigationSheetTheme.Typography.micro)
            }
            Text(text)
                .font(NavigationSheetTheme.Typography.caption)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, NavigationSheetTheme.Spacing.sm - 2)
        .padding(.vertical, NavigationSheetTheme.Spacing.xxs + 2)
        .background(Capsule().fill(background))
        .overlay(
            Capsule()
                .strokeBorder(NavigationSheetTheme.divider, lineWidth: NavigationSheetTheme.Border.hairline)
        )
    }
}

// MARK: - Fixed-Aspect Vehicle Artwork Slot

/// Renders any `TransportMode.vehicleImage` inside a fixed-aspect container with a coral/charcoal radial glow
/// and soft ground shadow so square (1:1) and landscape train (3:2) renders swap without layout jumps.
struct VehicleArtworkSlot: View {
    let mode: TransportMode
    var size: CGSize
    var stageCornerRadius: CGFloat = NavigationSheetTheme.Radius.subcard
    var showsStageBackground: Bool = true
    var matchNamespace: Namespace.ID? = nil
    var matchId: String? = nil

    init(
        mode: TransportMode,
        size: CGSize,
        stageCornerRadius: CGFloat = NavigationSheetTheme.Radius.subcard,
        showsStageBackground: Bool = true,
        matchNamespace: Namespace.ID? = nil,
        matchId: String? = nil
    ) {
        self.mode = mode
        self.size = size
        self.stageCornerRadius = stageCornerRadius
        self.showsStageBackground = showsStageBackground
        self.matchNamespace = matchNamespace
        self.matchId = matchId
    }

    var body: some View {
        ZStack {
            if showsStageBackground {
                RoundedRectangle(cornerRadius: stageCornerRadius, style: .continuous)
                    .fill(NavigationSheetTheme.artworkRadialGlow)
                    .overlay(
                        RoundedRectangle(cornerRadius: stageCornerRadius, style: .continuous)
                            .strokeBorder(NavigationSheetTheme.divider, lineWidth: NavigationSheetTheme.Border.hairline)
                    )
            }

            // Ground shadow anchors the vehicle render cleanly on beige and indigo stages.
            Ellipse()
                .fill(NavigationSheetTheme.groundShadow)
                .frame(width: size.width * 0.72, height: max(size.height * 0.14, 6))
                .blur(radius: size.width * 0.05)
                .offset(y: size.height * 0.34)
                .accessibilityHidden(true)

            if let image = mode.vehicleImage {
                artwork(image)
            } else {
                Image(systemName: mode.navSymbolName)
                    .resizable()
                    .scaledToFit()
                    .padding(size.height * 0.24)
                    .foregroundStyle(Theme.mode(mode))
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func artwork(_ image: Image) -> some View {
        let base = image
            .resizable()
            .scaledToFit()
            .padding(mode.isLandscapeArtwork ? size.height * 0.04 : size.height * 0.06)

        if let matchNamespace, let matchId {
            base.matchedGeometryEffect(id: matchId, in: matchNamespace)
        } else {
            base
        }
    }
}

#Preview("Navigation Primitives") {
    VStack(spacing: 16) {
        HStack {
            StatusChip(state: .active)
            StatusChip(state: .arriving)
            StatusChip(state: .missed)
            StatusChip(state: .waiting)
        }
        HStack {
            ModeChip(mode: .train)
            ModeChip(mode: .walk)
            SheetTimeChip(text: "40 min")
            SheetTimeChip(text: "+6 min", systemImage: "exclamationmark.triangle.fill", tone: .alert)
        }
        HStack(spacing: 12) {
            ForEach([TransportMode.auto, .bike, .bus, .cab, .metro, .train], id: \.self) { mode in
                VehicleArtworkSlot(mode: mode, size: CGSize(width: 56, height: 48), stageCornerRadius: 12)
            }
        }
    }
    .padding()
    .background(NavigationSheetTheme.sheetBottomSurface)
}
