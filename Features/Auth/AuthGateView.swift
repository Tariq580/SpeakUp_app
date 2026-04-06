import AuthenticationServices
import SwiftUI

struct AuthGateView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var sessionController: AppSessionController

    private var privacyURL: URL {
        environment.config.privacyPolicyURL ?? URL(string: "https://tariq580.github.io/speakup_privacy/")!
    }

    private var termsURL: URL {
        environment.config.termsURL ?? URL(string: "https://tariq580.github.io/speakup_privacy/terms.html")!
    }

    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 52)

                Image("PaywallIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.bottom, 20)

                Text("SpeakUp. Speak better.")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(AppTheme.Colors.textSecondary)
                    .padding(.bottom, 28)

                Text("Welcome to SpeakUp")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(AppTheme.Colors.textPrimary)
                    .padding(.bottom, 16)

                VStack(spacing: 14) {
                    AppleSignInButton(isBusy: sessionController.isBusy) {
                        await sessionController.signInWithApple()
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)

                    Button {
                        Task {
                            await sessionController.signInWithGoogle()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            GoogleMarkView()

                            Text(sessionController.isBusy ? "Signing in..." : "Continue with Google")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(AppTheme.Colors.textPrimary)

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.black.opacity(0.14), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(sessionController.isBusy)
                }
                .padding(.horizontal, 24)

#if DEBUG
                if environment.config.useMockServices {
                    Button {
                        Task {
                            await sessionController.signInForDevelopment()
                        }
                    } label: {
                        Text(sessionController.isBusy ? "Signing in..." : "Use Dev Login (Simulator)")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(AppTheme.Colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(AppTheme.Colors.brandTintBg)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(sessionController.isBusy)
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                }
#endif

                Spacer()

                VStack(spacing: 6) {
                    Text("By continuing you agree to our")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.Colors.textSecondary)

                    HStack(spacing: 6) {
                        Link("Terms", destination: termsURL)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppTheme.Colors.textPrimary)
                        Text("and")
                            .font(.footnote)
                            .foregroundStyle(AppTheme.Colors.textSecondary)
                        Link("Privacy Policy", destination: privacyURL)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppTheme.Colors.textPrimary)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
        }
    }
}

private struct AppleSignInButton: UIViewRepresentable {
    let isBusy: Bool
    let action: () async -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
        button.cornerRadius = 12
        button.addTarget(context.coordinator, action: #selector(Coordinator.didTap), for: .touchUpInside)
        return button
    }

    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        uiView.isEnabled = !isBusy
        uiView.alpha = isBusy ? 0.65 : 1.0
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    static func dismantleUIView(_ uiView: ASAuthorizationAppleIDButton, coordinator: Coordinator) {
        uiView.removeTarget(coordinator, action: #selector(Coordinator.didTap), for: .touchUpInside)
    }

    final class Coordinator: NSObject {
        private let action: () async -> Void

        init(action: @escaping () async -> Void) {
            self.action = action
        }

        @objc func didTap() {
            Task {
                await action()
            }
        }
    }
}

private struct GoogleMarkView: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: 26, height: 26)
            Text("G")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color(hex: "4285F4"))
        }
        .accessibilityHidden(true)
    }
}
