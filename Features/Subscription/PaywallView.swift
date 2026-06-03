import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var sessionController: AppSessionController
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) private var dismiss

    let isDismissible: Bool
    let message: String?
    let onUnlocked: (() -> Void)?

    @State private var toastMessage: String?

    init(isDismissible: Bool = true, message: String? = nil, onUnlocked: (() -> Void)? = nil) {
        self.isDismissible = isDismissible
        self.message = message
        self.onUnlocked = onUnlocked
    }

    private var privacyURL: URL {
        environment.config.privacyPolicyURL ?? URL(string: "https://tariq580.github.io/speakup_privacy/")!
    }

    private var termsURL: URL {
        environment.config.termsURL ?? URL(string: "https://tariq580.github.io/speakup_privacy/terms.html")!
    }

    private var purchaseTitle: String {
        if let product = subscriptionManager.product {
            return "Start for \(product.displayPrice) / month"
        }
        if subscriptionManager.isLoadingProduct {
            return "Loading monthly plan..."
        }
        return "Subscription unavailable"
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topTrailing) {
                Color(hex: "F0F2F5")
                    .ignoresSafeArea()

                VStack(spacing: 24) {
                    Spacer(minLength: 18)

                    Image("PaywallIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 6)

                    VStack(spacing: 10) {
                        Text("SpeakUp. Speak better.")
                            .font(.system(size: 30, weight: .bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(AppTheme.Colors.textPrimary)

                        Text(message ?? "One monthly plan. Unlimited speaking practice with AI feedback on every session.")
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(AppTheme.Colors.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        benefitRow("Unlimited practice sessions")
                        benefitRow("Detailed AI feedback on every speech")
                        benefitRow("Track your progress over time")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.white)
                    )

                    PrimaryButton(title: purchaseTitle, icon: "sparkles") {
                        purchase()
                    }
                    .disabled(subscriptionManager.product == nil || sessionController.isBusy)
                    .opacity(subscriptionManager.product == nil ? 0.65 : 1)

                    Text("Cancel anytime in your iPhone Settings")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button("Restore Purchases") {
                        restorePurchases()
                    }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.Colors.textPrimary)

                    Spacer()

                    HStack(spacing: 20) {
                        Link("Privacy Policy", destination: privacyURL)
                        Link("Terms of Use", destination: termsURL)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 16)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)

                if isDismissible {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.white.opacity(0.9)))
                    }
                    .padding(.top, 16)
                    .padding(.trailing, 16)
                }
            }
            .overlay(alignment: .bottom) {
                if let toastMessage {
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.82))
                        )
                        .padding(.bottom, 28)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .task {
                await subscriptionManager.loadProduct()
            }
        }
    }

    private func benefitRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color(hex: "E8A000"))
                .padding(.top, 1)
            Text(text)
                .font(.body.weight(.medium))
                .foregroundStyle(AppTheme.Colors.textPrimary)
        }
    }

    private func purchase() {
        Task {
            let unlocked = await sessionController.purchase(productId: SubscriptionManager.productID)
            if unlocked {
                onUnlocked?()
                dismiss()
            }
        }
    }

    private func restorePurchases() {
        Task {
            let restored = await sessionController.restorePurchases()
            showToast(restored ? "Purchases restored." : "No purchases found.")
            if restored {
                onUnlocked?()
                dismiss()
            }
        }
    }

    private func showToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }

        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }
}
