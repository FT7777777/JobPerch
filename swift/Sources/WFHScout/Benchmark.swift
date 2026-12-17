import SwiftUI
import ScoutCore

/// Timings for the slow paths, with a realistic number of jobs. Runs during the build's window check when
/// WFH_BENCH is set, and prints "bench: <what> <ms>" lines to the build log.
enum Benchmark {
    @MainActor static func run(_ model: AppModel) {
        func time(_ name: String, _ times: Int = 1, _ f: () -> Void) {
            let t0 = Date()
            for _ in 0..<times { f() }
            let ms = Date().timeIntervalSince(t0) * 1000 / Double(times)
            print(String(format: "bench: %@ %.1f ms", name, ms)); fflush(stdout)
        }
        // 3,000 jobs with full-length postings.
        let desc = String(repeating: "Answer calls and chats from members about billing, claims and benefits. ", count: 8)
            + "Requirements: • High school diploma or GED • 1 - 2 years of customer service experience • Comfortable with Salesforce and Zendesk • Typing 40 WPM • A quiet, dedicated workspace "
            + "Benefits • Health insurance • 401(k) • Paid time off. Hours are 9am - 5pm Pacific, Monday through Friday."
        let titles = ["Chat Support Agent", "Customer Care Representative", "Data Entry Clerk", "Medical Billing Specialist", "Claims Processor", "Support Specialist"]
        var jobs: [Job] = []
        time("build 3000 jobs") {
            jobs = (0..<3000).map { i in
                var j = Job(id: "b\(i)", title: titles[i % 6] + " \(i)", company: "Company \(i % 400)")
                j.category = [Cat.chat, Cat.callCenter, Cat.data, Cat.health, Cat.insClaim, Cat.service][i % 6]
                j.pay = "$\(16 + i % 10)/hr"; j.payHourly = Double(16 + i % 10)
                j.url = "https://example.com/j/\(i)"; j.source = i % 2 == 0 ? "Greenhouse" : "Remotive"
                j.snippet = snippet(desc); j.summary = summaryOf(j.snippet)
                j.reqs = jobRequirements(desc); j.asks = requirementItems(desc); j.closes = closingDate(desc)
                j.listedSince = Date().addingTimeInterval(-Double(i % 60) * 86400)
                j.scope = "US-wide"
                return j
            }
        }
        // Each step of reading a posting, 3000 times.
        time("posting: snippet x3000") { for _ in 0..<3000 { _ = snippet(desc) } }
        time("posting: jobRequirements x3000") { for _ in 0..<3000 { _ = jobRequirements(desc) } }
        time("posting: requirementItems x3000") { for _ in 0..<3000 { _ = requirementItems(desc) } }
        time("posting: closingDate x3000") { for _ in 0..<3000 { _ = closingDate(desc) } }
        time("posting: findSkills x3000") { for _ in 0..<3000 { _ = findSkills(desc) } }
        time("posting: jobTypeOf x3000") { for _ in 0..<3000 { _ = jobTypeOf("Support Specialist", desc) } }
        time("posting: scamScore x3000") { for _ in 0..<3000 { _ = scamScore(title: "Support Specialist", desc: desc, company: "Acme", pay: "$18/hr", category: Cat.chat) } }
        let pdesc = Rx.prepare(desc)
        time("posting: foreignOnly x3000") { for _ in 0..<3000 { _ = foreignOnly(location: "Remote, US Chat Support Agent", desc: pdesc, pay: "$18/hr") } }
        time("posting: closedReason x3000") { for _ in 0..<3000 { _ = closedReason(pdesc) } }
        time("posting: parsePay x3000") { for _ in 0..<3000 { _ = parsePay(pdesc) } }
        time("posting: stateNote x3000") { for _ in 0..<3000 { _ = stateNote(pdesc) } }
        time("posting: state name matching x3000") { for _ in 0..<3000 { _ = locationCheck("Atlanta, GA — Remote", remoteFlag: true) } }
        time("posting: inPersonNote x3000") { for _ in 0..<3000 { _ = inPersonNote(pdesc) } }
        time("posting: locationCheck x3000") { for _ in 0..<3000 { _ = locationCheck("Remote, US", remoteFlag: true) } }
        time("posting: summaryOf x3000") { let sn = snippet(desc); for _ in 0..<3000 { _ = summaryOf(sn) } }
        time("posting: scamScore (prepared) x3000") { for _ in 0..<3000 { _ = scamScore(title: "Support Specialist", desc: pdesc, company: "Acme", pay: "$18/hr", category: Cat.chat) } }
        time("posting: jobRequirements (prepared) x3000") { for _ in 0..<3000 { _ = jobRequirements(pdesc) } }
        time("posting: degreeStatus x3000") { for _ in 0..<3000 { _ = degreeStatus(desc) } }
        // The whole check a search does on each posting, one core at a time and then on all cores.
        let raws: [Raw] = (0..<3000).map { i in
            var r = Raw(id: "r\(i)", title: titles[i % 6]); r.desc = desc; r.remote = true; r.location = "Remote, US"
            r.url = "https://example.com/r/\(i)"; r.pay = "$\(16 + i % 10)/hr"; return r
        }
        let sc = ScanContext(settings: model.settings)
        let st = model.settings
        var kept = 0
        time("search: check 3000 postings, one at a time") {
            kept = raws.filter { evaluate($0, company: "Acme", saved: false, sc: sc, settings: st, isBoard: true).0 != nil }.count
        }
        time("search: check 3000 postings, all cores (\(ProcessInfo.processInfo.activeProcessorCount))") {
            kept = onAllCores(raws.count) { evaluate(raws[$0], company: "Acme", saved: false, sc: sc, settings: st, isBoard: true).0 }.compactMap { $0 }.count
        }
        print("bench: (postings kept: \(kept))")
        time("rate 3000 jobs") { for i in jobs.indices { rate(&jobs[i], direct: i % 2 == 0, weights: model.settings) } }
        model.store.write { _, s, r in
            r = jobs
            for j in jobs.prefix(150) { s.tracker[j.id] = Tracked(job: j, applied: Date().addingTimeInterval(-Double(j.id.count) * 86400)); s.applied[j.id] = Date() }
        }
        time("save everything") { model.store.persist() }
        time("reload", 5) { model.reload() }
        model.reloadTimings = true
        model.reload()
        model.reloadTimings = false
        time("achievements") { var st = model.state; _ = achievements(&st) }
        time("stats") { _ = computeStats(model.state) }
        time("job list (filter and sort)", 5) { _ = model.filteredJobs(model.results, model.settings) }
        time("recommendations: full sort", 20) {
            _ = model.results.map { ($0, model.pickScore($0)) }.sorted { $0.1 > $1.1 }.prefix(3).map(\.0)
        }
        time("recommendations: bounded top 3", 20) {
            _ = bestJobs(model.results, limit: 3, score: { model.pickScore($0) })
        }
        let suggestions = JobSuggestionIndex(jobs: model.results)
        time("search suggestions: indexed", 50) {
            _ = suggestions.matches("support")
        }
        let selectedStates = model.settings.searchStates
        time("state eligibility and scope x3000", 5) {
            for job in model.results { _ = matchingSearchScope(job, selected: selectedStates) }
        }
        let scopeIndex = JobScopeIndex(jobs: model.results, selected: selectedStates)
        for i in model.results.indices { _ = scopeIndex.scopedJob(at: i) }
        time("cached state eligibility and scope x3000", 5) {
            for i in model.results.indices { _ = scopeIndex.scopedJob(at: i) }
        }
        let cache = ListCache()
        _ = cache.get(settings: model.settings, key: [1]) { model.filteredJobs(model.results, model.settings) }
        time("cached job list and counts", 100) {
            _ = cache.get(settings: model.settings, key: [1]) { model.filteredJobs(model.results, model.settings) }
            _ = cache.companyCount + cache.newCount
        }
        time("search box (\"billing\")", 5) {
            var s = model.settings; s.viewQuery = "billing"
            _ = model.filteredJobs(model.results, s)
        }
        time("search, old way: every job's text cleaned each time", 5) {
            _ = model.results.filter { jobMatchesQuery($0, "billing") }
        }
        time("save, old way: all three files every time") {
            let enc = JSONEncoder()
            _ = try? enc.encode(model.companies); _ = try? enc.encode(model.state); _ = try? enc.encode(model.results)
        }
        time("job row details (facts) x3000") { for j in model.results { _ = facts(j, model.settings, model) } }
        time("star breakdown x3000") { for j in model.results { _ = starParts(j, direct: readers[j.source] != nil) } }
        time("hide a job (click to updated list)") { model.hide(model.results[10]) }
        time("save after a change") { model.store.persist() }
    }
}
