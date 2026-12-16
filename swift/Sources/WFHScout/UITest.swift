import SwiftUI
import ScoutCore

/// A smoke test of the real window, run by the release build (`WFHScout --ui-test`): sample data in a throwaway
/// folder, every page, a job's details and the main windows, then a clean exit. A crash or hang stops the release.
enum UITest {
    nonisolated(unsafe) static var on = false
    static let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wfhbook-uitest-\(getpid())")

    @MainActor static func run(_ model: AppModel) async {
        func pause(_ s: Double = 0.8) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        func step(_ name: String) { print("ui-test: \(name)"); fflush(stdout) }
        seed(model)
        await pause(1.5)
        for p in SidebarItem.allCases { step("page \(p.rawValue)"); model.page = p; await pause() }
        step("job details"); model.page = .jobs; await pause()
        if let j = model.results.first { model.selectedJob = j.id; model.expandedJobs.insert(j.id) }
        await pause()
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
        for (name, open, close) in sheets { step("window \(name)"); open(); await pause(); close(); await pause(0.5) }
        step("achievement popup")
        if let a = achievements(&model.state).all.first(where: { $0.unlocked == nil }) { model.achievementPopups = [a] }
        await pause()
        step("apply banner"); model.pendingApply = model.results.first; await pause(); model.pendingApply = nil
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
