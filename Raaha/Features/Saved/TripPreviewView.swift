import SwiftUI

struct TripPreviewView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                hero

                infoCard(
                    symbol: "clock",
                    symbolTint: Theme.accentMuted,
                    title: "Expected Travel Time"
                ) {
                    Text("45–60 min")
                        .font(.raahaTitle)
                        .foregroundStyle(Theme.textPrimary)
                    Text("(from your current location)")
                        .font(.raahaFootnote)
                        .foregroundStyle(Theme.textSecondary)
                }

                infoCard(
                    symbol: "sun.max",
                    symbolTint: Theme.warning,
                    title: "Weather Forecast"
                ) {
                    Text("Sunny · 34°C")
                        .font(.raahaBody)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Low chance of rain")
                        .font(.raahaSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                }

                infoCard(
                    symbol: "exclamationmark.triangle",
                    symbolTint: Theme.danger,
                    title: "Travel Advisory"
                ) {
                    Text("Higher crowd density expected during weekend mornings.")
                        .font(.raahaSubheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .contentMargins(.bottom, 16, for: .scrollContent)
        .safeAreaInset(edge: .bottom) {
            Button {
                router.push(.tripSaved)
            } label: {
                ChevronLabel(title: "Save Trip")
            }
            .buttonStyle(.pillLight)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .raahaScreenBackground()
        .pushedChrome(leadingTitle: "Trip Preview")
    }

    private var hero: some View {
        VStack(spacing: 0) {
            FillImage(name: "preview_beach", height: 150)
                .accessibilityHidden(true)

            HStack(spacing: 14) {
                Image("icon_pin")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .foregroundStyle(Theme.accentMuted)
                    .frame(width: 48, height: 48)
                    .background(
                        Circle()
                            .fill(Theme.surface)
                            .background(.ultraThinMaterial, in: Circle())
                    )
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text(router.plan.destination)
                        .font(.raahaTitle2)
                        .foregroundStyle(Theme.textPrimary)
                    Text(router.plan.combinedText)
                        .font(.raahaFootnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            .padding(14)
            .background(Theme.surfaceElevated)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.10), radius: 10, x: 0, y: 5)
        .accessibilityElement(children: .combine)
    }

    private func infoCard<Body: View>(
        symbol: String,
        symbolTint: Color,
        title: String,
        @ViewBuilder content: () -> Body
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.raahaTitle3)
                .foregroundStyle(symbolTint)
                .frame(width: 52, height: 52)
                .background(
                    Circle()
                        .fill(Theme.surfaceElevated)
                        .background(.ultraThinMaterial, in: Circle())
                )
                .overlay(Circle().stroke(Theme.border, lineWidth: 1))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.raahaHeadline)
                    .foregroundStyle(Theme.textPrimary)
                content()
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.surface.opacity(0.84))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .shadow(color: Theme.shadowTint.opacity(0.08), radius: 8, x: 0, y: 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    TripPreviewView()
        .environment(AppRouter())
}
