import Foundation

/// Searchable navigation metadata, shared by the settings window and embedded page.
public enum SettingsCategory: String, CaseIterable, Identifiable, Sendable {
    case jobs, searching, sources, safety, stars, appearance, browser, resume, details, answers, comfort

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .jobs: return "Jobs"
        case .searching: return "Searching"
        case .sources: return "Companies & sources"
        case .safety: return "Safety"
        case .stars: return "Stars"
        case .appearance: return "Appearance"
        case .browser: return "Apply & links"
        case .resume: return "Resume"
        case .details: return "My details"
        case .answers: return "Answers"
        case .comfort: return "Comfort & data"
        }
    }
    public var icon: String {
        switch self {
        case .jobs: return "briefcase"
        case .searching: return "magnifyingglass"
        case .sources: return "building.2"
        case .safety: return "shield.lefthalf.filled"
        case .stars: return "star"
        case .appearance: return "paintpalette"
        case .browser: return "cursorarrow.click"
        case .resume: return "doc.text"
        case .details: return "person.text.rectangle"
        case .answers: return "text.bubble"
        case .comfort: return "sparkles"
        }
    }
    public var subtitle: String {
        switch self {
        case .jobs: return "Job types, locations, keywords and filters"
        case .searching: return "Automatic searches, speed and updates"
        case .sources: return "Employers, job boards and API keys"
        case .safety: return "Scams, verified employers and direct links"
        case .stars: return "Customize how jobs are rated"
        case .appearance: return "Theme, text size, layout and job cards"
        case .browser: return "Application browser, privacy and reset"
        case .resume: return "Resume import and job matching"
        case .details: return "Personal information for applications"
        case .answers: return "Reusable application answers"
        case .comfort: return "Notifications, goals, backups and data"
        }
    }
    private var keywords: String {
        switch self {
        case .jobs: return "remote hybrid onsite on-site office state pay salary benefits schedule degree full-time part-time contract exclude blocked senior sort group results keywords"
        case .searching: return "performance fast gentle normal concurrency refresh cache recheck frequency morning notifications version upgrade auto update"
        case .sources: return "catalog discovery board enable disable USAJOBS Adzuna Jooble credentials reputation API key"
        case .safety: return "fraud fake job ghost trust suspicious scam strict relaxed verified direct employer"
        case .stars: return "rating weights ranking pay requirements fit score"
        case .appearance: return "dark light midnight accent colors font compact row summaries glass startup top picks repeats"
        case .browser: return "Safari Chrome Firefox Edge Brave Arc external internal web browser extensions cookies login sessions password history bookmarks trackers privacy reset"
        case .resume: return "CV PDF skills match import replace remove"
        case .details: return "name email phone address contact pitch personal information"
        case .answers: return "interview questions salary experience templates copy"
        case .comfort: return "battery low power sleep awake dock badge sound volume achievements reminder weekly daily goal favorites saved hidden restore backup export import cache logs keyboard shortcuts"
        }
    }
    public static func matching(_ query: String) -> [SettingsCategory] {
        let terms = query.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard !terms.isEmpty else { return allCases }
        return allCases.filter { category in
            let haystack = (category.title + " " + category.subtitle + " " + category.keywords).lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
    }
}
