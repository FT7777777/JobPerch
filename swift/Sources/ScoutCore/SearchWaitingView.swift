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
    @State private var started = Date()
    @State private var cornerCelebrated = false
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
                        let x = SearchLogoBounce.axis(distance: (width - logoWidth) * random(3) + dx, span: width - logoWidth)
                        let y = SearchLogoBounce.axis(distance: (height - logoHeight) * random(4) + dy, span: height - logoHeight)
                        let corner = SearchLogoBounce.isCorner(x: x.position, y: y.position, spanX: width - logoWidth, spanY: height - logoHeight)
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
                            .onChange(of: corner) { _, hit in
                                if hit { cornerCelebrated = true }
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
