import Foundation
import Observation
import SlimCityCore

/// Which Dock screen shows (R9).
public enum DockScreen: Equatable, Sendable {
    /// No contract: the cities, the open count, the incoming offers and the log (R9.1).
    case list
    /// The three-row offer form to one city (R9.2).
    case offerForm(city: String)
    /// "Waiting for <city>" with Cancel offer (R9.3).
    case waiting(id: String)
    /// A city's offer: accept and sign, counter back, decline, cancel (R9.4).
    case incoming(id: String)
    /// The same three-row form, to answer a city's offer (R9.4).
    case counterForm(id: String)
    /// A running contract (R9.5).
    case contract
}

public struct DockCityRow: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let icon: String
    public let tag: String
    /// Tradable resources with how full that city's ring is, 0 to 1.
    public let strengths: [(resource: ResourceType, fraction: Double)]

    public static func == (a: DockCityRow, b: DockCityRow) -> Bool {
        a.id == b.id && a.name == b.name && a.icon == b.icon && a.tag == b.tag
            && a.strengths.map(\.resource) == b.strengths.map(\.resource)
            && a.strengths.map(\.fraction) == b.strengths.map(\.fraction)
    }
}

/// One open negotiation as a list row or a thread.
public struct DockNegotiationRow: Equatable, Identifiable, Sendable {
    public let id: String
    public let cityName: String
    /// True when the city's offer waits on you.
    public let waitingOnMe: Bool
    /// The newest offer, three lines: "I need ...", "I offer ...", "For ...".
    public let lines: [String]
    /// "23 h 10 min left" for an offer waiting on you, else nil (R8.6).
    public let timerText: String?
}

/// One message of a thread, for the waiting and counter screens.
public struct DockThreadRow: Equatable, Identifiable, Sendable {
    public let id: Int
    /// "You offered" or "<City> proposed".
    public let author: String
    public let lines: [String]
}

/// The running contract as the screen shows it (R9.5).
public struct DockContractCard: Equatable, Sendable {
    public let cityName: String
    public let cityIcon: String
    public let need: ResourceType
    public let offer: ResourceType
    public let termText: String
    public let timeLeftText: String
    public let fraction: Double
    public let sentText: String
    public let receiveText: String
    /// "Waiting for <city>" while the partner has not settled, else nil (R7.10).
    public let waitingText: String?
}

/// What the Dock screen reads and calls (R9). The rules are in `DockService`; this holds the
/// screen state (which city, which thread, the draft) and the text.
///
/// `tick()` runs `DockService.afterSync` with no new events so the five second reply shows
/// while the screen is open. It saves a wallet change the same way a sync does.
@MainActor
@Observable
public final class DockModel {
    public static let emptyText = "Build a Dock to trade with other cities."
    public static let formHint = "The longer the contract, the greater the share of goods you receive."
    public static let cancelWarning = "Cancel the contract? You get nothing."
    public static let noLogText = "No contracts finished yet."

    /// The offer form. Three rows, no amounts (R9.2).
    public private(set) var need: ResourceType
    public private(set) var offer: ResourceType
    public private(set) var termIndex = 0
    public private(set) var selectedCity: String?
    public private(set) var selectedNegotiation: String?
    public private(set) var isCountering = false
    /// The Cancel contract button was tapped once and asks again (R7.11).
    public private(set) var confirmingCancel = false
    public private(set) var lastError: DockError?
    /// Bumped by `tick` and by each action so the view re-reads the saved record.
    private var revision = 0

    public let tradable: [ResourceType]
    private let service: DockService
    private let city: CityViewModel
    private let partner: PartnerSource
    private let clock: Clock
    private let calendar: Calendar

    init(
        service: DockService, city: CityViewModel, clock: Clock = SystemClock(), calendar: Calendar = .current
    ) {
        self.service = service
        self.city = city
        self.partner = FakePartnerSource(data: city.data)
        self.clock = clock
        self.calendar = calendar
        let tradable = city.data.dock.tradable.compactMap(ResourceType.init(rawValue:))
        self.tradable = tradable
        self.need = tradable.first ?? .food
        self.offer = tradable.dropFirst().first ?? tradable.first ?? .wood
    }

    private var rules: DockRules { city.data.dock }
    private var record: DockRecord { _ = revision; return service.record }

    /// A finished Dock stands in the city (R1.3).
    public var isBuilt: Bool {
        city.state.buildings.contains {
            $0.status == .open && city.definition(of: $0)?.featureId == DockService.featureId
        }
    }

    // MARK: Screen choice

    public var screen: DockScreen {
        let rec = record
        if rec.contract != nil { return .contract }
        if let id = selectedNegotiation, let n = rec.negotiations.first(where: { $0.id == id }) {
            if n.turn == .city { return .waiting(id: id) }
            return isCountering ? .counterForm(id: id) : .incoming(id: id)
        }
        if let id = selectedCity { return .offerForm(city: id) }
        return .list
    }

    // MARK: Text

    public var title: String { "Dock" }

    public var subtitle: String {
        switch screen {
        case .list: return "Pick a city to trade with"
        case .offerForm(let id): return "Offer to \(cityName(id))"
        case .waiting(let id): return "Waiting for \(negotiationCity(id))"
        case .incoming(let id): return "\(negotiationCity(id)) proposed"
        case .counterForm(let id): return "Counter to \(negotiationCity(id))"
        case .contract: return "Contract in place"
        }
    }

    public var cities: [DockCityRow] {
        rules.cities.map { c in
            DockCityRow(
                id: c.id, name: c.name, icon: c.icon, tag: c.tag,
                strengths: tradable.map { ($0, min(1, NSDecimalNumber(decimal: c.profile[$0.rawValue] ?? 0).doubleValue)) })
        }
    }

    public func city(_ id: String) -> DockCityRow? { cities.first { $0.id == id } }

    /// "1 of 3 open" (R9.1).
    public var openCountText: String { "\(record.negotiations.count) of \(rules.negotiationSlots) open" }

    public var slotsFull: Bool { record.negotiations.count >= rules.negotiationSlots }

    public var negotiations: [DockNegotiationRow] {
        let now = clock.now
        return record.negotiations.map { n in
            DockNegotiationRow(
                id: n.id, cityName: cityName(n.city), waitingOnMe: n.turn == .me,
                lines: n.latest.map(offerLines) ?? [],
                timerText: n.turn == .me ? n.expiresAt.map { Self.leftText($0.timeIntervalSince(now)) } : nil)
        }
    }

    public func thread(_ id: String) -> [DockThreadRow] {
        guard let n = record.negotiations.first(where: { $0.id == id }) else { return [] }
        return n.thread.enumerated().map { index, m in
            DockThreadRow(
                id: index, author: m.by == .me ? "You offered" : "\(cityName(n.city)) proposed",
                lines: offerLines(m.offer))
        }
    }

    /// The log, newest first, "You sent ... / You received ..." (R7.14).
    public var logLines: [String] {
        record.log.sorted { $0.endedAt > $1.endedAt }.map { "\($0.sentLine) / \($0.receivedLine)" }
    }

    public var termChoices: [(index: Int, text: String)] {
        rules.terms.enumerated().map { ($0.offset, "\($0.element.hours) hours") }
    }

    /// Send is off while the slots are full (R8.2).
    public var canSend: Bool {
        guard record.contract == nil else { return false }
        if case .counterForm = screen { return true }
        return !slotsFull
    }

    public var contractCard: DockContractCard? {
        guard let c = record.contract else { return nil }
        let now = clock.now
        let progress = ContractEngine.progress(c, now: now, partner: partner, rules: rules, calendar: calendar)
        let term = max(1, Double(c.termHours) * 3600)
        let ended = now >= c.endsAt
        let name = cityName(c.city)
        return DockContractCard(
            cityName: name, cityIcon: rules.cities.first { $0.id == c.city }?.icon ?? "",
            need: c.offer.need, offer: c.offer.offer, termText: "\(c.termHours) hour contract",
            timeLeftText: ended ? "Ended" : Self.leftText(c.endsAt.timeIntervalSince(now)),
            fraction: min(1, max(0, now.timeIntervalSince(c.signedAt) / term)),
            sentText: "So far you sent \(progress.sent) \(resourceName(c.offer.offer))",
            receiveText: "So far you will receive \(progress.received) \(resourceName(c.offer.need))",
            waitingText: ended && !progress.isFinal ? "Waiting for \(name)" : nil)
    }

    // MARK: Navigation and the draft

    public func selectCity(_ id: String) {
        guard rules.cities.contains(where: { $0.id == id }) else { return }
        selectedCity = id
        lastError = nil
    }

    public func openNegotiation(_ id: String) {
        selectedNegotiation = id
        isCountering = false
        lastError = nil
    }

    /// Back to the list.
    public func back() {
        selectedCity = nil
        selectedNegotiation = nil
        isCountering = false
        confirmingCancel = false
        lastError = nil
    }

    public func setNeed(_ r: ResourceType) { if tradable.contains(r) { need = r } }
    public func setOffer(_ r: ResourceType) { if tradable.contains(r) { offer = r } }
    public func setTerm(_ index: Int) { if rules.terms.indices.contains(index) { termIndex = index } }

    private var draft: Offer { Offer(need: need, offer: offer, termIndex: termIndex) }

    /// Opens the form to answer a city's offer, starting from its terms (R9.4).
    public func beginCounter(_ id: String) {
        guard let n = record.negotiations.first(where: { $0.id == id }), let latest = n.latest else { return }
        need = latest.need
        offer = latest.offer
        termIndex = latest.termIndex
        selectedNegotiation = id
        isCountering = true
        lastError = nil
    }

    // MARK: Actions

    /// Sends the draft to the picked city, or as a counter. Returns false on an error, kept in `lastError`.
    @discardableResult
    public func send() -> Bool {
        run {
            switch screen {
            case .offerForm(let cityId):
                let n = try service.send(draft, to: cityId, at: clock.now)
                selectedCity = nil
                selectedNegotiation = n.id
                isCountering = false
            case .counterForm(let id):
                try service.counter(id, with: draft, at: clock.now)
                isCountering = false
            default:
                break
            }
        }
    }

    @discardableResult
    public func accept(_ id: String) -> Bool {
        run { try service.accept(id, at: clock.now); back() }
    }

    @discardableResult
    public func decline(_ id: String) -> Bool {
        run { try service.decline(id); back() }
    }

    @discardableResult
    public func cancelNegotiation(_ id: String) -> Bool {
        run { try service.cancelNegotiation(id); back() }
    }

    /// First tap asks again, second tap ends the contract and pays nothing (R7.11).
    public func cancelContractTapped() {
        if confirmingCancel {
            service.cancelContract()
            confirmingCancel = false
            revision += 1
        } else {
            confirmingCancel = true
        }
    }

    public func keepContract() { confirmingCancel = false }

    /// Runs the Dock's rules for "now": a due reply becomes the contract, an ended term pays.
    /// A paid contract changes the wallet, so the city is saved like any other wallet change.
    public func tick() {
        guard isBuilt else { return }
        var state = city.state
        service.afterSync(events: [], now: clock.now, state: &state)
        if state.wallet != city.state.wallet { city.setWallet(state.wallet) }
        revision += 1
    }

    // MARK: Helpers

    private func run(_ body: () throws -> Void) -> Bool {
        do {
            try body()
            lastError = nil
            revision += 1
            return true
        } catch let error as DockError {
            lastError = error
            return false
        } catch {
            return false
        }
    }

    private func cityName(_ id: String) -> String { rules.cities.first { $0.id == id }?.name ?? id }
    private func negotiationCity(_ id: String) -> String {
        record.negotiations.first { $0.id == id }.map { cityName($0.city) } ?? ""
    }

    private func resourceName(_ r: ResourceType) -> String {
        (city.data.rule(for: r)?.displayName ?? r.rawValue.capitalized).lowercased()
    }

    /// "I need Stone", "I offer Wood", "For 24 hours". No amount, no percent (R9.2).
    private func offerLines(_ o: Offer) -> [String] {
        let hours = rules.terms.indices.contains(o.termIndex) ? rules.terms[o.termIndex].hours : 0
        return ["I need \(resourceName(o.need))", "I offer \(resourceName(o.offer))", "For \(hours) hours"]
    }

    /// "2 d 3 h left", "5 h 10 min left", "12 min left", "Less than a minute left".
    static func leftText(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(0, seconds) / 60)
        if minutes < 1 { return "Less than a minute left" }
        if minutes < 60 { return "\(minutes) min left" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) h \(minutes % 60) min left" }
        return "\(hours / 24) d \(hours % 24) h left"
    }
}
