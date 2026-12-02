/// How placing and upgrading work (R9). `.timed` is the game: placing is free and
/// scaffolds fill over time. `.instant` is a debug mode: the full cost comes
/// from the stockpile and the building is ready at once. Never stored.
public enum ConstructionMode: Equatable, Sendable {
    case timed
    case instant
}
