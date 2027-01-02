import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import SlimCityCore
import SlimCityPersistence

/// Assembles and owns the iOS app's object graph: data file, persistence, the
/// router, the city view model, the live sync coordinator and the notification
/// service. Kept out of the SwiftUI views so wiring stays in one place.
@MainActor
@Observable
final class AppContainer {
    let data: GameData
    let router: Router
    let cityViewModel: CityViewModel

    private let persistence: PersistenceController?
    private let dockService: DockService
    private let realHealth: any HealthDataProviding
    private let notifications: any NotificationService
    private var coordinator: LiveSyncCoordinator?
    private var limiter: NotificationLimiter
    private var syncing = false
    private var observing = false
    private let calendar = Calendar.current

    /// False while the app is in the background, so a background wake may notify.
    var appIsActive = false {  // true once the app is in the foreground; a background wake leaves it false
        didSet { if appIsActive != oldValue { updateLiveTick() } }
    }

    // MARK: Live progress
    private var liveTickTask: Task<Void, Never>?
    private var lastFinishSyncAt: Date?
    private static let liveTickSeconds = 2.0
    /// A projected finish asks for a real sync, at most this often.
    private static let finishSyncGapSeconds: TimeInterval = 30

    /// The 2 second timer runs only while the app is active.
    private func updateLiveTick() {
        if appIsActive {
            guard liveTickTask == nil else { return }
            liveTickTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Self.liveTickSeconds))
                    guard !Task.isCancelled else { return }
                    self?.liveTick()
                }
            }
        } else {
            liveTickTask?.cancel()
            liveTickTask = nil
            cityViewModel.clearProjection()
        }
    }

    /// Display-only. Skips while a sync runs; a projected finish triggers a real sync, throttled.
    private func liveTick() {
        guard !syncing else { return }
        guard cityViewModel.tickProjection() else { return }
        let now = Date()
        if let last = lastFinishSyncAt, now.timeIntervalSince(last) < Self.finishSyncGapSeconds { return }
        lastFinishSyncAt = now
        Task { await syncNow() }
    }

    #if DEBUG
    /// The fake Health feed for DEBUG builds (R17.4).
    let fakeFeed = FakeHealthProvider()
    private(set) var useFakeFeed = false
    var debugActions: DebugActions? { DebugActions(feed: fakeFeed, viewModel: cityViewModel) }
    /// The last stress-scene measurement, for the debug panel.
    private(set) var stressResult = ""
    #endif

    private static let limiterKey = "slimcity.notificationLimiter"

    init() {
        #if DEBUG
        Self.debugLoadBuildSpeed()
        #endif
        // A bad bundled data file is a build mistake the Core tests catch.
        let data = (try? GameData.load()) ?? { fatalError("game-data.json is invalid") }()
        self.data = data
        let router = Router()
        self.router = router
        let controller = try? PersistenceController()
        self.persistence = controller
        let city = CityViewModel(data: data, store: controller, router: router)
        self.cityViewModel = city
        let dockService = DockService(store: controller, data: data)
        self.dockService = dockService
        // The three town buildings' screens (town R1.1). Each reads its own saved record.
        city.marketplaceModel = MarketplaceModel(city: city, store: controller)
        city.dockModel = DockModel(service: dockService, city: city)
        #if canImport(HealthKit)
        let missionHealth: any MissionHealthProviding = HealthKitMissionProvider(
            strengthWorkoutTypes: data.missions.strengthWorkoutTypes,
            skipTypedIn: data.hooks["typedInFilter"]?.on == true)
        #else
        let missionHealth: any MissionHealthProviding = UnavailableHealthProvider()
        #endif
        city.missionBoardModel = MissionBoardModel(city: city, health: missionHealth, store: controller)

        #if canImport(HealthKit)
        self.realHealth = HealthKitService()
        #else
        self.realHealth = UnavailableHealthProvider()
        #endif
        #if canImport(UserNotifications)
        self.notifications = UserNotificationService()
        #else
        self.notifications = NoNotifications()
        #endif
        self.limiter = (UserDefaults.standard.data(forKey: Self.limiterKey))
            .flatMap { try? JSONDecoder().decode(NotificationLimiter.self, from: $0) } ?? NotificationLimiter()
        cityViewModel.requestNotifications = { [notifications] in await notifications.requestPermission() }
        // The first-run intro button shows the system Health ask, unless the
        // system already has an answer (R16.7).
        cityViewModel.requestHealthAccess = { [weak self] in await self?.askForHealthAccess() }
        // Placing the first Hall starts tracking and pays today so far (R16.5).
        cityViewModel.onHallPlaced = { [weak self] in Task { await self?.syncNow() } }
        cityViewModel.forceSync = { [weak self] in await self?.forceSyncNow() }
        rebuildCoordinator()
        #if DEBUG
        // Launch with `-slimcityStress` to run the frame-rate measurement by itself (6.6).
        if CommandLine.arguments.contains("-slimcityStress") { Task { await runStressTest() } }
        #endif
    }

    private var provider: any HealthDataProviding {
        #if DEBUG
        return useFakeFeed ? fakeFeed : realHealth
        #else
        return realHealth
        #endif
    }

    private func rebuildCoordinator() {
        guard let persistence else { coordinator = nil; return }
        coordinator = LiveSyncCoordinator(provider: provider, store: persistence, data: data, calendar: calendar)
        coordinator?.dock = dockService
    }

    /// Called on launch and when the app returns to the foreground (R27.1).
    func onForeground() async {
        appIsActive = true
        // A player with a saved city who was never asked (an older install) is
        // asked now. A new install is asked from the intro screen instead.
        if !cityViewModel.needsFirstRun { await askForHealthAccess() }
        startObservingIfNeeded()
        await syncNow()
    }

    /// Shows the system Health ask once. HealthKit gives no "denied", so an
    /// empty read after this is what turns into the blocked screen (R17).
    func askForHealthAccess() async {
        if await provider.authorizationStatus() == .notDetermined {
            _ = try? await provider.requestAuthorization()
        }
    }

    /// Runs one live sync and hands the result to the view model (D9). Skips if
    /// one is already running.
    func syncNow() async {
        guard !syncing, let coordinator else { return }
        syncing = true
        defer { syncing = false }
        coordinator.mode = cityViewModel.constructionMode
        let outcome = await coordinator.sync()
        let kinds = cityViewModel.handle(outcome)
        await notify(kinds)
        // The board's progress is read live from Health at each sync (town R3.4).
        await cityViewModel.missionBoardModel?.refresh()
    }

    /// The refresh icon. Unlike `syncNow` it does not skip when a sync is running: it waits for that
    /// one to end, then reads again, so the tap always ends with a read that started after the tap.
    func forceSyncNow() async {
        var waited = 0
        while syncing, waited < 100 { try? await Task.sleep(for: .milliseconds(100)); waited += 1 }
        await syncNow()
    }

    /// Background delivery wakes the app. Needs a device to verify.
    func startObservingIfNeeded() {
        guard !observing else { return }
        observing = true
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.provider.startObserving { [weak self] in
                    await self?.syncNow()
                }
            } catch {
                // Not authorized yet, for example. The next foreground tries again.
                self.observing = false
            }
        }
    }

    /// Sends at most one of each kind per day, and none while the app is open (R26).
    private func notify(_ kinds: [NotificationKind]) async {
        let now = Date()
        for kind in kinds
        where limiter.shouldSend(kind, now: now, calendar: calendar, appActive: appIsActive,
                                 perDay: data.hud.notificationsPerDay) {
            limiter.recordSent(kind, now: now, calendar: calendar)
            if let encoded = try? JSONEncoder().encode(limiter) {
                UserDefaults.standard.set(encoded, forKey: Self.limiterKey)
            }
            await notifications.schedule(kind)
        }
    }

    #if DEBUG
    /// Switches between real Health and the fake feed.
    func setUseFakeFeed(_ on: Bool) {
        useFakeFeed = on
        observing = false
        rebuildCoordinator()
    }

    func debugResetFeed() { fakeFeed.clear() }

    private static let buildSpeedKey = "slimcity.debug.buildSpeed"

    /// Loads the saved build speed scale. Called once at launch.
    static func debugLoadBuildSpeed() {
        let saved = UserDefaults.standard.double(forKey: buildSpeedKey)
        BuildSpeed.scale = saved > 0 ? Decimal(saved) : 1
        UserDefaults.standard.removeObject(forKey: "slimcity.debug.timeOffsetSeconds")   // an earlier build kept one
    }

    /// Sets how fast workers build, and keeps it across launches.
    func debugSetBuildSpeed(_ scale: Double) {
        BuildSpeed.scale = Decimal(scale)
        UserDefaults.standard.set(scale, forKey: Self.buildSpeedKey)
    }

    /// Task 6.6: 30 staged buildings on the real display, measured for 10 seconds.
    /// The result is printed (`STRESS_RESULT ...`, readable with `devicectl --console`)
    /// and kept in `stressResult`. The scene is not saved.
    func runStressTest() async {
        #if canImport(UIKit)
        stressResult = "Loading scene..."
        let placed = cityViewModel.debugLoadStressScene()
        try? await Task.sleep(for: .seconds(5))        // let the scene build and settle
        let result = await FrameRateMeter().measure(seconds: 10)
        let maxParts = data.buildings.flatMap(\.art.stages).map(\.count).max() ?? 0
        // A screen that is off (a locked phone) stops the display link: far fewer
        // frames than a real run. Say so instead of printing a fake number.
        let valid = result.frames >= 200
        let line = String(
            format: (valid ? "STRESS_RESULT" : "STRESS_INVALID_SCREEN_OFF") + " buildings=%d fps_avg=%.1f fps_worst1pct=%.1f frames=%d seconds=%.1f device=%@ ios=%@ "
                + "pieces_per_tile_side=2 max_parts_per_stage=%d",
            placed, result.averageFPS, result.worstOnePercentFPS, result.frames, result.seconds,
            DeviceInfo.model, UIDevice.current.systemVersion, maxParts)
        stressResult = line
        print(line)
        #endif
    }
    #endif
}

#if !canImport(UserNotifications)
struct NoNotifications: NotificationService {
    func requestPermission() async -> Bool { false }
    func schedule(_ kind: NotificationKind) async {}
}
#endif
