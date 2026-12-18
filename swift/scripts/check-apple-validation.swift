import Foundation

struct Step: Decodable {
    let name: String
    let conclusion: String?
}
struct Job: Decodable {
    let name: String
    let runID: Int
    let headSHA: String
    let runnerID: Int?
    let status: String
    let conclusion: String?
    let steps: [Step]?
    enum CodingKeys: String, CodingKey {
        case name, status, conclusion, steps
        case runID = "run_id", headSHA = "head_sha", runnerID = "runner_id"
    }
}
struct JobList: Decodable { let jobs: [Job] }

let macSteps = [
    "Test", "Build universal app", "Make app bundle, DMG and zip",
    "Check the app window (UI smoke test)", "Verify packaged update before publishing"
]
let mobileSteps = ["Build universal iPhone and iPad app", "Check device families and bundled data"]
let macJobs = ["build_intel", "build_silicon"]
let mobileJobs = ["simulator (macos-15-intel)", "simulator (macos-15)"]

func evidenceIssues(source: String, jobs: [Job], expected: [String], mustPass: [String]) -> [String] {
    var issues: [String] = []
    let selected = jobs.filter { expected.contains($0.name) }
    if Set(selected.map(\.runID)).count > 1 { issues.append("Expected jobs came from different workflow runs.") }
    for name in expected {
        let matches = selected.filter { $0.name == name }
        guard matches.count == 1, let job = matches.first else {
            issues.append("\(name): expected exactly one latest job, found \(matches.count).")
            continue
        }
        guard job.headSHA == source else {
            issues.append("\(name): job belongs to a different source commit.")
            continue
        }
        guard (job.runnerID ?? 0) > 0 else {
            issues.append("\(name): GitHub did not assign a runner (\(job.conclusion ?? job.status)).")
            continue
        }
        guard job.status == "completed", job.conclusion == "success" else {
            issues.append("\(name): runner did not pass (\(job.conclusion ?? job.status)).")
            continue
        }
        for step in mustPass {
            let runSteps = (job.steps ?? []).filter { $0.name == step }
            if runSteps.count != 1 || runSteps.first?.conclusion != "success" {
                issues.append("\(name): missing or unsuccessful required step '\(step)'.")
            }
        }
    }
    return issues
}

func selfTest() {
    let sha = String(repeating: "a", count: 40)
    func job(_ name: String, steps: [String], source: String? = nil, runner: Int? = 1,
             status: String = "completed", result: String = "success", run: Int = 4) -> Job {
        Job(name: name, runID: run, headSHA: source ?? sha, runnerID: runner, status: status,
            conclusion: result, steps: steps.map { Step(name: $0, conclusion: "success") })
    }
    let intel = job(macJobs[0], steps: macSteps)
    let arm = job(macJobs[1], steps: macSteps)
    func mac(_ jobs: [Job]) -> [String] {
        evidenceIssues(source: sha, jobs: jobs, expected: macJobs, mustPass: macSteps)
    }
    func mobile(_ jobs: [Job]) -> [String] {
        evidenceIssues(source: sha, jobs: jobs, expected: mobileJobs, mustPass: mobileSteps)
    }
    precondition(mac([intel, arm]).isEmpty)
    precondition(!mac([intel]).isEmpty)
    precondition(!mac([intel, intel, arm]).isEmpty)
    precondition(!mac([intel, job(macJobs[1], steps: macSteps, source: String(repeating: "b", count: 40))]).isEmpty)
    precondition(!mac([intel, job(macJobs[1], steps: [], runner: 0, result: "cancelled")]).isEmpty)
    precondition(!mac([intel, job(macJobs[1], steps: macSteps, run: 5)]).isEmpty)
    precondition(!mac([intel, job(macJobs[1], steps: Array(macSteps.dropLast()))]).isEmpty)
    let intelMobile = job(mobileJobs[0], steps: mobileSteps)
    precondition(mobile([intelMobile, job(mobileJobs[1], steps: mobileSteps)]).isEmpty)
    precondition(!mobile([intelMobile, job(mobileJobs[1], steps: [mobileSteps[0]])]).isEmpty)
    print("Passed 9 release-evidence assertions.")
}

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--self-test"] {
    selfTest()
} else if args.count == 3, args[0].utf8.count == 40,
          args[0].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) {
    do {
        let decoder = JSONDecoder()
        func read(_ path: String) throws -> [Job] {
            try decoder.decode(JobList.self, from: Data(contentsOf: URL(fileURLWithPath: path))).jobs
        }
        let problems = evidenceIssues(source: args[0], jobs: try read(args[1]), expected: macJobs, mustPass: macSteps)
            + evidenceIssues(source: args[0], jobs: try read(args[2]), expected: mobileJobs, mustPass: mobileSteps)
        if !problems.isEmpty {
            for problem in problems { print("BLOCKED: \(problem)") }
            exit(1)
        }
        print("Apple build evidence is complete for \(args[0]). No release was published.")
    } catch {
        print("Could not read workflow job evidence: \(error)")
        exit(2)
    }
} else {
    print("Usage: swift swift/scripts/check-apple-validation.swift SOURCE_SHA MAC_JOBS_JSON MOBILE_JOBS_JSON")
    exit(2)
}
