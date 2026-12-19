import SwiftUI

/// A large, readable pull-to-search affordance with clear armed feedback.
/// The existing search progress card takes over once a search starts.
struct PullSearchIndicator: View {
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var armed: Bool { progress >= 1 }

    var body: some View {
        VStack(spacing: 11) {
            ZStack {
                Circle().strokeBorder(Color.secondary.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: armed ? "arrow.clockwise.circle.fill" : "arrow.clockwise")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .rotationEffect(.degrees(reduceMotion ? 0 : (armed ? 0 : progress * 270)))
                    .scaleEffect(armed && !reduceMotion ? 1.16 : 1)
                    .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72), value: armed)
            }
            .frame(width: 88, height: 88)
            Text(armed ? "Release to search" : "Pull farther to search")
                .font(.sTitle3.weight(armed ? .bold : .semibold))
                .foregroundStyle(armed ? Color.primary : Color.secondary)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.accentColor.opacity(armed ? 0.48 : 0.16), lineWidth: armed ? 2 : 1))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
        .offset(y: reduceMotion ? 0 : min(26, progress * 26))
        .accessibilityLabel(armed ? "Release to search for jobs" : "Pull down to search for jobs")
        .accessibilityValue("\(Int(max(0, min(1, progress)) * 100)) percent")
    }
}
