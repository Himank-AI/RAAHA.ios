import SwiftUI

/// Flow screens for RAAHA authentication
enum AuthFlowScreen: Hashable {
    case emailLogin
    case signUp
}

/// RAAHA Login / Sign Up screen.
struct LoginView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var navigationPath: [AuthFlowScreen] = []

    var body: some View {
        NavigationStack(path: $navigationPath) {
            landingView
                .navigationDestination(for: AuthFlowScreen.self) { screen in
                    switch screen {
                    case .emailLogin:
                        EmailLoginView(
                            onSuccess: { handleLoginSuccess() },
                            onNavigateToSignUp: {
                                if !navigationPath.isEmpty {
                                    navigationPath.removeLast()
                                }
                                navigationPath.append(.signUp)
                            }
                        )
                        .navigationBarBackButtonHidden(true)

                    case .signUp:
                        SignUpView(
                            onSuccess: { handleLoginSuccess() },
                            onNavigateToSignIn: {
                                if !navigationPath.isEmpty {
                                    navigationPath.removeLast()
                                }
                                navigationPath.append(.emailLogin)
                            }
                        )
                        .navigationBarBackButtonHidden(true)
                    }
                }
        }
    }

    private var landingView: some View {
        VStack(spacing: 0) {
            AuthHeaderCard(
                title: "Welcome to RAAHA!",
                subtitle: "Plan, save and track your journeys across Chennai."
            )

            ScrollView(showsIndicators: false) {
                welcomeCard
                    .padding(.horizontal, 24)
                    .padding(.top, 28)
                    .padding(.bottom, 32)
            }
        }
        .background(RaahaScreenBackground())
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose how you'd like to continue")
                .font(.raahaHeadline)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 2)

            AuthOptionRow(title: "Continue with Email", action: { navigationPath.append(.emailLogin) }) {
                Image(systemName: "envelope")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
            }

            AuthOptionRow(title: "Continue with Google", action: handleLoginSuccess) {
                GoogleLogoView(size: 22)
            }

            AuthOptionRow(title: "Continue with Apple", action: handleLoginSuccess) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
            }

            VStack(spacing: 6) {
                HStack(spacing: 12) {
                    HairlineDivider()
                    Text("Don't have an account?")
                        .font(.raahaSubheadlineMedium)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize()
                    HairlineDivider()
                }
                Button("Sign Up") { navigationPath.append(.signUp) }
                    .font(.system(.subheadline).weight(.bold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
        }
    }

    // MARK: - Actions
    private func handleLoginSuccess() {
        withAnimation(.easeInOut(duration: 0.3)) {
            router.showLogin = false
            dismiss()
        }
    }
}

// MARK: - Custom RAAHA Location Pin
struct RaahaLocationPin: View {
    var body: some View {
        ZStack {
            PinTeardropShape()
                .fill(Theme.accent)
                .frame(width: 17, height: 23)

            Circle()
                .fill(Theme.onAccent)
                .frame(width: 5.5, height: 5.5)
                .offset(y: -4)
        }
    }
}

struct PinTeardropShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = rect.width / 2
        let center = CGPoint(x: rect.midX, y: radius)
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(145),
            endAngle: .degrees(35),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Vector Google "G" Logo
struct GoogleLogoView: View {
    var size: CGFloat = 20

    var body: some View {
        Canvas { context, canvasSize in
            let scale = canvasSize.width / 24.0
            context.scaleBy(x: scale, y: scale)

            // Red (top arc)
            var red = Path()
            red.move(to: CGPoint(x: 12, y: 5))
            red.addCurve(to: CGPoint(x: 17.5, y: 7.2), control1: CGPoint(x: 14.1, y: 5), control2: CGPoint(x: 16, y: 5.8))
            red.addLine(to: CGPoint(x: 20.8, y: 3.9))
            red.addCurve(to: CGPoint(x: 12, y: 0.5), control1: CGPoint(x: 18.3, y: 1.6), control2: CGPoint(x: 15.3, y: 0.5))
            red.addCurve(to: CGPoint(x: 3.6, y: 5.4), control1: CGPoint(x: 8.3, y: 0.5), control2: CGPoint(x: 5.2, y: 2.5))
            red.addLine(to: CGPoint(x: 7.5, y: 8.5))
            red.addCurve(to: CGPoint(x: 12, y: 5), control1: CGPoint(x: 8.6, y: 6.4), control2: CGPoint(x: 10.2, y: 5))
            context.fill(red, with: .color(Color(.sRGB, red: 234 / 255, green: 67 / 255, blue: 53 / 255)))

            // Yellow (bottom-left arc)
            var yellow = Path()
            yellow.move(to: CGPoint(x: 3.6, y: 5.4))
            yellow.addLine(to: CGPoint(x: 7.5, y: 8.5))
            yellow.addCurve(to: CGPoint(x: 7, y: 12), control1: CGPoint(x: 7.2, y: 9.6), control2: CGPoint(x: 7, y: 10.8))
            yellow.addCurve(to: CGPoint(x: 7.5, y: 15.5), control1: CGPoint(x: 7, y: 13.2), control2: CGPoint(x: 7.2, y: 14.4))
            yellow.addLine(to: CGPoint(x: 3.6, y: 18.6))
            yellow.addCurve(to: CGPoint(x: 2, y: 12), control1: CGPoint(x: 2.6, y: 16.6), control2: CGPoint(x: 2, y: 14.4))
            yellow.addCurve(to: CGPoint(x: 3.6, y: 5.4), control1: CGPoint(x: 2, y: 9.6), control2: CGPoint(x: 2.6, y: 7.4))
            context.fill(yellow, with: .color(Color(.sRGB, red: 251 / 255, green: 188 / 255, blue: 5 / 255)))

            // Green (bottom arc)
            var green = Path()
            green.move(to: CGPoint(x: 12, y: 19))
            green.addCurve(to: CGPoint(x: 7.5, y: 15.5), control1: CGPoint(x: 10.2, y: 19), control2: CGPoint(x: 8.6, y: 17.6))
            green.addLine(to: CGPoint(x: 3.6, y: 18.6))
            green.addCurve(to: CGPoint(x: 12, y: 23.5), control1: CGPoint(x: 5.2, y: 21.5), control2: CGPoint(x: 8.3, y: 23.5))
            green.addCurve(to: CGPoint(x: 20.3, y: 19.8), control1: CGPoint(x: 15.5, y: 23.5), control2: CGPoint(x: 18.4, y: 22.2))
            green.addLine(to: CGPoint(x: 16.5, y: 16.8))
            green.addCurve(to: CGPoint(x: 12, y: 19), control1: CGPoint(x: 15.3, y: 18.2), control2: CGPoint(x: 13.8, y: 19))
            context.fill(green, with: .color(Color(.sRGB, red: 52 / 255, green: 168 / 255, blue: 83 / 255)))

            // Blue (crossbar & right arc)
            var blue = Path()
            blue.move(to: CGPoint(x: 22, y: 12))
            blue.addLine(to: CGPoint(x: 12, y: 12))
            blue.addLine(to: CGPoint(x: 12, y: 16.5))
            blue.addLine(to: CGPoint(x: 17.8, y: 16.5))
            blue.addCurve(to: CGPoint(x: 16.5, y: 16.8), control1: CGPoint(x: 17.4, y: 16.6), control2: CGPoint(x: 17, y: 16.7))
            blue.addLine(to: CGPoint(x: 20.3, y: 19.8))
            blue.addCurve(to: CGPoint(x: 22, y: 12), control1: CGPoint(x: 21.4, y: 17.6), control2: CGPoint(x: 22, y: 14.9))
            context.fill(blue, with: .color(Color(.sRGB, red: 66 / 255, green: 133 / 255, blue: 244 / 255)))
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    LoginView()
        .environment(AppRouter())
}

