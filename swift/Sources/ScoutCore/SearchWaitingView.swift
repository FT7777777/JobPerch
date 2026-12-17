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
    private let colors: [Color] = [.teal, .blue, .purple, .pink, .orange, .green]
    public init() {}

    public var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geometry in
                let width = max(0, geometry.size.width)
                let height = max(0, geometry.size.height)
                let logoWidth = min(172, width)
                let logoHeight = min(76, height)
                let scale = min(logoWidth / 172, logoHeight / 76)
                if reduceMotion {
                    logo(color: .teal)
                        .scaleEffect(scale)
                        .position(x: width / 2, y: height / 2)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        let elapsed = max(0, context.date.timeIntervalSince(started))
                        let x = SearchLogoBounce.axis(distance: (width - logoWidth) * 0.22 + elapsed * 118, span: width - logoWidth)
                        let y = SearchLogoBounce.axis(distance: (height - logoHeight) * 0.31 + elapsed * 91, span: height - logoHeight)
                        logo(color: colors[(x.hits + y.hits) % colors.count])
                            .scaleEffect(scale)
                            .position(x: logoWidth / 2 + x.position, y: logoHeight / 2 + y.position)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
            VStack(spacing: 5) {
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
                Image(systemName: "briefcase.fill")
                    .font(.system(size: 25, weight: .semibold))
                Text("JobPerch")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
            }
            Capsule()
                .fill(color.opacity(0.8))
                .frame(width: 126, height: 5)
        }
        .foregroundStyle(color)
        .frame(width: 172, height: 76)
    }
}
