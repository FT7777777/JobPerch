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
        case .standard: return 260
        case .extraFirm: return 1320
        }
    }
    public var minimumDownwardDistance: Double {
        switch self {
        case .off, .deliberate: return 100
        case .standard: return 32
        case .extraFirm: return 240
        }
    }
    public var feedbackStart: Double {
        switch self {
        case .off, .deliberate: return 90
        case .standard: return 45
        case .extraFirm: return 330
        }
    }
    public var minimumDuration: Double {
        switch self {
        case .off, .deliberate: return 0.34
        case .standard: return 0.18
        case .extraFirm: return 0.90
        }
    }
    public var minimumSamples: Int {
        switch self {
        case .standard: return 4
        case .off, .deliberate: return 5
        case .extraFirm: return 10
        }
    }
    public var description: String {
        switch self {
        case .off: return "Search only with the button or keyboard shortcut."
        case .standard: return "A shorter, intentional pull."
        case .deliberate: return "A longer, sustained downward or diagonal pull. This is the default."
        case .extraFirm: return "A longer, slower pull to prevent accidental searches."
        }
    }
}

/// Normalize AppKit scroll-wheel deltas to the physical input direction.
/// AppKit applies the user's natural-scrolling preference to these values.
public struct PullSearchScrollDelta: Equatable, Sendable {
    public let vertical: Double
    public let horizontal: Double

    public init(vertical: Double, horizontal: Double, invertedFromDevice: Bool) {
        self.vertical = invertedFromDevice ? -vertical : vertical
        self.horizontal = invertedFromDevice ? -horizontal : horizontal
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
    private var downwardDistance = 0.0
    private var started = 0.0
    private var initialSidewaysDistance = 0.0
    private var lastEvent: Double?
    private var samples = 0
    private var firstMovement: Double?
    private var lastMovement: Double?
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
              timestamp.isFinite, timestamp >= started, timestamp >= (lastEvent ?? started) else { cancel(); return 0 }
        lastEvent = timestamp
        if abs(vertical) > 1_000 || abs(horizontal) > 1_000 {
            cancel()
            return 0
        }
        // A diagonal trackpad gesture may contain isolated horizontal samples.
        // Do not count those toward distance or allow them to arm a search.
        if vertical >= -2 && vertical <= 2 && abs(horizontal) > 4 {
            // Permit a tiny sideways wobble at the start, not a horizontal swipe.
            if firstMovement == nil {
                initialSidewaysDistance += abs(horizontal)
                if initialSidewaysDistance > 12 { cancel() }
                return 0
            }
            guard downwardDistance > 2,
                  let last = lastMovement, timestamp - last <= 0.30 else { cancel(); return 0 }
            // A small sideways wobble after arming is not a reversal.
            if armed {
                if abs(horizontal) <= 10 && vertical >= 0 { return 1 }
                cancel()
                return 0
            }
            let progress = max(0, (distance - sensitivity.feedbackStart) / (sensitivity.threshold - sensitivity.feedbackStart))
            return min(0.95, progress, downwardDistance / sensitivity.minimumDownwardDistance)
        }
        if vertical < -2 && abs(horizontal) > 4 { cancel(); return 0 }
        // Scrolling into the list first must not turn into a refresh on reversal.
        if distance == 0 && vertical < -2 {
            cancel()
            return 0
        }
        if vertical > 2 {
            // A pause followed by a second movement is not a single sustained pull.
            if let last = lastMovement, timestamp - last > 0.30 {
                cancel()
                return 0
            }
            if firstMovement == nil { firstMovement = timestamp }
            lastMovement = timestamp
            samples += 1
        }
        // Limit the influence of unusually large individual trackpad deltas.
        // Accept diagonal pulls in either direction, but require a real downward component.
        let movement = vertical > 2 ? min(hypot(vertical, horizontal), 150) : min(0, vertical)
        downwardDistance = max(0, downwardDistance + min(vertical, 150))
        distance = min(sensitivity.threshold, max(0, distance + movement))
        // An idle event after a fast flick cannot arm the gesture. Only further
        // purposeful downward movement can arm it after the duration requirement.
        if distance < sensitivity.threshold || downwardDistance < sensitivity.minimumDownwardDistance { armed = false }
        else if vertical > 2 {
            armed = downwardDistance >= sensitivity.minimumDownwardDistance && samples >= sensitivity.minimumSamples
                && timestamp - (firstMovement ?? timestamp) >= sensitivity.minimumDuration
        }
        let progress = max(0, (distance - sensitivity.feedbackStart) / (sensitivity.threshold - sensitivity.feedbackStart))
        return armed ? 1 : min(0.95, progress, downwardDistance / sensitivity.minimumDownwardDistance)
    }

    public mutating func release(timestamp: Double? = nil) -> Bool {
        let fresh = timestamp.map { time in
            time.isFinite && time >= (lastEvent ?? started) &&
                time - (lastMovement ?? started) <= 0.35
        } ?? true
        let refresh = active && armed && fresh
        cancel()
        return refresh
    }

    public mutating func cancel() {
        active = false
        distance = 0
        downwardDistance = 0
        samples = 0
        firstMovement = nil
        lastMovement = nil
        armed = false
        started = 0
        initialSidewaysDistance = 0
        lastEvent = nil
    }
}
