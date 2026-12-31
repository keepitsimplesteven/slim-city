import SwiftUI
import RealityKit
import simd
import SlimCityCore

/// Builds and owns the RealityKit scene for the isometric city: an orthographic
/// camera at a fixed ~45 degree angle, basic lighting, a ground grid that grows
/// with the Hall level, one entity per placed building (a footprint-sized box
/// or its USDZ), and a highlight for the footprint being placed.
///
/// Rendering only. It reads the view model and draws it. All rules stay in Core.
/// Stage models, rings and badges are stack-4 and later work (tasks 5.9, 6.1).
@MainActor
final class CitySceneController {
    /// Everything the scene draws hangs off this entity.
    let root = Entity()
    private(set) var mapper: IsometricGridMapper
    private let factory: BuildingEntityFactory
    private let buildingsRoot = Entity()
    private let groundRoot = Entity()
    private let previewRoot = Entity()
    private let cameraEntity = Entity()
    private var cameraOffset = SIMD3<Float>.zero
    private var rig: CameraRig
    private var span: Double
    private var bounds: GridBounds
    private let data: GameData
    /// Terrain entities per cell, so details can hide under buildings.
    private var terrainCells: [GridPosition: TerrainLayer.Cell] = [:]
    private var terrainRoot = Entity()

    private static let dockID = "dock"

    /// RealityKit's `OrthographicCameraComponent.scale` per unit of `CameraRig.scale`
    /// (the rig's value is the half-width of the view in world units).
    private static let cameraScaleFactor: Float = 1

    /// Ground colors sampled from the Kenney Fantasy Town colormap, so the board
    /// matches the models: tree foliage (#3B9C74) for tiles, hedge highlight
    /// (#4EB583) for the grid lines between them.
    private static let groundGreen = PlatformColor(red: 0x3B / 255, green: 0x9C / 255, blue: 0x74 / 255, alpha: 1)
    private static let gridLineGreen = PlatformColor(red: 0x4E / 255, green: 0xB5 / 255, blue: 0x83 / 255, alpha: 1)

    /// Pans the view by a drag delta in points (content follows the finger).
    func pan(dx: Double, dy: Double, viewWidth: Double) {
        rig.pan(dx: dx, dy: dy, viewWidth: viewWidth)
        applyRig()
    }

    /// Zooms by a pinch factor (>1 zooms in).
    func zoom(by pinchScale: Double) {
        rig.zoom(by: pinchScale)
        applyRig()
    }

    /// The grid cell under a screen point, if it lands on the grid. The tap is
    /// turned into a ground point by the camera math, not by a renderer hit test.
    func gridPosition(atScreen point: CGPoint, viewSize: CGSize) -> GridPosition? {
        let ground = rig.groundPoint(
            screenX: Double(point.x), screenY: Double(point.y),
            viewWidth: Double(viewSize.width), viewHeight: Double(viewSize.height)
        )
        return mapper.gridPosition(atWorld: ground)
    }

    /// The screen point of a footprint's center, for floating controls and badges.
    func screenPoint(anchor: GridPosition, rotation: Int, footprint: Footprint, viewSize: CGSize) -> CGPoint {
        let size = Grid.size(footprint, rotation: rotation)
        let world = mapper.worldCenter(anchor: anchor, width: size.w, height: size.h)
        return rig.screenPoint(ground: world, viewWidth: Double(viewSize.width), viewHeight: Double(viewSize.height))
    }

    /// Aims the camera at the focus from the fixed isometric offset, and sets zoom.
    private func applyRig() {
        let focus = SIMD3<Float>(Float(rig.focus.x), 0, Float(rig.focus.y))
        cameraEntity.look(at: focus, from: focus + cameraOffset, relativeTo: nil)
        cameraEntity.components[OrthographicCameraComponent.self]?.scale =
            Float(rig.scale) * Self.cameraScaleFactor
    }

    // The factory defaults to nil, not `BuildingEntityFactory()`: default-argument
    // values run in a nonisolated context, and the factory is main-actor.
    init(data: GameData, bounds: GridBounds, factory: BuildingEntityFactory? = nil) {
        self.data = data
        self.bounds = bounds
        self.mapper = IsometricGridMapper(bounds: bounds)
        self.factory = factory ?? BuildingEntityFactory()
        self.factory.buildingScale = Float(NSDecimalNumber(decimal: data.art.buildingScale).doubleValue)
        self.span = Double(bounds.side)
        self.rig = CameraRig(gridSpan: Double(bounds.side))
        buildingsRoot.name = "buildingsRoot"
        groundRoot.name = "groundRoot"
        previewRoot.name = "previewRoot"
        root.addChild(groundRoot)
        root.addChild(buildingsRoot)
        root.addChild(previewRoot)
        configureCamera()
        configureLighting()
        addGroundGrid()
    }

    /// Loads building models. Call once, before the first `rebuild`, so the
    /// USDZ houses show instead of the placeholder boxes.
    func preload() async {
        await factory.preload(modelNames: data.buildings.map(\.modelName) + RoadShape.modelNames + TerrainLook.modelNames)
        addGroundGrid()   // again, now with the terrain models loaded
    }

    /// Orthographic camera tilted to the classic isometric 3/4 view.
    private func configureCamera() {
        // Horizontal projection: the scale is the half-WIDTH, so the whole board
        // fits a portrait phone screen (vertical fit cut it off).
        rig = CameraRig(gridSpan: span)
        var camera = OrthographicCameraComponent()
        camera.scaleDirection = .horizontal
        camera.near = 0.1
        camera.far = Float(span * 10)
        cameraEntity.components.set(camera)
        // Offset equally on X/Y/Z, which creates the classic isometric 3/4 view,
        // then AIM at the focus with a look-at. Panning moves the focus and the
        // camera together, so the angle never changes.
        let distance = Float(span)
        cameraOffset = SIMD3(distance, distance, distance)
        cameraEntity.name = "isoCamera"
        root.addChild(cameraEntity)
        applyRig()
    }

    private func configureLighting() {
        // RealityKit's virtual camera supplies soft ambient light of its own;
        // this adds the sun.
        let sun = DirectionalLight()
        sun.light.intensity = 2500
        sun.orientation = simd_quatf(angle: Float.pi / 5, axis: [0, 1, 0])
            * simd_quatf(angle: -Float.pi / 3, axis: [1, 0, 0])
        root.addChild(sun)
    }

    /// A thin floor plus one tile per cell so empty tiles are visible.
    private func addGroundGrid() {
        groundRoot.children.removeAll()
        // The floor and tiles cover the whole terrain map, not only the Hall grid (R1.3).
        let map = data.terrainMap
        let width = Float(max(bounds.side, map.side))
        let floorMaterial = SimpleMaterial(color: Self.gridLineGreen, roughness: 1, isMetallic: false)
        let floor = ModelEntity(
            mesh: .generateBox(width: width, height: 0.05, depth: width),
            materials: [floorMaterial]
        )
        floor.position = SIMD3(0, -0.225, 0)   // under the sunken terrain tiles (top at -0.2)
        floor.name = "ground"
        groundRoot.addChild(floor)

        // One tile per cell of the map. Terrain colors and the edge marker are slots with placeholder looks.
        let terrain = TerrainLayer.build(map: map, mapper: mapper, material: TerrainLayer.placeholderMaterial, factory: factory)
        groundRoot.addChild(terrain.root)
        terrainCells = terrain.cells
        terrainRoot = terrain.root
        groundRoot.addChild(EdgeMarker.build(bounds: bounds, mapper: mapper))
    }

    /// Redraws from the view model: ground (when the Hall level grew), buildings,
    /// and the placement or edit highlight.
    func rebuild(from viewModel: CityViewModel) {
        let newBounds = viewModel.bounds
        if newBounds != bounds {
            bounds = newBounds
            mapper = IsometricGridMapper(bounds: newBounds)
            span = Double(newBounds.side)
            rig = CameraRig(gridSpan: span)
            applyRig()
            addGroundGrid()
        }

        buildingsRoot.children.removeAll()
        // Roads take their shape from their neighbors, so the whole set is redrawn each time.
        let roadJoins = RoadShape.joinTiles(viewModel.state, catalog: viewModel.data.catalog)
        var covered = Set<GridPosition>(), roadCells = Set<GridPosition>()
        for b in viewModel.state.buildings {
            guard let def = viewModel.definition(of: b) else { continue }
            let cells = Grid.cells(def.footprint, anchor: b.anchor, rotation: b.rotation)
            covered.formUnion(cells)
            if def.id == RoadShape.roadID { roadCells.formUnion(cells) }
        }
        TerrainLayer.update(terrainCells, covered: covered, roads: roadCells)
        // Water under every placed dock and under the placement ghost of one (R5.4).
        var dockCells = Set<GridPosition>()
        for b in viewModel.state.buildings {
            guard let def = viewModel.definition(of: b), def.id == Self.dockID else { continue }
            dockCells.formUnion(Grid.cells(def.footprint, anchor: b.anchor, rotation: b.rotation))
        }
        if let p = viewModel.preview, p.definitionID == Self.dockID,
           let def = viewModel.data.catalog.definition(for: p.definitionID) {
            dockCells.formUnion(Grid.cells(def.footprint, anchor: p.anchor, rotation: p.rotation))
        }
        TerrainLayer.setWaterOverride(dockCells, cells: &terrainCells, root: terrainRoot, mapper: mapper)
        for placed in viewModel.state.buildings {
            guard let definition = viewModel.definition(of: placed) else { continue }
            if definition.id == RoadShape.roadID {
                let pick = RoadShape.pick(at: placed.anchor, joins: roadJoins)
                let entity = factory.entity(forModelName: pick.modelName, footprint: definition.footprint)
                entity.scale = SIMD3(repeating: Float(mapper.tileSize))   // a road fills its tile, like the terrain
                place(entity, definition: definition, anchor: placed.anchor, rotation: 0)
                entity.orientation = simd_quatf(angle: Float(pick.turnDegrees) * .pi / 180, axis: [0, 1, 0])
                buildingsRoot.addChild(entity)
                continue
            }
            let entity: Entity
            switch viewModel.visual(for: placed) {
            case .scaffold(let progress): entity = factory.scaffoldEntity(for: definition, progress: progress)
            case .stage(let n): entity = factory.entity(for: definition, stage: n)
            case .finished: entity = factory.entity(for: definition)
            }
            place(entity, definition: definition, anchor: placed.anchor, rotation: placed.rotation)
            buildingsRoot.addChild(entity)
        }

        previewRoot.children.removeAll()
        if let preview = viewModel.preview, let definition = viewModel.data.catalog.definition(for: preview.definitionID) {
            addHighlight(definition, anchor: preview.anchor, rotation: preview.rotation, valid: preview.isValid)
            addIllegalTerrain(preview.illegalTerrainCells)
        } else if let id = viewModel.editingID, let b = viewModel.state.building(id),
                  let definition = viewModel.definition(of: b) {
            addHighlight(definition, anchor: b.anchor, rotation: b.rotation, valid: true)
        }
    }

    /// Puts an entity at the center of its (rotated) footprint and turns it.
    private func place(_ entity: Entity, definition: BuildingDefinition, anchor: GridPosition, rotation: Int) {
        let size = Grid.size(definition.footprint, rotation: rotation)
        let world = mapper.worldCenter(anchor: anchor, width: size.w, height: size.h)
        entity.position = SIMD3(Float(world.x), entity.position.y, Float(world.y))
        entity.orientation = simd_quatf(angle: Float(rotation) * .pi / 2, axis: [0, 1, 0])
    }

    /// Marks footprint cells on terrain the building may not use, with the same
    /// "not allowed" tint as an invalid preview (R8.6).
    private func addIllegalTerrain(_ cells: [GridPosition]) {
        guard !cells.isEmpty else { return }
        let tint = PlatformColor(red: 0.95, green: 0.2, blue: 0.2, alpha: 0.55)
        let size = Float(mapper.tileSize) * 0.94
        let mesh = MeshResource.generateBox(width: size, height: 0.02, depth: size)
        for cell in cells {
            let world = mapper.worldCenter(of: cell)
            let marker = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: tint)])
            marker.position = SIMD3(Float(world.x), 0.09, Float(world.y))
            marker.name = "illegalTerrain"
            previewRoot.addChild(marker)
        }
    }

    private func addHighlight(_ definition: BuildingDefinition, anchor: GridPosition, rotation: Int, valid: Bool) {
        let size = Grid.size(definition.footprint, rotation: rotation)
        let color = valid
            ? PlatformColor(red: 0.2, green: 0.9, blue: 0.4, alpha: 0.55)
            : PlatformColor(red: 0.95, green: 0.2, blue: 0.2, alpha: 0.55)
        // The ghost is drawn at the same smaller size as the building it stands for (R13).
        let scale = factory.buildingScale
        let mesh = MeshResource.generateBox(width: Float(size.w) * scale, height: 0.08, depth: Float(size.h) * scale)
        let highlight = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: color)])
        let world = mapper.worldCenter(anchor: anchor, width: size.w, height: size.h)
        highlight.position = SIMD3(Float(world.x), 0.06, Float(world.y))
        highlight.name = "placementHighlight"
        previewRoot.addChild(highlight)
    }
}

#if canImport(UIKit)
/// Embeds the city `RealityView` in SwiftUI and routes taps to the view model.
struct CitySceneView: View {
    let viewModel: CityViewModel

    @State private var controller: CitySceneController?
    @State private var lastDrag = CGSize.zero
    @State private var lastMagnification = 1.0
    @State private var cameraTick = 0

    var body: some View {
        // Read what the scene draws here so SwiftUI re-runs `update` when it changes.
        let observed = (viewModel.state, viewModel.preview, viewModel.editingID)
        GeometryReader { geometry in
            ZStack {
            RealityView { content in
                let controller = CitySceneController(data: viewModel.data, bounds: viewModel.bounds)
                await controller.preload()
                controller.rebuild(from: viewModel)
                content.camera = .virtual
                content.add(controller.root)
                self.controller = controller
            } update: { _ in
                _ = observed
                controller?.rebuild(from: viewModel)
            }
            .realityViewCameraControls(.none)
            .gesture(
                SpatialTapGesture().onEnded { tap in
                    guard let controller,
                          let cell = controller.gridPosition(atScreen: tap.location, viewSize: geometry.size)
                    else { return }
                    viewModel.tapCell(cell)
                }
            )
            // Pan (one finger drag) and pinch-zoom. A tap still acts; a drag
            // past the minimum distance becomes a pan instead.
            .simultaneousGesture(
                DragGesture(minimumDistance: 8).onChanged { drag in
                    let step = CGSize(
                        width: drag.translation.width - lastDrag.width,
                        height: drag.translation.height - lastDrag.height
                    )
                    lastDrag = drag.translation
                    controller?.pan(dx: step.width, dy: step.height, viewWidth: geometry.size.width)
                    cameraTick += 1
                }
                .onEnded { _ in lastDrag = .zero }
            )
            .simultaneousGesture(
                MagnifyGesture().onChanged { pinch in
                    controller?.zoom(by: pinch.magnification / lastMagnification)
                    lastMagnification = pinch.magnification
                    cameraTick += 1
                }
                .onEnded { _ in lastMagnification = 1 }
            )
            if let controller {
                SceneOverlays(viewModel: viewModel, controller: controller, size: geometry.size, cameraTick: cameraTick)
            }
            }
        }
    }
}
#endif
