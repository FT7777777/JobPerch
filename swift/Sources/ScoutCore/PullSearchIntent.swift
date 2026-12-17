import Foundation

/// Deliberate Safari-style pull-to-refresh intent, independent of AppKit.
/// Raw precise scroll deltas are accumulated only during a new top-edge gesture.
public struct PullSearchIntent {
    public static let threshold = 320.0
    public static let feedbackStart = 64.0
    public private(set) var active = false
    private var distance = 0.0

    public init() {}

    public mutating func begin(atTop: Bool) {
        distance = 0
        active = atTop
    }

    /// Progress is invisible during short incidental pulls. Reversing a pull
    /// disarms it again, and a primarily horizontal gesture cancels completely.
    public mutating func update(vertical: Double, horizontal: Double) -> Double {
        guard active, vertical.isFinite, horizontal.isFinite else { cancel(); return 0 }
        if abs(horizontal) > max(4, abs(vertical)) {
            cancel()
            return 0
        }
        distance = min(Self.threshold, max(0, distance + vertical))
        return max(0, (distance - Self.feedbackStart) / (Self.threshold - Self.feedbackStart))
    }

    public mutating func release() -> Bool {
        let armed = active && distance >= Self.threshold
        cancel()
        return armed
    }

    public mutating func cancel() {
        active = false
        distance = 0
    }
}
