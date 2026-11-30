import Foundation
import SwiftUI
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
    private let realHealth: any HealthDataProviding
    private let notifications: any NotificationService
    private var coordinator: LiveSyncCoordinator?
    private var limiter: NotificationLimiter
    private var syncing = false
    private var observing = false
    private let calendar = Calendar.current

    /// False while the app is in the background, so a background wake may notify.
    var appIsActive = true

    #if DEBUG
    /// The fake Health feed for DEBUG builds (R17.4).
    let fakeFeed = FakeHealthProvider()
    private(set) var useFakeFeed = false
    var debugActions: DebugActions? { DebugActions(feed: fakeFeed) }
    #endif

    private static let limiterKey = "slimcity.notificationLimiter"

    init() {
        // A bad bundled data file is a build mistake the Core tests catch.
        let data = (try? GameData.load()) ?? { fatalError("game-data.json is invalid") }()
        self.data = data
        let router = Router()
        self.router = router
        let controller = try? PersistenceController()
        self.persistence = controller
        self.cityViewModel = CityViewModel(data: data, store: controller, router: router)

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
        rebuildCoordinator()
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
        let outcome = await coordinator.sync()
        let kinds = cityViewModel.handle(outcome)
        await notify(kinds)
    }

    /// Background delivery wakes the app. Needs a device to verify.
    private func startObservingIfNeeded() {
        guard !observing else { return }
        observing = true
        Task { [weak self] in
            guard let self else { return }
            try? await self.provider.startObserving { [weak self] in
                Task { @MainActor in await self?.syncNow() }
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
    #endif
}

#if !canImport(UserNotifications)
struct NoNotifications: NotificationService {
    func requestPermission() async -> Bool { false }
    func schedule(_ kind: NotificationKind) async {}
}
#endif
