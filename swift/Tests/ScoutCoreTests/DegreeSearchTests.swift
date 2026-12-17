import XCTest
@testable import ScoutCore

final class DegreeSearchTests: XCTestCase {
    func testWaiversReachSearchAndResumeScore() {
        for text in ["No degree required.", "No college degree is necessary", "Degree not required",
                     "No bachelor’s degree needed", "We do not require a degree.", "No degree\nrequired"] {
            var job = Job(id: "a", title: "Agent", company: "A")
            job.degree = degreeStatus(text)
            XCTAssertTrue(jobMatchesQuery(job, "degree:none"), text)
            XCTAssertFalse(jobMatchesQuery(job, "degree:required"), text)
            XCTAssertTrue(matchJob(job, ResumeProfile()).good.contains("No degree needed"), text)
        }
        XCTAssertEqual(degreeStatus("No bachelor's degree required. Associate degree required."), "Degree required")
        XCTAssertEqual(degreeStatus("Master’s degree in accounting"), "Degree required")
        XCTAssertEqual(degreeStatus("Degree preferred"), "Degree preferred / or experience")
        XCTAssertEqual(degreeStatus("Work with a high degree of precision."), "Degree not stated")
    }

    func testWaivedBachelorDoesNotOverrideRequiredAssociate() {
        var job = Job(id: "b", title: "Agent", company: "B")
        job.snippet = "No bachelor's degree required. Associate degree required."
        job.degree = degreeStatus(job.snippet)
        var profile = ResumeProfile()
        profile.education = "associate"
        XCTAssertTrue(matchJob(job, profile).good.contains { $0.contains("degree level") })
    }

    func testSkillsFirstAndInsightsAgreeWithSearch() {
        let now = Date()
        var state = AppState()
        var jobs = [Job]()
        for text in ["Friendly team", "Bachelor’s degree preferred", "College degree required", "No degree required"] {
            var job = Job(id: text, title: "Agent", company: "A")
            job.category = Cat.service
            job.degree = degreeStatus(text)
            jobs.append(job)
            state.tracker[text] = Tracked(job: job, applied: now)
            XCTAssertEqual(computeStats(state, now: now).noDegree, jobs.filter { jobMatchesQuery($0, "degree:none") }.count)
        }
        XCTAssertEqual(marketInsights(jobs).noDegreeShare, 25)
        XCTAssertEqual(marketInsights(jobs).types.first?.noDegree, 1)
        XCTAssertTrue(achievements(&state, now: now).fresh.contains { $0.id == "nodegree-1" })
    }
}
