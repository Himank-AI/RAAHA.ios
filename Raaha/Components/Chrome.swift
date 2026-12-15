import SwiftUI

// MARK: - Shared Tab Header Background (Profile, Trips, Explore)

/// Unified top header card surface shared across Profile, Trips, and Explore:
/// - Light mode: deep navy (`#1E1B4B`), matching Profile's top card.
/// - Dark mode: `[Theme.surface, Theme.surfaceElevated]`, matching Trips' top card.
struct TabHeaderBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let lightNavy = Color(red: 0x1E / 255, green: 0x1B / 255, blue: 0x4B / 255)

    var body: some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous)
            .fill(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Theme.surface, Theme.surfaceElevated]
                        : [Self.lightNavy, Self.lightNavy],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: Theme.shadowTint.opacity(0.18), radius: 14, x: 0, y: 6)
            .ignoresSafeArea(edges: .top)
    }
}

// MARK: - Navy header used by Explore

struct NavyHeader<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { TabHeaderBackground() }
    }
}

// MARK: - Indigo header (consistent title and body height across tab roots)

/// Height of the area under the title, so every indigo header is the same size.
private let indigoHeaderBodyHeight: CGFloat = 84

/// Unified header built from `TabHeaderBackground` so Light and Dark modes match Profile and Explore.
struct IndigoHeader<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.raahaTitle)
                .foregroundStyle(Color.white)
                .accessibilityAddTraits(.isHeader)

            content
                .frame(maxWidth: .infinity, minHeight: indigoHeaderBodyHeight, alignment: .topLeading)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TabHeaderBackground() }
    }
}

// MARK: - Back button (Unified Frosted Glass Circular Back Button)

struct BackButton: View {
    @Environment(\.dismiss) private var dismiss
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            if let action = action {
                action()
            } else {
                dismiss()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Theme.surface.opacity(0.7), Theme.surface.opacity(0.2)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Theme.border.opacity(0.95), Theme.border.opacity(0.25)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )

                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .offset(x: -1)
            }
            .frame(width: 38, height: 38)
            .shadow(color: Theme.shadowTint.opacity(0.14), radius: 8, x: 0, y: 4)
            .contentShape(Circle())
        }
        .buttonStyle(GlassBackButtonStyle())
        .accessibilityLabel("Back")
    }
}

private struct GlassBackButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

// MARK: - Navigation chrome (100% Pure SwiftUI)

extension View {
    /// Tab-root screens: light status bar over the navy header, transparent empty nav bar.
    func navyHeaderChrome() -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
    }

    /// Tab-root screens with light header: dark status bar over light background.
    func lightHeaderChrome() -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
    }

    /// Pushed screens: completely transparent header in pure SwiftUI, custom circular back button, optional centred title.
    func pushedChrome(title: String? = nil) -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 0) {
                    BackButton()

                    Spacer(minLength: 8)

                    if let title, !title.isEmpty {
                        Text(title)
                            .font(.raahaHeadline)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    // Symmetrical invisible spacer to balance the back button width
                    Color.clear
                        .frame(width: 38, height: 38)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 4)
            }
    }

    /// Pushed screens with a custom view (e.g. a live direction banner) centred beside the back button.
    func pushedChrome<Center: View>(@ViewBuilder center: () -> Center) -> some View {
        let center = center()
        return self
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 8) {
                    BackButton()

                    center
                        .frame(maxWidth: .infinity)

                    // Symmetrical invisible spacer to balance the back button width
                    Color.clear
                        .frame(width: 38, height: 38)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 4)
            }
    }

    /// Pushed screens whose title sits left-aligned beside the back button (Trip Preview).
    func pushedChrome(leadingTitle: String) -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 12) {
                    BackButton()
                    Text(leadingTitle)
                        .font(.raahaTitle3)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 4)
            }
    }
}
