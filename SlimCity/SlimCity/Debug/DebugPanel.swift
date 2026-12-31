#if DEBUG
import SwiftUI
import SlimCityCore

/// Developer-only debug menu (R29). DEBUG builds only. It adds resources, fast
/// forwards the clock, resets, and resets the seen hints. It never fakes whole
/// days and never edits paid progress.
struct DebugPanel: View {
    let viewModel: CityViewModel
    let container: AppContainer?

    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<ResourceType> = Set(ResourceType.allCases)
    @State private var customAmount = 50
    @State private var showResetConfirm = false
    @State private var status = ""
    @State private var instantBuild = false
    @State private var offsetHours = Int(DebugTimeOffset.seconds / 3600)

    var body: some View {
        NavigationStack {
            Form {
                Section("Add resource") {
                    chips
                    HStack(spacing: 8) {
                        ForEach([10, 100, 500], id: \.self) { n in
                            Button("+\(n)") { add(n) }
                                .buttonStyle(.borderedProminent)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(picked.isEmpty)
                    Stepper("Custom: \(customAmount)", value: $customAmount, in: 1...10_000, step: 10)
                    Button("Add \(customAmount) to each picked") { add(customAmount) }
                        .disabled(picked.isEmpty)
                    Text("The quick buttons add at once to every picked resource.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Time") {
                    Button("Fast forward 1 hour") {
                        Task {
                            await container?.debugFastForward(hours: 1)
                            offsetHours = Int(DebugTimeOffset.seconds / 3600)
                            status = "Moved the game clock forward 1 hour and synced."
                        }
                    }
                    .disabled(container == nil)
                    Button("Sync now") { Task { await container?.syncNow(); status = "Synced." } }
                        .disabled(container == nil)
                    Text("Game clock is \(offsetHours) h ahead of the real clock.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Only forward. The offset is kept across launches and cleared by Reset all, so the log never sees time go backwards.")
                        .font(.footnote).foregroundStyle(.secondary)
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
                Section {
                    Button("Reset seen hints") { viewModel.debugResetHints() }
                    Button("Reset all", role: .destructive) { showResetConfirm = true }
                        .confirmationDialog("Reset the city?", isPresented: $showResetConfirm, titleVisibility: .visible) {
                            Button("Reset everything", role: .destructive) {
                                container?.debugResetFeed()
                                container?.debugResetTime()
                                offsetHours = 0
                                viewModel.debugReset()
                                viewModel.beginPlacement(GameData.hallID)
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Wipes the city, the log, paid progress, seen hints and the clock offset. This can't be undone.")
                        }
                }
            }
            .navigationTitle("Debug Menu")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    /// One toggle chip per resource. Tap to pick or drop it.
    private var chips: some View {
        HStack(spacing: 8) {
            ForEach(ResourceType.allCases, id: \.self) { type in
                let on = picked.contains(type)
                Button {
                    if on { picked.remove(type) } else { picked.insert(type) }
                } label: {
                    Text(type.rawValue.capitalized)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(on ? Color.accentColor : Color.secondary.opacity(0.2), in: Capsule())
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func add(_ amount: Int) {
        for type in ResourceType.allCases where picked.contains(type) {
            viewModel.debugAdd(type, amount: Decimal(amount))
        }
    }
}
#endif
