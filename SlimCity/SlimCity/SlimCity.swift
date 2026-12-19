import SwiftUI

@main struct SlimCity: App {
    /// Built at launch, not when the first view appears: a Health background
    /// wake launches the app with no window, and the observer must exist then.
    private let container: AppContainer

    init() {
        let container = AppContainer()
        self.container = container
        container.startObservingIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(container: container)
        }
    }
}
