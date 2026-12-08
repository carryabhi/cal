import SwiftUI

@main
struct CalcVaultApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
        }
    }
}

/// Decides what is on screen: first-time setup, the calculator, or the unlocked vault.
struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if !appState.hasPasscode {
                SetupView()
            } else if let vault = appState.vault {
                VaultView()
                    .environmentObject(vault)
            } else {
                CalculatorView()
            }

            // While the vault is open, cover it with a fake calculator whenever the
            // app is not active, so the app switcher never shows your private data.
            if appState.vault != nil && scenePhase != .active {
                CalculatorView(interactive: false)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, newPhase in
            // Leaving the app always locks the vault and returns to the calculator.
            if newPhase == .background {
                appState.lock()
            }
        }
    }
}
