import SwiftUI

struct TripSavedView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            illustration
                .padding(.bottom, 28)

            Text("Trip Saved!")
                .font(.raahaLargeTitle)
                .foregroundStyle(Theme.textPrimary)

            Text(router.plan.routeText)
                .font(.raahaTitle3)
                .foregroundStyle(Theme.accent)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 8)

            Text(router.plan.combinedText)
                .font(.raahaSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 6)

            Button {
                router.showTrips()
            } label: {
                ChevronLabel(title: "View Saved Trips")
            }
            .buttonStyle(.pillLight)
            .padding(.top, 32)

            Button("Back to Explore") {
                router.popToRoot()
            }
            .font(.raahaHeadline)
            .foregroundStyle(Theme.accentMuted)
            .frame(minHeight: 44)
            .padding(.top, 10)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .raahaScreenBackground()
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Calendar-with-check illustration drawn natively.
    private var illustration: some View {
        ZStack {
            Circle()
                .fill(Theme.surfaceElevated.opacity(0.82))
                .background(.ultraThinMaterial, in: Circle())
                .frame(width: 210, height: 210)
                .overlay(Circle().stroke(Theme.border, lineWidth: 1))

            // Calendar
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.surface)
                    .frame(width: 130, height: 118)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.border, lineWidth: 1)
                    )
                    .shadow(color: Theme.shadowTint.opacity(0.08), radius: 8, x: 0, y: 4)

                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.surfaceElevated)
                    .frame(width: 118, height: 82)
                    .offset(y: 30)
                    .overlay(alignment: .center) {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) { cell; cell; cell }
                            HStack(spacing: 8) { cell; cell; Color.clear.frame(width: 26, height: 20) }
                        }
                        .offset(y: 30)
                    }

                HStack(spacing: 56) {
                    ring
                    ring
                }
                .offset(y: -10)
            }
            .offset(y: -2)

            // Check badge
            Image(systemName: "checkmark")
                .font(.raahaLargeTitle)
                .foregroundStyle(Theme.background)
                .frame(width: 66, height: 66)
                .background(Circle().fill(Theme.success))
                .overlay(Circle().stroke(Theme.background, lineWidth: 3))
                .shadow(color: Theme.success.opacity(0.32), radius: 8, x: 0, y: 3)
                .offset(x: 52, y: 44)
        }
        .frame(height: 220)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trip saved")
    }

    private var cell: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(Theme.textSecondary.opacity(0.28))
            .frame(width: 26, height: 20)
    }

    private var ring: some View {
        Capsule()
            .fill(Theme.accentMuted)
            .frame(width: 10, height: 30)
    }
}

#Preview {
    TripSavedView()
        .environment(AppRouter())
}
