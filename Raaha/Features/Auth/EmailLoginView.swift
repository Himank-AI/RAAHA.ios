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
            RaahaScreenBackground()

            VStack(spacing: 0) {
                AuthHeaderCard(
                    title: "Sign in with Email",
                    subtitle: "Enter your credentials to manage your journeys, metro passes, and saved Chennai routes.",
                    onBack: { dismiss() }
                )

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 14) {
                            // Error Message Banner (if any)
                            if let error = errorMessage {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(Theme.danger)
                                    Text(error)
                                        .font(.system(.footnote).weight(.medium))
                                        .foregroundStyle(Theme.danger)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Theme.danger.opacity(0.14))
                                )
                            }

                            // Form Card
                            VStack(spacing: 16) {
                                AuthInputField(
                                    title: "Email Address",
                                    placeholder: "Email Address",
                                    systemImage: "envelope.fill",
                                    text: $email,
                                    keyboardType: .emailAddress,
                                    textContentType: .emailAddress,
                                    showsTitle: false
                                )

                                AuthInputField(
                                    title: "Password",
                                    placeholder: "Password",
                                    systemImage: "lock.fill",
                                    text: $password,
                                    textContentType: .password,
                                    isSecure: true,
                                    showsTitle: false
                                )

                                // Remember Me & Forgot Password Row
                                HStack {
                                    Button {
                                        rememberMe.toggle()
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: rememberMe ? "checkmark.square.fill" : "square")
                                                .font(.system(size: 17))
                                                .foregroundStyle(rememberMe ? Theme.accent : Theme.textSecondary)

                                            Text("Remember me")
                                                .font(.system(.footnote).weight(.medium))
                                                .foregroundStyle(Theme.textPrimary)
                                        }
                                    }
                                    .buttonStyle(PlainButtonStyle())

                                    Spacer()

                                    Button {
                                        showForgotPasswordAlert = true
                                    } label: {
                                        Text("Forgot Password?")
                                            .font(.raahaFootnoteSemibold)
                                            .foregroundStyle(Theme.accentMuted)
                                    }
                                }
                                .padding(.top, 4)
                            }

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
                        .padding(.top, 22)
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .alert("Reset Password", isPresented: $showForgotPasswordAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(email.isEmpty ? "Please enter your email address to receive password reset instructions." : "Password reset instructions have been sent to \(email).")
        }
    }

    // MARK: - Sign In Action Button
    private var signInButton: some View {
        AuthPrimaryButton(title: "Sign In", isLoading: isLoading) {
            performSignIn()
        }
    }

    // MARK: - Social Divider
    private var socialDivider: some View {
        HStack(spacing: 14) {
            HairlineDivider()

            Text("or continue with")
                .font(.raahaFootnoteSemibold)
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
                        .font(.system(.subheadline).weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    Capsule()
                        .fill(Theme.surface)
                        .shadow(color: Theme.shadowTint.opacity(0.10), radius: 10, x: 0, y: 4)
                )
                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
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
                        .font(.system(.subheadline).weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    Capsule()
                        .fill(Theme.surface)
                        .shadow(color: Theme.shadowTint.opacity(0.10), radius: 10, x: 0, y: 4)
                )
                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
            }
            .buttonStyle(TactileButtonStyle())
        }
    }

    // MARK: - Sign Up Prompt
    private var signUpPrompt: some View {
        HStack(spacing: 6) {
            Text("Don't have an account?")
                .font(.raahaSubheadline)
                .foregroundStyle(Theme.textSecondary)

            Button {
                onNavigateToSignUp()
            } label: {
                VStack(spacing: 2) {
                    Text("Sign Up")
                        .font(.system(.subheadline).weight(.bold))
                        .foregroundStyle(Theme.accent)

                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 1))
                        p.addQuadCurve(to: CGPoint(x: 52, y: 1), control: CGPoint(x: 26, y: 4))
                    }
                    .stroke(
                        Theme.accent,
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
