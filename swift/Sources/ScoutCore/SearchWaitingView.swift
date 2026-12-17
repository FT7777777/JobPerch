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

/// Decorative animation, independent of progress, with a low-frequency clock
/// only while visible. It never displays partial listings or fake result counts.
public struct SearchWaitingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public init() {}
    public var body: some View {
        VStack(spacing: 20) {
            if reduceMotion {
                illustration(phase: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 3.2 * 2 * Double.pi
                    illustration(phase: phase)
                }
            }
            VStack(spacing: 6) {
                Text("Finding your next opportunity").font(.title2.bold())
                Text("Checking job boards and employers. Your results will appear when the search is complete.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func illustration(phase: Double) -> some View {
        ZStack {
            Circle().fill(Color.accentColor.opacity(0.06)).frame(width: 170, height: 170)
            ForEach(0..<3, id: \.self) { i in
                RoundedRectangle(cornerRadius: 12)
                    .fill(.regularMaterial)
                    .overlay {
                        VStack(alignment: .leading, spacing: 7) {
                            Image(systemName: "briefcase.fill").font(.system(size: 16)).foregroundStyle(Color.accentColor)
                            Capsule().fill(Color.secondary.opacity(0.23)).frame(width: 70, height: 6)
                            Capsule().fill(Color.secondary.opacity(0.14)).frame(width: 45, height: 5)
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor.opacity(0.16)))
                    .frame(width: 105, height: 72)
                    .rotationEffect(.degrees(Double(i - 1) * 12))
                    .offset(x: CGFloat(i - 1) * 33, y: CGFloat(11 + 5 * sin(phase + Double(i) * 0.8)))
            }
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(10)
                .background(.regularMaterial, in: Circle())
                .offset(x: CGFloat(38 * sin(phase)), y: CGFloat(-29 + 8 * cos(phase)))
        }
        .frame(width: 210, height: 180)
        .accessibilityHidden(true)
    }
}
