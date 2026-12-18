/// Separate offline checks from the live background search before loading any store.
public enum AppLaunchMode: Equatable, Sendable {
    case interactive, selfTest, windowTest, automaticSearch, conflictingModes

    public init(arguments: [String]) {
        let flags = Set(arguments)
        let modes: [(String, Self)] = [
            ("--self-test", .selfTest),
            ("--ui-test", .windowTest),
            ("--auto-search", .automaticSearch)
        ]
        let requested = modes.filter { flags.contains($0.0) }
        self = requested.count > 1 ? .conflictingModes : (requested.first?.1 ?? .interactive)
    }
}
