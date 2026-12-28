#if DEBUG
import SwiftUI
import SlimCityCore

/// Developer-only debug menu (R29). DEBUG builds only. It fakes progress inside
/// today, adds resources, resets, and resets the seen hints. It never fakes
/// whole days and never edits paid progress.
struct DebugPanel: View {
    let viewModel: CityViewModel
    let container: AppContainer?

    @Environment(\.dismiss) private var dismiss
    @State private var creditType: ResourceType = .wood
    @State private var creditAmount = 10
    @State private var progress = 25
    @State private var showResetConfirm = false
    @State private var status = ""
    @State private var instantBuild = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Health feed") {
                    Toggle("Use fake feed", isOn: Binding(
                        get: { container?.useFakeFeed ?? false },
                        set: { container?.setUseFakeFeed($0) }))
                        .disabled(container == nil)
                    Stepper("Progress: \(progress)% of every ring", value: $progress, in: 5...100, step: 5)
                    Button("Add fake progress, then sync") {
                        Task {
                            container?.debugActions?.addFakeProgress(Decimal(progress) / 100)
                            await container?.syncNow()
                            status = "Synced."
                        }
                    }
                    .disabled(container?.useFakeFeed != true)
                    Button("Sync now") { Task { await container?.syncNow(); status = "Synced." } }
                        .disabled(container == nil)
                    if !status.isEmpty { Text(status).font(.footnote).foregroundStyle(.secondary) }
                }
                Section("Construction (R9)") {
                    Toggle("Instant build", isOn: Binding(
                        get: { instantBuild },
                        set: { instantBuild = $0; viewModel.setInstantBuild($0) }))
                    Text("Placing takes the full cost from the stockpile and the building is ready at once. Off by default.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .onAppear { instantBuild = viewModel.constructionMode == .instant }
                Section("Frame rate (task 6.6)") {
                    Button("Load 30-building scene and measure 10 s") { Task { await container?.runStressTest() } }
                        .disabled(container == nil)
                    if let text = container?.stressResult, !text.isEmpty { Text(text).font(.caption2.monospaced()) }
                }
                Section("Add resource") {
                    Picker("Type", selection: $creditType) {
                        ForEach(ResourceType.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    Stepper("Amount: \(creditAmount)", value: $creditAmount, in: 1...10_000, step: 10)
                    Button("Add \(creditAmount) \(creditType.rawValue)") {
                        viewModel.debugAdd(creditType, amount: Decimal(creditAmount))
                    }
                }
                Section {
                    Button("Reset seen hints") { viewModel.debugResetHints() }
                    Button("Reset all", role: .destructive) { showResetConfirm = true }
                        .confirmationDialog("Reset the city?", isPresented: $showResetConfirm, titleVisibility: .visible) {
                            Button("Reset everything", role: .destructive) {
                                container?.debugResetFeed()
                                viewModel.debugReset()
                                viewModel.beginPlacement(GameData.hallID)
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Wipes the city, the log, paid progress and seen hints. This can't be undone.")
                        }
                }
            }
            .navigationTitle("Debug Menu")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
#endif
