import SwiftUI
import ScoutCore
import WebKit

/// A smoke test of the real window, run by the release build (`WFHScout --ui-test`): sample data in a throwaway
/// folder, every page, a job's details and the main windows, then a clean exit. A crash or hang stops the release.
enum UITest {
    nonisolated(unsafe) static var on = false
    @MainActor static var applicationWindowWidth: CGFloat?
    // Intel hosted runners may lack a usable Metal device; exercise the solid-card interface.
    static var lowGraphics: Bool {
        #if arch(x86_64)
        return on
        #else
        return false
        #endif
    }
    static let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wfhbook-uitest-\(getpid())")

    @MainActor static func run(_ model: AppModel) async {
        func pause(_ s: Double = 0.8) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        func step(_ name: String) { print("ui-test: \(name)"); fflush(stdout) }
        // With WFH_SHOTS set, saves a picture of the window (and any open sheet) after each step, for checking the layout.
        let shots = ProcessInfo.processInfo.environment["WFH_SHOTS"].map { URL(fileURLWithPath: $0) }
        var shotNumber = 0
        func shot(_ name: String, window: NSWindow? = nil) {
            guard let dir = shots else { return }
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let w = window ?? NSApp.windows.first(where: { $0.isVisible && $0.attachedSheet != nil }) ?? NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.frame.width > 500 }) else { return }
            shotNumber += 1
            let safe = name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression)
            for (suffix, win) in [("", w), ("-sheet", w.attachedSheet)] {
                guard let win, let v = win.contentView?.superview ?? win.contentView,
                      let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                v.cacheDisplay(in: v.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent(String(format: "%02d-%@%@.png", shotNumber, safe, suffix)))
                }
            }
        }
        step("starting sample data (solid cards: \(lowGraphics))")
        seed(model)
        step("sample data ready")
        await pause(1.5)
        if shots != nil, let w = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 500 }) {
            w.setFrame(NSRect(x: 0, y: 0, width: 1280, height: 820), display: true)   // a typical laptop-size window
            await pause()
        }
        for p in SidebarItem.allCases { step("page \(p.rawValue)"); model.page = p; await pause(); shot("page \(p.rawValue)") }
        step("job details"); model.page = .jobs; await pause()
        if let j = model.results.first { model.selectedJob = j.id; model.expandedJobs.insert(j.id) }
        await pause(); shot("job details")
        step("hide and undo")
        if let j = model.results.first {
            model.hide(j); await pause(); shot("hidden with undo")
            model.undoLast(); await pause()
            if !model.results.contains(where: { $0.id == j.id }) || model.state.hidden[j.id] != nil { print("ui-test: undo didn't bring the job back"); exit(1) }
        }
        step("grouped by job type")
        var grouped = model.settings; grouped.groupBy = "type"; model.settings = grouped
        model.collapsedSections = [Cat.callCenter, Cat.data]
        await pause(); shot("grouped by job type")
        var plain = model.settings; plain.groupBy = "none"; model.settings = plain
        model.collapsedSections = []
        let tracked = Array(model.state.tracker.values)
        let sheets: [(String, () -> Void, () -> Void)] = [
            ("Your week", { model.showWeek = true }, { model.showWeek = false }),
            ("Insights", { model.showInsights = true }, { model.showInsights = false }),
            ("Typing test", { model.showTypingTest = true }, { model.showTypingTest = false }),
            ("Compare jobs", { model.compareIDs = Array(model.results.prefix(3).map(\.id)); model.showCompare = true }, { model.showCompare = false; model.compareIDs = [] }),
            ("Offers", { model.showOffers = true }, { model.showOffers = false }),
            ("Offer details", { model.offerSheet = OfferRef(id: tracked.first { $0.status == "Offer" }?.job.id ?? "") }, { model.offerSheet = nil }),
            ("Interview time", { model.interviewSheet = InterviewRef(id: tracked.first { $0.status == "Interview" }?.job.id ?? "") }, { model.interviewSheet = nil }),
            ("Resume fit", { model.resumeFit = ResumeFitRef() }, { model.resumeFit = nil }),
            ("What's new", { model.openWhatsNew() }, { model.whatsNew = [] }),
        ]
        for (name, open, close) in sheets { step("window \(name)"); open(); await pause(); shot("window \(name)"); close(); await pause(0.5) }
        // Keep the fixture entirely offline; WebKit treats these bytes as a response
        // to the fictional HTTPS request. Nothing is sent or submitted.
        func webSurface(in view: NSView) -> WKWebView? {
            if let web = view as? WKWebView { return web }
            for child in view.subviews {
                if let web = webSurface(in: child) { return web }
            }
            return nil
        }
        func fail(_ message: String) -> Never {
            step("failure: \(message)")
            exit(1)
        }
        func verifyRenderedPage(in window: NSWindow, recordText: Bool) async -> WKWebView {
            guard let root = window.contentView, let web = webSurface(in: root),
                  let address = URL(string: "https://careers.example.com/fixture") else {
                fail("browser window has no web content")
            }
            guard !web.configuration.websiteDataStore.isPersistent else {
                fail("browser smoke test must not use persistent cookies")
            }
            web.loadSimulatedRequest(URLRequest(url: address), responseHTML: """
            <!doctype html>
            <html lang="en"><head><meta charset="utf-8"><title>JobPerch fixture</title>
            <style>body{font:16px system-ui;margin:2rem;color:#18372d;background:#e4f0e9}</style></head>
            <body><h1>Example application</h1><label>Sample note <input id="draft" type="text"></label>
            <p>This is fictional test data. Nothing is submitted.</p></body></html>
            """)
            let start = ProcessInfo.processInfo.systemUptime
            while web.isLoading || web.title != "JobPerch fixture" {
                if ProcessInfo.processInfo.systemUptime - start >= 15 {
                    fail("fictional page did not finish rendering")
                }
                await pause(0.10)
            }
            let script = recordText
                ? "document.getElementById('draft').value = 'Sample draft'"
                : "document.getElementById('draft').value"
            guard let value = try? await web.evaluateJavaScript(script) as? String,
                  value == (recordText ? "Sample draft" : "") else {
                fail("fictional page input was unavailable or shared across windows")
            }
            return web
        }
        step("application browser lifecycle")
        if let job = model.results.first(where: { !model.isApplied($0) }) {
            var browserSettings = model.settings
            browserSettings.useApplicationBrowser = true
            browserSettings.rememberBrowserSessions = true
            browserSettings.markAppliedOnApply = false
            browserSettings.browserConfirmClose = false
            model.settings = browserSettings
            // Exercise the same initial geometry a narrow restored window would
            // get, without writing to the user's real frame defaults.
            applicationWindowWidth = 780
            model.apply(job)
            await pause()
            guard let normal = model.openApplicationEntries.first(where: { $0.job.id == job.id && $0.persistent }),
                  model.hasDefaultApplicationWindow(job) else {
                print("ui-test: remembered browser did not open"); exit(1)
            }
            step("resize the frame-sized application browser")
            guard let browser = NSApp.windows.first(where: { $0.isVisible && $0.windowController is ApplicationBrowserWindow }) else {
                print("ui-test: application browser window not found"); exit(1)
            }
            guard abs(browser.frame.width - 780) <= 2 else { fail("narrow initial browser width not applied") }
            step("render offline application and fill fictional draft")
            let web = await verifyRenderedPage(in: browser, recordText: true)
            for width: CGFloat in [780, 1180, 930, 780] {
                var frame = browser.frame
                frame.size.width = width
                browser.setFrame(frame, display: true)
                await pause(0.4)
                guard browser.isVisible, abs(browser.frame.width - width) <= 2,
                      let content = browser.contentView, let hosted = content.subviews.first,
                      abs(hosted.frame.width - content.bounds.width) <= 2,
                      abs(hosted.frame.height - content.bounds.height) <= 2 else {
                    print("ui-test: application browser content did not match its window"); exit(1)
                }
            }
            guard let draft = try? await web.evaluateJavaScript("document.getElementById('draft').value") as? String,
                  draft == "Sample draft" else { fail("resize discarded the fictional draft") }
            shot("application browser", window: browser)
            model.apply(job)
            await pause(0.3)
            guard model.openApplicationEntries.filter({ $0.job.id == job.id }).count == 1 else {
                print("ui-test: duplicate remembered browser"); exit(1)
            }
            model.applyPrivately(job)
            await pause()
            guard let privateEntry = model.openApplicationEntries.first(where: { $0.job.id == job.id && !$0.persistent }),
                  model.openApplicationEntries.filter({ $0.job.id == job.id }).count == 2 else {
                print("ui-test: private browser did not open independently"); exit(1)
            }
            guard let privateBrowser = NSApp.windows.first(where: {
                $0 !== browser && $0.isVisible && $0.windowController is ApplicationBrowserWindow
            }) else { fail("private browser window not found") }
            _ = await verifyRenderedPage(in: privateBrowser, recordText: false)
            shot("private application browser", window: privateBrowser)
            applicationWindowWidth = nil
            model.closeApplication(privateEntry.id)
            await pause()
            guard model.openApplicationEntries.contains(where: { $0.id == normal.id }),
                  !model.openApplicationEntries.contains(where: { $0.id == privateEntry.id }) else {
                print("ui-test: private browser close affected another window"); exit(1)
            }
            model.resumeApplication(normal.id)
            await pause(0.3)
            model.closeApplication(normal.id)
            await pause()
            guard model.openApplicationEntries.isEmpty, !model.isApplied(job) else {
                print("ui-test: browser cleanup or application tracking failed"); exit(1)
            }
        } else {
            print("ui-test: no available sample job for browser test"); exit(1)
        }
        step("achievement popup")
        if let a = achievements(&model.state).all.first(where: { $0.unlocked == nil }) { model.achievementPopups = [a] }
        await pause()
        step("apply banner"); model.pendingApply = model.results.first; await pause(); model.pendingApply = nil
        if ProcessInfo.processInfo.environment["WFH_BENCH"] != nil { Benchmark.run(model) }
        print("ui-test: ok"); fflush(stdout)
        exit(0)
    }

    /// Sample jobs, applications, a resume and check-ins, so pages have something to show.
    @MainActor static func seed(_ model: AppModel) {
        let now = Date()
        let cats = [Cat.chat, Cat.callCenter, Cat.data, Cat.health, Cat.insClaim, Cat.service]
        var jobs: [Job] = []
        for i in 0..<30 {
            var j = Job(id: "ui\(i)", title: ["Chat Support Agent", "Customer Care Representative", "Data Entry Clerk", "Medical Billing Specialist", "Claims Processor", "Support Specialist"][i % 6],
                        company: ["Acme Health", "Peach Bank", "Northwind", "Contoso Care", "Fabrikam", "Globex"][i % 6])
            j.category = cats[i % cats.count]
            j.pay = "$\(16 + i % 8)/hr"; j.payHourly = Double(16 + i % 8)
            j.url = "https://example.com/jobs/\(i)"
            j.isNew = i % 3 == 0
            j.posted = now.addingTimeInterval(-Double(i % 10) * 86400)
            j.listedSince = now.addingTimeInterval(-Double(i * 3) * 86400)
            j.skills = ["Microsoft Office", "Salesforce", "Epic"].prefix(i % 4).map { $0 }
            j.applyMins = [5, 12, 25][i % 3]
            let hours: String = i % 2 == 0 ? "9 AM - 5 PM Eastern" : "8 AM - 4:30 PM Pacific"
            let noMac: String = i % 5 == 0 ? " Mac computers are not supported." : ""
            j.reqs = jobRequirements("Monday through Friday, \(hours). 1 year of call center experience. Typing 35 WPM. 10-key 8,000 KPH. Health insurance, 401(k) and paid time off.\(noMac)")
            j.asks = ["High school diploma or GED", "1 year of customer service experience", "Comfortable with Salesforce", "A quiet, dedicated workspace"]
            jobs.append(j)
        }
        var resume = ResumeProfile(); resume.categories = [Cat.health, Cat.service]; resume.titleWords = ["billing", "support"]; resume.skills = ["Epic", "Salesforce"]; resume.years = 5
        model.store.write { _, s, r in
            r = jobs
            for (i, j) in jobs.prefix(8).enumerated() {
                var t = Tracked(job: j, status: ["Applied", "Interview", "Offer", "Rejected", "No response", "Applied", "Offer", "Applied"][i], applied: now.addingTimeInterval(-Double(i * 5) * 86400))
                t.minutes = 10 + i
                if t.status == "Interview" { t.interviewAt = now.addingTimeInterval(86400) ; t.interviewLink = "https://zoom.us/j/1" }
                if t.status == "Offer" { t.offerPay = "$\(19 + i)/hr"; t.offerDeadline = now.addingTimeInterval(3 * 86400) }
                s.tracker[j.id] = t
                s.applied[j.id] = t.applied
            }
            s.resumeName = "Resume.pdf"; s.resumeSkills = resume.skills; s.resumeProfile = resume
            s.energyLog[dayKey(now)] = 4
            s.settings.dailyGoal = 5; s.settings.myWPM = 40; s.settings.myKPH = 9000
        }
        model.store.persist()
        model.reload()
    }
}
