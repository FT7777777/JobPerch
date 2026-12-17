import Foundation

// MARK: - Job market insights
//
// What the jobs in your latest search say about each kind of work: how many, typical pay and range,
// and how often they come with health insurance, need no degree, apply quickly or skip nights and weekends.

public struct TypeInsight: Sendable, Identifiable {
    public var id: String { category }
    public var category = ""
    public var jobs = 0
    /// Hourly pay: median and the middle half (25th–75th percentile), from jobs that list pay.
    public var medianPay = 0.0, lowPay = 0.0, highPay = 0.0
    public var withPay = 0
    public var healthInsurance = 0, noDegree = 0, quickApply = 0, dayHours = 0, newJobs = 0
    public func share(_ n: Int) -> Int { jobs == 0 ? 0 : Int((Double(n) / Double(jobs) * 100).rounded()) }
}

public struct CompanyPay: Sendable, Identifiable {
    public var id: String { company }
    public var company = ""
    public var medianPay = 0.0
    public var jobs = 0
}

public struct MarketInsights: Sendable {
    public var types: [TypeInsight] = []
    public var topPayers: [CompanyPay] = []
    public var total = 0
    public var medianPay = 0.0
    public var healthShare = 0, noDegreeShare = 0, quickShare = 0
}

func percentile(_ sorted: [Double], _ p: Double) -> Double {
    guard !sorted.isEmpty else { return 0 }
    let x = p * Double(sorted.count - 1)
    let i = Int(x), f = x - Double(i)
    return i + 1 < sorted.count ? sorted[i] + (sorted[i + 1] - sorted[i]) * f : sorted[i]
}

/// Insights from a list of jobs (usually your latest search).
public func marketInsights(_ jobs: [Job]) -> MarketInsights {
    var m = MarketInsights()
    m.total = jobs.count
    guard !jobs.isEmpty else { return m }
    var byType: [String: [Job]] = [:]
    for j in jobs where !j.category.isEmpty { byType[j.category, default: []].append(j) }
    for (cat, list) in byType {
        var t = TypeInsight(); t.category = cat; t.jobs = list.count
        let pays = list.map(\.payHourly).filter { $0 > 0 }.sorted()
        t.withPay = pays.count
        t.medianPay = percentile(pays, 0.5); t.lowPay = percentile(pays, 0.25); t.highPay = percentile(pays, 0.75)
        for j in list {
            if j.reqs.healthInsurance { t.healthInsurance += 1 }
            if j.degree == "No degree required" { t.noDegree += 1 }
            if effortOf(j).level == 1 && j.applyMins > 0 { t.quickApply += 1 }
            if !j.reqs.nights && !j.reqs.weekends { t.dayHours += 1 }
            if j.isNew { t.newJobs += 1 }
        }
        m.types.append(t)
    }
    m.types.sort { $0.jobs != $1.jobs ? $0.jobs > $1.jobs : $0.category < $1.category }
    // Best-paying companies (at least one job with pay listed).
    var byCompany: [String: [Double]] = [:]
    for j in jobs where j.payHourly > 0 && !j.company.isEmpty { byCompany[j.company, default: []].append(j.payHourly) }
    m.topPayers = byCompany.map { CompanyPay(company: $0.key, medianPay: percentile($0.value.sorted(), 0.5), jobs: $0.value.count) }
        .sorted { $0.medianPay != $1.medianPay ? $0.medianPay > $1.medianPay : $0.company < $1.company }
        .prefix(8).map { $0 }
    let all = jobs.map(\.payHourly).filter { $0 > 0 }.sorted()
    m.medianPay = percentile(all, 0.5)
    func share(_ f: (Job) -> Bool) -> Int { Int((Double(jobs.filter(f).count) / Double(jobs.count) * 100).rounded()) }
    m.healthShare = share { $0.reqs.healthInsurance }
    m.noDegreeShare = share { $0.degree == "No degree required" }
    m.quickShare = share { effortOf($0).level == 1 && $0.applyMins > 0 }
    return m
}

/// "$18.50/hr" with a yearly figure for full-time work.
public func hourlyText(_ v: Double, yearly: Bool = false) -> String {
    guard v > 0 else { return "—" }
    let h = String(format: "$%.2f", v).replacingOccurrences(of: ".00", with: "") + "/hr"
    guard yearly else { return h }
    let y = Int((v * 2080 / 1000).rounded())
    return h + " (~$\(y)k/yr)"
}
