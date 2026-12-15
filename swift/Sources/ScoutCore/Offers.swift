import Foundation

// MARK: - Comparing offers
//
// Facts side by side so you can weigh them yourself: pay offered (per hour and per year), benefits, schedule,
// equipment, employee or contractor, resume match, start date and deadline.

public struct OfferRow: Sendable, Identifiable {
    public var id: String { label }
    public let label: String
    /// One value per offer, in the same order as the offers.
    public let values: [String]
    /// Which offers have the strongest value in this row (empty = no winner).
    public let best: Set<Int>
}

/// Hourly pay of an offer: the pay they offered if you entered it, else the posted pay.
private let reOfferAmount = Rx(#"(?i)([\d,]+(?:\.\d+)?)\s*(k\b)?"#)

public func offerHourly(_ t: Tracked) -> Double {
    let p = t.offerPay.lowercased()
    if let g = reOfferAmount.groups(p), var v = Double(g[1].replacingOccurrences(of: ",", with: "")), v > 0 {
        if !g[2].isEmpty { v *= 1000 }
        let yearly = v >= 1000 || p.contains("yr") || p.contains("year") || p.contains("annual") || p.contains("salary")
        return yearly ? (v / 2080 * 100).rounded() / 100 : v
    }
    return t.job.payHourly
}

public func compareOffers(_ offers: [Tracked], profile: ResumeProfile? = nil) -> [OfferRow] {
    func row(_ label: String, _ values: [String], best: Set<Int> = []) -> OfferRow { OfferRow(label: label, values: values, best: best) }
    func winners(_ scores: [Double]) -> Set<Int> {
        guard let m = scores.max(), m > 0, scores.filter({ $0 == m }).count < scores.count else { return [] }
        return Set(scores.indices.filter { scores[$0] == m })
    }
    let hourly = offers.map(offerHourly)
    var rows: [OfferRow] = []
    rows.append(row("Job", offers.map { $0.job.title }))
    rows.append(row("Pay", hourly.map { hourlyText($0) }, best: winners(hourly)))
    rows.append(row("Per year, full time", hourly.map { $0 > 0 ? "$" + NumberFormatter.localizedString(from: NSNumber(value: Int(($0 * 2080).rounded())), number: .decimal) : "—" }, best: winners(hourly)))
    rows.append(row("Pay source", offers.map { $0.offerPay.isEmpty ? "As posted" : "As offered" }))
    let kinds = ["Health insurance", "Dental", "Vision", "401(k)", "Paid time off", "Paid training"]
    let benefitScores = offers.map { t in Double(kinds.filter { t.job.reqs.benefits.contains($0) }.count) }
    rows.append(row("Benefits", offers.map { t in
        if t.job.reqs.benefits.contains("No benefits") { return "None" }
        let b = kinds.filter { t.job.reqs.benefits.contains($0) }
        return b.isEmpty ? "Not stated" : b.joined(separator: ", ")
    }, best: winners(benefitScores)))
    rows.append(row("Employee or contractor", offers.map { $0.job.reqs.contractor ? "Contractor (1099)" : "Employee" },
                    best: winners(offers.map { $0.job.reqs.contractor ? 0.0 : 1.0 })))
    rows.append(row("Schedule", offers.map { t in t.job.reqs.schedule.isEmpty ? "Not stated" : t.job.reqs.schedule.prefix(3).joined(separator: ", ") }))
    rows.append(row("Equipment", offers.map { t in
        t.job.reqs.setup.contains("Equipment provided") ? "Provided" : t.job.reqs.setup.contains("Your own computer") ? "Your own" : "Not stated"
    }, best: winners(offers.map { $0.job.reqs.setup.contains("Equipment provided") ? 1.0 : 0.0 })))
    if let p = profile {
        let m = offers.map { Double(matchJob($0.job, p).percent) }
        rows.append(row("Resume match", m.map { "\(Int($0))%" }, best: winners(m)))
    }
    let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
    rows.append(row("Start date", offers.map { $0.offerStart.map { df.string(from: $0) } ?? "—" }))
    rows.append(row("Respond by", offers.map { $0.offerDeadline.map { df.string(from: $0) } ?? "—" }))
    return rows
}

/// Plain facts worth knowing about one offer.
public func offerNotes(_ t: Tracked) -> [String] {
    var n: [String] = []
    if t.job.reqs.contractor {
        n.append("As a contractor (1099) you pay both halves of Social Security and Medicare (about 15.3% instead of 7.65%), and usually get no benefits, so the same hourly pay is worth less than an employee's.")
    }
    if !t.job.reqs.healthInsurance && !t.job.reqs.contractor { n.append("The posting doesn't mention health insurance: ask what benefits come with the job.") }
    if t.job.reqs.setup.contains("Your own computer") { n.append("You'd use your own computer: ask whether they help pay for equipment or internet.") }
    if t.offerPay.isEmpty { n.append("Add the pay they actually offered: it can differ from the posting.") }
    return n
}
