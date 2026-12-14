import SwiftUI
import ScoutCore
import UniformTypeIdentifiers

struct AppliedView: View {
    @Environment(AppModel.self) private var model
    @State private var exporting = false

    var body: some View {
        let rows = model.state.tracker.values.sorted { $0.applied > $1.applied }
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                StatTile(value: model.stats.today, label: "today")
                StatTile(value: model.stats.week, label: "this week")
                StatTile(value: model.stats.total, label: "applied")
                StatTile(value: model.stats.interviews, label: "interviews")
                StatTile(value: model.stats.streak, label: "day streak")
                Spacer()
                Button { exporting = true } label: { Label("Export spreadsheet", systemImage: "tablecells") }.disabled(rows.isEmpty)
            }
            .padding(16)
            if rows.isEmpty {
                ContentUnavailableView("No applications yet", systemImage: "checkmark.seal",
                                       description: Text("Click Mark applied on a job and it shows up here, even after it drops out of search results."))
            } else {
                Table(rows) {
                    TableColumn("Job") { t in
                        VStack(alignment: .leading) {
                            Button(t.job.title) { model.open(t.job.applyURL) }.buttonStyle(.link)
                            Text(t.job.company).font(.caption).foregroundStyle(.secondary)
                        }
                    }.width(min: 220, ideal: 320)
                    TableColumn("Pay") { t in Text(t.job.pay).foregroundStyle(.green) }.width(130)
                    TableColumn("Applied") { t in Text(t.applied.formatted(date: .abbreviated, time: .omitted)) }.width(100)
                    TableColumn("Status") { t in
                        Picker("", selection: Binding(get: { t.status }, set: { model.updateTracked(t.job.id, status: $0) })) {
                            ForEach(["Applied", "Interview", "Offer", "Rejected", "Withdrew"], id: \.self) { Text($0).tag($0) }
                        }.labelsHidden()
                    }.width(120)
                    TableColumn("Notes") { t in
                        TextField("Notes", text: Binding(get: { t.notes }, set: { model.updateTracked(t.job.id, notes: $0) }))
                    }
                    TableColumn("") { t in
                        Button(role: .destructive) { model.unmarkApplied(t.job) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                    }.width(30)
                }
            }
        }
        .fileExporter(isPresented: $exporting, document: CSVDoc(text: csv(rows)), contentType: .commaSeparatedText, defaultFilename: "WFH Scout applications") { _ in }
    }

    private func csv(_ rows: [Tracked]) -> String {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var out = "Job,Company,Pay,Applied,Status,Notes,Link\n"
        for t in rows {
            out += [t.job.title, t.job.company, t.job.pay, t.applied.formatted(date: .numeric, time: .omitted), t.status, t.notes, t.job.applyURL].map(q).joined(separator: ",") + "\n"
        }
        return out
    }
}

struct CSVDoc: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = "" }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

struct StatTile: View {
    let value: Int
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)").font(.system(.title, design: .rounded).bold()).contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .glassCard(cornerRadius: 12)
    }
}

struct AchievementsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let got = model.achievements.filter { $0.unlocked != nil }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(got) of \(model.achievements.count) unlocked").font(.title2.bold())
                        Text("\(model.stats.total) applications · best day \(model.stats.bestDay) · \(model.stats.searches) searches").foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
                    ForEach(model.achievements) { a in BadgeView(a: a) }
                }
            }
            .padding(20)
        }
    }
}

struct BadgeView: View {
    let a: Achievement
    var body: some View {
        let on = a.unlocked != nil
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: on ? a.icon + ".fill" : a.icon)
                .font(.system(size: 28))
                .foregroundStyle(on ? AnyShapeStyle(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(.secondary))
            Text(a.name).font(.headline)
            Text(a.desc).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let d = a.unlocked {
                Text("Unlocked " + d.formatted(date: .abbreviated, time: .omitted)).font(.caption2).foregroundStyle(.orange)
            } else {
                ProgressView(value: Double(a.have), total: Double(a.goal))
                Text("\(a.have) / \(a.goal)").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .padding(14)
        .glassCard()
        .opacity(on ? 1 : 0.7)
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    let openJobs: () -> Void
    @State private var expanded: String?
    @State private var confirmClear = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Your last 30 searches").font(.title2.bold())
                    Spacer()
                    Button("Clear history", role: .destructive) { confirmClear = true }.disabled(model.history.isEmpty)
                }
                if model.history.isEmpty { ContentUnavailableView("No searches yet", systemImage: "clock") }
                ForEach(model.history) { h in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.started.formatted(date: .abbreviated, time: .shortened)).bold()
                                Text("\(Int(h.finished.timeIntervalSince(h.started)) / 60) min \(Int(h.finished.timeIntervalSince(h.started)) % 60) sec\(h.stopped ? " · stopped early" : "")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.frame(width: 180, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(h.found) jobs").bold(); Text("\(h.new) new").font(.caption).foregroundStyle(.secondary)
                            }.frame(width: 90, alignment: .leading)
                            Text("\(h.companies) companies, \(h.boards) job boards\n\(h.types) job types, last \(h.days >= 365 ? "any time" : "\(h.days) days")")
                                .font(.caption).foregroundStyle(.secondary).frame(width: 190, alignment: .leading)
                            Text(h.filtered.sorted { $0.value > $1.value }.map { "\($0.value) \($0.key)" }.joined(separator: ", "))
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("View") { model.viewingHistory = h; openJobs() }
                            if !h.leftOut.isEmpty {
                                Button(expanded == h.id ? "Close" : "Check left out") { expanded = expanded == h.id ? nil : h.id }
                            }
                        }
                        if expanded == h.id {
                            Text("Left out as likely scams or closed listings. If a company is real, click Not a scam and its jobs will show next time.")
                                .font(.caption).foregroundStyle(.secondary)
                            ForEach(h.leftOut, id: \.self) { x in
                                HStack {
                                    LeftOutText(x: x)
                                    Spacer()
                                    if !x.url.isEmpty { Button("Open") { model.open(x.url) } }
                                    if x.reason.hasPrefix("possible scam") && !x.company.isEmpty {
                                        Button(model.settings.trustCompanies.contains(x.company) ? "Trusted ✓" : "Not a scam") { model.trust(x.company) }
                                            .disabled(model.settings.trustCompanies.contains(x.company))
                                    }
                                }
                                Divider()
                            }
                        }
                    }
                    .padding(14).glassCard()
                }
            }
            .padding(20)
        }
        .confirmationDialog("Delete your search history?", isPresented: $confirmClear) {
            Button("Delete", role: .destructive) { model.store.clearHistory(); model.reload() }
        }
    }
}

struct LeftOutText: View {
    let x: LeftOut
    var body: some View {
        let company = x.company.isEmpty ? "unknown company" : x.company
        VStack(alignment: .leading) {
            HStack(spacing: 4) {
                Text(x.title).bold()
                Text("· \(company) · \(x.source)").foregroundStyle(.secondary)
            }
            Text(x.reason).font(.caption).foregroundStyle(.secondary)
        }
    }
}
