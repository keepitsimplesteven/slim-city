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
    @State private var picked: Set<ResourceType> = []
    @State private var speedIndex = DebugPanel.speedIndex(for: BuildSpeed.scale)
    @State private var showResetConfirm = false
    @State private var status = ""
    @State private var instantBuild = false
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Add resource") {
                    chips
                    HStack(spacing: 8) {
                        ForEach([10, 100, 1000], id: \.self) { n in
                            Button("+\(n)") { add(n) }
                                .buttonStyle(.borderedProminent)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(picked.isEmpty)
                    Text("The quick buttons add at once to every picked resource.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Build speed") {
                    Slider(value: Binding(
                        get: { Double(speedIndex) },
                        set: { speedIndex = Int($0.rounded()); container?.debugSetBuildSpeed(Self.speeds[speedIndex]) }),
                           in: 0...Double(Self.speeds.count - 1), step: 1)
                    Text("Workers build at \(Self.label(Self.speeds[speedIndex])) normal speed.")
                        .font(.footnote)
                    Text("Only changes how fast workers pull stock onto builds. The clock, the log and earning are not touched. Kept across launches.")
                        .font(.footnote).foregroundStyle(.secondary)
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
                Section {
                    Button("Reset seen hints") { viewModel.debugResetHints() }
                    Button("Reset all", role: .destructive) { showResetConfirm = true }
                        .confirmationDialog("Reset the city?", isPresented: $showResetConfirm, titleVisibility: .visible) {
                            Button("Reset everything", role: .destructive) {
                                container?.debugResetFeed()
                                container?.debugSetBuildSpeed(1)
                                speedIndex = Self.speedIndex(for: 1)
                                viewModel.debugReset()
                                viewModel.beginPlacement(GameData.hallID)
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Wipes the city, the log, paid progress, seen hints and the build speed. This can't be undone.")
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

    static let speeds: [Double] = [0.25, 0.5, 1, 2, 5, 10, 50, 100, 500]

    static func speedIndex(for scale: Decimal) -> Int {
        let v = NSDecimalNumber(decimal: scale).doubleValue
        return speeds.enumerated().min { abs($0.element - v) < abs($1.element - v) }?.offset ?? 2
    }

    static func label(_ v: Double) -> String { v < 1 ? String(format: "%.2gx", v) : "\(Int(v))x" }

    private func add(_ amount: Int) {
        for type in ResourceType.allCases where picked.contains(type) {
            viewModel.debugAdd(type, amount: Decimal(amount))
        }
    }
}
#endif
