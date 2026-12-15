import SwiftUI

/// Screen presented when user taps "Sign Up" on the RAAHA landing or email sign-in screen.
/// Two steps (Personal Details → Account Setup) followed by an "Account Created!" confirmation.
struct SignUpView: View {
    let onSuccess: () -> Void
    let onNavigateToSignIn: () -> Void

    private enum Stage: Equatable {
        case personalDetails
        case accountSetup
        case created
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage: Stage = .personalDetails
    @State private var fullName: String = ""
    @State private var email: String = ""
    @State private var phoneNumber: String = ""
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var agreeToTerms: Bool = true
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil

    // Password strength calculation
    private var passwordStrength: (level: Int, title: String, color: Color) {
        if password.isEmpty {
            return (0, "", .clear)
        } else if password.count < 6 {
            return (1, "Weak", Theme.danger)
        } else if password.count < 8 {
            return (2, "Fair", Theme.warning)
        } else if password.count < 10 {
            return (3, "Good", Theme.accent)
        } else {
            return (4, "Strong", Theme.success)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            RaahaScreenBackground()

            VStack(spacing: 0) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        switch stage {
                        case .personalDetails:
                            AuthStepIndicator(step: 1)
                            errorBanner
                            personalDetailsCard
                            AuthPrimaryButton(title: "Continue") {
                                goToAccountSetup()
                            }

                        case .accountSetup:
                            AuthStepIndicator(step: 2)
                            errorBanner
                            accountSetupCard
                            AuthPrimaryButton(title: "Create Account", isLoading: isLoading) {
                                performSignUp()
                            }

                        case .created:
                            accountCreatedView
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: stage)
    }

    // MARK: - Header
    @ViewBuilder
    private var header: some View {
        if stage == .created {
            AuthHeaderCard()
        } else {
            AuthHeaderCard(
                title: "Create Account",
                subtitle: "Join RAAHA to plan, save and track your journeys across Chennai.",
                alignment: .center,
                onBack: { goBack() }
            )
        }
    }

    // MARK: - Error Banner
    @ViewBuilder
    private var errorBanner: some View {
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
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.danger.opacity(0.14))
            )
        }
    }

    // MARK: - Step 1: Personal Details
    private var personalDetailsCard: some View {
        VStack(spacing: 16) {
            AuthInputField(
                title: "Full Name",
                placeholder: "e.g. Aditi Raman",
                systemImage: "person.fill",
                text: $fullName,
                textContentType: .name
            )

            AuthInputField(
                title: "Email Address",
                placeholder: "aditi@example.com",
                systemImage: "envelope.fill",
                text: $email,
                keyboardType: .emailAddress,
                textContentType: .emailAddress
            )

            phoneNumberField
        }
    }

    // MARK: - Step 2: Account Setup
    private var accountSetupCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                AuthInputField(
                    title: "Password",
                    placeholder: "At least 8 characters",
                    systemImage: "lock.fill",
                    text: $password,
                    textContentType: .newPassword,
                    isSecure: true
                )

                if !password.isEmpty {
                    passwordStrengthView
                }
            }

            AuthInputField(
                title: "Confirm Password",
                placeholder: "Re-enter your password",
                systemImage: "lock.fill",
                text: $confirmPassword,
                textContentType: .newPassword,
                isSecure: true
            )

            AuthCheckbox(isOn: $agreeToTerms) {
                termsText
            }
            .padding(.top, 4)
        }
    }

    private var termsText: some View {
        let terms = Text("Terms of Service")
            .foregroundStyle(Theme.accent)
            .fontWeight(.semibold)
        let privacy = Text("Privacy Policy")
            .foregroundStyle(Theme.accent)
            .fontWeight(.semibold)
        return Text("I agree to RAAHA's \(terms) and \(privacy) for Chennai travel services.")
            .font(.raahaCaption)
            .foregroundStyle(Theme.textSecondary)
            .multilineTextAlignment(.leading)
            .lineSpacing(2)
    }

    // MARK: - Account Created
    private var accountCreatedView: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 84, height: 84)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 18, x: 0, y: 10)
                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
            }
            .padding(.bottom, 6)
            .accessibilityHidden(true)

            Text("Account Created!")
                .font(.raahaTitle2)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text("You're all set to explore Chennai with RAAHA.")
                .font(.raahaSubheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)

            AuthPrimaryButton(title: "Start Planning", trailingSystemImage: "arrow.right") {
                onSuccess()
            }
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 56)
    }

    // MARK: - Mobile Number Field
    private var phoneNumberField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("Mobile Number")
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textPrimary)

                Text("(for transit alerts)")
                    .font(.raahaCaption2)
                    .foregroundStyle(Theme.textSecondary)
            }

            HStack(spacing: 10) {
                // Country code
                HStack(spacing: 4) {
                    Text("🇮🇳")
                        .font(.raahaSubheadline)
                    Text("+91")
                        .font(.system(.subheadline).weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("India, plus 91")

                Rectangle()
                    .fill(Theme.border)
                    .frame(width: 1, height: 24)

                TextField("", text: $phoneNumber, prompt: Text("98765 43210").foregroundStyle(Theme.textSecondary.opacity(0.65)))
                    .font(.raahaSubheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .accessibilityLabel("Mobile Number")
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.surfaceElevated.opacity(0.90))
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
    }

    // MARK: - Password Strength View
    private var passwordStrengthView: some View {
        let strength = passwordStrength
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(1...4, id: \.self) { index in
                    Capsule()
                        .fill(index <= strength.level ? strength.color : Theme.border)
                        .frame(height: 4)
                }
            }

            Text(strength.title)
                .font(.system(.caption2).weight(.bold))
                .foregroundStyle(strength.color)
                .frame(width: 50, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Password strength: \(strength.title)")
    }

    // MARK: - Navigation
    private func goBack() {
        errorMessage = nil
        switch stage {
        case .accountSetup:
            stage = .personalDetails
        case .personalDetails, .created:
            dismiss()
        }
    }

    private func goToAccountSetup() {
        errorMessage = nil
        stage = .accountSetup
    }

    // MARK: - Sign Up Logic
    private func performSignUp() {
        errorMessage = nil

        if !confirmPassword.isEmpty && confirmPassword != password {
            errorMessage = "Passwords don't match."
            return
        }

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
            stage = .created
        }
    }
}

#Preview {
    SignUpView(onSuccess: {}, onNavigateToSignIn: {})
}
