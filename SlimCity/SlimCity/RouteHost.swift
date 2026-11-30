import SwiftUI
import SlimCityCore

/// Draws whatever the `Router` says is showing. One sheet, switched on the
/// route (D9). The bodies here are bare placeholders that exercise the view
/// model intents; the real carousel, sheets, popovers, modal and drawer are
/// stack-4 work (5.4 to 5.10).
struct RouteHost: ViewModifier {
    let viewModel: CityViewModel

    private var router: Router { viewModel.router }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(
                get: { router.current != nil },
                set: { if !$0 { router.dismiss() } }
            )) {
                if let route = router.current {
                    RouteBody(route: route, viewModel: viewModel)
                        .presentationDetents([.medium, .large])
                        .interactiveDismissDisabled(route == .blocked)
                }
            }
    }
}

private struct RouteBody: View {
    let route: Route
    let viewModel: CityViewModel

    var body: some View {
        switch route {
        case .buildCarousel:
            List(viewModel.menu) { entry in
                Button {
                    viewModel.beginPlacement(entry.id)
                } label: {
                    HStack {
                        Text(entry.definition.displayName)
                        Spacer()
                        if let level = entry.lockedUntilLevel {
                            Text("Hall level \(level)").foregroundStyle(.secondary)
                        } else {
                            Text(Self.cost(entry.cost)).foregroundStyle(entry.affordable ? Color.primary : Color.red)
                        }
                    }
                }
                .disabled(entry.lockedUntilLevel != nil)
            }
        case .buildingSheet(let id, _):
            BuildingSheetStub(id: id, viewModel: viewModel)
        case .collected(let payload):
            VStack(spacing: 12) {
                Text("Collected").font(.title2.bold())
                Text(Self.cost(payload.gained))
                if payload.foodEaten > 0 { Text("Food eaten: \(NSDecimalNumber(decimal: payload.foodEaten).intValue)") }
                Button("OK") { viewModel.dismissCollected() }
            }.padding()
        case .dialog(let hint):
            VStack(spacing: 12) {
                Text(hint.text)
                Button("Got it") { viewModel.gotIt(hint) }
                Button("Don't show tips") { viewModel.turnTipsOff() }
            }.padding()
        case .drawer(.notificationAsk):
            VStack(spacing: 12) {
                Text("Get a ping when a build is ready or food runs short?")
                Button("Allow") {
                    Task {
                        _ = await viewModel.requestNotifications?()
                        viewModel.notificationAskAnswered()
                    }
                }
                Button("Not now") { viewModel.notificationAskAnswered() }
            }.padding()
        case .blocked:
            VStack(spacing: 12) {
                Text("Slim City needs Health access").font(.title2.bold())
                Text("Check Settings > Health > Slim City.")
            }.padding()
        case .resourcePopover, .peoplePopover, .syncPopover, .settings, .fullScreen:
            Text("Coming in the UI stack.").padding()
        }
    }

    static func cost(_ bundle: ResourceBundle) -> String {
        ResourceType.allCases
            .filter { bundle[$0] > 0 }
            .map { "\($0.rawValue) \(bundle.display($0))" }
            .joined(separator: "  ")
    }
}

/// A plain building sheet so the intents can be driven by hand.
private struct BuildingSheetStub: View {
    let id: UUID
    let viewModel: CityViewModel

    var body: some View {
        if let b = viewModel.state.building(id), let def = viewModel.definition(of: b) {
            VStack(spacing: 12) {
                Text(def.displayName).font(.title2.bold())
                Text("Status: \(b.status.rawValue)")
                if let s = b.scaffold {
                    Text("Workers: \(s.workers)")
                    HStack {
                        Button("-") { viewModel.removeWorker(id) }
                        Button("+") { viewModel.addWorker(id) }
                    }
                    Button("Cancel build", role: .destructive) { viewModel.cancelConstruction(id) }
                }
                if b.status == .ready || b.scaffold?.ready == true {
                    Button("Open !") { viewModel.openBuilding(id) }
                }
                if b.status == .open, def.workerCapacity > 0 {
                    Text("People: \(b.stationed)")
                    HStack {
                        Button("-") { viewModel.removeStationed(id) }
                        Button("+") { viewModel.addStationed(id) }
                    }
                }
                if b.status == .open, b.scaffold == nil, !def.upgrades.isEmpty {
                    Button("Upgrade") { viewModel.startUpgrade(id) }
                }
                Button("Edit") { viewModel.beginEdit(id) }
            }.padding()
        } else {
            Text("That building is gone.").padding()
        }
    }
}
