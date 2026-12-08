import SwiftUI

/// Screen presented when user taps "Sign Up" on the RAAHA landing or email sign-in screen.
struct SignUpView: View {
    let onSuccess: () -> Void
    let onNavigateToSignIn: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var fullName: String = ""
    @State private var email: String = ""
    @State private var phoneNumber: String = ""
    @State private var password: String = ""
    @State private var agreeToTerms: Bool = true
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil

    // Password strength calculation
    private var passwordStrength: (level: Int, title: String, color: Color) {
        if password.isEmpty {
            return (0, "", .clear)
        } else if password.count < 6 {
            return (1, "Weak", Theme.statusError)
        } else if password.count < 8 {
            return (2, "Fair", Theme.statusDelay)
        } else if password.count < 10 {
            return (3, "Good", Theme.iconTint)
        } else {
            return (4, "Strong", Theme.statusOnTime)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Background ignoring safe area
            LinearGradient.raahaScreen
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    // Back button only (no RAAHA logo)
                    HStack {
                        AuthBackButton {
                            dismiss()
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 6)

                    VStack(alignment: .leading, spacing: 16) {
                        // Header Titles
                        headerTitles

                        // Error Message Banner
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
                            // Full Name
                            AuthInputField(
                                title: "Full Name",
                                placeholder: "e.g. Aditi Raman",
                                systemImage: "person.fill",
                                text: $fullName,
                                textContentType: .name
                            )

                            // Email Address
                            AuthInputField(
                                title: "Email Address",
                                placeholder: "aditi@example.com",
                                systemImage: "envelope.fill",
                                text: $email,
                                keyboardType: .emailAddress,
                                textContentType: .emailAddress
                            )

                            // Mobile Number Field
                            phoneNumberField

                            // Password
                            VStack(alignment: .leading, spacing: 6) {
                                AuthInputField(
                                    title: "Password",
                                    placeholder: "At least 8 characters",
                                    systemImage: "lock.fill",
                                    text: $password,
                                    textContentType: .newPassword,
                                    isSecure: true
                                )

                                // Real-time password strength meter
                                if !password.isEmpty {
                                    passwordStrengthView
                                        .padding(.top, 2)
                                }
                            }

                            // Terms Agreement Checkbox
                            termsAgreementCheckbox
                                .padding(.top, 4)
                        }
                        .padding(20)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(Theme.surface.opacity(0.84))
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Theme.divider, lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.10), radius: 20, x: 0, y: 10)

                        // Primary Create Account Button
                        createAccountButton

                        // Social Divider
                        socialDivider

                        // Social Buttons Row
                        socialButtonsRow

                        // Switch to Sign In Prompt
                        signInPrompt
                            .padding(.top, 4)
                            .padding(.bottom, 28)
                    }
                    .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    // MARK: - Header Titles
    private var headerTitles: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Create Account")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
        }
    }

    // MARK: - Mobile Number Field
    private var phoneNumberField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Mobile Number")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)

                Text("(for transit alerts)")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }

            HStack(spacing: 10) {
                // Country Code Pill
                HStack(spacing: 4) {
                    Text("🇮🇳")
                        .font(.system(size: 14))
                    Text("+91")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .padding(.horizontal, 10)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surfaceElevated.opacity(0.90))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.divider, lineWidth: 1)
                )

                // Phone Input
                HStack(spacing: 8) {
                    Image(systemName: "phone.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.iconTint)

                    TextField("98765 43210", text: $phoneNumber)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.textPrimary)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                }
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surfaceElevated.opacity(0.90))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.divider, lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Password Strength View
    private var passwordStrengthView: some View {
        let strength = passwordStrength
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(1...4, id: \.self) { index in
                    Capsule()
                        .fill(index <= strength.level ? strength.color : Theme.divider)
                        .frame(height: 4)
                }
            }

            Text(strength.title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(strength.color)
                .frame(width: 50, alignment: .trailing)
        }
    }

    // MARK: - Terms Agreement Checkbox
    private var termsAgreementCheckbox: some View {
        Button {
            agreeToTerms.toggle()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: agreeToTerms ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18))
                    .foregroundStyle(agreeToTerms ? Theme.accentStart : Theme.textSecondary)
                    .offset(y: 1)

                Text("I agree to RAAHA's Terms of Service and Privacy Policy for Chennai travel services.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(2)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - Create Account Button
    private var createAccountButton: some View {
        Button {
            performSignUp()
        } label: {
            Group {
                if isLoading {
                    ProgressView()
                        .tint(Theme.onAccent)
                } else {
                    Text("Create Account")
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
                    .shadow(color: Theme.accentStart.opacity(0.32), radius: 12, x: 0, y: 5)
            )
        }
        .buttonStyle(TactileButtonStyle())
        .disabled(isLoading)
    }

    // MARK: - Social Divider
    private var socialDivider: some View {
        HStack(spacing: 14) {
            HairlineDivider()

            Text("or sign up with")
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
                performSignUp()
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
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surface.opacity(0.84))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.divider, lineWidth: 1)
                )
            }
            .buttonStyle(TactileButtonStyle())

            // Apple
            Button {
                performSignUp()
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
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surface.opacity(0.84))
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.divider, lineWidth: 1)
                )
            }
            .buttonStyle(TactileButtonStyle())
        }
    }

    // MARK: - Sign In Prompt
    private var signInPrompt: some View {
        HStack(spacing: 6) {
            Text("Already have an account?")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Theme.textSecondary)

            Button {
                onNavigateToSignIn()
            } label: {
                VStack(spacing: 2) {
                    Text("Sign In")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.accentStart)

                    // Hand-drawn curved underline
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 1))
                        p.addQuadCurve(to: CGPoint(x: 48, y: 1), control: CGPoint(x: 24, y: 4))
                    }
                    .stroke(
                        Theme.accentStart,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .frame(width: 48, height: 4)
                }
            }
            .buttonStyle(TactileButtonStyle(scale: 0.95))
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Sign Up Logic
    private func performSignUp() {
        errorMessage = nil

        if fullName.isEmpty {
            fullName = "Chennai Traveler"
        }
        if email.isEmpty {
            email = "traveler@raaha.in"
        }
        if password.isEmpty {
            password = "securePassword123"
        }

        isLoading = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            isLoading = false
            onSuccess()
        }
    }
}

#Preview {
    SignUpView(onSuccess: {}, onNavigateToSignIn: {})
}
