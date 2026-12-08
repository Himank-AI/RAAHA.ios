import SwiftUI

struct RouteDetailView: View {
    let kind: RouteKind
    @Environment(AppRouter.self) private var router
    @Environment(\.colorScheme) private var colorScheme
    @State private var expandedLegIds: Set<String> = []

    private var option: RouteOption { MockData.route(kind) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headerSummary
                    .padding(.top, 14)

                endpointsSection
                    .padding(.top, 20)

                StepByStepDirectionsCard(
                    legs: option.legs,
                    expandedLegIds: $expandedLegIds
                )
                .padding(.top, 20)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .contentMargins(.bottom, 22, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            SlideToStartJourneyButton(title: "Start Live Journey") {
                router.push(.live(kind, 0))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(
                LinearGradient(
                    colors: [
                        Theme.background.opacity(0.0),
                        Theme.background.opacity(0.82),
                        Theme.background
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea(edges: .bottom)
            )
        }
        .background(RouteDetailBackground())
        .pushedChrome()
        .onAppear {
            expandedLegIds.removeAll()
        }
    }

    // MARK: - Header Summary

    private var headerSummary: some View {
        VStack(alignment: .leading, spacing: 0) {
            RouteDetailBadge(kind: kind)

            Text("\(option.minutes) min")
                .font(.system(size: 40, weight: .bold, design: .default))
                .tracking(-0.8)
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 10)

            Text("\(option.modeCount) modes · \(option.fareText)")
                .font(.system(size: 18, weight: .medium, design: .default))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Source & Destination

    private var endpointsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            JourneyEndpointRow(
                kind: .origin,
                label: "FROM",
                value: router.journeyFrom
            )
            JourneyEndpointRow(
                kind: .destination,
                label: "TO",
                value: router.journeyTo
            )
        }
    }
}

// MARK: - Ambient Gradient Background (No Illustrations)

private struct RouteDetailBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                Theme.background

                // Diagonal upper-right soft beige / indigo wash
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.accentSoft,
                                Theme.backgroundSecondary.opacity(0.6),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 14,
                            endRadius: w * 0.72
                        )
                    )
                    .frame(width: w * 1.18, height: w * 0.88)
                    .rotationEffect(.degrees(-26))
                    .position(x: w * 0.76, y: h * 0.21)
                    .blur(radius: 56)

                // Soft curving ribbon along the upper-right fold
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Theme.accentSoft,
                                Theme.surfaceElevated.opacity(0.45),
                                Color.clear
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
                    .frame(width: w * 0.95, height: w * 0.34)
                    .rotationEffect(.degrees(-28))
                    .position(x: w * 0.78, y: h * 0.19)
                    .blur(radius: 36)

                // Upper-right soft indigo glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.accentSoft,
                                Theme.accentMuted.opacity(colorScheme == .dark ? 0.18 : 0.12),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: w * 0.54
                        )
                    )
                    .frame(width: w * 0.94, height: w * 0.94)
                    .position(x: w * 0.93, y: h * 0.10)
                    .blur(radius: 58)

                // Subtle lower-left depth wash so bottom card & CTA sit cleanly
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Theme.surfaceElevated.opacity(colorScheme == .dark ? 0.50 : 0.45),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 20,
                            endRadius: w * 0.62
                        )
                    )
                    .frame(width: w * 0.95, height: w * 0.95)
                    .position(x: w * 0.16, y: h * 0.86)
                    .blur(radius: 72)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Header Route Kind Badge

private struct RouteDetailBadge: View {
    let kind: RouteKind
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(iconColor)

            Text(kind.title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(Capsule().fill(Theme.accentSoft))
        )
        .overlay(
            Capsule()
                .strokeBorder(Theme.border, lineWidth: 0.9)
        )
        .shadow(
            color: Theme.shadowTint.opacity(colorScheme == .dark ? 0.24 : 0.06),
            radius: 8,
            x: 0,
            y: 3
        )
    }

    private var symbolName: String {
        switch kind {
        case .fastest:     return "bolt.fill"
        case .cheapest:    return "indianrupeesign"
        case .comfortable: return "sparkles"
        }
    }

    private var iconColor: Color {
        switch kind {
        case .fastest:     return Theme.accent
        case .cheapest:    return Theme.success
        case .comfortable: return Theme.accentMuted
        }
    }
}

// MARK: - Source / Destination Row

private struct JourneyEndpointRow: View {
    enum EndpointKind {
        case origin
        case destination
    }

    let kind: EndpointKind
    let label: String
    let value: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Circle()
                            .fill(
                                kind == .origin
                                    ? Theme.surfaceElevated.opacity(0.88)
                                    : Theme.surface.opacity(0.86)
                            )
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(Theme.border, lineWidth: 1)
                    )
                    .shadow(
                        color: Theme.shadowTint.opacity(colorScheme == .dark ? 0.26 : 0.07),
                        radius: 6,
                        x: 0,
                        y: 3
                    )

                switch kind {
                case .origin:
                    ZStack {
                        Circle()
                            .fill(Theme.accentSoft)
                            .frame(width: 19, height: 19)
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 11, height: 11)
                    }
                case .destination:
                    Image("icon_pin")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                        .foregroundStyle(Theme.accentMuted)
                }
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(Theme.textSecondary)

                Text(value)
                    .font(.system(size: 16.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Step-by-Step Directions Card

private struct StepByStepDirectionsCard: View {
    let legs: [RouteLeg]
    @Binding var expandedLegIds: Set<String>
    @Environment(\.colorScheme) private var colorScheme

    private let cornerRadius: CGFloat = 24

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "map")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(colorScheme == .dark ? Theme.textSecondary : Theme.textPrimary)

                Text("Step-by-Step Directions")
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)

                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 13)

            HairlineDivider(color: Theme.border)

            VStack(spacing: 0) {
                ForEach(Array(legs.enumerated()), id: \.element.id) { index, leg in
                    let isExpanded = expandedLegIds.contains(leg.id)
                    TimelineLegRow(
                        leg: leg,
                        isLast: index == legs.count - 1,
                        isExpanded: isExpanded,
                        onToggleExpand: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                if isExpanded {
                                    expandedLegIds.remove(leg.id)
                                } else {
                                    expandedLegIds.insert(leg.id)
                                }
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 18)
        }
        .background(cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1.1)
        )
        .shadow(
            color: Theme.shadowTint.opacity(colorScheme == .dark ? 0.36 : 0.08),
            radius: 22,
            x: 0,
            y: 10
        )
        .shadow(
            color: Theme.shadowTint.opacity(colorScheme == .dark ? 0.18 : 0.03),
            radius: 4,
            x: 0,
            y: 2
        )
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.surface.opacity(colorScheme == .dark ? 0.78 : 0.84))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Theme.backgroundSecondary.opacity(colorScheme == .dark ? 0.08 : 0.36),
                                Color.clear
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
            )
    }
}

// MARK: - Transport Segment Visual Style

private struct RouteSegmentStyle {
    let tint: Color
    let fill: Color
    let border: Color

    static func style(for mode: TransportMode) -> RouteSegmentStyle {
        let tint = Theme.mode(mode)
        return RouteSegmentStyle(
            tint: tint,
            fill: tint.opacity(0.14),
            border: tint.opacity(0.32)
        )
    }
}

// MARK: - Timeline Leg Row

private struct TimelineLegRow: View {
    let leg: RouteLeg
    let isLast: Bool
    let isExpanded: Bool
    let onToggleExpand: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var style: RouteSegmentStyle { RouteSegmentStyle.style(for: leg.mode) }

    private var isExpandable: Bool {
        leg.mode == .metro || leg.mode == .bus || leg.mode == .train
    }

    var body: some View {
        Button {
            if isExpandable {
                onToggleExpand()
            }
        } label: {
            HStack(alignment: .top, spacing: 14) {
                // Consistent vertical axis: circular icon container + dotted connector
                VStack(spacing: 4) {
                    RouteModeBadgeCircle(mode: leg.mode, style: style, size: 42)

                    if !isLast {
                        DashedVLine(
                            color: style.tint.opacity(colorScheme == .dark ? 0.65 : 0.58),
                            lineWidth: 1.8,
                            dash: [2.5, 4.2],
                            lineCap: .round
                        )
                        .frame(maxHeight: .infinity)
                        .padding(.bottom, 4)
                    }
                }
                .frame(width: 42)

                // Segment body
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .center, spacing: 8) {
                        HStack(spacing: 6) {
                            legTitleView(for: leg.title)

                            if isExpandable {
                                Image(systemName: isExpanded ? "chevron.up.circle" : "chevron.down.circle")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }

                        Spacer(minLength: 8)

                        if let fare = leg.fare {
                            RouteFareChip(text: fare, style: style)
                        }
                    }

                    Text(leg.detail)
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.top, 1)

                    Text(leg.description)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)

                    if let lighting = leg.lighting, leg.mode != .walk {
                        LightingTag(lighting: lighting)
                            .padding(.top, 4)
                    }

                    if isExpanded && isExpandable {
                        expandedLegDetails(for: leg)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                            .padding(.top, 6)
                            .padding(.bottom, 4)
                    }

                    if !isLast {
                        HairlineDivider(color: Theme.border)
                            .padding(.top, 13)
                            .padding(.bottom, 13)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .sensoryFeedback(.selection, trigger: isExpanded)
    }

    @ViewBuilder
    private func legTitleView(for title: String) -> some View {
        if title.contains("(Green Line)") {
            HStack(spacing: 4) {
                Text(title.replacingOccurrences(of: "(Green Line)", with: "").trimmingCharacters(in: .whitespaces))
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)

                Text("(Green Line)")
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(Theme.success)
            }
        } else {
            Text(title)
                .font(.system(size: 16.5, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
        }
    }

    @ViewBuilder
    private func expandedLegDetails(for leg: RouteLeg) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch leg.mode {
            case .metro:
                guidancePill(mode: leg.mode, text: "Platform 2 • Washermanpet to Airport Corridor")
            case .bus:
                guidancePill(icon: "bus.fill", text: "MTC Bus Bay 4 • Frequency every 5–10 mins")
                guidancePill(icon: "ticket.fill", text: "Singara Chennai Card & Cash Accepted")
            case .train:
                guidancePill(mode: leg.mode, text: "Suburban Platform 1 • Beach–Tambaram Fast")
            default:
                EmptyView()
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(style.fill.opacity(0.65))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style.border, lineWidth: 1)
        )
    }

    private func guidancePill(icon: String, text: String) -> some View {
        guidancePill(text: text) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(style.tint)
        }
    }

    private func guidancePill(mode: TransportMode, text: String) -> some View {
        guidancePill(text: text) {
            ModeGlyph(mode: mode)
                .foregroundStyle(style.tint)
                .frame(width: 12, height: 12)
        }
    }

    private func guidancePill<Icon: View>(text: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 8) {
            icon()
                .frame(width: 16)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
        }
    }
}

// MARK: - Circular Segment Icon Container

private struct RouteModeBadgeCircle: View {
    let mode: TransportMode
    let style: RouteSegmentStyle
    let size: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .overlay(Circle().fill(style.fill.opacity(colorScheme == .dark ? 0.90 : 0.92)))
                .overlay(Circle().strokeBorder(style.border, lineWidth: 1))
                .shadow(
                    color: style.tint.opacity(colorScheme == .dark ? 0.22 : 0.10),
                    radius: 8,
                    x: 0,
                    y: 3
                )

            ModeGlyph(mode: mode)
                .foregroundStyle(style.tint)
                .frame(width: size * 0.46, height: size * 0.46)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Capsule Fare Chip

private struct RouteFareChip: View {
    let text: String
    let style: RouteSegmentStyle
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "banknote")
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.system(size: 12.5, weight: .bold))
        }
        .foregroundStyle(style.tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(Capsule().fill(style.fill.opacity(colorScheme == .dark ? 0.85 : 0.90)))
        )
        .overlay(
            Capsule()
                .strokeBorder(style.border, lineWidth: 1)
        )
    }
}

#Preview("Route Detail - Light") {
    RouteDetailView(kind: .fastest)
        .environment(AppRouter())
        .preferredColorScheme(.light)
}

#Preview("Route Detail - Dark") {
    RouteDetailView(kind: .fastest)
        .environment(AppRouter())
        .preferredColorScheme(.dark)
}
