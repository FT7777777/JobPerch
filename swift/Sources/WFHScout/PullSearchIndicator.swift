import SwiftUI

/// A compact circular progress indicator like a browser's pull-to-reload affordance.
/// The existing search progress card takes over once a search starts.
struct PullSearchIndicator: View {
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var armed: Bool { progress >= 1 }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().strokeBorder(Color.secondary.opacity(0.2), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: armed ? "arrow.clockwise.circle.fill" : "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .rotationEffect(.degrees(reduceMotion ? 0 : (armed ? 0 : progress * 240)))
                    .scaleEffect(armed && !reduceMotion ? 1.1 : 1)
                    .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.62), value: armed)
            }
            .frame(width: 31, height: 31)
            Text(armed ? "Release to search" : "Keep pulling to search")
                .font(.sCallout.weight(armed ? .semibold : .medium))
                .foregroundStyle(armed ? Color.primary : Color.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
        .offset(y: reduceMotion ? 0 : min(22, progress * 22))
        .accessibilityLabel(armed ? "Release to search for jobs" : "Pull down to search for jobs")
    }
}
