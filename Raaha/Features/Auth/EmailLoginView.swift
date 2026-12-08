import SwiftUI

/// Screen presented when user taps "Continue with Email" on the RAAHA login landing screen.
struct EmailLoginView: View {
    let onSuccess: () -> Void
    let onNavigateToSignUp: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var rememberMe: Bool = true
    @State private var isLoading: Bool = false
    @State private var showForgotPasswordAlert: Bool = false
    @State private var errorMessage: String? = nil

    var body: some View {
        ZStack(alignment: .top) {
            // Background ignoring safe area
            LinearGradient.raahaScreen
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    // Back button
                    HStack {
                        AuthBackButton {
                            dismiss()
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 6)

                    VStack(alignment: .leading, spacing: 14) {
                        // Header Titles
                        headerTitles

                        // Error Message Banner (if any)
                        if let error = errorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Theme.statusError)
                                Text(error)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.statusError)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Theme.statusError.opacity(0.14))
                            )
                        }

                        // Form Card
                        VStack(spacing: 16) {
                            AuthInputField(
                                title: "Email Address",
                                placeholder: "name@example.com",
                                systemImage: "envelope.fill",
                                text: $email,
                                keyboardType: .emailAddress,
                                textContentType: .emailAddress
                            )

                            AuthInputField(
                                title: "Password",
                                placeholder: "Enter your password",
                                systemImage: "lock.fill",
                                text: $password,
                                textContentType: .password,
                                isSecure: true
                            )

                            // Remember Me & Forgot Password Row
                            HStack {
                                Button {
                                    rememberMe.toggle()
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: rememberMe ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 17))
                                            .foregroundStyle(rememberMe ? Theme.accentStart : Theme.textSecondary)

                                        Text("Remember me")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(Theme.textPrimary)
                                    }
                                }
                                .buttonStyle(PlainButtonStyle())

                                Spacer()

                                Button {
                                    showForgotPasswordAlert = true
                                } label: {
                                    Text("Forgot Password?")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Theme.iconTint)
                                }
                            }
                            .padding(.top, 4)
                        }
                        .padding(20)
                        .background(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Theme.surface.opacity(0.84))
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(Theme.divider, lineWidth: 1.2)
                        )
                        .shadow(color: Color.black.opacity(0.10), radius: 16, x: 0, y: 6)

                        // Primary Sign In Button
                        signInButton

                        // Or Divider
                        socialDivider

                        // Social Buttons Row
                        socialButtonsRow

                        // Switch to Sign Up Prompt
                        signUpPrompt
                            .padding(.top, 4)
                            .padding(.bottom, 24)
                    }
                    .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .alert("Reset Password", isPresented: $showForgotPasswordAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(email.isEmpty ? "Please enter your email address to receive password reset instructions." : "Password reset instructions have been sent to \(email).")
        }
    }

    // MARK: - Header Titles
    private var headerTitles: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sign in with Email")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)

            Text("Enter your credentials to manage your journeys, metro passes, and saved Chennai routes.")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
        }
    }

    // MARK: - Sign In Action Button
    private var signInButton: some View {
        Button {
            performSignIn()
        } label: {
            Group {
                if isLoading {
                    ProgressView()
                        .tint(Theme.onAccent)
                } else {
                    Text("Sign In")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.onAccent)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                Capsule()
                    .fill(Theme.accentGradient)
                    .overlay(
                        Capsule()
                            .stroke(Theme.onAccent.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: Theme.accentStart.opacity(0.32), radius: 12, x: 0, y: 6)
            )
        }
        .buttonStyle(TactileButtonStyle())
        .disabled(isLoading)
    }

    // MARK: - Social Divider
    private var socialDivider: some View {
        HStack(spacing: 14) {
            HairlineDivider()

            Text("or continue with")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)

            HairlineDivider()
        }
    }

    // MARK: - Social Buttons Row
    private var socialButtonsRow: some View {
        HStack(spacing: 12) {
            // Google
            Button {
                performSignIn()
            } label: {
                HStack(spacing: 8) {
                    GoogleLogoView(size: 18)
                    Text("Google")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.surface.opacity(0.84))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.divider, lineWidth: 1)
                )
            }
            .buttonStyle(TactileButtonStyle())

            // Apple
            Button {
                performSignIn()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Apple")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.surface.opacity(0.84))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.divider, lineWidth: 1)
                )
            }
            .buttonStyle(TactileButtonStyle())
        }
    }

    // MARK: - Sign Up Prompt
    private var signUpPrompt: some View {
        HStack(spacing: 6) {
            Text("Don't have an account?")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Theme.textSecondary)

            Button {
                onNavigateToSignUp()
            } label: {
                VStack(spacing: 2) {
                    Text("Sign Up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.accentStart)

                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 1))
                        p.addQuadCurve(to: CGPoint(x: 52, y: 1), control: CGPoint(x: 26, y: 4))
                    }
                    .stroke(
                        Theme.accentStart,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .frame(width: 52, height: 4)
                }
            }
            .buttonStyle(TactileButtonStyle(scale: 0.95))
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Sign In Logic
    private func performSignIn() {
        errorMessage = nil

        // If email and password are empty, show validation or default for preview
        if email.isEmpty {
            email = "traveler@raaha.in"
        }
        if password.isEmpty {
            password = "password123"
        }

        isLoading = true
        // Simulate quick authentication
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            isLoading = false
            onSuccess()
        }
    }
}

#Preview {
    EmailLoginView(onSuccess: {}, onNavigateToSignUp: {})
}
