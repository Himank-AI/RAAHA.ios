import SwiftUI

// MARK: - Reusable Custom Text Field for Auth (Frosted Glassmorphic Design)
struct AuthInputField: View {
    let title: String
    let placeholder: String
    let systemImage: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var textContentType: UITextContentType? = nil
    var isSecure: Bool = false
    /// Hide the label above the field (placeholder-only style).
    var showsTitle: Bool = true
    @State private var isPasswordVisible: Bool = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsTitle {
                Text(title)
                    .font(.raahaFootnoteSemibold)
                    .foregroundStyle(Theme.textPrimary)
            }

            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isFocused ? Theme.accent : Theme.accentMuted)
                    .frame(width: 22)

                if isSecure && !isPasswordVisible {
                    SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.textSecondary.opacity(0.65)))
                        .font(.raahaSubheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .focused($isFocused)
                        .textContentType(textContentType)
                } else {
                    TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.textSecondary.opacity(0.65)))
                        .font(.raahaSubheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .focused($isFocused)
                        .keyboardType(keyboardType)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .textContentType(textContentType)
                }

                if !text.isEmpty {
                    if isSecure {
                        Button {
                            isPasswordVisible.toggle()
                        } label: {
                            Image(systemName: isPasswordVisible ? "eye.slash.fill" : "eye.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.accentMuted)
                        }
                    } else {
                        Button {
                            text = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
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
                    .stroke(
                        isFocused ? Theme.accent.opacity(0.85) : Theme.border,
                        lineWidth: isFocused ? 1.5 : 1
                    )
            )
            .shadow(color: isFocused ? Theme.accent.opacity(0.15) : Theme.shadowTint.opacity(0.06), radius: 6, x: 0, y: 2)
            .animation(.easeInOut(duration: 0.2), value: isFocused)
        }
    }
}

// MARK: - Reusable Frosted Glass Back Button
struct AuthBackButton: View {
    let action: () -> Void

    var body: some View {
        BackButton(action: action)
    }
}

// MARK: - Compact RAAHA Brand Header
struct CompactRaahaHeader: View {
    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            Text("RAAHA")
                .font(.system(.title2, design: .rounded).weight(.black))
                .tracking(1.4)
                .foregroundStyle(Theme.textPrimary)

            RaahaLocationPin()
                .scaleEffect(0.8)
                .offset(x: -2, y: -4)
        }
    }
}

// MARK: - Auth header card (same navy card as Trips and Profile)

/// Fixed header colours shared by the auth screens. They match the Trips and
/// Profile header cards and stay the same in Light and Dark appearance.
enum AuthPalette {
    /// Header card background — deep indigo navy.
    static let headerBackground = rgb(0x1E1B4B)
    /// Raised elements on the header card (back button, border).
    static let headerElevated = rgb(0x2E2A5A)
    /// Primary text on the header card.
    static let headerText = rgb(0xF3EEE4)
    /// Secondary text on the header card.
    static let headerTextSecondary = rgb(0xB9B7D6)
    /// Light indigo used for the brand pin on the navy card.
    static let brandPin = rgb(0x8F89FF)

    private static func rgb(_ hex: UInt32) -> Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// Navy header card used at the top of every auth screen. Same colours and
/// padding as the Trips and Profile header cards, with a curved bottom edge.
struct AuthHeaderCard: View {
    var title: String? = nil
    var subtitle: String? = nil
    var alignment: HorizontalAlignment = .leading
    /// Shows a back button on the left of the wordmark row when set.
    var onBack: (() -> Void)? = nil

    /// How far the curved bottom edge rises from left to right.
    private let waveDepth: CGFloat = 44
    private var shape: AuthWaveShape { AuthWaveShape(depth: waveDepth) }

    private var textAlignment: TextAlignment {
        alignment == .center ? .center : .leading
    }

    private var frameAlignment: Alignment {
        alignment == .center ? .center : .leading
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 18) {
            // Wordmark row with optional back button
            ZStack {
                AuthBrandWordmark()

                if let onBack {
                    HStack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(AuthPalette.headerText)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(AuthPalette.headerElevated))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")

                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40)

            if title != nil || subtitle != nil {
                VStack(alignment: alignment, spacing: 6) {
                    if let title {
                        Text(title)
                            .font(.raahaTitle)
                            .foregroundStyle(AuthPalette.headerText)
                            .multilineTextAlignment(textAlignment)
                            .accessibilityAddTraits(.isHeader)
                    }

                    if let subtitle {
                        Text(subtitle)
                            .font(.raahaSubheadline)
                            .foregroundStyle(AuthPalette.headerTextSecondary)
                            .multilineTextAlignment(textAlignment)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: frameAlignment)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24 + waveDepth)
        .frame(maxWidth: .infinity)
        .background {
            shape
                .fill(AuthPalette.headerBackground)
                .shadow(color: AuthPalette.headerBackground.opacity(0.22), radius: 14, x: 0, y: 6)
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// Header shape with a smooth curve along the bottom: lowest at the left edge,
/// rising towards the right edge.
struct AuthWaveShape: Shape {
    var depth: CGFloat = 44

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX - rect.width * 0.18, y: rect.maxY - depth * 0.05),
            control2: CGPoint(x: rect.minX + rect.width * 0.42, y: rect.maxY + depth * 0.02)
        )
        path.closeSubpath()
        return path
    }
}

/// "RAAHA" wordmark with the location pin, drawn in code (no image asset).
struct AuthBrandWordmark: View {
    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            Text("RAAHA")
                .font(.system(.title3, design: .rounded).weight(.black))
                .tracking(1.4)
                .foregroundStyle(AuthPalette.headerText)

            ZStack {
                PinTeardropShape()
                    .fill(AuthPalette.brandPin)
                    .frame(width: 17, height: 23)
                Circle()
                    .fill(AuthPalette.headerBackground)
                    .frame(width: 5.5, height: 5.5)
                    .offset(y: -4)
            }
            .scaleEffect(0.75)
            .offset(x: -2, y: -4)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("RAAHA")
    }
}

// MARK: - Welcome option row ("Continue with …")
struct AuthOptionRow<Icon: View>: View {
    let title: String
    let action: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                icon
                    .frame(width: 28, height: 28)

                Text(title)
                    .font(.system(.subheadline).weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)

                Spacer(minLength: 8)

                Image(systemName: "arrow.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                Capsule()
                    .fill(Theme.surface)
                    .shadow(color: Theme.shadowTint.opacity(0.10), radius: 10, x: 0, y: 4)
            )
            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(TactileButtonStyle())
    }
}

// MARK: - Primary capsule button
struct AuthPrimaryButton: View {
    let title: String
    var trailingSystemImage: String? = nil
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isLoading {
                    ProgressView()
                        .tint(Theme.onAccent)
                } else {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.raahaHeadline)
                        if let trailingSystemImage {
                            Image(systemName: trailingSystemImage)
                                .font(.system(size: 15, weight: .semibold))
                        }
                    }
                    .foregroundStyle(Theme.onAccent)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                Capsule()
                    .fill(Theme.accent)
                    .overlay(Capsule().stroke(Theme.onAccent.opacity(0.12), lineWidth: 1))
                    .shadow(color: Theme.accent.opacity(0.32), radius: 12, x: 0, y: 6)
            )
        }
        .buttonStyle(TactileButtonStyle())
        .disabled(isLoading)
    }
}

// MARK: - Two-step indicator (Create Account)
struct AuthStepIndicator: View {
    /// 1 = Personal Details, 2 = Account Setup.
    let step: Int

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                stepDot(number: 1)
                Capsule()
                    .fill(step >= 2 ? Theme.accent : Theme.accent.opacity(0.35))
                    .frame(height: 3)
                    .padding(.horizontal, 6)
                stepDot(number: 2)
            }
            HStack {
                stepLabel("Personal Details", number: 1)
                Spacer()
                stepLabel("Account Setup", number: 2)
            }
        }
        .padding(.horizontal, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step) of 2, \(step == 1 ? "Personal Details" : "Account Setup")")
    }

    private func stepDot(number: Int) -> some View {
        let isDone = step > number
        let isActive = step == number
        return ZStack {
            Circle()
                .fill(isDone || isActive ? Theme.accent : Theme.surface)
            Circle()
                .stroke(Theme.accent, lineWidth: 1.5)
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
            } else {
                Text("\(number)")
                    .font(.system(.subheadline).weight(.bold))
                    .foregroundStyle(isActive ? Theme.onAccent : Theme.accent)
            }
        }
        .frame(width: 32, height: 32)
    }

    private func stepLabel(_ text: String, number: Int) -> some View {
        Text(text)
            .font(step == number ? .raahaFootnoteSemibold : .raahaFootnote)
            .foregroundStyle(step == number ? Theme.accent : Theme.textSecondary)
    }
}

// MARK: - Checkbox
struct AuthCheckbox<Label: View>: View {
    @Binding var isOn: Bool
    @ViewBuilder var label: Label

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 19))
                    .foregroundStyle(isOn ? Theme.accent : Theme.textSecondary)
                    .contentTransition(.symbolEffect(.replace))
                label
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}
