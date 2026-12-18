import SwiftUI
import ScoutCore

// The job list: your filters and sort applied to the results. Built once per change (see ListCache), and
// written to take one snapshot of your data up front, since it runs over every job.

extension AppModel {
    nonisolated static func newer(_ a: Job, _ b: Job) -> Bool {
        if a.isNew != b.isNew { return a.isNew }
        return (a.posted ?? .distantPast) > (b.posted ?? .distantPast)
    }
    nonisolated static func moreStars(_ a: Job, _ b: Job, callCenterFirst: Bool) -> Bool {
        if a.stars != b.stars { return a.stars > b.stars }
        if callCenterFirst {
            let x = a.category == Cat.callCenter, y = b.category == Cat.callCenter
            if x != y { return x }
        }
        return a.payHourly > b.payHourly
    }

    func filteredJobs(_ all: [Job], _ s: ScoutSettings) -> [Job] {
        // One look at your data up front, instead of going through the live data for every job and every comparison.
        let st = state
        let hidden = st.hidden, applied = st.applied, tracker = st.tracker, profile = st.resumeProfile
        let favorites = favoriteSet
        let ccFirst = s.callCenterFirst
        func moreStars(_ a: Job, _ b: Job) -> Bool { AppModel.moreStars(a, b, callCenterFirst: ccFirst) }
        func isFav(_ c: String) -> Bool { !favorites.isEmpty && favorites.contains(c.trimmingCharacters(in: .whitespaces).lowercased()) }
        func isApplied(_ j: Job) -> Bool { applied[j.id] != nil || tracker[j.id] != nil }
        let query = JobQuery(s.viewQuery)
        let activeAlert = s.activeAlert.isEmpty ? nil : s.alerts.first { $0.id == s.activeAlert }?.prepared()
        let blocked = Set(s.blockedCompanies.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty })
        let must = s.mustIncludeWords.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        let types = Set(s.jobTypesShown)
        let selectedStates = s.searchStates
        let categories = Set(s.filterCategories), industryFilters = Set(s.filterIndustries)
        let resultFilters = s.resultFilters.preparedForMatching()
        let saved = st.savedJobs
        let filterNow = Date()
        let hideAppliedBefore = s.autoHideAppliedDays > 0 ? Date().addingTimeInterval(-Double(s.autoHideAppliedDays) * 86400) : nil
        // Discard cheaply excluded rows before copying jobs or recomputing location scopes.
        let index: JobScopeIndex
        if let cached = scopeIndex, cached.represents(all, selected: selectedStates) {
            index = cached
        } else {
            index = JobScopeIndex(jobs: all, selected: selectedStates)
            scopeIndex = index
        }
        let candidates = all.indices.lazy.filter { position in
            let j = all[position]
            if hidden[j.id] != nil || !s.workModes.contains(j.workMode) { return false }
            if activeAlert != nil && (isApplied(j) || (j.closes ?? .distantFuture) < filterNow) { return false }
            if !s.viewShowApplied && isApplied(j) { return false }
            if s.viewOnlyNew && !j.isNew { return false }
            if s.viewOnlyMine && !j.saved { return false }
            if !categories.isEmpty && !categories.contains(j.category) { return false }
            if j.stars < s.minStars { return false }
            if s.minPayHourly > 0 && j.payHourly > 0 && j.payHourly < s.minPayHourly { return false }
            if s.maxApplyMinutes > 0 && j.applyMins > s.maxApplyMinutes { return false }
            if !types.isEmpty && !j.jobType.isEmpty && !types.contains(j.jobType) { return false }
            if s.hideUnknownType && j.jobType.isEmpty { return false }
            if s.onlyFavorites && !isFav(j.company) { return false }
            if s.hideNoMac && j.reqs.windowsOnly { return false }
            if s.onlyHealthInsurance && !j.reqs.healthInsurance { return false }
            if s.hideNights && j.reqs.nights { return false }
            if s.hideWeekends && j.reqs.weekends { return false }
            if s.hide1099 && j.reqs.contractor { return false }
            if s.hideDegreeRequired && j.degree == "Degree required" { return false }
            guard resultFilters.matchesPrepared(j, isSaved: saved[j.id] != nil, now: filterNow) else { return false }
            return true
        }.compactMap { position -> (Int, Job)? in
            guard let job = index.scopedJob(at: position) else { return nil }
            return (position, job)
        }.filter { [self] pair in
            let (position, j) = pair
            if !blocked.isEmpty {
                let company = j.company.lowercased()
                if blocked.contains(where: { company.contains($0) }) { return false }
            }
            if !must.isEmpty {
                let title = j.title.lowercased()
                if !must.contains(where: { title.contains($0) }) { return false }
            }
            if s.onlyUSWide && j.scope != "US-wide" { return false }
            if !industryFilters.isEmpty && !industryFilters.contains(self.industry(of: j)) { return false }
            guard query.matches(j, text: { index.searchText(at: position) }) else { return false }
            if s.onlyVerified && self.verified(j) == nil { return false }
            if let a = activeAlert, !a.matches(j, score: { self.match(j)?.percent }) { return false }
            if s.minMatch > 0, let m = self.match(j), m.percent < s.minMatch { return false }
            if s.hideOddHours, let y = yourHours(j.reqs.schedule), y.early || y.late { return false }
            if s.hideFasterTyping, s.myWPM > 0, let n = typingNeeded(j.reqs), n > s.myWPM { return false }
            if s.hideFasterTyping, s.myKPH > 0, let n = tenKeyNeeded(j.reqs), n > s.myKPH { return false }
            if s.hideGhost && ghostHint(j) != nil { return false }
            if s.lowEnergy && effortOf(j).level > 1 { return false }
            if let cut = hideAppliedBefore, let when = tracker[j.id]?.applied ?? applied[j.id], when < cut { return false }
            return true
        }
        var list: [Job] = candidates.map { $0.1 }
        switch s.sortBy {
        case "relevance":
            if query.hasRelevanceTerms {
                list = list.map { (job: $0, rank: query.relevance($0)) }
                    .sorted { $0.rank > $1.rank }.map(\.job)
            } else { list.sort(by: moreStars) }
        case "new": list.sort(by: AppModel.newer)
        case "retrieved": list.sort { moreRecentlyRetrieved($0, $1, now: filterNow) }
        case "pay": list.sort { $0.payHourly > $1.payHourly }
        case "company": list.sort { $0.company.localizedCaseInsensitiveCompare($1.company) == .orderedAscending }
        case "type":
            let order = Dictionary(uniqueKeysWithValues: (Categories.all + [Cat.extra]).enumerated().map { ($1, $0) })
            list.sort { a, b in
                let x = order[a.category] ?? 99, y = order[b.category] ?? 99
                return x != y ? x < y : moreStars(a, b)
            }
        case "industry":
            let order = Dictionary(uniqueKeysWithValues: industries.enumerated().map { ($1, $0) })
            let ranks = Dictionary(list.map { ($0.id, order[industry(of: $0)] ?? 99) }, uniquingKeysWith: { first, _ in first })
            list.sort { a, b in
                let x = ranks[a.id] ?? 99, y = ranks[b.id] ?? 99
                return x != y ? x < y : moreStars(a, b)
            }
        case "competition":
            let score = Dictionary(list.map { ($0.id, competition($0).score) }, uniquingKeysWith: { a, _ in a })
            list.sort { a, b in
                let x = score[a.id] ?? 0, y = score[b.id] ?? 0
                return x != y ? x < y : moreStars(a, b)
            }
        case "quick": list.sort { a, b in
            let x = a.applyMins == 0 ? 999 : a.applyMins, y = b.applyMins == 0 ? 999 : b.applyMins
            return x != y ? x < y : moreStars(a, b)
        }
        case "closing":
            // Soonest deadline first; jobs without one keep their star order after.
            list.sort { a, b in
                switch (a.closes, b.closes) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                case (nil, _?): return false
                default: return moreStars(a, b)
                }
            }
        case "match":
            if profile != nil {
                let pct = Dictionary(list.map { ($0.id, match($0)?.percent ?? 0) }, uniquingKeysWith: { a, _ in a })
                list.sort { a, b in
                    let x = pct[a.id] ?? 0, y = pct[b.id] ?? 0
                    return x != y ? x > y : moreStars(a, b)
                }
            } else { list.sort(by: moreStars) }
        default: list.sort(by: moreStars)
        }
        if s.favoritesFirst && !favorites.isEmpty {
            var fav: [Job] = [], other: [Job] = []
            for job in list {
                if isFav(job.company) { fav.append(job) } else { other.append(job) }
            }
            if !fav.isEmpty { list = fav + other }
        }
        // Repeat postings (same title at the same company): keep the first (best-sorted) one and count the rest.
        var repeats: [String: Int] = [:]
        if s.collapseRepeats {
            var seen: [String: String] = [:]   // key -> id of the kept job
            var kept: [Job] = []
            seen.reserveCapacity(list.count)
            kept.reserveCapacity(list.count)
            for j in list {
                let key = j.company.lowercased() + "|" + j.title.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " } + j.workLocationKey
                if let keepID = seen[key] { repeats[keepID, default: 0] += 1 } else { seen[key] = j.id; kept.append(j) }
            }
            list = kept
        }
        listCache.repeats = repeats
        return list
    }
}
