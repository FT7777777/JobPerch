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
        case .off, .deliberate: return 520
        case .standard: return 380
        case .extraFirm: return 750
        }
    }
    public var feedbackStart: Double {
        switch self {
        case .off, .deliberate: return 120
        case .standard: return 90
        case .extraFirm: return 180
        }
    }
    public var minimumDuration: Double {
        switch self {
        case .off, .deliberate: return 0.35
        case .standard: return 0.30
        case .extraFirm: return 0.50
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
    public static let threshold = 520.0
    public static let feedbackStart = 120.0
    public static let minimumDuration = 0.35
    public static let minimumSamples = 4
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
        armed = distance >= sensitivity.threshold && samples >= Self.minimumSamples
            && timestamp - started >= sensitivity.minimumDuration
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
