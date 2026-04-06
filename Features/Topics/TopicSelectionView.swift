import SwiftUI

struct TopicSelectionView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @StateObject private var viewModel = TopicSelectionViewModel()
    @State private var selectedTopic: Topic?
    @State private var selectedTopicAllowsRefresh = false
    @State private var showRecording = false
    @State private var showingPaywall = false
    @State private var pendingTopicAfterPurchase: Topic?
    @State private var pendingTopicAllowsRefresh = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose Your Topic")
                    .font(.title.bold())

                Text("What do you want to practice?")
                    .foregroundStyle(.secondary)

                PrimaryButton(title: "Surprise me", icon: "dice.fill") {
                    AppHaptics.tap()
                    let randomTopic = environment.topicService.randomTopic()
                    attemptStart(with: randomTopic, allowsRefresh: true)
                }

                ForEach(Topic.Category.allCases, id: \.self) { category in
                    if let topics = viewModel.groupedTopics[category], !topics.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            categoryHeader(category)

                            ForEach(viewModel.visibleTopics(for: category)) { topic in
                                Button {
                                    AppHaptics.tap()
                                    attemptStart(with: topic)
                                } label: {
                                    topicRow(topic)
                                }
                                .buttonStyle(.plain)
                            }

                            if viewModel.canLoadMore(category) {
                                BrandPillButton(title: "Show More") {
                                    AppHaptics.tap()
                                    viewModel.loadMore(for: category)
                                }
                            }
                        }
                    }
                }

                customTopicSection
            }
            .padding()
        }
        .background(AppTheme.Colors.background)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showRecording) {
            if let selectedTopic {
                RecordingView(topic: selectedTopic, allowsTopicRefresh: selectedTopicAllowsRefresh)
            }
        }
        .fullScreenCover(isPresented: $showingPaywall) {
            PaywallView(isDismissible: true) {
                continueAfterPurchase()
            }
        }
        .onAppear {
            viewModel.load(using: environment.topicService)
        }
        .onChange(of: viewModel.customTitle) { newValue in
            if newValue.count > 60 {
                viewModel.customTitle = String(newValue.prefix(60))
            }
        }
        .onChange(of: viewModel.customPrompt) { newValue in
            if newValue.count > 240 {
                viewModel.customPrompt = String(newValue.prefix(240))
            }
        }
    }

    private func attemptStart(with topic: Topic, allowsRefresh: Bool = false) {
        if subscriptionManager.canStartPractice {
            selectedTopic = topic
            selectedTopicAllowsRefresh = allowsRefresh
            showRecording = true
            return
        }

        pendingTopicAfterPurchase = topic
        pendingTopicAllowsRefresh = allowsRefresh
        showingPaywall = true
    }

    private func continueAfterPurchase() {
        guard let pendingTopicAfterPurchase else { return }
        selectedTopic = pendingTopicAfterPurchase
        selectedTopicAllowsRefresh = pendingTopicAllowsRefresh
        self.pendingTopicAfterPurchase = nil
        pendingTopicAllowsRefresh = false
        showRecording = true
    }

    @ViewBuilder
    private func categoryHeader(_ category: Topic.Category) -> some View {
        HStack(spacing: 8) {
            Image(systemName: category.icon)
                .foregroundStyle(AppTheme.Colors.brandYellow)
            Text(category.title)
                .font(.headline)
                .foregroundStyle(AppTheme.Colors.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color.white)
                .overlay(
                    Capsule()
                        .stroke(AppTheme.Colors.brandBorder.opacity(0.9), lineWidth: 1)
                )
        )
    }

    private func topicRow(_ topic: Topic) -> some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(AppTheme.Colors.brandYellow)
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: topic.symbolName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.Colors.brandYellow)
                        .frame(width: 18)

                    Text(topic.title)
                        .font(.headline)
                        .foregroundStyle(AppTheme.Colors.textPrimary)
                }
                Text(topic.prompt)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white)
        )
    }

    private var customTopicSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "pencil")
                    .foregroundStyle(AppTheme.Colors.brandYellow)
                Text("Custom Topic")
                    .font(.headline)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                TextField("Title", text: $viewModel.customTitle)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(hex: "F9F9F9"))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color(hex: "DDDDDD"), lineWidth: 1)
                            )
                    )
                Text("\(viewModel.customTitle.count)/60")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            VStack(alignment: .leading, spacing: 6) {
                TextField("Prompt", text: $viewModel.customPrompt, axis: .vertical)
                    .lineLimit(3...5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(hex: "F9F9F9"))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color(hex: "DDDDDD"), lineWidth: 1)
                            )
                    )
                Text("\(viewModel.customPrompt.count)/240")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            PrimaryButton(title: "Add custom topic", icon: "plus") {
                viewModel.addCustom(using: environment.topicService)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }
}
