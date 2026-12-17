import SwiftUI

/// Composable, data-driven multimodal navigation screen + bottom sheet.
/// Derives every module strictly from `currentLeg.mode` traits and `nextLeg`, with zero hardcoded mode pairs.
struct NavigationSheetView: View {
    @State private var viewModel: NavigationSheetViewModel
    @State private var detent: NavigationSheetDetent = .medium

    @Namespace private var heroArtworkNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let onBack: () -> Void
    private let onOpenMissedTrain: () -> Void
    private let onCompleteJourney: () -> Void

    init(
        viewModel: NavigationSheetViewModel,
        onBack: @escaping () -> Void = {},
        onOpenMissedTrain: @escaping () -> Void = {},
        onCompleteJourney: @escaping () -> Void = {}
    ) {
        self._viewModel = State(initialValue: viewModel)
        self.onBack = onBack
        self.onOpenMissedTrain = onOpenMissedTrain
        self.onCompleteJourney = onCompleteJourney
    }

    var body: some View {
        ZStack {
            // Interactive map stays live behind the sheet
            JourneyMapView(activeMode: viewModel.currentLeg?.mode)

            // Composable 3-detent navigation sheet
            SheetContainer(detent: $detent, peekHeight: 230) { currentDetent in
                sheetContent(detent: currentDetent)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) {
            topMapOverlay
        }
        // Dynamic Island / Lock Screen Live Activity mirrors this sheet while the journey is live.
        .onAppear { JourneyLiveActivityController.shared.start(with: viewModel) }
        .onChange(of: viewModel.legs) { JourneyLiveActivityController.shared.update(with: viewModel) }
        .onChange(of: viewModel.currentIndex) { JourneyLiveActivityController.shared.update(with: viewModel) }
        .onChange(of: viewModel.isJourneyCompleted) { JourneyLiveActivityController.shared.update(with: viewModel) }
    }

    // MARK: - Top Map Overlay

    private var topMapOverlay: some View {
        HStack(spacing: NavigationSheetTheme.Spacing.xs) {
            BackButton(action: onBack)

            Spacer(minLength: 4)

            if let leg = viewModel.currentLeg, leg.mode.supportsTurnBanner, let turn = leg.turnInstruction {
                TurnInstructionBanner(instruction: turn)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                liveJourneyPill
            }

            Spacer(minLength: 4)

            // Balance the back button width so the live pill stays centered.
            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.md)
        .padding(.top, NavigationSheetTheme.Spacing.xxs)
        .padding(.bottom, NavigationSheetTheme.Spacing.xxs)
    }

    private var liveJourneyPill: some View {
        HStack(spacing: NavigationSheetTheme.Spacing.xs) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(NavigationSheetTheme.semanticSuccess)
                .frame(width: 24, height: 24)
                .background(Circle().fill(NavigationSheetTheme.semanticSuccessTint))

            Text(String(localized: "Live Chennai Journey"))
                .font(NavigationSheetTheme.Typography.subtitle)
                .foregroundStyle(NavigationSheetTheme.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, 5)
        .padding(.trailing, NavigationSheetTheme.Spacing.md - 2)
        .padding(.vertical, 5)
        .navigationCard(radius: NavigationSheetTheme.Radius.subcard)
    }

    // MARK: - Sheet Body

    @ViewBuilder
    private func sheetContent(detent: NavigationSheetDetent) -> some View {
        VStack(spacing: NavigationSheetTheme.Spacing.sm + 2) {
            if let leg = viewModel.currentLeg {
                if viewModel.legs.count > 1 {
                    JourneyOverviewStrip(
                        legs: viewModel.legs,
                        currentIndex: viewModel.currentIndex,
                        isExpanded: $viewModel.isItineraryExpanded,
                        totalRemainingMinutes: viewModel.totalRemainingMinutes,
                        estimatedArrival: viewModel.estimatedArrivalTime,
                        onSelectLeg: { idx in
                            withAnimation(legTransitionAnimation) {
                                viewModel.selectLeg(at: idx)
                            }
                        }
                    )
                }

                // Hero Card (Walk = icon-based; Vehicle = vehicle artwork + matchedGeometry)
                heroSection(for: leg)

                if detent != .peek {
                    // Contextual Detail Modules driven strictly by mode traits
                    contextualDetailsSection(for: leg)

                    // Scheduled Transit Missed Action (Bus / Metro / Train only)
                    if leg.mode.supportsMissedVehicleAction {
                        MissedVehicleAction(
                            leg: leg,
                            onOpenSchedules: {
                                if leg.mode == .train {
                                    onOpenMissedTrain()
                                } else {
                                    withAnimation(legTransitionAnimation) {
                                        viewModel.markMissedCurrentVehicle()
                                    }
                                }
                            },
                            onSelectAlternative: { alternative in
                                withAnimation(legTransitionAnimation) {
                                    viewModel.rerouteWithAlternative(alternative)
                                }
                            }
                        )
                    }

                    // Next-step module: NextTransferCard (vehicles only) / UpNextWalkRow / Destination & Arrival
                    nextElementSection(for: leg)
                }
            }
        }
        .padding(.horizontal, NavigationSheetTheme.Spacing.md)
        .padding(.top, NavigationSheetTheme.Spacing.xxs)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: viewModel.currentIndex)
    }

    @ViewBuilder
    private func heroSection(for leg: JourneyLeg) -> some View {
        Group {
            if leg.mode == .walk {
                WalkHeroCard(leg: leg, isFinalLeg: viewModel.isLastLeg)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                VehicleHeroCard(
                    leg: leg,
                    matchNamespace: reduceMotion ? nil : heroArtworkNamespace
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .id("hero-\(leg.mode == .walk ? "walk" : "vehicle")")
    }

    @ViewBuilder
    private func contextualDetailsSection(for leg: JourneyLeg) -> some View {
        if leg.mode.supportsStopsTimeline {
            StopsTimelineCard(leg: leg) {
                withAnimation(legTransitionAnimation) {
                    viewModel.advanceStop()
                }
            }
        }

        if leg.mode.supportsRouteEndpoints {
            RouteEndpointsCard(leg: leg, isFinalWalk: leg.mode == .walk && viewModel.isLastLeg)
        }
    }

    @ViewBuilder
    private func nextElementSection(for leg: JourneyLeg) -> some View {
        if viewModel.isJourneyCompleted {
            ArrivalCard(estimatedArrival: viewModel.estimatedArrivalTime, isCompleted: true, action: onCompleteJourney)
            DestinationCard(
                destination: viewModel.legs.last?.to ?? leg.to,
                arrivalTime: viewModel.estimatedArrivalTime,
                isCompleted: true,
                action: onCompleteJourney
            )
        } else if let next = viewModel.nextLeg {
            if next.mode.isTransfer {
                NextTransferCard(nextLeg: next) {
                    advanceLegAnimated()
                }
            } else {
                UpNextWalkRow(
                    walkLeg: next,
                    followingVehicle: viewModel.vehicleAfterNextWalk
                ) {
                    advanceLegAnimated()
                }
            }
        } else {
            // Last leg: show Destination card + Arrival reassurance card
            if leg.mode == .walk {
                DestinationCard(
                    destination: leg.to,
                    arrivalTime: viewModel.estimatedArrivalTime,
                    action: onCompleteJourney
                )
            } else {
                ArrivalCard(estimatedArrival: viewModel.estimatedArrivalTime, action: onCompleteJourney)
            }
        }
    }

    private func advanceLegAnimated() {
        withAnimation(legTransitionAnimation) {
            if viewModel.isLastLeg {
                viewModel.advanceToNextLeg()
                onCompleteJourney()
            } else {
                viewModel.advanceToNextLeg()
            }
        }
    }

    private var legTransitionAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.84)
    }
}

// MARK: - Comprehensive Previews

#if DEBUG
#Preview("Fastest Walk→Train→Auto (Light)") {
    NavigationSheetView(
        viewModel: NavigationSheetViewModel(legs: NavigationSheetScenarios.all[0].legs, currentIndex: 0)
    )
    .preferredColorScheme(.light)
}

#Preview("Fastest Train→Auto (Dark)") {
    NavigationSheetView(
        viewModel: NavigationSheetViewModel(legs: NavigationSheetScenarios.all[1].legs, currentIndex: 0)
    )
    .preferredColorScheme(.dark)
}

#Preview("6-Leg Multimodal Chain") {
    NavigationSheetView(
        viewModel: NavigationSheetViewModel(legs: NavigationSheetScenarios.all[7].legs, currentIndex: 1)
    )
}

#Preview("Missed Train Recovery") {
    NavigationSheetView(
        viewModel: NavigationSheetViewModel(legs: NavigationSheetScenarios.all[13].legs, currentIndex: 0)
    )
}

#Preview("Long Place Names & Edge Cases") {
    NavigationSheetView(
        viewModel: NavigationSheetViewModel(legs: NavigationSheetScenarios.all[15].legs, currentIndex: 0)
    )
}
#endif
