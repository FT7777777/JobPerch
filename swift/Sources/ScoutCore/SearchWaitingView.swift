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

/// Reflect travel at the two edges rather than accumulating frame-by-frame
/// movement. The logo stays inside the available space even after a resize.
struct SearchLogoBounce {
    /// Accumulate only active animation time; the idle gap between searches
    /// and time spent in the background never advance the corner schedule.
    static func activeElapsed(saved: Double, startedAt: Double?, now: Double) -> Double {
        let base = saved.isFinite ? max(0, saved) : 0
        guard let startedAt, startedAt.isFinite, now.isFinite else { return base }
        return base + max(0, now - startedAt)
    }

    static func seededRandom(seed: UInt64, salt: UInt64) -> Double {
        var value = seed &+ salt &* 0x9E3779B97F4A7C15
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return Double((value ^ (value >> 31)) % 10_000) / 10_000
    }

    /// A deterministic set of independently randomized intervals; the seed and
    /// elapsed active time persist, so new searches don't reset the countdown.
    struct CornerSchedule {
        let durations: [Double]
        let ends: [Double]
        let total: Double

        init(seed: UInt64) {
            var durations: [Double] = []
            var ends: [Double] = []
            var total = 0.0
            for index in 0..<128 {
                var duration = 60 + floor(SearchLogoBounce.seededRandom(seed: seed, salt: UInt64(index) + 1000) * 241)
                if durations.last == duration || (index == 127 && durations.first == duration) {
                    duration = duration == 300 ? 299 : duration + 1
                }
                durations.append(duration)
                total += duration
                ends.append(total)
            }
            self.durations = durations
            self.ends = ends
            self.total = total
        }

        struct Frame {
            let cycle: Double
            let index: Int
            let fraction: Double
            let sinceCorner: Double
            var hasHit: Bool { cycle > 0 || index > 0 }
        }

        func frame(at elapsed: Double) -> Frame {
            let time = elapsed.isFinite ? max(0, elapsed) : 0
            let cycle = floor(time / total)
            let within = time.truncatingRemainder(dividingBy: total)
            let index = ends.firstIndex(where: { $0 > within }) ?? durations.count - 1
            let start = index == 0 ? 0 : ends[index - 1]
            let since = max(0, within - start)
            return Frame(cycle: cycle, index: index, fraction: min(1, since / durations[index]), sinceCorner: since)
        }
    }

    /// Precompute reflected travel for the current layout outside the animation
    /// timeline. Integer wall counts keep each scheduled arrival continuous.
    struct CornerAxisPlan {
        let span: Double
        let phase: Double
        let wobble: Double
        let counts: [Double]
        let starts: [Double]
        let total: Double

        init(schedule: CornerSchedule, span: Double, phase: Double, preferredSpeed: Double,
             wobble: Double, oddWallCount: Bool = false) {
            self.span = span
            self.phase = min(0.95, max(0.05, phase))
            self.wobble = min(0.12, max(-0.12, wobble))
            var counts: [Double] = [], starts: [Double] = []
            var total = 0.0
            for duration in schedule.durations {
                var count = span > 0 ? max(1, (preferredSpeed * duration / span).rounded()) : 1
                if oddWallCount && count.truncatingRemainder(dividingBy: 2) == 0 { count += 1 }
                starts.append(total)
                counts.append(count)
                total += count
            }
            self.counts = counts
            self.starts = starts
            self.total = total
        }

        func position(at frame: CornerSchedule.Frame) -> (position: Double, hits: Int) {
            let f = frame.fraction
            let eased = f + wobble * sin(2 * .pi * f)
            let offset = !frame.hasHit ? phase * (1 - eased) : 0
            let units = frame.cycle * total + starts[frame.index] + counts[frame.index] * eased + offset
            return SearchLogoBounce.axis(distance: span * units, span: span)
        }
    }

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

/// A DVD-style bouncing JobPerch wordmark, independent of real search progress.
public struct SearchWaitingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("jobperch.cornerElapsed") private var savedElapsed = 0.0
    @AppStorage("jobperch.cornerSeed") private var savedSeed = ""
    @State private var animationBase = 0.0
    @State private var activeSince: Double?
    @State private var visible = false
    @State private var cornerCelebrated = false
    @State private var seed = UInt64.random(in: 1...UInt64.max)
    private let colors: [Color] = (0..<24).map { Color(hue: Double($0) / 24, saturation: 0.78, brightness: 0.88) }

    private func random(_ salt: UInt64) -> Double {
        SearchLogoBounce.seededRandom(seed: seed, salt: salt)
    }
    public init() {}

    private func resumeIfVisible() {
        guard visible, !reduceMotion, scenePhase == .active, activeSince == nil else { return }
        animationBase = max(animationBase, SearchLogoBounce.activeElapsed(saved: savedElapsed, startedAt: nil, now: 0))
        activeSince = ProcessInfo.processInfo.systemUptime
    }

    private func pauseAnimation() {
        guard let activeSince else { return }
        animationBase = SearchLogoBounce.activeElapsed(saved: animationBase, startedAt: activeSince,
            now: ProcessInfo.processInfo.systemUptime)
        savedElapsed = max(savedElapsed.isFinite ? savedElapsed : 0, animationBase)
        self.activeSince = nil
    }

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
                    let schedule = SearchLogoBounce.CornerSchedule(seed: seed)
                    let spanX = max(0, width - logoWidth)
                    let spanY = max(0, height - logoHeight)
                    let xPlan = SearchLogoBounce.CornerAxisPlan(schedule: schedule, span: spanX,
                        phase: random(3), preferredSpeed: 95 + random(1) * 60,
                        wobble: 0.04 + random(5) * 0.06, oddWallCount: true)
                    let yPlan = SearchLogoBounce.CornerAxisPlan(schedule: schedule, span: spanY,
                        phase: random(4), preferredSpeed: 75 + random(2) * 65,
                        wobble: -0.04 - random(6) * 0.06)
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: activeSince == nil)) { _ in
                        let elapsed = SearchLogoBounce.activeElapsed(saved: animationBase, startedAt: activeSince,
                            now: ProcessInfo.processInfo.systemUptime)
                        let frame = schedule.frame(at: elapsed)
                        let x = xPlan.position(at: frame)
                        let y = yPlan.position(at: frame)
                        let celebrate = frame.hasHit && frame.sinceCorner < 2 && spanX > 10 && spanY > 10
                        let hits = x.hits + y.hits
                        // Alternate palette halves to guarantee a color change on single-edge hits.
                        let colorIndex = Int(random(UInt64(hits) + 10) * 12) + (hits % 2) * 12
                        let edge = min(min(x.position, max(0, width - logoWidth - x.position)),
                                       min(y.position, max(0, height - logoHeight - y.position)))
                        let compression = max(0, 1 - edge / 28)
                        let squash = 1 - 0.20 * compression * compression
                        logo(color: colors[colorIndex])
                            .scaleEffect(x: scale * CGFloat(1 + (1 - squash) * 0.4), y: scale * CGFloat(squash))
                            .shadow(color: colors[colorIndex].opacity(0.25 * compression), radius: 6 * compression)
                            .position(x: logoWidth / 2 + x.position, y: logoHeight / 2 + y.position)
                            .onChange(of: celebrate, initial: true) { _, hit in
                                cornerCelebrated = hit
                            }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
            // Replace, rather than insert, the status lines during a celebration
            // so the logo's available travel area does not suddenly shrink.
            ZStack {
                VStack(spacing: 5) {
                    Text("Finding your next opportunity").font(.headline)
                    Text("Your results will appear when the search is complete.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .opacity(cornerCelebrated && !reduceMotion ? 0 : 1)
                .accessibilityHidden(cornerCelebrated && !reduceMotion)
                VStack(spacing: 5) {
                    Label("You hit a corner!", systemImage: "sparkles")
                        .font(.headline).foregroundStyle(.teal)
                    Text("Congrats, you finally did it!").font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .opacity(cornerCelebrated && !reduceMotion ? 1 : 0)
                .accessibilityHidden(!cornerCelebrated || reduceMotion)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            visible = true
            if let persisted = UInt64(savedSeed), persisted != 0 { seed = persisted }
            else { savedSeed = String(seed) }
            animationBase = SearchLogoBounce.activeElapsed(saved: savedElapsed, startedAt: nil, now: 0)
            resumeIfVisible()
        }
        .onDisappear {
            visible = false
            pauseAnimation()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { resumeIfVisible() }
            else { pauseAnimation() }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { pauseAnimation() }
            else { resumeIfVisible() }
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
