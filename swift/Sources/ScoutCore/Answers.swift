import Foundation

// MARK: - Answers to common application questions
//
// Write each answer once (or start from JobPerch's draft); every copy is filled in for the job you're applying to:
// {company}, {title}, {name}, {years}, {experience}, {skills}, {schedule} and, for salary, {ask}.

public struct ApplicationQuestion: Sendable, Identifiable {
    public let key: String
    public let question: String
    public let draft: String
    public var id: String { key }
}

public let applicationQuestions: [ApplicationQuestion] = [
    .init(key: "tell", question: "Tell us about yourself",
          draft: "I'm {name}, and I have {years} of experience in {experience}. I'm dependable, organized and calm under pressure, and I take pride in getting things right the first time. I'm looking for a remote role where I can keep growing, and the {title} position at {company} is a great fit for what I do best."),
    .init(key: "why_company", question: "Why do you want to work for us?",
          draft: "I've been looking for a remote role with a company that takes good care of its customers, and {company} stood out. The {title} position fits my experience in {experience}, and I'd be proud to represent {company} and help its customers every day."),
    .init(key: "experience", question: "Describe your relevant experience",
          draft: "I have {years} of experience in {experience}. Day to day I've used {skills}, kept accurate records, met quality and speed targets, and worked independently while staying in close touch with my team. I learn new systems quickly and I'm comfortable working from home."),
    .init(key: "customer", question: "Tell us about a time you helped a difficult customer",
          draft: "In a previous role, a customer contacted me upset because ___. I let them explain without interrupting, apologized for the trouble and told them exactly what I would do. I ___, and kept them updated until it was fixed. By the end they ___. It taught me that listening first and following through builds trust, even when the news isn't what someone wants to hear."),
    .init(key: "strengths", question: "What are your greatest strengths?",
          draft: "Patience, accuracy and clear communication. I'm comfortable with {skills}, I pick up new tools quickly, and I stay calm and friendly when things get busy. I also manage my own time well, which matters when working remotely."),
    .init(key: "why_remote", question: "Why do you want to work remotely?",
          draft: "I do my best work in a quiet, focused space. I have a dedicated workspace at home with reliable high-speed internet, and I'm used to managing my time, staying reachable during my hours and communicating clearly in writing."),
    .init(key: "setup", question: "Describe your home office setup",
          draft: "I have a quiet, dedicated workspace with a door that closes, a reliable computer, a noise-canceling headset and high-speed internet. I can work without interruptions for my whole shift."),
    .init(key: "availability", question: "When can you start, and what's your availability?",
          draft: "I can start within two weeks of an offer. I'm available {schedule}, and I'm open to discussing the schedule that works best for the team."),
    .init(key: "salary", question: "What are your salary expectations?",
          draft: "{ask} I'm also interested in the full picture, including benefits and training, and I'm happy to discuss it."),
    .init(key: "leaving", question: "Why are you leaving your current job?",
          draft: "I'm looking for a fully remote role where I can grow and contribute for the long term. This position is a great match for my experience and the kind of work I enjoy."),
]

/// What answers are filled in with.
public struct AnswerContext: Sendable {
    public var name = "", company = "", title = "", pay = "", schedule: [String] = []
    public var years = 0
    public var experience: [String] = []
    public var skills: [String] = []
    /// Typical hourly pay for this kind of job, when the posting doesn't say.
    public var typicalHourly: Double = 0
    public init() {}

    public init(job j: Job, profile: ResumeProfile?, details: [String: String], typicalHourly: Double = 0) {
        name = (details["name"] ?? "").trimmingCharacters(in: .whitespaces)
        company = j.company; title = j.title; pay = j.pay; schedule = j.reqs.schedule
        years = profile?.years ?? 0
        experience = profile?.categories ?? []
        let mine = Set(profile?.skills ?? [])
        let both = j.skills.filter { mine.contains($0) }
        skills = both.isEmpty ? Array((profile?.skills ?? []).prefix(3)) : Array(both.prefix(3))
        self.typicalHourly = typicalHourly
    }
}

private func listText(_ items: [String]) -> String {
    switch items.count {
    case 0: return ""
    case 1: return items[0]
    case 2: return items[0] + " and " + items[1]
    default: return items.dropLast().joined(separator: ", ") + " and " + items.last!
    }
}

private let reAmounts = Rx(#"\$([\d,]+(?:\.\d+)?)"#)

/// The salary sentence: aim for the top of a posted range, or near the typical pay when none is posted.
public func salaryAsk(pay: String, typicalHourly: Double) -> String {
    if pay.lowercased().hasPrefix("up to ") {
        return "I understand the advertised maximum is \(pay.replacingOccurrences(of: "/hr", with: " an hour").replacingOccurrences(of: "/yr", with: " a year").dropFirst(6)). I would like to discuss the full pay range and responsibilities."
    }
    let nums = reAmounts.allGroups(pay).compactMap { Double($0[1].replacingOccurrences(of: ",", with: "")) }
    let hourly = pay.hasSuffix("/hr")
    func money(_ v: Double) -> String {
        hourly ? (v.truncatingRemainder(dividingBy: 1) == 0 ? "$\(Int(v))" : String(format: "$%.2f", v)) + " an hour"
               : "$" + (NumberFormatter.localizedString(from: NSNumber(value: Int((v / 1000).rounded()) * 1000), number: .decimal)) + " a year"
    }
    if nums.count >= 2, let hi = nums.max(), let lo = nums.min(), hi > lo {
        return "Based on the posted range of \(pay.replacingOccurrences(of: "/hr", with: " an hour").replacingOccurrences(of: "/yr", with: " a year")), I'm looking for around \(money(lo + (hi - lo) * 0.75)), depending on the full role."
    }
    if let v = nums.first { return "The posted pay of \(money(v)) works for me." }
    if typicalHourly > 0 {
        let v = (typicalHourly * 2).rounded() / 2
        return "I'm looking for around \(v.truncatingRemainder(dividingBy: 1) == 0 ? "$\(Int(v))" : String(format: "$%.2f", v)) an hour, which is typical for similar remote roles, and I'm flexible."
    }
    return "I'm flexible, and I'd like to learn more about the pay range for this role."
}

/// An answer for a job: your own saved text if you wrote one, otherwise the draft, with the blanks filled in.
public func fillAnswer(_ q: ApplicationQuestion, saved: String?, _ c: AnswerContext) -> String {
    let text = (saved?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? q.draft
    let exp = c.experience.isEmpty ? "customer service and administrative work" : listText(c.experience.prefix(2).map { $0.lowercased() })
    let sched = c.schedule.filter { !$0.contains("hrs/week") }
    let values: [String: String] = [
        "{name}": c.name.isEmpty ? "a dedicated remote professional" : c.name,
        "{company}": c.company.isEmpty ? "your company" : c.company,
        "{title}": c.title.isEmpty ? "this" : c.title,
        "{experience}": exp,
        "{skills}": c.skills.isEmpty ? "the usual office and customer service tools" : listText(c.skills),
        "{schedule}": sched.isEmpty ? "full time" : listText(sched.prefix(3).map { $0.replacingOccurrences(of: "Monday–Friday", with: "Monday through Friday") }),
        "{ask}": salaryAsk(pay: c.pay, typicalHourly: c.typicalHourly),
        "{pay}": c.pay,
    ]
    // "{years} of experience" → "6 years of experience", "a year of experience" or "hands-on experience".
    var out = text.replacingOccurrences(of: "{years} of experience",
                                        with: c.years >= 2 ? "\(c.years) years of experience" : c.years == 1 ? "a year of experience" : "hands-on experience")
    out = out.replacingOccurrences(of: "{years}", with: c.years >= 2 ? "\(c.years) years" : c.years == 1 ? "a year" : "several years")
    for (k, v) in values { out = out.replacingOccurrences(of: k, with: v) }
    return out
}

public func applicationCoverNote(_ j: Job, details d: [String: String], resumeSkills: [String]) -> String {
    let mine = Set(resumeSkills)
    let skills = j.skills.filter { mine.contains($0) }.prefix(3)
    let name = (d["name"] ?? "").trimmingCharacters(in: .whitespaces)
    var lines: [String] = ["Dear \(j.company) Hiring Team,", ""]
    lines.append("I'm excited to apply for the \(j.title) position. I take pride in clear, friendly communication and reliable follow-through.")
    if !skills.isEmpty {
        lines.append("My experience with \(skills.joined(separator: ", ")) lines up well with what you're looking for.")
    }
    if let pitch = d["pitch"], !pitch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append(pitch) }
    if let why = d["why"], !why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append(why) }
    lines.append("")
    lines.append("Thank you for your time. I'd welcome the chance to talk about how I can help your team.")
    lines.append("")
    lines.append("Sincerely,")
    lines.append(name.isEmpty ? "[Your name]" : name)
    for k in ["email", "phone"] { if let v = d[k], !v.isEmpty { lines.append(v) } }
    return lines.joined(separator: "\n")
}
