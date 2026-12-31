import SwiftUI
import SlimCityCore

/// The city screen (R24): the isometric scene is home. Everything else is a
/// sheet, popover, modal or drawer over it, opened through the one `Router`.
/// Chrome is the Kenney skin (`KUI`).
struct CityScreen: View {
    let viewModel: CityViewModel
    #if DEBUG
    let container: AppContainer?
    @State private var showDebugPanel = false
    #endif

    var body: some View {
        ZStack {
            #if canImport(UIKit)
            CitySceneView(viewModel: viewModel)
                .ignoresSafeArea()
            #else
            Color.gray.opacity(0.2).ignoresSafeArea()
            #endif

            VStack(spacing: 8) {
                HeaderView(viewModel: viewModel)
                if !viewModel.needsFirstRun, let note = viewModel.syncNote {
                    Text(note)
                        .font(KUI.footnote)
                        .multilineTextAlignment(.center)
                        .kuiPanel(.parchment, padding: 10)
                }
                Spacer()
                if let error = viewModel.lastError {
                    Text(Self.message(error))
                        .font(KUI.subheadline.bold())
                        .kuiPanel(.parchment, padding: 12)
                }
                bottom
            }
            .padding()

            #if DEBUG
            VStack {
                HStack {
                    Spacer()
                    Button { showDebugPanel = true } label: { Image(systemName: "ladybug.fill") }
                    .buttonStyle(KRoundButtonStyle(size: 40, dark: true))
                    .accessibilityIdentifier("debug-menu-button")
                }
                Spacer()
            }
            .padding(.top, 110).padding(.trailing, 12)
            #endif
        }
        .kuiText()
        .overlayPreferenceValue(HintTargetsKey.self) { targets in
            RouteOverlays(viewModel: viewModel, targets: targets)
        }
        .modifier(RouteSheets(viewModel: viewModel))
        #if DEBUG
        .sheet(isPresented: $showDebugPanel) {
            DebugPanel(viewModel: viewModel, container: container)
        }
        #endif
        .task { viewModel.ensureGhostHall() }
    }

    /// Footer (R24.3): Build and Edit. The carousel rises in its place.
    @ViewBuilder private var bottom: some View {
        if viewModel.router.current == .buildCarousel {
            BuildCarouselView(viewModel: viewModel)
        } else if viewModel.editPicking {
            HStack(spacing: 12) {
                Text("Tap a building to edit")
                Button("Cancel") { viewModel.cancelEditPicking() }.buttonStyle(.kuiCompact)
            }
            .kuiPanel(.parchment, padding: 10)
        } else if viewModel.preview == nil, viewModel.editingID == nil, !viewModel.needsFirstRun {
            HStack(spacing: 12) {
                Button("Build") { viewModel.router.present(.buildCarousel) }
                Button("Edit") { viewModel.beginEditPicking() }
                    .disabled(viewModel.state.buildings.isEmpty)
                Button("Summary") { viewModel.openDailySummary() }
                    .accessibilityLabel("Daily summary")
            }
            .buttonStyle(.kui)
        }
    }

    static func message(_ error: PlacementError) -> String {
        switch error {
        case .unknownBuilding: return "Unknown building."
        case .unknownUpgrade: return "Unknown upgrade."
        case .notFound: return "That building is gone."
        case .locked(let level): return "Unlocks at Hall level \(level)."
        case .notEnoughResources: return "Not enough resources."
        case .tooManyScaffolds: return "Too many builds at once. Finish one first."
        case .outOfBounds: return "That is off the grid."
        case .overlap: return "Something is already there."
        case .terrain: return "That cannot be built on this ground."
        case .hallLimit: return "Only one Village Hall."
        case .limitReached: return "Only one of these per city."
        case .needsBuildings(let ids): return "Needs: \(ids.joined(separator: ", "))."
        case .upgradeInProgress: return "An upgrade is already running."
        case .upgradeUnavailable: return "That upgrade is not available."
        case .noNextUpgrade: return "Nothing left to upgrade."
        case .hallNotDeletable: return "The Village Hall cannot be deleted."
        case .wrongStatus: return "Not possible right now."
        case .noWorkersFree: return "No free people."
        case .workerLimit: return "At the worker limit."
        }
    }
}
