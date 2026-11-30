import SwiftUI

/// Root content for the iOS app. Hosts the city screen; app-level wiring
/// (persistence, live sync, notifications) is assembled in `AppContainer`.
struct ContentView: View {
    @State private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        screen
            .task { await container.onForeground() }
            .onChange(of: scenePhase) { _, phase in
                container.appIsActive = phase == .active
                // Sync again each time the app returns to the foreground (R17.3, R27.1).
                if phase == .active { Task { await container.onForeground() } }
            }
    }

    @ViewBuilder
    private var screen: some View {
        #if DEBUG
        CityScreen(viewModel: container.cityViewModel, container: container)
        #else
        CityScreen(viewModel: container.cityViewModel)
        #endif
    }
}
