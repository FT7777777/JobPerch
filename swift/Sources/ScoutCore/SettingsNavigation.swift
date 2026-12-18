import Foundation

/// Searchable navigation metadata, shared by the settings window and embedded page.
public enum SettingsCategory: String, CaseIterable, Identifiable, Sendable {
    case jobs, searching, updates, sources, safety, stars, appearance, browser, resume, details, answers, comfort

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .jobs: return "Jobs"
        case .searching: return "Searching"
        case .updates: return "Updates"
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
        case .updates: return "arrow.triangle.2.circlepath"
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
        case .searching: return "Automatic searches, notifications and speed"
        case .updates: return "Check for updates and read all release notes"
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
        case .searching: return "performance fast gentle normal concurrency refresh cache recheck frequency morning notifications battery presets throughput pull gesture trackpad swipe sensitivity refresh scroll"
        case .updates: return "auto update version upgrade download install whats new what's new what’s new changelog release notes history changes"
        case .sources: return "catalog discovery board enable disable USAJOBS Adzuna Jooble credentials reputation API key"
        case .safety: return "fraud fake job ghost trust suspicious scam strict relaxed verified direct employer"
        case .stars: return "rating weights ranking pay requirements fit score"
        case .appearance: return "dark light midnight accent colors font compact row summaries glass startup top picks repeats presets detailed balanced header title scrolling navigation"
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


/// Explicit presets change only the controls named in their descriptions.
public enum JobCardPreset: String, CaseIterable, Identifiable, Sendable {
    case compact, balanced, detailed
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
    public var description: String {
        switch self {
        case .compact: return "Compact rows with essential pay, location and rating."
        case .balanced: return "Default job-card details and recommendations."
        case .detailed: return "All job-card details, including descriptions and resume skills."
        }
    }
    public func apply(to settings: inout Settings) {
        settings.compactRows = self == .compact
        settings.showCompanyBadges = self != .compact
        settings.showStars = true
        settings.showPay = true
        settings.showLocation = true
        settings.showApplyTime = self != .compact
        settings.showCompetition = self != .compact
        settings.showVerified = true
        settings.showSkills = self != .compact
        settings.showSummaries = self != .compact
        settings.showTopPicks = self != .compact
        if self == .balanced {
            let defaults = Settings()
            settings.showCompanyBadges = defaults.showCompanyBadges
            settings.showApplyTime = defaults.showApplyTime
            settings.showCompetition = defaults.showCompetition
            settings.showVerified = defaults.showVerified
            settings.showSkills = defaults.showSkills
            settings.showSummaries = defaults.showSummaries
            settings.showTopPicks = defaults.showTopPicks
        }
    }
}

public enum SearchPerformancePreset: String, CaseIterable, Identifiable, Sendable {
    case battery, balanced, throughput
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .battery: return "Battery friendly"
        case .balanced: return "Balanced"
        case .throughput: return "High throughput"
        }
    }
    public var description: String {
        switch self {
        case .battery: return "16 checks at once; allow sleep and skip automatic searches in Low Power Mode."
        case .balanced: return "40 checks at once; keep awake during searches and respect Low Power Mode."
        case .throughput: return "64 checks at once; keep awake during searches and respect Low Power Mode."
        }
    }
    public func apply(to settings: inout Settings) {
        switch self {
        case .battery: settings.searchSpeed = "gentle"; settings.keepAwake = false
        case .balanced: settings.searchSpeed = "normal"; settings.keepAwake = true
        case .throughput: settings.searchSpeed = "fast"; settings.keepAwake = true
        }
        settings.skipAutoOnLowPower = true
    }
}

extension Settings {
    /// Empty remains the existing all-types sentinel. Do not let the last
    /// selected type be removed accidentally, which would select everything.
    public static let listEmploymentTypes = ["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Internship"]
    public mutating func setListEmploymentType(_ type: String, enabled: Bool) {
        guard Self.listEmploymentTypes.contains(type) else { return }
        var selected = Set(jobTypesShown.isEmpty ? Self.listEmploymentTypes : jobTypesShown)
        if enabled { selected.insert(type) }
        else if selected.count > 1 { selected.remove(type) }
        jobTypesShown = selected == Set(Self.listEmploymentTypes) ? [] : selected.sorted()
    }

    /// Reset only performance preferences, leaving schedules and search criteria unchanged.
    public mutating func resetSearchPerformance() {
        let defaults = Settings()
        searchSpeed = defaults.searchSpeed
        keepAwake = defaults.keepAwake
        skipAutoOnLowPower = defaults.skipAutoOnLowPower
        recheckAll = defaults.recheckAll
    }
}


extension Settings {
    /// Restore preferences without discarding user-authored application material.
    public func resetPreservingPersonalData() -> Settings {
        var next = Settings()
        next.homeState = homeState
        next.selectedStates = selectedStates
        next.trustCompanies = trustCompanies
        next.usajobsKey = usajobsKey
        next.usajobsEmail = usajobsEmail
        next.adzunaId = adzunaId
        next.adzunaKey = adzunaKey
        next.joobleKey = joobleKey
        next.myDetails = myDetails
        next.answers = answers
        next.alerts = alerts
        next.quickTopics = quickTopics
        next.myWPM = myWPM
        next.myKPH = myKPH
        next.lastSeenVersion = lastSeenVersion
        return next
    }

    public mutating func resetBrowserPreferences() {
        let defaults = Settings()
        useApplicationBrowser = defaults.useApplicationBrowser
        openLinksWith = defaults.openLinksWith
        markAppliedOnApply = defaults.markAppliedOnApply
        rememberBrowserSessions = defaults.rememberBrowserSessions
        rememberBrowserHistory = defaults.rememberBrowserHistory
        browserShowJobDetails = defaults.browserShowJobDetails
        browserBlockTrackers = defaults.browserBlockTrackers
        browserConfirmReload = defaults.browserConfirmReload
        browserConfirmClose = defaults.browserConfirmClose
    }

    public mutating func resetNotificationPreferences() {
        let defaults = Settings()
        notify = defaults.notify
        notifyMinNew = defaults.notifyMinNew
        notifyMinStars = defaults.notifyMinStars
        notifySound = defaults.notifySound
        notifyAchievements = defaults.notifyAchievements
        notifySearchDone = defaults.notifySearchDone
        searchDoneSound = defaults.searchDoneSound
        searchSound = defaults.searchSound
        unlockSound = defaults.unlockSound
        soundVolume = defaults.soundVolume
        goalReminder = defaults.goalReminder
        goalReminderHour = defaults.goalReminderHour
        weeklyReport = defaults.weeklyReport
        dockBadge = defaults.dockBadge
    }
}


/// A local wall-clock schedule, using the same HH:mm format as previous releases.
public enum SearchSchedule {
    public static func components(_ time: String) -> (hour: Int, minute: Int)? {
        let parts = time.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        return (h, m)
    }

    public static func timeOptions(including current: String) -> [String] {
        var times = (0..<48).map { String(format: "%02d:%02d", $0 / 2, ($0 % 2) * 30) }
        if components(current) != nil && !times.contains(current) { times.append(current) }
        return times.sorted { a, b in
            let x = components(a)!, y = components(b)!
            return x.hour * 60 + x.minute < y.hour * 60 + y.minute
        }
    }

    public static func intervalOptions(including current: Int) -> [Int] {
        let standard = [0, 1, 2, 3, 4, 6, 8, 12, 24, 48, 72, 168]
        return Array(Set(standard + (current >= 0 ? [current] : []))).sorted()
    }
}

/// Shared notification filtering for foreground and scheduled searches.
public func qualifyingNewJobs(_ jobs: [Job], settings: Settings) -> [Job] {
    guard settings.notify else { return [] }
    let fresh = jobs.filter { $0.isNew && $0.stars >= settings.notifyMinStars }
    return fresh.count >= max(1, settings.notifyMinNew) ? fresh : []
}
