import SwiftUI

/// Composable, data-driven multimodal navigation screen + bottom sheet.
/// Derives every module strictly from `currentLeg.mode` traits and `nextLeg`, with zero hardcoded mode pairs.
struct NavigationSheetView: View {
    @State private var viewModel: NavigationSheetViewModel
    @State private var detent: NavigationSheetDetent = .medium
    @State private var showsScenarioPicker = false

    #if DEBUG
    @AppStorage("useNewNavigationSheet") private var useNewNavigationSheet = true
    #endif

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
        #if DEBUG
        .sheet(isPresented: $showsScenarioPicker) {
            ScenarioPickerSheet(viewModel: viewModel, useNewSheet: $useNewNavigationSheet)
                .presentationDetents([.medium, .large])
        }
        #endif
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

            #if DEBUG
            Button {
                showsScenarioPicker = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(NavigationSheetTheme.textOnTint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(NavigationSheetTheme.cardSurface))
                    .overlay(Circle().strokeBorder(NavigationSheetTheme.accentTintStrong, lineWidth: NavigationSheetTheme.Border.hairline))
                    .shadow(color: NavigationSheetTheme.cardShadow, radius: 6, x: 0, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Scenario Picker")
            #else
            Color.clear.frame(width: 38, height: 38)
            #endif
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

// MARK: - DEBUG Scenario Picker

#if DEBUG
private struct ScenarioPickerSheet: View {
    @Bindable var viewModel: NavigationSheetViewModel
    @Binding var useNewSheet: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Feature Flag") {
                    Toggle("Use New Navigation Sheet", isOn: $useNewSheet)
                        .tint(NavigationSheetTheme.accent)
                }

                Section("Current Leg Lifecycle") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(LegLifecycleState.allCases, id: \.self) { state in
                                Button(state.chipTitle) {
                                    viewModel.updateCurrentLegState(state)
                                }
                                .buttonStyle(.bordered)
                                .tint(viewModel.currentLeg?.state == state ? NavigationSheetTheme.accent : .secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    HStack {
                        Button("Simulate +6m Delay") {
                            viewModel.updateCurrentLegState(.active, delayMinutes: 6, isRerouting: false)
                        }
                        Spacer()
                        Button("Rerouting") {
                            viewModel.updateCurrentLegState(.active, delayMinutes: nil, isRerouting: true)
                        }
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(NavigationSheetTheme.semanticAlert)
                }

                ForEach(NavigationSheetScenario.Category.allCases, id: \.self) { category in
                    let items = NavigationSheetScenarios.all.filter { $0.category == category }
                    Section(category.rawValue) {
                        ForEach(items) { scenario in
                            Button {
                                viewModel.legs = scenario.legs
                                viewModel.selectLeg(at: scenario.initialIndex)
                                viewModel.isJourneyCompleted = scenario.startCompleted
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(scenario.title)
                                        .font(.headline)
                                    Text(scenario.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Navigation Scenarios")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
#endif

// MARK: - Comprehensive Previews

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
