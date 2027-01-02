import SwiftUI
import SlimCityCore

#if canImport(UIKit)
/// Things that float on the buildings in the 3D city (R10.4, R20): badges, one
/// progress ring per cost resource, one head per worker, and the placement and
/// edit controls. Each sits on its building by projecting the footprint center
/// to the screen. Kenney round badges and panels; system symbols inside them.
struct SceneOverlays: View {
    let viewModel: CityViewModel
    let controller: CitySceneController
    let size: CGSize
    /// Changes on pan and zoom so the markers follow the camera.
    let cameraTick: Int

    var body: some View {
        let _ = cameraTick
        ZStack {
            ForEach(viewModel.displayState.buildings) { b in
                if let def = viewModel.definition(of: b) {
                    BuildingMarkers(viewModel: viewModel, building: b, isFirstScaffold: b.id == firstScaffoldID)
                        .position(point(b.anchor, b.rotation, def, lift: 34 * markerScale))
                }
            }
            if let controls = controlsTarget {
                PlacementControls(viewModel: viewModel)
                    .position(point(controls.anchor, controls.rotation, controls.definition, lift: 56))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Buildings are drawn smaller (R13), so the markers sit lower by the same factor.
    private var markerScale: CGFloat { CGFloat(NSDecimalNumber(decimal: viewModel.data.art.buildingScale).doubleValue) }

    private var firstScaffoldID: UUID? { viewModel.state.buildings.first { $0.scaffold != nil }?.id }

    private var controlsTarget: (anchor: GridPosition, rotation: Int, definition: BuildingDefinition)? {
        if let p = viewModel.preview, let def = viewModel.data.catalog.definition(for: p.definitionID) {
            return (p.anchor, p.rotation, def)
        }
        if let id = viewModel.editingID, let b = viewModel.state.building(id), let def = viewModel.definition(of: b) {
            return (b.anchor, b.rotation, def)
        }
        return nil
    }

    private func point(_ anchor: GridPosition, _ rotation: Int, _ def: BuildingDefinition, lift: CGFloat) -> CGPoint {
        let p = controller.screenPoint(anchor: anchor, rotation: rotation, footprint: def.footprint, viewSize: size)
        return CGPoint(x: p.x, y: p.y - lift)
    }
}

/// Badges, rings and worker heads for one building.
private struct BuildingMarkers: View {
    let viewModel: CityViewModel
    let building: PlacedBuilding
    let isFirstScaffold: Bool

    var body: some View {
        let badges = viewModel.badges[building.id] ?? []
        let locked = viewModel.isLockedByEdit(building.id)
        VStack(spacing: 3) {
            if !badges.isEmpty {
                HStack(spacing: 4) {
                    ForEach(badges) { badge in
                        Button {
                            viewModel.openSheet(building.id, part: SheetPart(rawValue: badge.opens))
                        } label: {
                            Image(systemName: Self.symbol(badge.icon))
                        }
                        .buttonStyle(KRoundButtonStyle(size: 30))
                        .disabled(locked)
                        .accessibilityLabel(badge.reason)
                        .modifier(BadgeHintTarget(id: Self.targetID(badge.id)))
                    }
                }
            }
            if let s = building.scaffold, !s.ready, building.status != .ready {
                HStack(spacing: 4) {
                    ForEach(ResourceType.allCases.filter { s.cost[$0] > 0 }, id: \.self) { type in
                        RingView(progress: progress(s, type))
                            .foregroundStyle(BuildingSheetView.barTint(type))
                            .frame(width: 20, height: 20)
                            .overlay(ResourceIcon(type: type, data: viewModel.data, size: 11).foregroundStyle(KUI.ink))
                            .padding(3)
                            .background(Circle().fill(KUI.cream))
                            .overlay(KRingFrame())
                    }
                }
                .modifier(BadgeHintTarget(id: isFirstScaffold ? "building.rings" : nil))
            }
            let heads = (building.scaffold?.workers ?? 0) + building.stationed
            if heads > 0 {
                HStack(spacing: 1) { ForEach(0..<heads, id: \.self) { _ in Image(systemName: "person.fill").font(.caption2) } }
                    .foregroundStyle(KUI.cream)
                    .shadow(color: KUI.ink, radius: 0.5, y: 1)
            }
        }
        .opacity(locked ? 0.4 : 1)
    }

    private func progress(_ s: Scaffold, _ type: ResourceType) -> Double {
        guard s.cost[type] > 0 else { return 0 }
        return NSDecimalNumber(decimal: s.gathered[type] / s.cost[type]).doubleValue
    }

    /// Maps the icon names in the data file to system symbols.
    static func symbol(_ icon: String) -> String {
        switch icon {
        case "exclamation": return "exclamationmark"
        case "worker": return "person.fill.questionmark"
        case "food": return "fork.knife"
        case "hourglass": return "hourglass"
        case "link": return "link"
        default: return "questionmark"
        }
    }

    static func targetID(_ badgeID: String) -> String? {
        switch badgeID {
        case "ready": return "building.readyBadge"
        case "needsWorkers": return "building.badge"
        default: return nil
        }
    }
}

private struct BadgeHintTarget: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id { content.hintTarget(id) } else { content }
    }
}

/// Rotate, confirm and cancel for a placement, or rotate, done and delete for an
/// edit, sitting on the building (R10.3, R10.4, R9.5). Delete needs a second press.
struct PlacementControls: View {
    let viewModel: CityViewModel

    var body: some View {
        HStack(spacing: 8) {
            if let preview = viewModel.preview {
                control("arrow.clockwise", "Rotate") { viewModel.rotatePreview() }
                control("checkmark.circle.fill", "Confirm") { viewModel.confirmPlacement() }
                    .disabled(!preview.isValid)
                if !viewModel.needsFirstRun { control("xmark.circle.fill", "Cancel") { viewModel.cancelPlacement() } }
                // The matching-tile count of a producer here (R8.6). A slot: plain text, no styling.
                if let tiles = preview.matchingTiles,
                   let terrain = viewModel.data.catalog.definition(for: preview.definitionID)?.terrainBonus?.terrain {
                    Text("\(tiles) tiles on \(terrain.rawValue)").font(KUI.caption)
                }
            } else if let id = viewModel.editingID {
                control("arrow.clockwise", "Rotate") { viewModel.editRotate() }
                control("checkmark.circle.fill", "Done") { viewModel.endEdit() }
                if viewModel.state.building(id)?.definitionID != GameData.hallID {
                    if viewModel.deleteArmed {
                        Button("Delete?", role: .destructive) { viewModel.confirmDelete() }
                            .buttonStyle(KButtonStyle(kind: .red, compact: true))
                        control("xmark", "Keep") { viewModel.cancelDeleteRequest() }
                    } else {
                        control("trash", "Delete") { viewModel.requestDelete() }.font(.caption)
                    }
                }
            }
        }
        .kuiPanel(.dark, padding: 8)
    }

    private func control(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(KRoundButtonStyle(size: 36))
            .accessibilityLabel(label)
    }
}
#endif
