import SwiftUI
import ScoutCore
import UserNotifications

/// Connects the search engine to the windows. Everything the interface shows comes from here.
@MainActor
@Observable
final class AppModel {
    let store: Store
    let scanner: ScoutCore.Scanner
    let updater: Updater

    var companies: [Company] = []
    var state = AppState()
    var results: [Job] = []
    var progress = ScanProgress()
    var live: [Job] = []
    var history: [HistoryEntry] = []
    var achievements: [Achievement] = []
    var stats = Stats()
    var toast: String?
    var celebrate: Achievement?
    var viewingHistory: HistoryEntry?
    var update = UpdateInfo()

    var settings: ScoutSettings {
        get { state.settings }
        set { saveSettings(newValue) }
    }

    private var autoTimer: Timer?

    init() {
        store = Store()
        scanner = ScoutCore.Scanner(store: store)
        updater = Updater()
        scanner.onChange = { [weak self] in Task { @MainActor in self?.pullProgress() } }
        scanner.onFinish = { [weak self] newCount, total, first, added in
            Task { @MainActor in self?.searchFinished(newCount: newCount, total: total, first: first, added: added) }
        }
        reload()
        Task { await startup() }
    }

    // MARK: loading

    func reload() {
        let (c, s, r) = store.read { ($0, $1, $2) }
        companies = c; state = s; results = r
        history = store.history()
        var st = state
        let a = ScoutCore.achievements(&st)
        achievements = a.all
        stats = computeStats(st)
        if !a.fresh.isEmpty {
            store.write { _, s, _ in s.unlocked = st.unlocked }
            store.persist()
            state.unlocked = st.unlocked
            celebrate = a.fresh.first
        }
    }

    private func pullProgress() {
        progress = scanner.progress
        live = scanner.live
        if !progress.running { reload() }
    }

    private func startup() async {
        // Update first (it may restart the app), then the shared list, then a search if results are old.
        if settings.autoUpdate {
            update = await updater.check()
            if update.available { await installUpdate(); return }
        } else {
            update = await updater.check()
        }
        let added = await Catalog.refresh(store)
        if !added.isEmpty { reload(); show("Added \(added.count) companies from the shared list") }
        Net.pruneCache()
        startAutoSearchTimer()
        maybeAutoSearch()
        if settings.notify { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    // MARK: searching

    func search(problemsOnly: Bool = false) {
        viewingHistory = nil
        if scanner.start(problemsOnly: problemsOnly) { pullProgress() }
    }
    func stop() { scanner.stop() }

    private func startAutoSearchTimer() {
        autoTimer?.invalidate()
        autoTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.maybeAutoSearch()
                if let self { _ = await Catalog.refresh(self.store) }
            }
        }
    }

    private func maybeAutoSearch() {
        let h = settings.openSearchHours
        guard h > 0, !progress.running else { return }
        let last = state.lastScan ?? .distantPast
        if Date().timeIntervalSince(last) >= Double(h) * 3600 { search() }
    }

    private func searchFinished(newCount: Int, total: Int, first: Job?, added: [String]) {
        reload()
        if !added.isEmpty { show("Added \(added.count) new compan\(added.count == 1 ? "y" : "ies") found on job boards") }
        guard settings.notify, newCount > 0, !NSApp.isActive else { return }
        let c = UNMutableNotificationContent()
        c.title = "\(newCount) new remote job\(newCount == 1 ? "" : "s")"
        c.body = first.map { "\($0.title) — \($0.company)\($0.pay.isEmpty ? "" : ", " + $0.pay)" } ?? "\(total) jobs in WFH Scout"
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    // MARK: settings

    func saveSettings(_ s: ScoutSettings) {
        let old = state.settings
        state.settings = s
        store.write { _, st, _ in st.settings = s }
        store.persist()
        Home.set(s.homeState)
        let weightsChanged = [old.weightCompany, old.weightPay, old.weightDegree, old.weightReal, old.weightFit] != [s.weightCompany, s.weightPay, s.weightDegree, s.weightReal, s.weightFit]
        if weightsChanged { store.rerateAll(); results = store.results }
        if old.openSearchHours != s.openSearchHours { startAutoSearchTimer() }
        if old.dailySearchTime != s.dailySearchTime { MorningSearch.set(s.dailySearchTime) }
    }

    func binding<T>(_ kp: WritableKeyPath<ScoutSettings, T>) -> Binding<T> {
        Binding(get: { self.state.settings[keyPath: kp] }, set: { v in var s = self.state.settings; s[keyPath: kp] = v; self.saveSettings(s) })
    }

    // MARK: jobs

    /// Jobs shown on the Jobs page: a saved search from History, jobs found so far, or the latest results.
    var shownJobs: [Job] {
        if let h = viewingHistory { return h.jobs }
        if progress.running && !live.isEmpty { return live }
        return results
    }

    func isApplied(_ j: Job) -> Bool { state.applied[j.id] != nil || state.tracker[j.id] != nil }
    func isHidden(_ j: Job) -> Bool { state.hidden[j.id] != nil }

    func markApplied(_ j: Job) {
        store.write { _, s, _ in
            s.applied[j.id] = Date()
            if s.tracker[j.id] == nil { s.tracker[j.id] = Tracked(job: j) }
        }
        store.persist(); reload()
        show("Marked as applied — see Applied")
    }
    func unmarkApplied(_ j: Job) {
        store.write { _, s, _ in s.applied[j.id] = nil; s.tracker[j.id] = nil }
        store.persist(); reload()
    }
    func hide(_ j: Job) {
        store.write { _, s, _ in s.hidden[j.id] = Date() }
        store.persist(); reload()
        show("Hidden")
    }
    func updateTracked(_ id: String, status: String? = nil, notes: String? = nil) {
        store.write { _, s, _ in
            if let st = status { s.tracker[id]?.status = st }
            if let n = notes { s.tracker[id]?.notes = n }
            s.tracker[id]?.updated = Date()
        }
        store.persist(); reload()
    }
    func trust(_ company: String) {
        var s = settings
        if !s.trustCompanies.contains(company) { s.trustCompanies.append(company) }
        settings = s
        show("\(company) won't be flagged as a scam again")
    }

    func open(_ url: String) { if let u = URL(string: url) { NSWorkspace.shared.open(u) } }

    // MARK: companies

    func setCompany(_ id: String, _ f: (inout Company) -> Void) {
        store.write { cs, _, _ in if let i = cs.firstIndex(where: { $0.id == id }) { f(&cs[i]) } }
        store.persist(); reload()
    }
    func remove(_ c: Company) {
        store.write { cs, s, _ in
            cs.removeAll { $0.id == c.id }
            s.removed += [c.name.lowercased(), normURL(c.url)]   // stays removed after updates
        }
        store.persist(); reload()
    }
    func restore(_ c: Company) {
        store.write { cs, s, _ in
            if !cs.contains(where: { $0.id == c.id }) { cs.append(c) }
            s.removed.removeAll { $0 == c.name.lowercased() || $0 == normURL(c.url) }
        }
        store.persist(); reload()
    }
    func addCompany(name: String, url: String, group: String = "Added by me") -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces), u = url.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, u.hasPrefix("http") else { return false }
        if companies.contains(where: { normURL($0.url) == normURL(u) || $0.name.lowercased() == n.lowercased() }) { return false }
        store.write { cs, s, _ in
            cs.append(Company(id: slug(n) + "-\(Int(Date().timeIntervalSince1970) % 100000)", name: n, group: group, url: u))
            s.removed.removeAll { $0 == n.lowercased() || $0 == normURL(u) }
        }
        store.persist(); reload()
        return true
    }

    // MARK: misc

    func show(_ text: String) {
        toast = text
        Task { try? await Task.sleep(nanoseconds: 3_000_000_000); if toast == text { toast = nil } }
    }

    func installUpdate() async {
        show("Updating WFH Scout to \(update.latest)…")
        await updater.install(update)
    }
}
