import SwiftUI

struct MissedTrainView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var station = MockData.nearbyStations[0]
    @State private var isPickingStation = false
    @State private var selectedTrain = MockData.nextTrains.first?.id
    @State private var refreshTurns: Double = 0
    @State private var isLivePulsing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero

                locationPicker
                    .padding(.top, 22)

                HStack {
                    Text("Next Available Trains")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    liveBadge
                }
                .padding(.top, 26)
                .padding(.horizontal, 4)

                VStack(spacing: 12) {
                    ForEach(MockData.nextTrains) { train in
                        TrainOptionRow(train: train, isSelected: selectedTrain == train.id) {
                            withAnimation(.spring(duration: 0.3)) { selectedTrain = train.id }
                        }
                    }
                }
                .padding(.top, 14)

                infoRow
                    .padding(.top, 16)
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, 16, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            refreshButton
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 8)
        }
        .raahaScreenBackground()
        .pushedChrome()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) {
                isLivePulsing = true
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Missed\nMy Train?")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineSpacing(-2)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)

            Text("Don't worry!")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 14)

            Text("Find the next available trains\nfrom your current location.")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topLeading) {
            Image("missed_train_hero")
                .resizable()
                .scaledToFit()
                .frame(height: 250)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.12),
                            .init(color: .black, location: 0.32)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0.35),
                            .init(color: .black.opacity(0.5), location: 0.6),
                            .init(color: .clear, location: 0.88)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .offset(x: 70, y: -100)
                .accessibilityHidden(true)
        }
    }

    // MARK: Location

    private var locationPicker: some View {
        Button {
            isPickingStation = true
        } label: {
            HStack(spacing: 14) {
                Image("icon_pin")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 15, height: 15)
                    .foregroundStyle(Theme.accentMuted)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.surfaceElevated))
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Current Location")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                    Text(station)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }

                Spacer()

                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accentMuted)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .missedGlass(radius: 22)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Current location, \(station)")
        .accessibilityHint("Choose a different station")
        .confirmationDialog("Choose your station", isPresented: $isPickingStation, titleVisibility: .visible) {
            ForEach(MockData.nearbyStations, id: \.self) { name in
                Button(name) { station = name }
            }
        }
    }

    private var liveBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.success)
                .frame(width: 6, height: 6)
                .opacity(isLivePulsing ? 0.35 : 1)
            Text("Live Updates")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.success)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Footer

    private var infoRow: some View {
        Button {
            router.push(.routeDetail(.fastest))
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "info")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.accentMuted)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Theme.surfaceElevated))
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))

                Text("You can also check route options\nor view live train schedule.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accentMuted)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .missedGlass(radius: 22, fill: 0.72)
        }
        .buttonStyle(.plain)
    }

    private var refreshButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) {
                refreshTurns += 1
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .rotationEffect(.degrees(refreshTurns * 360))
                Text("Refresh Trains")
            }
        }
        .buttonStyle(.pillLight)
    }
}

// MARK: - Surfaces

private extension View {
    func missedGlass(radius: CGFloat, fill: Double = 0.85) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Theme.surface.opacity(fill))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.08), radius: 12, x: 0, y: 5)
    }
}

// MARK: - Train row

private struct TrainOptionRow: View {
    let train: MissedOption
    let isSelected: Bool
    let onTake: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image("local_train_illustration")
                .resizable()
                .scaledToFill()
                .frame(width: 66, height: 66, alignment: .trailing)
                .clipped()
                .background(Theme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(train.name)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(train.destination)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 6) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.accentMuted)
                    Text("\(train.minutesAway) min")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                    Rectangle()
                        .fill(Theme.border)
                        .frame(width: 1, height: 14)
                    Text("Platform \(train.platform)")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 4)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 0)

            Button(action: onTake) {
                Text("Take This Train")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background {
                        if isSelected {
                            Capsule().fill(Theme.accentGradient)
                        } else {
                            Capsule().fill(Theme.surfaceElevated)
                        }
                    }
                    .overlay(
                        Capsule().strokeBorder(
                            isSelected ? Theme.onAccent.opacity(0.15) : Theme.border,
                            lineWidth: 1
                        )
                    )
                    .shadow(
                        color: isSelected ? Theme.accent.opacity(0.28) : Theme.shadowTint.opacity(0.06),
                        radius: 6, x: 0, y: 3
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Take \(train.name) \(train.destination)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
        .padding(10)
        .padding(.trailing, 4)
        .missedGlass(radius: 20)
    }
}

#Preview {
    NavigationStack {
        MissedTrainView()
    }
    .environment(AppRouter())
}
