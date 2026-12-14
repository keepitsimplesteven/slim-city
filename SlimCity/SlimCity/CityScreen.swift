import SwiftUI
import SlimCityCore

/// The city screen: the isometric scene with a plain header, a footer and a
/// placement bar. Presentations come from the `Router` and are drawn by
/// `RouteHost`.
///
/// This is a bare-bones frame so the app builds and runs on the new Core. The
/// real header slots, popovers, carousel and sheets are stack-4 work (tasks
/// 5.3 to 5.8). No styling decisions are made here.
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

            VStack {
                HeaderBar(model: viewModel.header)
                Spacer()
                if let error = viewModel.lastError {
                    Text(Self.message(error))
                        .font(.subheadline.bold())
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                FooterBar(viewModel: viewModel)
            }
            .padding()

            #if DEBUG
            VStack {
                HStack {
                    Spacer()
                    Button { showDebugPanel = true } label: {
                        Image(systemName: "ladybug.fill")
                            .font(.title3).padding(10)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("debug-menu-button")
                }
                Spacer()
            }
            .padding(.top, 64).padding(.trailing, 12)
            #endif
        }
        .modifier(RouteHost(viewModel: viewModel))
        #if DEBUG
        .sheet(isPresented: $showDebugPanel) {
            DebugPanel(viewModel: viewModel, container: container)
        }
        #endif
        .onAppear {
            if viewModel.needsFirstRun, viewModel.preview == nil { viewModel.beginPlacement(GameData.hallID) }
        }
    }

    static func message(_ error: PlacementError) -> String {
        switch error {
        case .unknownBuilding: return "Unknown building."
        case .unknownUpgrade: return "Unknown upgrade."
        case .notFound: return "That building is gone."
        case .locked(let level): return "Unlocks at Hall level \(level)."
        case .notEnoughResources: return "Not enough resources."
        case .outOfBounds: return "That is off the grid."
        case .overlap: return "Something is already there."
        case .hallLimit: return "Only one Village Hall."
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

/// Header: four resources, people used/total, and the sync age. Slots only.
struct HeaderBar: View {
    let model: HeaderModel

    var body: some View {
        HStack(spacing: 14) {
            ForEach(ResourceType.allCases, id: \.self) { type in
                Label("\(model.wallet[type] ?? 0)", systemImage: Self.icon(type))
                    .foregroundStyle(type == .food && model.foodIsRed ? Color.red : Color.primary)
            }
            Spacer()
            Label("\(model.peopleUsed)/\(model.peopleTotal)", systemImage: "person.fill")
            Image(systemName: "arrow.triangle.2.circlepath")
        }
        .font(.headline.monospacedDigit())
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
    }

    static func icon(_ type: ResourceType) -> String {
        switch type {
        case .food: return "leaf.fill"
        case .wood: return "tree.fill"
        case .stone: return "mountain.2.fill"
        case .gold: return "dollarsign.circle.fill"
        }
    }
}

/// Footer: Build and Edit, or the placement controls while a footprint is shown.
struct FooterBar: View {
    let viewModel: CityViewModel

    var body: some View {
        HStack(spacing: 12) {
            if let preview = viewModel.preview {
                Button("Rotate") { viewModel.rotatePreview() }
                Button("Confirm") { viewModel.confirmPlacement() }
                    .disabled(!preview.isValid)
                if !viewModel.needsFirstRun { Button("Cancel") { viewModel.cancelPlacement() } }
            } else if let id = viewModel.editingID {
                Button("Rotate") { viewModel.editRotate() }
                Button("Done") { viewModel.endEdit() }
                Button(viewModel.deleteArmed ? "Really delete" : "Delete", role: .destructive) {
                    if viewModel.deleteArmed { viewModel.confirmDelete() } else { viewModel.requestDelete() }
                }
                .disabled(viewModel.state.building(id)?.definitionID == GameData.hallID)
            } else {
                Button("Build") { viewModel.router.present(.buildCarousel) }
                    .disabled(viewModel.needsFirstRun)
                Button("Edit") {
                    if let id = viewModel.state.buildings.first?.id { viewModel.beginEdit(id) }
                }
                .disabled(viewModel.state.buildings.isEmpty)
            }
        }
        .buttonStyle(.borderedProminent)
    }
}
