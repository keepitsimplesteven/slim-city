import SwiftUI
import SlimCityCore

/// The one building sheet (R22). The body changes with the building's state:
/// scaffold, ready, open, stub. An open building with an upgrade running shows
/// the open body plus the upgrade progress part below it. Kenney skin (`KUI`).
struct BuildingSheetView: View {
    let viewModel: CityViewModel
    let id: UUID
    let part: SheetPart?

    @State private var confirmCancel = false
    @State private var showUpgrades = false

    var body: some View {
        if let b = viewModel.displayState.building(id), let def = viewModel.definition(of: b) {
            let model = viewModel.sheetModel(for: b)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(def.displayName).font(KUI.title)
                        if model.kind == .stub { Text("Coming soon").foregroundStyle(KUI.inkSoft) }
                        // New buildings open on their own (R11). Only a finished upgrade waits for the tap.
                        if model.upgradeReady { readyPart(b).id(SheetPart.open.rawValue) }
                        if model.kind == .scaffold { scaffoldPart(b, title: "Building") }
                        if model.kind == .open { featureBody(def) }
                        if model.kind == .open || model.kind == .stub { openCard(b, def, model) }
                        if model.upgradeInProgress, let s = b.scaffold { scaffoldPart(b, scaffold: s, title: "Upgrade").id(SheetPart.upgrade.rawValue) }
                    }
                    .padding(20)
                }
                .onAppear {
                    if let part { DispatchQueue.main.async { proxy.scrollTo(part.rawValue, anchor: .top) } }
                }
            }
            .presentationDetents([.medium, .large])
            .overlay {
                if confirmCancel {
                    KDialog(
                        title: "Cancel this build?",
                        message: "What is on this build goes back to your stockpile.",
                        actions: [
                            KDialogAction(title: "Cancel build", kind: .red) {
                                confirmCancel = false
                                viewModel.cancelConstruction(id)
                            },
                            KDialogAction(title: "Keep building") { confirmCancel = false },
                        ],
                        onDismiss: { confirmCancel = false })
                }
            }
            .animation(.easeOut(duration: 0.15), value: confirmCancel)
        } else {
            Text("That building is gone.").padding()
        }
    }

    // MARK: Ready

    private func readyPart(_ b: PlacedBuilding) -> some View {
        Button { viewModel.openBuilding(id) } label: { Label("Open it", systemImage: "exclamationmark.circle.fill") }
            .buttonStyle(.kui)
    }

    // MARK: Scaffold and upgrade progress (R22.2, R22.5)

    private func scaffoldPart(_ b: PlacedBuilding, scaffold: Scaffold? = nil, title: String) -> some View {
        let s = scaffold ?? b.scaffold ?? Scaffold(target: .newBuilding, cost: .zero)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(KUI.headline)
            ForEach(ResourceType.allCases.filter { s.cost[$0] > 0 }, id: \.self) { type in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        ResourceIcon(type: type, data: viewModel.data, size: 16)
                        Text("\(viewModel.data.rule(for: type)?.displayName ?? type.rawValue.capitalized): \(s.gathered.display(type)) of \(s.cost.display(type))")
                    }
                    KProgressBar(progress: ringProgress(s, type), color: Self.barColor(type))
                }
            }
            if let line = viewModel.scaffoldStatus(s).line { Text(line).font(KUI.subheadline) }
            let causes = viewModel.recentCauses(for: id)
            if !causes.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Latest").font(KUI.caption.bold())
                    ForEach(causes, id: \.self) { Text($0).font(KUI.caption).foregroundStyle(KUI.inkSoft) }
                }
            }
            HStack(spacing: 10) {
                Text("Workers: \(s.workers)")
                Button { viewModel.removeWorker(id) } label: { Image(systemName: "minus") }.buttonStyle(.kuiRound)
                    .accessibilityLabel("Remove a worker")
                Button { viewModel.addWorker(id) } label: { Image(systemName: "plus") }.buttonStyle(.kuiRound)
                    .accessibilityLabel("Add a worker")
            }
            .id(SheetPart.workers.rawValue)
            if let message = viewModel.lastError.map { CityScreen.message($0) } { Text(message).font(KUI.footnote).foregroundStyle(KUI.danger) }
            Button(title == "Upgrade" ? "Cancel upgrade" : "Cancel", role: .destructive) { confirmCancel = true }
                .buttonStyle(KButtonStyle(kind: .red, compact: true))
        }
    }

    private func ringProgress(_ s: Scaffold, _ type: ResourceType) -> Double {
        let cost = s.cost[type]
        guard cost > 0 else { return 0 }
        return NSDecimalNumber(decimal: s.gathered[type] / cost).doubleValue
    }

    /// The same colors as SwiftUI tints, for the rings on the buildings.
    static func barTint(_ type: ResourceType) -> Color {
        switch barColor(type) {
        case .red: return Color(red: 0.85, green: 0.33, blue: 0.3)
        case .green: return Color(red: 0.42, green: 0.72, blue: 0.3)
        case .blue: return Color(red: 0.3, green: 0.58, blue: 0.86)
        }
    }

    /// Bars follow the ring colors: food red, wood green, stone blue. Gold has no bar color, so blue.
    static func barColor(_ type: ResourceType) -> KProgressBar.KBarColor {
        switch type {
        case .food: return .red
        case .wood: return .green
        case .stone, .gold: return .blue
        }
    }

    // MARK: Town features (town R1.1)

    /// The screen of an open building whose `featureId` is registered. A missing model draws nothing.
    @ViewBuilder
    private func featureBody(_ def: BuildingDefinition) -> some View {
        switch def.featureId {
        case "marketplace":
            if let m = viewModel.marketplaceModel { MarketplaceView(model: m, data: viewModel.data) }
        case "missionBoard":
            if let m = viewModel.missionBoardModel { MissionBoardView(model: m, data: viewModel.data) }
        case "dock":
            if let m = viewModel.dockModel { DockView(model: m, data: viewModel.data) }
        default:
            EmptyView()
        }
    }

    // MARK: Open card (R22.4)

    private func openCard(_ b: PlacedBuilding, _ def: BuildingDefinition, _ model: SheetModel) -> some View {
        let people = People.summary(viewModel.state, data: viewModel.data)
        let capacity = EffectsEngine.capacity(
            of: b, in: viewModel.state, catalog: viewModel.data.catalog,
            layout: CityLayout.make(viewModel.state, data: viewModel.data))
        return VStack(alignment: .leading, spacing: 10) {
            // Terrain and connection (R8.4). Plain text slots.
            if let line = model.terrainLine { Text(line) }
            if let connected = model.isConnected {
                Text(connected ? "Connected to the Village Hall" : "Not connected to the Village Hall")
            }
            let effects = (def.effects + b.upgradesOwned.compactMap { def.upgrade($0) }.flatMap(\.effects))
            if !effects.isEmpty {
                Text("Effects").font(KUI.headline)
                ForEach(Array(effects.enumerated()), id: \.offset) { _, e in Text(EffectText.describe(e)) }
            }
            if capacity > 0 {
                HStack(spacing: 10) {
                    Text("People: \(b.stationed) of \(capacity)  (free: \(people.free))")
                    Button { viewModel.removeStationed(id) } label: { Image(systemName: "minus") }.buttonStyle(.kuiRound)
                        .accessibilityLabel("Remove a person")
                    Button { viewModel.addStationed(id) } label: { Image(systemName: "plus") }.buttonStyle(.kuiRound)
                        .accessibilityLabel("Add a person")
                }
                .id(SheetPart.people.rawValue)
            }
            HStack(spacing: 10) {
                Button("Edit") { viewModel.beginEdit(id) }
                if !model.upgradeInProgress && !model.upgradeReady && !def.upgrades.isEmpty {
                    Button("Upgrade") { showUpgrades.toggle() }
                }
            }
            .buttonStyle(.kui)
            if showUpgrades { upgradeMenu() }
        }
    }

    private func upgradeMenu() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(viewModel.upgradeChoices(for: id)) { choice in
                VStack(alignment: .leading, spacing: 2) {
                    Button { viewModel.startUpgrade(id, node: choice.id); showUpgrades = false } label: {
                        Text("\(choice.title)  \(ResourceText.cost(choice.node.cost))")
                    }
                    .buttonStyle(.kuiCompact)
                    .disabled(choice.blockedBy != nil)
                    ForEach(choice.unlocks, id: \.self) { line in
                        Text(line).font(KUI.footnote)
                    }
                    if !choice.needs.isEmpty {
                        Text("Needs: \(choice.needs.joined(separator: ", "))").font(KUI.footnote)
                    }
                    if let why = choice.blockedBy { Text(CityScreen.message(why)).font(KUI.footnote).foregroundStyle(KUI.inkSoft) }
                }
            }
        }
    }
}

/// A plain progress ring.
struct RingView: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle().stroke(lineWidth: 4).opacity(0.25)
            Circle().trim(from: 0, to: min(max(progress, 0), 1)).stroke(style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
