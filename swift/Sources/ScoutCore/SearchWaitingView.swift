import SwiftUI

/// A single top-of-page progress panel; only the bar represents actual progress.
public struct SearchProgressPanel: View {
    public let progress: ScanProgress
    public let stop: () -> Void
    public init(progress: ScanProgress, stop: @escaping () -> Void) {
        self.progress = progress
        self.stop = stop
    }
    public var body: some View {
        let fraction = min(1.0, max(0.0, Double(progress.done) / Double(max(1, progress.total))))
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(progress.total > 0 && progress.done >= progress.total ? "Finalizing results…" : "Searching · \(Int(fraction * 100))%")
                        .font(.headline)
                    Text(progress.current.isEmpty ? progress.message : "Checking " + progress.current)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("\(progress.found) found").font(.subheadline.monospacedDigit())
                Button(role: .destructive, action: stop) {
                    Label("Stop", systemImage: "stop.fill").labelStyle(.titleOnly)
                }.buttonStyle(.bordered)
            }
            ProgressView(value: fraction, total: 1)
                .accessibilityLabel("Search progress")
            Text("\(progress.done) of \(progress.total) sources checked")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Keep the result total visible and the full breakdown readable on every device.
public struct SearchCompletionDetails: View {
    public let message: String
    @State private var showingBreakdown = false

    public init(message: String) { self.message = message }

    public var body: some View {
        let summary = SearchCompletionText(message)
        if !summary.headline.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        headline(summary.headline)
                        if summary.breakdown != nil { detailsButton }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 4) {
                        headline(summary.headline)
                        if summary.breakdown != nil { detailsButton }
                    }
                }
                if showingBreakdown, let breakdown = summary.breakdown {
                    Text("Left out: " + breakdown)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .onChange(of: message) { _, _ in showingBreakdown = false }
        }
    }

    private func headline(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var detailsButton: some View {
        Button { showingBreakdown.toggle() } label: {
            Label(showingBreakdown ? "Hide details" : "Search details",
                  systemImage: showingBreakdown ? "chevron.up" : "chevron.down")
                .font(.caption)
                #if os(iOS)
                .frame(minHeight: 44)
                #endif
        }
        .buttonStyle(.borderless)
        .accessibilityValue(showingBreakdown ? "Expanded" : "Collapsed")
    }
}

/// Reflect travel at the two edges rather than accumulating frame-by-frame
/// movement. The logo stays inside the available space even after a resize.
struct SearchLogoBounce {
    // A corner hit within one rendered frame; collapsed axes cannot hit a corner.
    static func isCorner(x: Double, y: Double, spanX: Double, spanY: Double, tolerance: Double = 5) -> Bool {
        guard spanX > tolerance * 2, spanY > tolerance * 2, tolerance >= 0,
              x >= 0, x <= spanX, y >= 0, y <= spanY else { return false }
        return min(x, spanX - x) <= tolerance && min(y, spanY - y) <= tolerance
    }

    static func axis(distance: Double, span: Double) -> (position: Double, hits: Int) {
        guard span > 0, span.isFinite, distance.isFinite, distance >= 0 else { return (0, 0) }
        let segments = floor(distance / span)
        // Only the small modulo is needed for selecting a color.
        let hits = Int(segments.truncatingRemainder(dividingBy: 60))
        let remainder = distance.truncatingRemainder(dividingBy: span)
        return (hits.isMultiple(of: 2) ? remainder : span - remainder, hits)
    }
}

/// One per running app, not per search view. The wall-clock deadline keeps
/// advancing while no search is shown; overdue hits wait for a visible bird.
struct CornerHitClock {
    private(set) var deadline: Date
    init(now: Date, interval: TimeInterval) {
        deadline = now.addingTimeInterval(Self.bounded(interval))
    }
    private static func bounded(_ interval: TimeInterval) -> TimeInterval {
        min(300, max(60, interval))
    }
    func visibleDeadline(now: Date) -> Date {
        max(deadline, now.addingTimeInterval(0.8))
    }
    mutating func didHit(now: Date, interval: TimeInterval) {
        deadline = now.addingTimeInterval(Self.bounded(interval))
    }
}

@MainActor private enum SearchCornerSession {
    static var clock = CornerHitClock(now: Date(), interval: .random(in: 60...300))
}

/// A DVD-style bouncing JobPerch wordmark, independent of real search progress.
public struct SearchWaitingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()
    @State private var cornerCelebrated = false
    @State private var scheduledHit = Date.distantFuture
    @State private var hitsCelebrated = 0
    @State private var lastCornerHit: Date?
    @State private var startX: Double?
    @State private var startY: Double?
    @State private var seed = UInt64.random(in: 1...UInt64.max)
    private let colors: [Color] = (0..<24).map { Color(hue: Double($0) / 24, saturation: 0.78, brightness: 0.88) }

    private func random(_ salt: UInt64) -> Double {
        var value = seed &+ salt &* 0x9E3779B97F4A7C15
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return Double((value ^ (value >> 31)) % 10_000) / 10_000
    }
    public init() {}

    public var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geometry in
                let width = max(0, geometry.size.width)
                let height = max(0, geometry.size.height)
                // Reserve the true rendered dimensions for both axes, including
                // the bounce stretch, so the mark stays inside compact layouts.
                let scale = min(1.45, min(width / 188, height / 84))
                let logoWidth = 188 * scale
                let logoHeight = 84 * scale
                if reduceMotion {
                    logo(color: .teal)
                        .scaleEffect(scale)
                        .position(x: width / 2, y: height / 2)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        let elapsed = max(0, context.date.timeIntervalSince(started))
                        let vx = 95 + random(1) * 60
                        let vy = 75 + random(2) * 65
                        let dx = elapsed * vx + 32 * sin(elapsed * 1.4 + random(5) * 6.28) - 32 * sin(random(5) * 6.28)
                        let dy = elapsed * vy + 25 * sin(elapsed * 1.8 + random(6) * 6.28) - 25 * sin(random(6) * 6.28)
                        let spanX = width - logoWidth
                        let spanY = height - logoHeight
                        let x = SearchLogoBounce.axis(distance: spanX * (startX ?? random(3)) + dx, span: spanX)
                        let y = SearchLogoBounce.axis(distance: spanY * (startY ?? random(4)) + dy, span: spanY)
                        let targetX = random(UInt64(hitsCelebrated) + 100) < 0.5 ? 0.0 : 1.0
                        let targetY = random(UInt64(hitsCelebrated) + 200) < 0.5 ? 0.0 : 1.0
                        let room = spanX > 10 && spanY > 10
                        let approach = room ? min(1, max(0, 1 - scheduledHit.timeIntervalSince(context.date) / 0.8)) : 0
                        let eased = approach * approach * (3 - 2 * approach)
                        // Outside the scheduled approach, avoid an accidental
                        // two-edge collision so only the timer awards hits.
                        let nearCorner = SearchLogoBounce.isCorner(x: x.position, y: y.position, spanX: spanX, spanY: spanY)
                        let naturalY = nearCorner && elapsed > 0.1 ? (y.position < spanY / 2 ? 6.0 : spanY - 6.0) : y.position
                        let px = x.position * (1 - eased) + spanX * targetX * eased
                        let py = naturalY * (1 - eased) + spanY * targetY * eased
                        let due = room && approach >= 1
                        let hits = x.hits + y.hits + hitsCelebrated
                        // Alternate palette halves to guarantee a color change on single-edge hits.
                        let colorIndex = Int(random(UInt64(hits) + 10) * 12) + (hits % 2) * 12
                        let edge = min(min(px, max(0, spanX - px)),
                                       min(py, max(0, spanY - py)))
                        let compression = max(0, 1 - edge / 28)
                        let squash = 1 - 0.24 * compression * compression
                        let impactAge = lastCornerHit.map { context.date.timeIntervalSince($0) } ?? 1
                        let impactPulse = impactAge >= 0 && impactAge < 0.75
                            ? exp(-6.5 * impactAge) * cos(17 * impactAge) : 0
                        let impact = max(0, impactPulse)
                        let rebound = max(0, -impactPulse)
                        let impactTilt = impactAge >= 0 && impactAge < 0.75
                            ? (targetX < 0.5 ? -1.0 : 1.0) * 4.5 * exp(-7 * impactAge) * sin(17 * impactAge) : 0
                        logo(color: colors[colorIndex])
                            .scaleEffect(x: scale * CGFloat(1 + (1 - squash) * 0.35 + impact * 0.045),
                                         y: scale * CGFloat(squash * (1 - impact * 0.27 + rebound * 0.10)))
                            .rotationEffect(.degrees(impactTilt))
                            .shadow(color: colors[colorIndex].opacity(0.25 * compression + 0.12 * impact), radius: 6 * compression + 5 * impact)
                            .position(x: logoWidth / 2 + px, y: logoHeight / 2 + py)
                            .onChange(of: due, initial: true) { _, hit in
                                guard hit else { return }
                                // Rebound from the exact corner rather than jumping back.
                                let now = context.date
                                cornerCelebrated = true
                                lastCornerHit = now
                                startX = targetX
                                startY = targetY
                                started = now
                                hitsCelebrated += 1
                                SearchCornerSession.clock.didHit(now: now, interval: .random(in: 60...300))
                                scheduledHit = SearchCornerSession.clock.deadline
                            }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
            VStack(spacing: 5) {
                if cornerCelebrated && !reduceMotion {
                    Label("Congrats, you finally did it!", systemImage: "sparkles")
                        .font(.headline).foregroundStyle(.teal)
                }
                Text("Finding your next opportunity").font(.headline)
                Text("Your results will appear when the search is complete.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            let now = Date()
            started = now
            scheduledHit = SearchCornerSession.clock.visibleDeadline(now: now)
        }
    }

    private func logo(color: Color) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 7) {
                Image(systemName: "bird.fill")
                    .font(.system(size: 26, weight: .bold))
                    .padding(6)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                Text("JobPerch")
                    .font(.system(size: 23, weight: .heavy, design: .rounded))
                    .tracking(-0.9)
            }
            Capsule()
                .fill(LinearGradient(colors: [color.opacity(0.45), color, color.opacity(0.45)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 136, height: 5)
        }
        .foregroundStyle(color)
        .shadow(color: color.opacity(0.16), radius: 4, y: 2)
        .frame(width: 172, height: 76)
        .accessibilityLabel("JobPerch")
    }
}
