import SwiftUI

/// Two tone pairs keep chips readable without relying on translucent material.
enum PerchBrand {
    static let lightInk: UInt32 = 0x00564A
    static let darkInk: UInt32 = 0x84E8CF
    static let lightChip: UInt32 = 0xD9F3EB
    static let darkChip: UInt32 = 0x183C37
    static let lightFill: UInt32 = 0x005F54
    static let darkFill: UInt32 = 0x167367

    static func color(_ rgb: UInt32) -> Color {
        Color(red: Double((rgb >> 16) & 255) / 255,
              green: Double((rgb >> 8) & 255) / 255,
              blue: Double(rgb & 255) / 255)
    }
}

public let perchAccentOptions = ["ocean", "blue", "teal", "green", "mint", "cyan", "indigo"]

public func perchAccentName(_ key: String) -> String {
    key == "ocean" ? "Evergreen" : key.capitalized
}

public func perchAppearanceScheme(_ appearance: String, forceDark: Bool = false) -> ColorScheme? {
    if forceDark || appearance == "dark" { return .dark }
    return appearance == "light" ? .light : nil
}

public func appAccent(_ name: String, scheme: ColorScheme = .light) -> Color {
    switch name {
    case "blue": return .blue
    case "green": return .green
    case "teal": return .teal
    case "mint": return .mint
    case "cyan": return .cyan
    case "indigo": return .indigo
    default: return PerchBrand.color(scheme == .dark ? PerchBrand.darkInk : PerchBrand.lightInk)
    }
}

/// Prominent controls use a deeper evergreen fill than links and selection outlines.
public func perchProminentAccent(_ name: String, scheme: ColorScheme) -> Color {
    if name == "ocean" || !perchAccentOptions.contains(name) {
        return PerchBrand.color(scheme == .dark ? PerchBrand.darkFill : PerchBrand.lightFill)
    }
    return appAccent(name, scheme: scheme)
}

public struct PerchNewListingBadge: View {
    @Environment(\.colorScheme) private var scheme
    private let font: Font

    public init(font: Font = .caption2.bold()) { self.font = font }

    public var body: some View {
        let dark = scheme == .dark
        Label("NEW", systemImage: "sparkles")
            .font(font)
            .foregroundStyle(PerchBrand.color(dark ? PerchBrand.darkInk : PerchBrand.lightInk))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(PerchBrand.color(dark ? PerchBrand.darkChip : PerchBrand.lightChip), in: Capsule())
            .accessibilityLabel("New job")
    }
}

public enum PerchPage: String, CaseIterable, Identifiable, Sendable {
    case today = "Today", jobs = "Jobs", saved = "Saved", sites = "More Job Sites", companies = "My Companies", add = "Add Companies", applied = "Applied", achievements = "Achievements", history = "History", check = "Check a Job"
    public var id: String { rawValue }
    /// Sidebar sections.
    public static let groups: [(title: String, items: [PerchPage])] = [
        ("Find jobs", [.today, .jobs, .saved, .sites, .check]), ("Companies", [.companies]),
        ("Your progress", [.applied, .achievements]),
    ]
    /// One line under the page title saying what the page is for.
    public var subtitle: String {
        switch self {
        case .today: return "Your plan, what's coming up and the best new jobs"
        case .jobs: return "Jobs in your selected states and work arrangements"
        case .saved: return "Jobs to apply to later and favorite companies"
        case .sites: return "LinkedIn, Indeed and more, opened in your browser"
        case .companies: return "Employers checked on every search"
        case .add: return "Add employers by link, list or bookmarks"
        case .applied: return "Track where you applied"
        case .achievements: return "Badges for searching and applying"
        case .history: return "Your last 30 searches"
        case .check: return "Paste a text, email or post to spot a scam"
        }
    }
    /// Pages reached from inside another page highlight that page in the sidebar.
    public var sidebarParent: PerchPage {
        switch self {
        case .add: return .companies
        case .history: return .jobs
        default: return self
        }
    }
    /// Each page's color in the sidebar.
    public var color: Color {
        switch self {
        case .today: return .orange
        case .jobs: return .blue
        case .saved: return .teal
        case .sites: return .cyan
        case .companies: return .indigo
        case .add: return .mint
        case .applied: return .green
        case .achievements: return .yellow
        case .history: return .orange
        case .check: return .pink
        }
    }
    /// Name saved in settings for the start page.
    public var key: String { String(describing: self) }
    public var icon: String {
        switch self {
        case .today: return "sun.max"
        case .jobs: return "briefcase"
        case .saved: return "bookmark"
        case .sites: return "safari"
        case .companies: return "building.2"
        case .add: return "plus.rectangle.on.rectangle"
        case .applied: return "checkmark.seal"
        case .achievements: return "trophy"
        case .history: return "clock.arrow.circlepath"
        case .check: return "checkmark.shield"
        }
    }
}

/// A colored circle with the company's initials (no logos, so no trademark issues).
public struct CompanyBadge: View {
    let name: String
    var size: CGFloat = 22
    public init(name: String, size: CGFloat = 22) {
        self.name = name
        self.size = size
    }
    public var body: some View {
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).prefix(2)
        let initials = words.map { String($0.prefix(1)).uppercased() }.joined()
        let hue = 0.30 + Double(abs(name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 })) / 360 * 0.32   // greens to blues
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(hue: hue, saturation: 0.6, brightness: 0.85), Color(hue: hue, saturation: 0.75, brightness: 0.6)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            #if os(macOS)
            .help(name)
            #endif
    }
}

/// Shared sidebar summary. Keep the exact count visible beyond the daily goal.
public struct PerchProgressSummary: View {
    private let today: Int, week: Int, goal: Int, streak: Int
    public init(today: Int, week: Int, goal: Int, streak: Int) {
        self.today = today
        self.week = week
        self.goal = goal
        self.streak = streak
    }
    public var body: some View {
        let met = goal > 0 && today >= goal
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.16), lineWidth: 4)
                if goal > 0 {
                    Circle().trim(from: 0, to: min(1, CGFloat(today) / CGFloat(max(1, goal))))
                        .stroke(AngularGradient(colors: [.teal, .mint, .green], center: .center),
                                style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: met ? "checkmark" : goal > 0 ? "target" : "paperplane.fill")
                    .font(.callout.bold()).foregroundStyle(met ? Color.green : Color.teal)
            }.frame(width: 34, height: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(goal > 0 ? "\(today) of \(goal) today" : "\(today) today")
                    .font(.headline).monospacedDigit()
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text("\(week) this week")
                        if streak > 1 { Label("\(streak)d", systemImage: "flame.fill").foregroundStyle(.orange) }
                    }
                    VStack(alignment: .leading) {
                        Text("\(week) this week")
                        if streak > 1 { Text("\(streak)-day streak").foregroundStyle(.orange) }
                    }
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("Applications")
            .accessibilityValue("\(today) today, daily goal \(goal), \(week) this week, \(streak)-day streak")
    }
}

public struct TodayAchievementCard: View {
    let badges: [Achievement]
    @AppStorage("jobperch.focusBadge") private var focus = ""
    public init(badges: [Achievement]) { self.badges = badges }
    public var body: some View {
        if let badge = todayAchievement(badges, focus: focus) {
            let earned = badge.unlocked != nil
            let pinned = badge.id == focus
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(earned ? "Goal achieved" : pinned ? "Your goal" : "Next achievement",
                          systemImage: earned ? "checkmark.seal.fill" : "trophy.fill")
                        .font(.subheadline.bold()).foregroundStyle(.teal)
                    Spacer()
                    Button(pinned ? (earned ? "Next goal" : "Unpin") : "Set goal") {
                        focus = pinned ? "" : badge.id
                    }.buttonStyle(.borderless)
                }
                Text(badge.name).font(.headline)
                Text(badge.desc).font(.subheadline).foregroundStyle(.secondary)
                if !earned {
                    HStack {
                        ProgressView(value: Double(min(badge.have, badge.goal)), total: Double(max(1, badge.goal)))
                        Text("\(badge.have) / \(badge.goal)").monospacedDigit().font(.caption.bold())
                    }
                }
            }.padding(.vertical, 4)
        }
    }
}
