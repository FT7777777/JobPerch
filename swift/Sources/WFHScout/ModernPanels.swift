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
