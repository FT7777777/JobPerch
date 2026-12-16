import Foundation

/// Accumulate deliberate scroll direction before changing the header, avoiding tiny
/// trackpad reversals and horizontal gestures. Positive deltas reveal the header.
public struct PageHeaderScrollIntent {
    private var accumulated: Double = 0
    private let threshold: Double = 24

    public init() {}

    public mutating func reset() { accumulated = 0 }

    public mutating func update(vertical: Double, horizontal: Double) -> Bool? {
        guard vertical.isFinite, horizontal.isFinite,
              abs(vertical) > abs(horizontal), abs(vertical) >= 0.25 else { return nil }
        if (vertical > 0) != (accumulated > 0) { accumulated = 0 }
        accumulated += vertical
        guard abs(accumulated) >= threshold else { return nil }
        let reveal = accumulated > 0
        accumulated = 0
        return reveal
    }
}
