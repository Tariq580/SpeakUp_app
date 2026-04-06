import SwiftUI

import FirebaseAuth

@main
struct SpeakUpApp: App {
    @UIApplicationDelegateAdaptor(FirebaseAppDelegate.self) var firebaseDelegate

    @StateObject private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(environment)
                .environmentObject(environment.recordingService)
                .environmentObject(environment.sessionController)
                .environmentObject(environment.subscriptionManager)
                .tint(AppTheme.Colors.brandYellow)
                .task {
                    await environment.subscriptionManager.loadProduct()
                    _ = await environment.subscriptionManager.refreshEntitlements()
                    await environment.sessionController.bootstrap()
                }
                .preferredColorScheme(.light)
                .onOpenURL { url in
                    _ = Auth.auth().canHandle(url)
                }
        }
    }
}
