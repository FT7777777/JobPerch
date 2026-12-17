import Foundation

/// Deliberate Safari-style pull-to-refresh intent, independent of AppKit.
/// Raw precise scroll deltas are accumulated only during a new top-edge gesture.
public struct PullSearchIntent {
    public static let threshold = 520.0
    public static let feedbackStart = 120.0
    public static let minimumDuration = 0.35
    public static let minimumSamples = 4
    public private(set) var active = false
    private var distance = 0.0
    private var started = 0.0
    private var samples = 0
    private var armed = false

    public init() {}

    public mutating func begin(atTop: Bool, timestamp: Double) {
        cancel()
        started = timestamp
        active = atTop && timestamp.isFinite
    }

    /// Short pulls stay invisible; a fast flick cannot arm even if its distance
    /// is sufficient. Reversing the pull disarms it before release.
    public mutating func update(vertical: Double, horizontal: Double, timestamp: Double) -> Double {
        guard active, vertical.isFinite, horizontal.isFinite,
              timestamp.isFinite, timestamp >= started else { cancel(); return 0 }
        if abs(horizontal) > max(4, abs(vertical)) {
            cancel()
            return 0
        }
        // Scrolling into the list first must not turn into a refresh on reversal.
        if distance == 0 && vertical < -2 {
            cancel()
            return 0
        }
        if vertical > 2 { samples += 1 }
        distance = min(Self.threshold, max(0, distance + vertical))
        armed = distance >= Self.threshold && samples >= Self.minimumSamples
            && timestamp - started >= Self.minimumDuration
        let progress = max(0, (distance - Self.feedbackStart) / (Self.threshold - Self.feedbackStart))
        return armed ? 1 : min(0.95, progress)
    }

    public mutating func release() -> Bool {
        let refresh = active && armed
        cancel()
        return refresh
    }

    public mutating func cancel() {
        active = false
        distance = 0
        samples = 0
        armed = false
        started = 0
    }
}
