import SwiftUI

struct LiveJourneyView: View {
    let kind: RouteKind
    let step: Int
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @AppStorage("useNewNavigationSheet") private var useNewNavigationSheet = true

    private var screens: [LiveScreen] { MockData.route(kind).liveScreens }
    private var content: LiveContent {
        let index = min(max(step, 0), screens.count - 1)
        return MockData.live(screens[index], kind: kind)
    }
    private var isLastStep: Bool { step >= screens.count - 1 }

    var body: some View {
        if useNewNavigationSheet {
            let option = MockData.route(kind)
            let legs = JourneyLegAdapter.legs(
                from: option,
                origin: router.journeyFrom,
                destination: router.journeyTo
            )
            let startIndex = JourneyLegAdapter.initialLegIndex(for: step, in: option, legs: legs)
            NavigationSheetView(
                viewModel: NavigationSheetViewModel(legs: legs, currentIndex: startIndex),
                onBack: {
                    JourneyLiveActivityController.shared.cancel()
                    dismiss()
                },
                onOpenMissedTrain: { router.push(.missedTrain) },
                onCompleteJourney: {
                    JourneyLiveActivityController.shared.finishArrived()
                    router.push(.arrived)
                }
            )
        } else {
            legacyBody
        }
    }

    private var legacyBody: some View {
        ZStack {
            JourneyMapView()

            BottomPanel(fitsContent: true) {
                VStack(spacing: 14) {
                    CurrentlyOnCard(content: content) { router.push(.missedTrain) }
                        .bottomPanelPeek()
                    timeline
                        .bottomPanelCollapsible(order: 0)
                    if content.showsMissedAlert {
                        MissedAlertBanner { router.push(.missedTrain) }
                            .bottomPanelCollapsible(order: 1)
                    }
                    Group {
                        if isLastStep, let arrival = content.arrival {
                            LegacyArrivalCard(time: arrival) { router.push(.arrived) }
                        } else {
                            LegacyNextTransferCard(next: content.next) {
                                router.push(isLastStep ? .arrived : .live(kind, step + 1))
                            }
                        }
                    }
                    .bottomPanelCollapsible(order: 2)
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }
        }
        .pushedChrome {
            if content.mode == .walk, let direction = content.direction {
                WalkDirectionBanner(direction: direction)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.success)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.success.opacity(0.14)))
                        .overlay(Circle().strokeBorder(Theme.success.opacity(0.35), lineWidth: 1))
                    Text("Live Chennai Journey")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                }
                .padding(.leading, 5)
                .padding(.trailing, 14)
                .padding(.vertical, 5)
                .premiumGlass(radius: 18)
            }
        }
        #if DEBUG
        .overlay(alignment: .topTrailing) {
            Button {
                useNewNavigationSheet = true
            } label: {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.surface.opacity(0.9)))
                    .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
            .padding(.top, 4)
            .accessibilityLabel("Switch to New Navigation Sheet")
        }
        #endif
    }

    @ViewBuilder
    private var timeline: some View {
        switch content.timeline {
        case .walk(let info):
            WalkTimelineCard(info: info)
        case .stops(let stops):
            LegacyStopsTimelineCard(stops: stops, mode: content.mode)
        case .pickupDrop(let info):
            PickupDropCard(info: info, tint: content.mode.color)
        case .rideStops(let info):
            RideStopsTimelineCard(info: info, mode: content.mode)
        }
    }
}

// MARK: - Glass Surfaces

/// Layered frosted glass: material blur, white body, optional mode-tinted glow,
/// top specular sheen, dual rim and a soft two-layer shadow (contact + ambient).
private struct PremiumGlass: ViewModifier {
    var radius: CGFloat
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content
            .background {
                ZStack {
                    shape.fill(.regularMaterial)
                    shape.fill(Theme.surface.opacity(0.82))
                    if let tint {
                        shape.fill(
                            RadialGradient(
                                colors: [tint.opacity(0.14), tint.opacity(0)],
                                center: .topTrailing,
                                startRadius: 0,
                                endRadius: 280
                            )
                        )
                    }
                }
                .shadow(color: Theme.shadowTint.opacity(0.06), radius: 1.5, x: 0, y: 1)
                .shadow(color: Theme.shadowTint.opacity(0.12), radius: 16, x: 0, y: 8)
            }
            .overlay {
                shape.strokeBorder(Theme.border, lineWidth: 1)
            }
    }
}

private struct GlassPill: ViewModifier {
    var tint: Color?

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.regularMaterial)
                    Capsule().fill(Theme.surfaceElevated.opacity(tint == nil ? 0.88 : 0.72))
                    if let tint {
                        Capsule().fill(tint.opacity(0.14))
                    }
                }
                .shadow(color: Theme.shadowTint.opacity(0.10), radius: 6, x: 0, y: 3)
            }
            .overlay(
                Capsule().strokeBorder(tint?.opacity(0.30) ?? Theme.border, lineWidth: 0.8)
            )
    }
}

private extension View {
    func premiumGlass(radius: CGFloat = 24, tint: Color? = nil) -> some View {
        modifier(PremiumGlass(radius: radius, tint: tint))
    }

    func glassPill(tint: Color? = nil) -> some View {
        modifier(GlassPill(tint: tint))
    }

    /// Soft tinted highlight for the timeline row the rider is currently on.
    func activeRowBackground(tint: Color = Theme.success) -> some View {
        background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.14), tint.opacity(0.04)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(tint.opacity(0.22), lineWidth: 0.8)
                )
        }
    }
}

/// Edge-to-clear colour wash shared by the illustrated cards.
private struct CardWash {
    let edge: Color
    let mid: Color

    static let sky = CardWash(edge: Theme.surfaceElevated.opacity(0.60), mid: Theme.surfaceElevated.opacity(0.22))
    static let natureGreen = CardWash(edge: Theme.success.opacity(0.22), mid: Theme.success.opacity(0.07))
    static let autoYellow = CardWash(edge: Theme.mode(.auto).opacity(0.26), mid: Theme.mode(.auto).opacity(0.08))
    static let autoYellowSoft = CardWash(edge: Theme.mode(.auto).opacity(0.20), mid: Theme.mode(.auto).opacity(0.06))
    static let busBlue = CardWash(edge: TransportMode.bus.color.opacity(0.26), mid: TransportMode.bus.color.opacity(0.08))
    static let metroTeal = CardWash(edge: TransportMode.metro.color.opacity(0.26), mid: TransportMode.metro.color.opacity(0.08))
    static let cabLavender = CardWash(edge: Theme.surfaceElevated.opacity(0.60), mid: Theme.surfaceElevated.opacity(0.20))

    func gradient(from start: UnitPoint, to end: UnitPoint) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: edge, location: 0),
                .init(color: mid, location: 0.45),
                .init(color: mid.opacity(0), location: 1)
            ],
            startPoint: start,
            endPoint: end
        )
    }
}

private struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - Shared Pieces

private struct LiveStatusPill: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.6), lineWidth: 1)
                    .scaleEffect(isPulsing ? 2.4 : 1)
                    .opacity(isPulsing ? 0 : 0.9)
                Circle()
                    .fill(color)
                    .shadow(color: color.opacity(0.6), radius: 3)
            }
            .frame(width: 7, height: 7)

            Text("Currently On")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .glassPill(tint: color)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }
}

private struct GlassChip: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color = Theme.accentMuted

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
            }
            Text(text)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassPill()
    }
}

private struct VerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

// MARK: - Walk Direction Banner

private struct WalkDirectionBanner: View {
    let direction: WalkDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isNudging = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: direction.turn.symbolName)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(Theme.background)
                .offset(y: isNudging ? -2 : 1)
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.success)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 0.8)
                )
                .shadow(color: Theme.success.opacity(0.35), radius: 6, x: 0, y: 3)

            Text("\(direction.turn.phrase) \(Text(direction.distance).foregroundStyle(Theme.success).fontWeight(.heavy))")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.leading, 5)
        .padding(.trailing, 16)
        .padding(.vertical, 5)
        .premiumGlass(radius: 16, tint: Theme.success)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(direction.turn.phrase) \(direction.distance)")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isNudging = true
            }
        }
    }
}

// MARK: - Cards

private struct CurrentlyOnCard: View {
    let content: LiveContent
    var onMissedTrain: () -> Void = {}

    private static let walkFraction: CGFloat = 0.35
    private static let illustrationInset: CGFloat = 122
    private static let rideIllustrationInset: CGFloat = 122

    private static let autoFraction: CGFloat = 0.35

    private var rideTint: Color { content.mode.color }

    private var rideIllustration: (name: String, size: CGSize, offsetX: CGFloat) {
        switch content.mode {
        case .train: return ("local_train_illustration", CGSize(width: 160, height: 112), -26)
        case .metro: return ("train_illustration", CGSize(width: 176, height: 112), -40)
        case .auto: return ("auto_illustration", CGSize(width: 184, height: 132), -40)
        case .bus: return ("bus_illustration", CGSize(width: 188, height: 124), -34)
        case .cab: return ("cab_illustration", CGSize(width: 210, height: 108), -24)
        default: return ("train_illustration", CGSize(width: 160, height: 112), -26)
        }
    }

    private var rideWash: CardWash {
        switch content.mode {
        case .auto: return .autoYellowSoft
        case .bus: return .busBlue
        case .metro: return .metroTeal
        case .cab: return .cabLavender
        default: return .sky
        }
    }

    var body: some View {
        if content.mode == .walk {
            walkCard
        } else if let ride = content.ride {
            rideCard(ride)
        } else {
            standardCard
        }
    }

    // MARK: Ride Card — illustrated vehicle with stop-by-stop progress
    private func rideCard(_ ride: RideProgress) -> some View {
        VStack(spacing: 0) {
            rideHeader(ride)
            if content.mode == .train {
                MissedTrainBanner(action: onMissedTrain)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
        .background(rideWash.gradient(from: .leading, to: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .premiumGlass()
    }

    @ViewBuilder
    private var rideTitle: some View {
        let marker = "(Blue Line)"
        let titleFont = Font.system(size: 24, weight: .bold, design: .rounded)
        if let range = content.title.range(of: marker) {
            let name = String(content.title[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            HStack(spacing: 5) {
                Text(name)
                    .foregroundStyle(Theme.textPrimary)
                Text(marker)
                    .foregroundStyle(Theme.accentMuted)
            }
            .font(titleFont)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            Text(content.title)
                .font(titleFont)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func rideHeader(_ ride: RideProgress) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                LiveStatusPill(color: rideTint)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    ForEach(content.chips, id: \.self) { chip in
                        GlassChip(text: chip, systemImage: chip.contains("₹") ? nil : "clock.fill")
                    }
                }
            }

            rideTitle
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(ride.lines, id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .padding(.top, 3)

            Group {
                if content.mode == .auto || content.mode == .cab {
                    RoadTrail(mode: content.mode, tint: rideTint, progress: Self.autoFraction, remaining: ride.remaining ?? "300 m")
                } else {
                    RideStopsTrack(
                        mode: content.mode,
                        tint: rideTint,
                        style: content.mode == .train || content.mode == .metro ? .rail : .road,
                        totalStops: ride.totalStops,
                        currentIndex: ride.currentStopIndex
                    )
                }
            }
            .padding(.top, 12)
        }
        .padding(.leading, Self.rideIllustrationInset)
        .padding(16)
        .background(alignment: .leading) {
            Image(rideIllustration.name)
                .resizable()
                .scaledToFill()
                .frame(width: rideIllustration.size.width, height: rideIllustration.size.height, alignment: .trailing)
                .clipped()
                .scaleEffect(x: content.mode == .cab ? -1 : 1)
                .mask(
                    LinearGradient(
                        stops: content.mode == .cab
                            ? [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.40),
                                .init(color: .black.opacity(0.28), location: 0.58),
                                .init(color: .clear, location: 0.72)
                            ]
                            : [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.1),
                                .init(color: .black, location: 0.6),
                                .init(color: .clear, location: 1)
                            ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .mask(
                    LinearGradient(
                        stops: content.mode == .cab
                            ? [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.82),
                                .init(color: .black.opacity(0.9), location: 1)
                            ]
                            : [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.6),
                                .init(color: .clear, location: 1)
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .offset(x: rideIllustration.offsetX)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Walk Card — illustration sits behind, content is inset past it
    private var walkCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                LiveStatusPill(color: Theme.success)
                Spacer(minLength: 8)
                if let chip = content.chips.first {
                    GlassChip(text: chip, systemImage: "clock.fill", tint: Theme.success)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Walking")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(content.subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.top, 10)

            walkProgress
                .padding(.top, 14)
        }
        .padding(.leading, Self.illustrationInset)
        .padding(16)
        .background(alignment: .bottomLeading) {
            Image("walk_illustration")
                .resizable()
                .scaledToFit()
                .frame(height: 132)
                .offset(x: -15, y: -6)
                .accessibilityHidden(true)
        }
        .background(CardWash.natureGreen.gradient(from: .leading, to: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .premiumGlass()
        .accessibilityElement(children: .combine)
    }

    private var walkProgress: some View {
        WalkStepTrail(progress: Self.walkFraction, remaining: "300 m")
    }

    // MARK: Standard Card (all other modes)
    private var standardCard: some View {
        HStack(alignment: .center, spacing: 14) {
            ModeBadge(mode: content.mode, size: 54)

            VStack(alignment: .leading, spacing: 5) {
                LiveStatusPill(color: content.mode.color)
                Text(content.title)
                    .font(.raahaTitle3)
                    .foregroundStyle(Theme.textPrimary)
                Text(content.subtitle)
                    .font(.raahaSubheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 8) {
                ForEach(content.chips, id: \.self) { chip in
                    GlassChip(text: chip)
                }
            }
        }
        .padding(16)
        .premiumGlass(tint: content.mode.color)
        .accessibilityElement(children: .combine)
    }
}

/// Walking progress as a trail of alternating footprints: walked steps fill in green and fade
/// behind the walker puck, while the next few steps light up in sequence to lead the way.
private struct WalkStepTrail: View {
    let progress: CGFloat
    let remaining: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: CGFloat = 0
    @State private var isPulsing = false

    private let stepPitch: CGFloat = 11
    private let puckSize: CGFloat = 24
    private let guideLength = 3

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                GeometryReader { geo in
                    let width = geo.size.width
                    let count = max(Int(width / stepPitch), 2)
                    let puckX = min(max(width * shown - puckSize / 2, 0), width - puckSize)

                    ZStack(alignment: .leading) {
                        TimelineView(.animation(minimumInterval: 0.22, paused: reduceMotion)) { context in
                            let wave = Int(context.date.timeIntervalSinceReferenceDate / 0.22) % guideLength
                            HStack(spacing: 0) {
                                ForEach(0..<count, id: \.self) { index in
                                    footstep(index: index, count: count, wave: wave)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                        }

                        puck
                            .offset(x: puckX)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: puckSize)

                destination
            }

            HStack {
                Text("\(Int((progress * 100).rounded()))% walked")
                    .foregroundStyle(Theme.success)
                Spacer(minLength: 4)
                Text("\(Text(remaining).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Theme.textPrimary)) to go")
                    .foregroundStyle(Theme.textSecondary)
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((progress * 100).rounded())) percent walked, \(remaining) to go")
        .onAppear {
            guard !reduceMotion else {
                shown = progress
                return
            }
            withAnimation(.spring(duration: 1.1, bounce: 0.2).delay(0.2)) {
                shown = progress
            }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }

    private func footstep(index: Int, count: Int, wave: Int) -> some View {
        let position = (CGFloat(index) + 0.5) / CGFloat(count)
        let isWalked = position <= shown
        let puckIndex = Int(shown * CGFloat(count))
        let isGuiding = !isWalked && !reduceMotion && index == puckIndex + 1 + wave
        let isLeftFoot = index.isMultiple(of: 2)
        let trailOpacity = 0.35 + 0.65 * Double(position / max(shown, 0.01))

        return Capsule()
            .fill(
                isWalked
                    ? Theme.success.opacity(trailOpacity)
                    : Theme.success.opacity(isGuiding ? 0.55 : 0)
            )
            .background(Capsule().fill(Theme.border))
            .frame(width: 4.5, height: 7.5)
            .scaleEffect(isGuiding ? 1.2 : 1)
            .rotationEffect(.degrees(90 + (isLeftFoot ? -14 : 14)))
            .offset(y: isLeftFoot ? -2.5 : 2.5)
            .animation(.easeInOut(duration: 0.2), value: isGuiding)
    }

    private var puck: some View {
        ZStack {
            Circle()
                .fill(Theme.success.opacity(0.25))
                .scaleEffect(isPulsing ? 1.7 : 1)
                .opacity(isPulsing ? 0 : 1)
            Circle()
                .fill(Theme.surface)
            Circle()
                .strokeBorder(Theme.success, lineWidth: 2.5)
            Image(systemName: "figure.walk")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.success)
        }
        .frame(width: puckSize, height: puckSize)
        .shadow(color: Theme.success.opacity(0.35), radius: 5, x: 0, y: 2)
    }

    private var destination: some View {
        FinishFlagBadge(size: puckSize)
    }
}

/// Ride progress as a stretch of road: tinted asphalt behind the vehicle, grey ahead,
/// with lane dashes that keep rolling toward the vehicle so the road feels in motion.
private struct RoadTrail: View {
    let mode: TransportMode
    let tint: Color
    let progress: CGFloat
    let remaining: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: CGFloat = 0
    @State private var isPulsing = false
    @State private var laneShift: CGFloat = 0

    private let puckSize: CGFloat = 24
    private let roadHeight: CGFloat = 10

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                GeometryReader { geo in
                    let width = geo.size.width
                    let puckX = min(max(width * shown - puckSize / 2, 0), width - puckSize)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Theme.border)
                            .frame(height: roadHeight)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.55), tint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(width * shown, roadHeight), height: roadHeight)

                        LaneDashes()
                            .stroke(
                                Theme.surface.opacity(0.9),
                                style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [5, 5], dashPhase: laneShift)
                            )
                            .frame(height: 2)
                            .padding(.horizontal, 4)

                        puck
                            .offset(x: puckX)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: puckSize)

                FinishFlagBadge(size: puckSize)
            }

            HStack {
                Text("\(Int((progress * 100).rounded()))% travelled")
                    .foregroundStyle(tint)
                Spacer(minLength: 4)
                Text("\(Text(remaining).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Theme.textPrimary)) to go")
                    .foregroundStyle(Theme.textSecondary)
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((progress * 100).rounded())) percent travelled, \(remaining) to go")
        .onAppear {
            guard !reduceMotion else {
                shown = progress
                return
            }
            withAnimation(.spring(duration: 1.1, bounce: 0.2).delay(0.2)) {
                shown = progress
            }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                laneShift = 10
            }
        }
    }

    private var puck: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.25))
                .scaleEffect(isPulsing ? 1.7 : 1)
                .opacity(isPulsing ? 0 : 1)
            Circle()
                .fill(Theme.surface)
            Circle()
                .strokeBorder(
                    LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .top, endPoint: .bottom),
                    lineWidth: 2.5
                )
            ModeGlyph(mode: mode)
                .foregroundStyle(tint)
                .frame(width: 12, height: 12)
        }
        .frame(width: puckSize, height: puckSize)
        .shadow(color: tint.opacity(0.35), radius: 5, x: 0, y: 2)
    }
}

private struct LaneDashes: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

private struct FinishFlagBadge: View {
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: "flag.checkered")
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(Theme.textPrimary)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.surface))
            .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
            .shadow(color: Theme.shadowTint.opacity(0.12), radius: 3, x: 0, y: 1)
    }
}

/// Railway track: two rails on sleepers, solid where the train has travelled and faded ahead.
/// Every stop on the leg sits on the track, the train puck rides to the current stop, and the finish flag ends the line.
private struct RideStopsTrack: View {
    enum Style { case rail, road }

    let mode: TransportMode
    let tint: Color
    var style: Style = .rail
    let totalStops: Int
    let currentIndex: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: CGFloat = 0
    @State private var isPulsing = false

    private let nodeSize: CGFloat = 24
    private let dotSize: CGFloat = 8

    private var stopsRemaining: Int { max(totalStops - currentIndex - 1, 0) }
    private var progress: CGFloat { position(of: currentIndex) }

    private func position(of index: Int) -> CGFloat {
        CGFloat(index + 1) / CGFloat(totalStops + 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                GeometryReader { geo in
                    let width = geo.size.width
                    let puckX = min(max(width * shown - nodeSize / 2, 0), width - nodeSize)

                    ZStack(alignment: .leading) {
                        switch style {
                        case .rail:
                            RailTrack(progress: shown, tint: tint)
                        case .road:
                            Capsule()
                                .fill(Theme.border)
                                .frame(height: 4)
                            Capsule()
                                .fill(tint)
                                .frame(width: max(width * shown, 4), height: 4)
                            Circle()
                                .fill(tint)
                                .frame(width: dotSize, height: dotSize)
                        }

                        ForEach(0..<max(totalStops, 0), id: \.self) { index in
                            stationDot(isPassed: position(of: index) <= shown + 0.001)
                                .offset(x: width * position(of: index) - dotSize / 2)
                        }

                        puck
                            .offset(x: puckX)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: nodeSize)

                FinishFlagBadge(size: nodeSize)
            }

            Text("\(stopsRemaining) \(stopsRemaining == 1 ? "stop" : "stops") remaining")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stop \(currentIndex + 1) of \(totalStops), \(stopsRemaining) \(stopsRemaining == 1 ? "stop" : "stops") remaining")
        .onAppear {
            guard !reduceMotion else {
                shown = progress
                return
            }
            withAnimation(.spring(duration: 1.1, bounce: 0.2).delay(0.2)) {
                shown = progress
            }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }

    @ViewBuilder
    private func stationDot(isPassed: Bool) -> some View {
        switch style {
        case .rail:
            Circle()
                .fill(isPassed ? tint : Theme.surface)
                .frame(width: dotSize, height: dotSize)
                .overlay(Circle().strokeBorder(tint.opacity(isPassed ? 1 : 0.6), lineWidth: 1.6))
                .shadow(color: Theme.shadowTint.opacity(0.12), radius: 2, x: 0, y: 1)
        case .road:
            Circle()
                .fill(isPassed ? tint : Theme.border)
                .frame(width: dotSize, height: dotSize)
        }
    }

    private var puck: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.25))
                .scaleEffect(isPulsing ? 1.7 : 1)
                .opacity(isPulsing ? 0 : 1)
            Circle()
                .fill(tint)
            Circle()
                .strokeBorder(Theme.surface, lineWidth: 1.5)
            ModeGlyph(mode: mode)
                .foregroundStyle(Theme.background)
                .frame(width: 12, height: 12)
        }
        .frame(width: nodeSize, height: nodeSize)
        .shadow(color: tint.opacity(0.4), radius: 5, x: 0, y: 2)
    }
}

/// Two rails on evenly spaced sleepers; the travelled stretch is solid, the rest faded.
private struct RailTrack: View, Animatable {
    var progress: CGFloat
    let tint: Color

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let midY = size.height / 2
            let railOffset: CGFloat = 3.5
            let travelledX = size.width * progress
            let ahead = tint.opacity(0.3)

            var x: CGFloat = 3
            while x < size.width - 1 {
                let sleeper = CGRect(x: x - 1, y: midY - 6, width: 2.2, height: 12)
                context.fill(
                    Path(roundedRect: sleeper, cornerRadius: 1),
                    with: .color(x <= travelledX ? tint.opacity(0.75) : ahead)
                )
                x += 6
            }

            for y in [midY - railOffset, midY + railOffset] {
                var travelled = Path()
                travelled.move(to: CGPoint(x: 0, y: y))
                travelled.addLine(to: CGPoint(x: travelledX, y: y))
                context.stroke(travelled, with: .color(tint), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

                var remaining = Path()
                remaining.move(to: CGPoint(x: travelledX, y: y))
                remaining.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(remaining, with: .color(ahead), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
    }
}

private struct WalkTimelineCard: View {
    let info: WalkTimeline

    private let railWidth: CGFloat = 30

    var body: some View {
        VStack(spacing: 0) {
            endpointRow(title: info.startTitle, caption: info.startCaption, isDestination: false)
            connector
            walkRow
            connector
            endpointRow(title: info.endTitle, caption: info.endCaption, isDestination: true)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .premiumGlass(tint: Theme.success)
        .accessibilityElement(children: .combine)
    }

    private func endpointRow(title: String, caption: String, isDestination: Bool) -> some View {
        HStack(spacing: 12) {
            node(isDestination: isDestination)
                .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(caption)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private func node(isDestination: Bool) -> some View {
        if isDestination {
            IconPin(size: 20)
                .foregroundStyle(Theme.success)
                .background(Circle().fill(Theme.surface).padding(2))
                .shadow(color: Theme.success.opacity(0.3), radius: 4, x: 0, y: 2)
        } else {
            Circle()
                .fill(Theme.surface)
                .overlay(Circle().strokeBorder(Theme.success, lineWidth: 4))
                .frame(width: 18, height: 18)
                .shadow(color: Theme.success.opacity(0.3), radius: 4, x: 0, y: 2)
        }
    }

    private var connector: some View {
        HStack(spacing: 0) {
            VerticalLine()
                .stroke(
                    Theme.success.opacity(0.55),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 4])
                )
                .frame(width: railWidth, height: 16)
            Spacer()
        }
        .padding(.horizontal, 8)
    }

    private var walkRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.walk")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.background)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.success))
                .shadow(color: Theme.success.opacity(0.35), radius: 5, x: 0, y: 3)
                .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 2) {
                Text(info.walkTitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text(info.walkCaption)
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer(minLength: 8)

            Text("Now")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.success)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .glassPill(tint: Theme.success)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .activeRowBackground()
    }
}

/// Previous → current → next stop, drawn as a steel line: solid where the ride has been,
/// marching dashes toward the next stop, with the current stop lifted into a highlighted row.
private struct RideStopsTimelineCard: View {
    let info: RideStopsTimeline
    let mode: TransportMode

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dashPhase: CGFloat = 0
    @State private var isPulsing = false

    private let railWidth: CGFloat = 34
    private var tint: Color { mode.color }

    var body: some View {
        VStack(spacing: 0) {
            stopRow(label: "Previous Stop", stop: info.previous, isPassed: true)
            connector(isTravelled: true)
            currentRow
            connector(isTravelled: false)
            stopRow(label: "Next Stop", stop: info.next, isPassed: false)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .premiumGlass(tint: tint)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                dashPhase = -8
            }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
    }

    private func stopRow(label: String, stop: RideStopsTimeline.Stop, isPassed: Bool) -> some View {
        HStack(spacing: 12) {
            node(isPassed: isPassed)
                .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 1) {
                Text(label.uppercased())
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(tint.opacity(isPassed ? 0.7 : 1))
                Text(stop.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary.opacity(isPassed ? 0.65 : 1))
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                Image(systemName: isPassed ? "checkmark.circle.fill" : "clock.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(stop.caption)
                    .monospacedDigit()
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(isPassed ? Theme.textSecondary : tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .glassPill(tint: isPassed ? nil : tint)
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func node(isPassed: Bool) -> some View {
        if isPassed {
            Image(systemName: "checkmark")
                .font(.system(size: 8, weight: .heavy))
                .foregroundStyle(Theme.background)
                .frame(width: 18, height: 18)
                .background(Circle().fill(tint.opacity(0.85)))
                .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 1.5))
                .shadow(color: tint.opacity(0.3), radius: 3, x: 0, y: 1)
        } else {
            Circle()
                .fill(Theme.surface)
                .overlay(Circle().strokeBorder(tint, lineWidth: 3.5))
                .frame(width: 18, height: 18)
                .shadow(color: tint.opacity(0.3), radius: 3, x: 0, y: 1)
        }
    }

    private func connector(isTravelled: Bool) -> some View {
        HStack(spacing: 0) {
            Group {
                if isTravelled {
                    Capsule()
                        .fill(tint.opacity(0.75))
                        .frame(width: 3)
                } else {
                    VerticalLine()
                        .stroke(
                            tint.opacity(0.7),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [3, 5], dashPhase: dashPhase)
                        )
                        .frame(width: 3)
                }
            }
            .frame(width: railWidth, height: 14)
            Spacer()
        }
        .padding(.horizontal, 8)
    }

    private var currentRow: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.25))
                    .scaleEffect(isPulsing ? 1.6 : 1)
                    .opacity(isPulsing ? 0 : 1)
                Circle()
                    .fill(tint)
                Circle()
                    .strokeBorder(Theme.surface, lineWidth: 1.5)
                ModeGlyph(mode: mode)
                    .foregroundStyle(Theme.background)
                    .frame(width: 15, height: 15)
            }
            .frame(width: 34, height: 34)
            .shadow(color: tint.opacity(0.4), radius: 6, x: 0, y: 3)
            .frame(width: railWidth)

            VStack(alignment: .leading, spacing: 3) {
                Text(info.current.name)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 5) {
                    Circle()
                        .fill(tint)
                        .frame(width: 6, height: 6)
                    Text(info.current.caption)
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundStyle(tint)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .activeRowBackground(tint: tint)
    }
}

private struct LegacyStopsTimelineCard: View {
    let stops: [StopItem]
    let mode: TransportMode

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(stops) { stop in
                StopRow(stop: stop, mode: mode)
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .leading) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [mode.color.opacity(0.45), Theme.border],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 2)
                .padding(.leading, 14 + 15)
                .padding(.vertical, 30)
        }
        .premiumGlass(tint: mode.color)
    }
}

private struct StopRow: View {
    let stop: StopItem
    let mode: TransportMode

    var body: some View {
        HStack(spacing: 14) {
            dot
                .frame(width: 32)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.name)
                        .font(.raahaSubheadlineMedium)
                        .foregroundStyle(Theme.textPrimary)
                    Text(stop.caption)
                        .font(.raahaFootnote)
                        .foregroundStyle(
                            stop.state == .next
                                ? mode.color
                                : Theme.textSecondary
                        )
                }
                Spacer()
                if stop.state == .next {
                    ModeGlyph(mode: mode)
                        .foregroundStyle(mode.color)
                        .frame(width: 14, height: 14)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle()
                                .fill(mode.color.opacity(0.14))
                                .background(.regularMaterial, in: Circle())
                        )
                        .overlay(Circle().stroke(mode.color.opacity(0.35), lineWidth: 1))
                        .shadow(color: mode.color.opacity(0.2), radius: 4, x: 0, y: 2)
                }
            }
            .padding(.horizontal, stop.state == .next ? 14 : 0)
            .padding(.vertical, stop.state == .next ? 10 : 0)
            .background {
                if stop.state == .next {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [mode.color.opacity(0.12), mode.color.opacity(0.04)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(mode.color.opacity(0.22), lineWidth: 0.8)
                        )
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var dot: some View {
        switch stop.state {
        case .boarded:
            Circle()
                .fill(Theme.textSecondary)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 2))
                .shadow(color: Theme.shadowTint.opacity(0.15), radius: 3, x: 0, y: 1)
        case .next:
            ZStack {
                Circle()
                    .fill(mode.color.opacity(0.18))
                    .frame(width: 24, height: 24)
                Circle()
                    .fill(mode.color)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Theme.surface, lineWidth: 2.5))
                    .shadow(color: mode.color.opacity(0.5), radius: 4, x: 0, y: 1)
            }
        case .upcoming, .arriving:
            Circle()
                .fill(Theme.surface)
                .frame(width: 10, height: 10)
                .overlay(Circle().stroke(Theme.textSecondary.opacity(0.60), lineWidth: 1.5))
        }
    }
}

/// Pick-up pin and drop flag joined by a dashed route, with a hairline between the two stops.
private struct PickupDropCard: View {
    let info: PickupDrop
    var tint: Color = Theme.mode(.auto)

    private let iconColumn: CGFloat = 26

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row(label: "Pick up", name: info.pickup) {
                Circle()
                    .fill(Theme.surface)
                    .overlay(Circle().strokeBorder(tint, lineWidth: 4))
                    .frame(width: 16, height: 16)
                    .shadow(color: tint.opacity(0.3), radius: 3, x: 0, y: 1)
                    .padding(.top, 2)
            }

            Rectangle()
                .fill(Theme.border)
                .frame(height: 1)
                .padding(.leading, iconColumn + 14)

            row(label: "Drop", name: info.drop) {
                Image("icon_pin")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(tint)
            }
        }
        .background(alignment: .topLeading) {
            VerticalLine()
                .stroke(tint.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
                .frame(width: 2)
                .padding(.top, 22)
                .padding(.bottom, 24)
                .offset(x: iconColumn / 2 - 1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .premiumGlass(tint: tint)
    }

    private func row<Icon: View>(label: String, name: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(alignment: .top, spacing: 14) {
            icon()
                .frame(width: iconColumn)
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                Text(name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Final-leg card: a glowing check badge, reassurance copy and the estimated arrival over a city skyline.
private struct LegacyArrivalCard: View {
    let time: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isGlowing = false

    private let green = Theme.success
    private let radius: CGFloat = 24

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                badge

                VStack(alignment: .leading, spacing: 0) {
                    Text("You're on your way!")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Reach your destination soon")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 3)

                    Rectangle()
                        .fill(Theme.border)
                        .frame(width: 150, height: 1)
                        .padding(.vertical, 10)

                    HStack(spacing: 5) {
                        Image("icon_pin")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 11, height: 11)
                            .foregroundStyle(green)
                        Text("Estimated Arrival")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text(time)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                        .padding(.top, 2)
                }
                .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .bottomTrailing) {
                Image("arrival_city")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 230, height: 130, alignment: .trailing)
                    .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.45)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .accessibilityHidden(true)
            }
            .background(CardWash.natureGreen.gradient(from: .leading, to: .trailing))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .premiumGlass(radius: radius)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows your arrival summary")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                isGlowing = true
            }
        }
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(green.opacity(0.1))
                .frame(width: 86, height: 86)
                .scaleEffect(isGlowing ? 1.06 : 0.96)
            Circle()
                .fill(green.opacity(0.14))
                .frame(width: 66, height: 66)
            Circle()
                .fill(green)
                .frame(width: 48, height: 48)
                .overlay(Circle().strokeBorder(Theme.background, lineWidth: 2))
                .shadow(color: green.opacity(0.4), radius: 8, x: 0, y: 4)
            Image(systemName: "checkmark")
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(Theme.background)
        }
        .frame(width: 86, height: 86)
        .accessibilityHidden(true)
    }
}

/// Error call-out inside the Train card: alert badge, copy, and a faded train with a runner chasing it.
private struct MissedTrainBanner: View {
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRunning = false

    private let radius: CGFloat = 18

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.background)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.danger))
                    .shadow(color: Theme.danger.opacity(0.35), radius: 5, x: 0, y: 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Missed my train?")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Find next available trains")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)

                Spacer(minLength: 4)

                chase

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.danger.opacity(0.16), Theme.danger.opacity(0.08)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface.opacity(0.82))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.danger.opacity(0.3), lineWidth: 1)
            )
            .shadow(color: Theme.danger.opacity(0.12), radius: 8, x: 0, y: 3)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Missed my train? Find next available trains")
        .accessibilityAddTraits(.isButton)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) {
                isRunning = true
            }
        }
    }

    private var chase: some View {
        ZStack(alignment: .trailing) {
            Image("local_train_illustration")
                .resizable()
                .scaledToFit()
                .frame(height: 30)
                .grayscale(1)
                .colorMultiply(Theme.danger)
                .opacity(0.22)
                .mask(
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .offset(x: -22)

            VStack(alignment: .trailing, spacing: 4) {
                ForEach([14, 20, 11], id: \.self) { width in
                    Capsule()
                        .fill(Theme.danger.opacity(0.45))
                        .frame(width: CGFloat(width), height: 2)
                }
            }
            .offset(x: -26 + (isRunning ? -2 : 1))

            Image(systemName: "figure.run")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Theme.danger)
                .offset(x: isRunning ? 1 : -1, y: isRunning ? -1 : 0)
        }
        .frame(width: 92, height: 34, alignment: .trailing)
        .accessibilityHidden(true)
    }
}

private struct MissedAlertBanner: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "exclamationmark")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.background)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.danger))
                    .shadow(color: Theme.danger.opacity(0.35), radius: 6, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Missed my train!")
                        .font(.raahaHeadline)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Find the next available train, get real-time updates and alternatives.")
                        .font(.raahaFootnote)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(14)
            .premiumGlass(radius: 22, tint: Theme.danger)
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Theme.danger.opacity(0.25), lineWidth: 1)
            )
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the next available trains")
    }
}

private struct LegacyNextTransferCard: View {
    let next: NextTransfer
    let action: () -> Void

    private let radius: CGFloat = 24

    private var illustration: (name: String, height: CGFloat, offset: CGSize) {
        switch next.icon {
        case .train: return ("local_train_illustration", 100, CGSize(width: 10, height: 10))
        case .auto: return ("auto_illustration", 138, CGSize(width: 10, height: 12))
        case .bus: return ("bus_illustration", 124, CGSize(width: 8, height: 6))
        default: return ("train_illustration", 100, CGSize(width: 10, height: 10))
        }
    }

    private var wash: CardWash {
        switch next.icon {
        case .auto: return .autoYellow
        case .bus: return .busBlue
        case .metro: return .metroTeal
        default: return .sky
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)

                        Text("Next Transfer")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .glassPill()

                    Spacer()

                    GlassChip(text: next.chip, systemImage: "clock.fill")
                }

                Text(next.headline)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, 10)

                VStack(alignment: .leading, spacing: 3) {
                    ForEach(next.lines) { line in
                        HStack(spacing: 4) {
                            Text(line.text)
                            if let trailing = line.trailing {
                                Text("· \(trailing)")
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                    }
                }
                .padding(.top, 3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .bottomTrailing) {
                ZStack(alignment: .bottomTrailing) {
                    wash.gradient(from: .trailing, to: .leading)

                    Image(illustration.name)
                        .resizable()
                        .scaledToFit()
                        .frame(height: illustration.height)
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .clear, location: 0.18),
                                    .init(color: .black.opacity(0.35), location: 0.42),
                                    .init(color: .black.opacity(0.85), location: 0.70),
                                    .init(color: .black, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .offset(illustration.offset)
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .premiumGlass(radius: radius)
        }
        .buttonStyle(PressableCardStyle())
        .sensoryFeedback(.impact(weight: .medium), trigger: next.headline)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Continues to the next leg of the journey")
    }
}

#Preview {
    LiveJourneyView(kind: .fastest, step: 0)
        .environment(AppRouter())
}
