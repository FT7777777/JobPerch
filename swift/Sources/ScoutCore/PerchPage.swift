import Foundation

public enum PerchPage: String, CaseIterable, Identifiable, Sendable {
    case today = "Today", jobs = "Jobs", saved = "Saved", sites = "More Job Sites", companies = "My Companies", add = "Add Companies", applied = "Applied", achievements = "Achievements", history = "History", check = "Check a Job"
    public var id: String { rawValue }
    /// Keep the same destinations and labels on desktop, tablet, and phone.
    public static let groups: [(title: String, items: [PerchPage])] = [
        ("Search", [.jobs, .history, .sites, .check]),
        ("Your job search", [.today, .saved, .applied, .achievements]),
        ("Employers", [.companies]),
    ]
    public static let quickPages: [PerchPage] = [.today, .jobs, .saved, .applied]
    /// Navigation names can clarify a destination without changing saved settings.
    public var navigationTitle: String { self == .history ? "Search History" : rawValue }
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
        default: return self
        }
    }
    /// Name saved in settings for the start page.
    public var key: String { String(describing: self) }
    public static func launchPage(last: String?, fallback: String) -> PerchPage {
        let pages = groups.flatMap(\.items)
        return pages.first { $0.key == last } ?? pages.first { $0.key == fallback } ?? .today
    }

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
