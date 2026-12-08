import SwiftUI

/// Three detents matching Apple Maps / Uber live navigation sheets while keeping the map interactive above.
enum NavigationSheetDetent: String, CaseIterable, Hashable, Sendable {
    case peek
    case medium
    case large

    func height(in availableHeight: CGFloat, peekContentHeight: CGFloat) -> CGFloat {
        let safePeek = min(max(peekContentHeight, 210), availableHeight * 0.42)
        switch self {
        case .peek:
            return safePeek
        case .medium:
            return min(max(availableHeight * 0.56, safePeek + 80), availableHeight * 0.72)
        case .large:
            return max(availableHeight * 0.88, safePeek + 140)
        }
    }
}

/// Interactive bottom sheet container with `peek`, `medium`, and `large` detents.
/// Only the sheet area intercepts touches, leaving the map behind it fully interactive.
struct SheetContainer<Content: View>: View {
    @Binding var detent: NavigationSheetDetent
    var peekHeight: CGFloat = 220
    @ViewBuilder let content: (_ currentDetent: NavigationSheetDetent) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @GestureState private var dragDelta: CGFloat = 0

    init(
        detent: Binding<NavigationSheetDetent>,
        peekHeight: CGFloat = 220,
        @ViewBuilder content: @escaping (_ currentDetent: NavigationSheetDetent) -> Content
    ) {
        self._detent = detent
        self.peekHeight = peekHeight
        self.content = content
    }

    private var snapAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.84)
    }

    var body: some View {
        GeometryReader { proxy in
            let available = proxy.size.height
            let targetHeight = detent.height(in: available, peekContentHeight: peekHeight)
            let minH = NavigationSheetDetent.peek.height(in: available, peekContentHeight: peekHeight)
            let maxH = NavigationSheetDetent.large.height(in: available, peekContentHeight: peekHeight)
            let liveHeight = clampedHeight(raw: targetHeight - dragDelta, min: minH, max: maxH)

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                VStack(spacing: 0) {
                    grabberHandle
                        .gesture(sheetDragGesture(availableHeight: available, minH: minH, maxH: maxH))

                    ScrollView(.vertical, showsIndicators: false) {
                        content(detent)
                            .padding(.bottom, max(proxy.safeAreaInsets.bottom, NavigationSheetTheme.Spacing.lg) + 12)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .frame(width: proxy.size.width, height: liveHeight, alignment: .top)
                .background(sheetSurface)
                .clipShape(sheetShape)
                .overlay(
                    sheetShape.strokeBorder(NavigationSheetTheme.cardBorder, lineWidth: NavigationSheetTheme.Border.hairline)
                )
                .shadow(color: NavigationSheetTheme.sheetShadow, radius: 18, x: 0, y: -4)
                .gesture(sheetDragGesture(availableHeight: available, minH: minH, maxH: maxH))
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.65), trigger: detent)
    }

    private var sheetShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: NavigationSheetTheme.Radius.sheetTop,
            topTrailingRadius: NavigationSheetTheme.Radius.sheetTop,
            style: .continuous
        )
    }

    private var sheetSurface: some View {
        ZStack(alignment: .top) {
            if reduceTransparency {
                NavigationSheetTheme.sheetBottomSurface
            } else {
                Rectangle().fill(.ultraThinMaterial)
                NavigationSheetTheme.sheetBackgroundGradient.opacity(0.92)
            }
            NavigationSheetTheme.topWarmTintGradient
                .frame(height: 110)
        }
    }

    private var grabberHandle: some View {
        Capsule()
            .fill(NavigationSheetTheme.textSecondary.opacity(0.32))
            .frame(width: 38, height: 5)
            .padding(.top, NavigationSheetTheme.Spacing.sm - 2)
            .padding(.bottom, NavigationSheetTheme.Spacing.xs)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(snapAnimation) {
                    detent = nextTapDetent(from: detent)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Sheet handle"))
            .accessibilityValue(detentAccessibilityName)
            .accessibilityHint(String(localized: "Double-tap to change sheet size"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                withAnimation(snapAnimation) {
                    detent = nextTapDetent(from: detent)
                }
            }
    }

    private var detentAccessibilityName: String {
        switch detent {
        case .peek: return String(localized: "Minimized")
        case .medium: return String(localized: "Half expanded")
        case .large: return String(localized: "Fully expanded")
        }
    }

    private func nextTapDetent(from current: NavigationSheetDetent) -> NavigationSheetDetent {
        switch current {
        case .peek: return .medium
        case .medium: return .large
        case .large: return .peek
        }
    }

    private func clampedHeight(raw: CGFloat, min minH: CGFloat, max maxH: CGFloat) -> CGFloat {
        if raw < minH {
            return minH - rubberBand(minH - raw)
        }
        if raw > maxH {
            return maxH + rubberBand(raw - maxH)
        }
        return raw
    }

    private func rubberBand(_ delta: CGFloat) -> CGFloat {
        let limit: CGFloat = 44
        return limit * (1 - 1 / (delta / limit * 0.55 + 1))
    }

    private func sheetDragGesture(availableHeight: CGFloat, minH: CGFloat, maxH: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($dragDelta) { value, state, _ in
                state = value.translation.height
            }
            .onEnded { value in
                let startH = detent.height(in: availableHeight, peekContentHeight: peekHeight)
                let projectedH = startH - value.predictedEndTranslation.height

                let candidates: [(NavigationSheetDetent, CGFloat)] = [
                    (.peek, minH),
                    (.medium, NavigationSheetDetent.medium.height(in: availableHeight, peekContentHeight: peekHeight)),
                    (.large, maxH)
                ]
                let nearest = candidates.min(by: { abs($0.1 - projectedH) < abs($1.1 - projectedH) })?.0 ?? .medium
                withAnimation(snapAnimation) {
                    detent = nearest
                }
            }
    }
}

#Preview("Sheet Container") {
    @Previewable @State var detent: NavigationSheetDetent = .medium
    ZStack {
        NavigationSheetTheme.sheetBottomSurface.ignoresSafeArea()
        SheetContainer(detent: $detent) { current in
            VStack(alignment: .leading, spacing: 12) {
                Text("Detent: \(current.rawValue)")
                    .font(NavigationSheetTheme.Typography.sectionTitle)
                RoundedRectangle(cornerRadius: 18)
                    .fill(NavigationSheetTheme.cardSurface)
                    .frame(height: 160)
                RoundedRectangle(cornerRadius: 18)
                    .fill(NavigationSheetTheme.cardSurface)
                    .frame(height: 200)
            }
            .padding(.horizontal, 16)
        }
    }
}
