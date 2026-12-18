import Foundation

/// High-specificity evidence used by listing checks and résumé ranking.
enum ApplicantEvidence {
    private static let depositCheck = try! NSRegularExpression(
        pattern: #"(?i)\b(?:deposit|cash|mobile[- ]deposit)\s+(?:(?:the|our|your|this|a)\s+)?(?:cashier['’]?s\s+)?check\b"#)
    private static let returnSurplus = try! NSRegularExpression(
        pattern: #"(?i)\b(?:send|wire|transfer|return)\s+(?:(?:(?:us|me|the recruiter|our vendor)\s+)?back\s+(?:the\s+)?(?:difference|remaining (?:money|funds|balance)|extra (?:money|funds)|excess (?:money|funds))|(?:the\s+)?(?:difference|remaining (?:money|funds|balance)|extra (?:money|funds)|excess (?:money|funds))\s+(?:back\b|to (?:us|me|(?:your|the) recruiter|(?:our|the) vendor)\b))"#)
    private static let deniedRequest = try! NSRegularExpression(
        pattern: #"(?i)\b(?:never|do not|don['’]t|will not|won['’]t|should not|shouldn['’]t|avoid|beware of|watch out for|if (?:someone|anyone|a recruiter) asks)\b"#)
    private static let clauseBreak = try! NSRegularExpression(
        pattern: #"[;\n]|\.(?=\s|$)|\b(?:but|however)\b"#, options: [.caseInsensitive])
    private static let unsupportedSkillLead = try! NSRegularExpression(
        pattern: #"(?i)^\s*(?:[-•–*]\s*)?(?:i\s+(?:(?:am|have)\s+)?)?(?:no (?:prior |direct |hands-on )?experience (?:with|in|using)|not (?:yet )?(?:familiar|proficient) (?:with|in)|(?:currently|still) learning|plan(?:ning|s)? to learn|interested in learning|want to learn)\b"#)

    /// Require both depositing a check and forwarding its surplus, close together.
    /// A check, equipment provision, or a routine refund alone is not enough.
    static func checkOverpaymentRequest(_ text: String) -> Bool {
        let lower = text.lowercased()
        guard lower.contains("check"), ["difference", "remaining", "extra", "excess"].contains(where: { lower.contains($0) }) else { return false }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        for deposit in depositCheck.matches(in: text, range: full) {
            let end = NSMaxRange(deposit.range)
            let lookAhead = NSRange(location: end, length: min(180, full.length - end))
            for transfer in returnSurplus.matches(in: text, range: lookAhead) {
                let left = max(0, deposit.range.location - 90)
                let before = ns.substring(with: NSRange(location: left, length: deposit.range.location - left))
                let between = ns.substring(with: NSRange(location: end, length: transfer.range.location - end))
                let precedingClause = before.split(whereSeparator: { ".!?;\n".contains($0) }).last.map(String.init) ?? ""
                let request = precedingClause + " " + between
                let requestRange = NSRange(location: 0, length: (request as NSString).length)
                if deniedRequest.firstMatch(in: request, range: requestRange) == nil { return true }
            }
        }
        return false
    }

    private static func unsupportedSkillClause(_ line: String) -> Bool {
        unsupportedSkillLead.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) != nil
    }

    static func startsWithUnsupportedSkillClaim(_ line: String) -> Bool { unsupportedSkillClause(line) }

    /// Drop only explicit negative or learning-only clauses. The same skill
    /// can still count if another clause describes actual experience using it.
    static func resumeSkillText(_ text: String) -> String {
        let ns = text as NSString
        let whole = NSRange(location: 0, length: ns.length)
        guard unsupportedSkillLead.firstMatch(in: text, options: [.anchored], range: whole) != nil ||
              ["experience", "learning", "learn", "familiar", "proficient"].contains(where: { text.localizedCaseInsensitiveContains($0) }) else { return text }
        var keep: [String] = []
        var start = 0
        for delimiter in clauseBreak.matches(in: text, range: whole) {
            let part = ns.substring(with: NSRange(location: start, length: delimiter.range.location - start))
            if !unsupportedSkillClause(part) { keep.append(part) }
            start = NSMaxRange(delimiter.range)
        }
        let tail = ns.substring(from: start)
        if !unsupportedSkillClause(tail) { keep.append(tail) }
        return keep.joined(separator: "\n")
    }

    /// An estimate must not suggest a near-perfect fit when stated required
    /// skills are missing or supported only by a broad, related skill.
    static func limitFit(_ score: Double, missingRequired: Bool, relatedOnly: Bool) -> Double {
        min(score, missingRequired ? 79 : relatedOnly ? 89 : 100)
    }
}
