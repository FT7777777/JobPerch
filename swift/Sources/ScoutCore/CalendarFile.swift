import Foundation

// MARK: - Calendar invitations
//
// A standard .ics file for an interview, which the Mac's Calendar (or Google, Outlook…) adds with one click.

private func icsEscape(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
        .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\n", with: "\\n")
}

private func icsDate(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
    f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
    return f.string(from: d)
}

/// An interview as a calendar event, with a reminder an hour before.
public func interviewICS(_ t: Tracked, now: Date = Date()) -> String? {
    guard let start = t.interviewAt else { return nil }
    let end = start.addingTimeInterval(Double(max(15, t.interviewMinutes)) * 60)
    var desc = "Interview for \(t.job.title) at \(t.job.company)."
    if !t.interviewLink.isEmpty { desc += "\nJoin: \(t.interviewLink)" }
    if !t.job.applyURL.isEmpty { desc += "\nJob: \(t.job.applyURL)" }
    desc += "\nPrepare in JobPerch: Applied › Prepare."
    var lines = [
        "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//JobPerch//Interview//EN", "CALSCALE:GREGORIAN", "METHOD:PUBLISH",
        "BEGIN:VEVENT",
        "UID:wfhbook-\(abs(t.job.id.hashValue))-\(Int(start.timeIntervalSince1970))@wfhbook",
        "DTSTAMP:\(icsDate(now))",
        "DTSTART:\(icsDate(start))",
        "DTEND:\(icsDate(end))",
        "SUMMARY:" + icsEscape("Interview: \(t.job.company) (\(t.job.title))"),
        "DESCRIPTION:" + icsEscape(desc),
    ]
    if !t.interviewLink.isEmpty { lines.append("URL:" + t.interviewLink); lines.append("LOCATION:" + icsEscape(t.interviewLink)) }
    lines += ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:" + icsEscape("Interview with \(t.job.company) in 1 hour"), "TRIGGER:-PT60M", "END:VALARM",
              "END:VEVENT", "END:VCALENDAR"]
    return lines.joined(separator: "\r\n") + "\r\n"
}

/// Searches for what people say about an employer, for checking it out before applying or interviewing.
public func companyResearchLinks(_ name: String) -> [(label: String, icon: String, url: String)] {
    func g(_ q: String) -> String { "https://www.google.com/search?q=" + (q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q) }
    let n = "\"\(name)\""
    return [
        ("Employee reviews (Glassdoor)", "star.bubble", g("site:glassdoor.com \(n) reviews")),
        ("Employee reviews (Indeed)", "text.bubble", g("site:indeed.com/cmp \(n) reviews")),
        ("What people say on Reddit", "bubble.left.and.bubble.right", g("site:reddit.com \(n) work from home")),
        ("Complaints (Better Business Bureau)", "exclamationmark.bubble", g("site:bbb.org \(n)")),
        ("Scam reports", "exclamationmark.shield", g("\(n) job scam")),
        ("Company on LinkedIn", "person.2", "https://www.linkedin.com/search/results/companies/?keywords=" + (name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name)),
    ]
}
