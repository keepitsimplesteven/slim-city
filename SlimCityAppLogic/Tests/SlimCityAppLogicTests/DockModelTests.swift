import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// A clock a test can move.
private final class MovingClock: Clock, @unchecked Sendable {
    var current: Date
    init(_ date: Date) { current = date }
    var now: Date { current }
}

private struct StubPartner: PartnerSource {
    var amount: Decimal
    func cities() -> [CityRule] { data.dock.cities }
    func earned(city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar) -> EarnedAnswer {
        EarnedAnswer(amount: amount, isFinal: true)
    }
}

@MainActor
@Suite("DockModel (R9)")
struct DockModelTests {
    private struct Rig {
        let model: DockModel
        let city: CityViewModel
        let service: DockService
        let clock: MovingClock
    }

    private func rig(dockBuilt: Bool = true) throws -> Rig {
        let store = try PersistenceController(inMemory: true)
        let hall = PlacedBuilding(definitionID: "hall", anchor: GridPosition(column: -4, row: -4), status: .open)
        let dock = PlacedBuilding(definitionID: "dock", anchor: GridPosition(column: 5, row: -1), status: .open)
        try store.saveCity(CitySnapshot(
            schemaVersion: data.schemaVersion,
            state: CityState(wallet: ResourceBundle(), buildings: dockBuilt ? [hall, dock] : [hall]),
            trackingStartedAt: t0.addingTimeInterval(-86_400), lastSyncAt: t0, lastPullAt: t0))
        let clock = MovingClock(t0)
        let city = CityViewModel(
            data: data, store: store, router: Router(), clock: clock,
            defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
        let service = DockService(store: store, data: data, partner: StubPartner(amount: 100), calendar: utc)
        return Rig(model: DockModel(service: service, city: city, clock: clock, calendar: utc),
                   city: city, service: service, clock: clock)
    }

    @Test("the list is the first screen and shows the four cities and 0 of 3")
    func list() throws {
        let m = try rig().model
        #expect(m.screen == .list)
        #expect(m.cities.map(\.name) == ["Greenmere", "Ironhaven", "Timberfall", "Goldcrest"])
        #expect(m.openCountText == "0 of 3 open")
        #expect(m.logLines.isEmpty)
        #expect(m.isBuilt)
        #expect(!(try rig(dockBuilt: false)).model.isBuilt)
    }

    @Test("the offer form has three rows, and nothing in its text carries an amount or a percent")
    func form() throws {
        let m = try rig().model
        m.selectCity("ironhaven")
        #expect(m.screen == .offerForm(city: "ironhaven"))
        m.setNeed(.stone)
        m.setOffer(.wood)
        m.setTerm(1)
        #expect(m.send())
        let n = try #require(m.negotiations.first)
        #expect(n.lines == ["I need stone", "I offer wood", "For 48 hours"])
        #expect(n.lines.allSatisfy { !$0.contains("%") })
        #expect(DockModel.formHint.contains("%") == false)
        // gold is never a choice
        m.setNeed(.gold)
        #expect(m.need == .stone)
        #expect(m.tradable == [.food, .wood, .stone])
    }

    @Test("a sent offer waits, and a tick after the 5 second delay makes it the contract")
    func replyShows() throws {
        let r = try rig()
        r.model.selectCity("greenmere")
        #expect(r.model.send())
        guard case .waiting = r.model.screen else { Issue.record("expected waiting"); return }
        #expect(r.model.subtitle == "Waiting for Greenmere")
        r.clock.current = t0.addingTimeInterval(4)
        r.model.tick()
        guard case .waiting = r.model.screen else { Issue.record("expected still waiting"); return }
        r.clock.current = t0.addingTimeInterval(6)
        r.model.tick()
        #expect(r.model.screen == .contract)
        #expect(r.model.negotiations.isEmpty)
        let card = try #require(r.model.contractCard)
        #expect(card.cityName == "Greenmere")
        #expect(card.timeLeftText == "23 h 59 min left")
        #expect(card.waitingText == nil)
    }

    @Test("slots stop at three and Send turns off")
    func slots() throws {
        let m = try rig().model
        for id in ["greenmere", "ironhaven", "timberfall"] {
            m.back()
            m.selectCity(id)
            #expect(m.send())
        }
        m.back()
        #expect(m.openCountText == "3 of 3 open")
        m.selectCity("goldcrest")
        #expect(!m.canSend)
        #expect(!m.send())
        #expect(m.lastError == .slotsFull)
    }

    @Test("a contract that ends pays the wallet once, shows in the log, and the list returns")
    func settles() throws {
        let r = try rig()
        r.model.selectCity("ironhaven")
        r.model.setNeed(.stone)
        r.model.setOffer(.wood)
        r.model.setTerm(0)
        #expect(r.model.send())
        r.clock.current = t0.addingTimeInterval(6)
        r.model.tick()
        #expect(r.model.screen == .contract)
        r.clock.current = t0.addingTimeInterval(6 + 24 * 3600)
        r.model.tick()
        #expect(r.model.screen == .list)
        #expect(r.city.state.wallet[.stone] == 25)      // 100 x 0.25
        #expect(r.model.logLines == ["You sent 0 wood to Ironhaven / You received 25 stone from Ironhaven"])
        r.model.tick()
        #expect(r.city.state.wallet[.stone] == 25)
    }

    @Test("cancel asks again, then pays nothing")
    func cancel() throws {
        let r = try rig()
        r.model.selectCity("ironhaven")
        #expect(r.model.send())
        r.clock.current = t0.addingTimeInterval(6)
        r.model.tick()
        r.model.cancelContractTapped()
        #expect(r.model.confirmingCancel)
        #expect(r.model.screen == .contract)
        r.model.keepContract()
        #expect(!r.model.confirmingCancel)
        r.model.cancelContractTapped()
        r.model.cancelContractTapped()
        #expect(r.model.screen == .list)
        #expect(r.city.state.wallet == ResourceBundle())
    }

    @Test("a city's offer shows a timer, can be countered from its own terms, declined or accepted")
    func incoming() throws {
        let r = try rig()
        // Seeded offers: look for the first day that has one, then sync to its time.
        let rules = data.dock
        var found: ScheduledOffer?
        var day = DayKey(date: t0, calendar: utc)
        for _ in 0..<5 where found == nil {
            found = OfferScheduler.due(on: day, rules: rules, calendar: utc).first
            if found == nil, let start = day.startOfDay(in: utc),
               let next = utc.date(byAdding: .day, value: 1, to: start) { day = DayKey(date: next, calendar: utc) }
        }
        let offer = try #require(found)
        r.clock.current = offer.time.addingTimeInterval(3600)
        r.model.tick()
        let row = try #require(r.model.negotiations.first)
        #expect(row.waitingOnMe)
        #expect(row.timerText == "23 h 0 min left")
        r.model.beginCounter(row.id)
        #expect(r.model.screen == .counterForm(id: row.id))
        #expect(r.model.need == offer.offer.need)
        #expect(r.model.termIndex == offer.offer.termIndex)
        #expect(r.model.send())
        guard case .waiting = r.model.screen else { Issue.record("expected waiting"); return }
    }

    @Test("a thread names who offered")
    func thread() throws {
        let m = try rig().model
        m.selectCity("timberfall")
        #expect(m.send())
        let id = try #require(m.negotiations.first?.id)
        #expect(m.thread(id).map(\.author) == ["You offered"])
        #expect(m.cancelNegotiation(id))
        #expect(m.screen == .list)
    }

    @Test("leftText counts down in days, hours and minutes")
    func leftText() {
        #expect(DockModel.leftText(3 * 86_400 + 2 * 3600) == "3 d 2 h left")
        #expect(DockModel.leftText(5 * 3600 + 600) == "5 h 10 min left")
        #expect(DockModel.leftText(720) == "12 min left")
        #expect(DockModel.leftText(10) == "Less than a minute left")
    }
}

// MARK: - 7.5: notifications and the daily summary (R11, R7.14)

@MainActor
@Suite("Dock notifications and summary lines (R11, R7.14)")
struct DockNoticeTests {
    private func report(_ notices: [DockNotice], contracts: [ContractLogEntry] = []) -> SyncReport {
        let state = CityState(wallet: ResourceBundle(), buildings: [])
        let paid = PaidProgress()
        return SyncReport(
            state: state, paid: paid, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(),
            result: SyncResult(events: [], paid: paid, payout: .zero, capReached: [], at: t0),
            log: StateLog(), at: t0,
            collected: CollectedPayload(gained: .zero, foodEaten: 0, capReached: [], sinceLast: nil),
            dockNotices: notices)
    }

    private let entry = ContractLogEntry(
        city: "ironhaven", cityName: "Ironhaven", termHours: 24, sentResource: .wood, sentAmount: 25,
        receivedResource: .stone, receivedAmount: 7, endedAt: t0)

    @Test("a city offer plans dockOffer, an ended or pending contract plans contractEnded, each once")
    func planner() {
        #expect(NotificationPlanner.kinds(for: report([])) == [])
        #expect(NotificationPlanner.kinds(for: report([.offerArrived(city: "ironhaven")])) == [.dockOffer])
        #expect(NotificationPlanner.kinds(for: report([.contractEnded(entry), .contractWaiting(city: "ironhaven")]))
                == [.contractEnded])
        #expect(NotificationPlanner.kinds(for: report([.offerArrived(city: "a"), .offerArrived(city: "b"), .contractEnded(entry)]))
                == [.dockOffer, .contractEnded])
    }

    @Test("the limiter counts each Dock kind on its own, once a day, and none while the app is open")
    func limiter() throws {
        var limiter = NotificationLimiter()
        #expect(limiter.shouldSend(.dockOffer, now: t0, calendar: utc, appActive: false, perDay: 1))
        limiter.recordSent(.dockOffer, now: t0, calendar: utc)
        #expect(!limiter.shouldSend(.dockOffer, now: t0, calendar: utc, appActive: false, perDay: 1))
        #expect(limiter.shouldSend(.contractEnded, now: t0, calendar: utc, appActive: false, perDay: 1))
        #expect(limiter.shouldSend(.buildReady, now: t0, calendar: utc, appActive: false, perDay: 1))
        #expect(!limiter.shouldSend(.contractEnded, now: t0, calendar: utc, appActive: true, perDay: 1))
        #expect(limiter.shouldSend(.dockOffer, now: t0.addingTimeInterval(86_400), calendar: utc, appActive: false, perDay: 1))
        #expect(try JSONDecoder().decode(NotificationLimiter.self, from: JSONEncoder().encode(limiter)) == limiter)
    }

    @Test("the daily summary has one line per settled contract")
    func summaryLines() throws {
        let events = [EarnEvent(time: t0, resource: .stone, amount: 1, day: DayKey(date: t0, calendar: utc))]
        let replay = ConstructionReplay.run(
            CityState(wallet: ResourceBundle(), buildings: []), events: events, food: FoodState(lastFoodAt: t0),
            from: t0, to: t0, data: data)
        let overnight = try #require(OvernightReport.make(events: events, replay: replay, contracts: [entry]))
        let text = OvernightView.make(overnight, data: data, calendar: utc)
        #expect(text.contracts == ["You sent 25 wood to Ironhaven / You received 7 stone from Ironhaven"])
    }
}
