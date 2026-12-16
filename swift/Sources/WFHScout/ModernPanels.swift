import SwiftUI

/// A little depth and color, layered over the app's existing appearance settings.
private struct ModernPanel: ViewModifier {
    let tint: Color
    @Environment(\.solidCards) private var solidCards
    func body(content: Content) -> some View {
        content
            .glassCard(cornerRadius: 20)
            .background {
                if !solidCards {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(tint.opacity(0.08))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(LinearGradient(colors: [tint.opacity(0.40), tint.opacity(0.07)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func modernPanel(tint: Color) -> some View { modifier(ModernPanel(tint: tint)) }
}

/// Real shortcuts, with a soft spring on pointer hover and press.
struct DashboardTile: View {
    let title: String
    let detail: String
    let icon: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 40, height: 40)
                        .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Text(title).font(.sHeadline).foregroundStyle(.primary).lineLimit(1)
                Text(detail).font(.sCaption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modernPanel(tint: tint)
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .scaleEffect(hovering && !reduceMotion ? 1.025 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.62), value: hovering)
        .onHover { hovering = $0 }
        .help(title + " · " + detail)
        .accessibilityLabel(title + ", " + detail)
    }
}

 
/// A compact, directly toggleable filter with a visible selection state.
struct BrowseFilterChip: View {
    let title: String
    let icon: String
    let tint: Color
    let isOn: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).foregroundStyle(isOn ? Color.white : tint)
                Text(title).font(.sCallout.weight(.medium))
                if isOn {
                    Image(systemName: "checkmark").font(.sCaption2.bold())
                }
            }
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(isOn ? tint : tint.opacity(0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(isOn ? 0 : 0.2)).allowsHitTesting(false))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.75), value: isOn)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .help(isOn ? "Remove " + title + " filter" : "Filter by " + title)
    }
}

/// A session-only count of decisions the user actually made.
struct SessionMetric: View {
    let title: String
    let value: Int
    let icon: String
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(value)").font(.sTitle3.bold().monospacedDigit())
                    .contentTransition(.numericText())
                Text(title).font(.sCaption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.76), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
    }
}

 
struct CollectionMetric: View {
    let title: String
    let count: Int
    let icon: String
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).font(.sTitle2).foregroundStyle(tint)
            Text("\(count)").font(.system(size: 29 * TextScale.factor, weight: .bold, design: .rounded))
                .monospacedDigit().contentTransition(.numericText())
            Text(title).font(.sCallout).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modernPanel(tint: tint)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.74), value: count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(count)")
    }
}
