import Foundation
import Observation
import SlimCityCore

/// Which part of the building sheet to scroll to (R20.5). Matches a badge's
/// `opens` value in the data file.
public enum SheetPart: String, Equatable, Sendable {
    case open
    case workers
    case people
    case upgrade
}

/// What the bottom drawer holds. Only the notification ask in the MVP.
public enum DrawerContent: Equatable, Sendable {
    case notificationAsk
}

/// Reserved for takeover screens. It has no cases in the MVP, so a takeover is a
/// new case plus a view (D9).
public enum FullScreenRoute: Equatable, Sendable {}

/// Everything that can be presented over the city (D9).
public enum Route: Equatable, Sendable {
    case buildCarousel
    case buildingSheet(id: UUID, part: SheetPart?)
    case resourcePopover(ResourceType)
    case peoplePopover
    case syncPopover
    case dailySummary
    case collected(CollectedPayload)
    case settings
    case drawer(DrawerContent)
    case dialog(HintRule)
    /// No Health access (R17). Covers the screen.
    case blocked
    case fullScreen(FullScreenRoute)
}

/// One router. `present` and `dismiss` are the only calls. The city view never
/// opens a screen by itself (R24).
@MainActor
@Observable
public final class Router {
    /// The presentation now showing, if any.
    public private(set) var current: Route?
    /// Stack for full-screen views. Empty in the MVP.
    public private(set) var fullScreenStack: [FullScreenRoute] = []

    public init() {}

    /// Shows a route. A blocked screen stays until Health access returns, so
    /// nothing else replaces it, except `blocked` itself.
    public func present(_ route: Route) {
        if current == .blocked, route != .blocked { return }
        if case .fullScreen(let screen) = route { fullScreenStack.append(screen) }
        current = route
    }

    /// Closes what is showing. The blocked screen only closes with `dismissBlocked`.
    public func dismiss() {
        guard current != .blocked else { return }
        current = nil
    }

    /// Closes the blocked screen once Health data returns (R17.3).
    public func dismissBlocked() {
        if current == .blocked { current = nil }
    }

    public var isBlocked: Bool { current == .blocked }
}
