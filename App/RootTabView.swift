import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var sessionController: AppSessionController

    @State private var selectedTab: AppTab = .home
    @State private var showOnboarding = false
    @State private var isResolvingOnboarding = false

    enum AppTab: Hashable {
        case home
        case history
        case profile
    }

    private var onboardingResolutionID: String {
        let userID = sessionController.authSession?.user.id ?? "signed-out"
        return "\(sessionController.isBootstrapping)-\(userID)"
    }

    private var reminderSyncID: String {
        sessionController.authSession?.user.id ?? "signed-out"
    }

    var body: some View {
        Group {
            if sessionController.isBootstrapping || (sessionController.authSession != nil && isResolvingOnboarding) {
                ProgressView("Loading SpeakUp...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppTheme.Colors.background.ignoresSafeArea())
            } else if sessionController.authSession == nil {
                AuthGateView()
            } else if showOnboarding {
                OnboardingFlowView {
                    showOnboarding = false
                    Task {
                        await sessionController.completeOnboardingForCurrentUser()
                    }
                }
            } else {
                ZStack(alignment: .top) {
                    TabView(selection: $selectedTab) {
                        HomeView()
                            .tabItem {
                                Label("Home", systemImage: "house.fill")
                            }
                            .tag(AppTab.home)

                        HistoryView()
                            .tabItem {
                                Label("History", systemImage: "clock.fill")
                            }
                            .tag(AppTab.history)

                        ProfileView {
                            selectedTab = .history
                        }
                        .tabItem {
                            Label("Profile", systemImage: "person.crop.circle.fill")
                        }
                        .tag(AppTab.profile)
                    }
                    .tint(AppTheme.Colors.brandYellow)
                    .background(AppTheme.Colors.background.ignoresSafeArea())

                    if sessionController.isSyncingCloud {
                        syncBanner(
                            icon: "arrow.triangle.2.circlepath",
                            text: "Syncing cloud data...",
                            tint: AppTheme.Colors.primary,
                            retry: nil
                        )
                    } else if let syncError = sessionController.cloudSyncErrorMessage {
                        syncBanner(
                            icon: "exclamationmark.triangle.fill",
                            text: syncError,
                            tint: AppTheme.Colors.warning
                        ) {
                            Task {
                                await sessionController.retryCloudSync()
                            }
                        }
                    }
                }
            }
        }
        .task(id: onboardingResolutionID) {
            await resolveOnboardingState()
        }
        .task(id: reminderSyncID) {
            await syncSavedDailyReminder()
        }
        .alert("Account", isPresented: Binding(get: { sessionController.errorMessage != nil }, set: { _ in sessionController.clearError() })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(sessionController.errorMessage ?? "")
        }
    }

    private func resolveOnboardingState() async {
        guard !sessionController.isBootstrapping else { return }
        guard sessionController.authSession != nil else {
            isResolvingOnboarding = false
            showOnboarding = false
            return
        }

        isResolvingOnboarding = true
        let shouldShowOnboarding = await sessionController.shouldShowOnboardingForCurrentUser()
        showOnboarding = shouldShowOnboarding
        isResolvingOnboarding = false
    }

    private func syncSavedDailyReminder() async {
        guard sessionController.authSession != nil else {
            await environment.reminderService.cancelDailyReminder()
            return
        }

        let settings = environment.settingsStore.load()
        guard settings.dailyReminderEnabled else {
            await environment.reminderService.cancelDailyReminder()
            return
        }

        let granted = await environment.reminderService.requestPermission()
        guard granted else { return }
        try? await environment.reminderService.scheduleDailyReminder(
            hour: settings.reminderHour,
            minute: settings.reminderMinute
        )
    }

    @ViewBuilder
    private func syncBanner(
        icon: String,
        text: String,
        tint: Color,
        retry: (() -> Void)?
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)

            Text(text)
                .font(.footnote)
                .lineLimit(2)

            Spacer(minLength: 8)

            if let retry {
                Button("Retry") {
                    retry()
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground).opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(tint.opacity(0.4), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 4)
    }
}

private struct OnboardingFlowView: View {
    let onFinish: () -> Void

    @State private var currentPage = 0

    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 28)

                TabView(selection: $currentPage) {
                    onboardingPage(
                        icon: "mic.fill",
                        title: "Welcome to SpeakUp",
                        subtitle: "Your personal AI public speaking coach"
                    )
                    .tag(0)

                    onboardingPage(
                        icon: "waveform",
                        title: "Record. Analyze. Improve.",
                        subtitle: "Speak on any topic, get instant AI feedback on your pace, clarity, and filler words"
                    )
                    .tag(1)

                    onboardingPage(
                        icon: "star.fill",
                        title: "You get 1 free session",
                        subtitle: "Try SpeakUp free — no credit card needed. Upgrade anytime to unlock unlimited sessions."
                    )
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(index == currentPage ? AppTheme.Colors.brandYellow : AppTheme.Colors.brandBorder)
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.top, 12)

                Spacer(minLength: 12)

                PrimaryButton(title: currentPage == 2 ? "Let's Go" : "Next", icon: nil) {
                    if currentPage == 2 {
                        onFinish()
                    } else {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentPage += 1
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 34)
            }
        }
    }

    private func onboardingPage(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 22) {
            Spacer()

            Image(systemName: icon)
                .font(.system(size: 72, weight: .regular))
                .foregroundStyle(AppTheme.Colors.brandYellow)

            VStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(AppTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)

                Text(subtitle)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(AppTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 34)
            }

            Spacer()
        }
        .padding(.top, 36)
    }
}
