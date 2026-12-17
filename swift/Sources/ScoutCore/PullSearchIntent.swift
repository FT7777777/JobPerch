import Foundation

public enum PullSearchSensitivity: String, Codable, CaseIterable, Identifiable, Sendable {
    case off, standard, deliberate, extraFirm
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .off: return "Off"
        case .standard: return "Standard"
        case .deliberate: return "Deliberate"
        case .extraFirm: return "Extra firm"
        }
    }
    public var threshold: Double {
        switch self {
        case .off, .deliberate: return 800
        case .standard: return 520
        case .extraFirm: return 1100
        }
    }
    public var feedbackStart: Double {
        switch self {
        case .off, .deliberate: return 200
        case .standard: return 120
        case .extraFirm: return 280
        }
    }
    public var minimumDuration: Double {
        switch self {
        case .off, .deliberate: return 0.55
        case .standard: return 0.35
        case .extraFirm: return 0.75
        }
    }
    public var minimumSamples: Int {
        switch self {
        case .standard: return 4
        case .off, .deliberate: return 6
        case .extraFirm: return 8
        }
    }
    public var description: String {
        switch self {
        case .off: return "Search only with the button or keyboard shortcut."
        case .standard: return "A shorter, intentional pull."
        case .deliberate: return "A firm pull; the current default."
        case .extraFirm: return "A longer, slower pull to prevent accidental searches."
        }
    }
}

/// Deliberate Safari-style pull-to-refresh intent, independent of AppKit.
/// Raw precise scroll deltas are accumulated only during a new top-edge gesture.
public struct PullSearchIntent {
    public static let threshold = PullSearchSensitivity.deliberate.threshold
    public static let feedbackStart = PullSearchSensitivity.deliberate.feedbackStart
    public static let minimumDuration = PullSearchSensitivity.deliberate.minimumDuration
    public static let minimumSamples = PullSearchSensitivity.deliberate.minimumSamples
    private let sensitivity: PullSearchSensitivity
    public private(set) var active = false
    private var distance = 0.0
    private var started = 0.0
    private var samples = 0
    private var armed = false

    public init(sensitivity: PullSearchSensitivity = .deliberate) {
        self.sensitivity = sensitivity
    }

    public mutating func begin(atTop: Bool, timestamp: Double) {
        cancel()
        started = timestamp
        active = sensitivity != .off && atTop && timestamp.isFinite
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
        distance = min(sensitivity.threshold, max(0, distance + vertical))
        // An idle event after a fast flick cannot arm the gesture. Only further
        // purposeful downward movement can arm it after the duration requirement.
        if distance < sensitivity.threshold { armed = false }
        else if vertical > 2 {
            armed = samples >= sensitivity.minimumSamples
                && timestamp - started >= sensitivity.minimumDuration
        }
        let progress = max(0, (distance - sensitivity.feedbackStart) / (sensitivity.threshold - sensitivity.feedbackStart))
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
