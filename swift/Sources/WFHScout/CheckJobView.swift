import SwiftUI
import ScoutCore

/// Paste a recruiter text, email, DM or job post and see how likely it is to be a scam, and why.
struct CheckJobView: View {
    @Environment(AppModel.self) private var model
    @State private var reading = false
    @State private var readFailed = false

    var body: some View {
        @Bindable var m = model
        let result = checkJob(text: model.checkPageText.isEmpty ? model.checkText : model.checkText + "\n" + model.checkPageText,
                              link: model.checkLink, company: model.checkCompany)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Got a job offer by text, email or message? Paste it here and JobPerch checks it for the signs of a job scam. Nothing you paste leaves your Mac.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 10) {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $m.checkText)
                            .font(.sBody).scrollContentBackground(.hidden).padding(6)
                            .frame(minHeight: 150, maxHeight: 260)
                        if model.checkText.isEmpty {
                            Text("Paste the message or job post here…")
                                .foregroundStyle(.tertiary).padding(.horizontal, 11).padding(.vertical, 6).allowsHitTesting(false)
                        }
                    }
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
                    HStack(spacing: 10) {
                        TextField("Company it says it's from (optional)", text: $m.checkCompany).textFieldStyle(.roundedBorder)
                        TextField("Link to apply (optional)", text: $m.checkLink).textFieldStyle(.roundedBorder)
                    }
                    if !model.checkLink.trimmed.isEmpty { pageRow }
                    HStack {
                        Button { paste() } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                        Button("Clear") { model.checkText = ""; model.checkLink = ""; model.checkCompany = ""; model.checkPageText = ""; readFailed = false }
                            .disabled(result.verdict == .empty)
                        Spacer()
                        Button { model.open("https://reportfraud.ftc.gov/") } label: { Label("Report a scam to the FTC", systemImage: "exclamationmark.bubble") }
                            .help("Reporting helps the FTC warn others and shut scams down")
                    }
                }
                .padding(14).glassCard()

                if result.verdict != .empty { ResultCard(result: result) }
                TipsCard()
            }
            .padding(16)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: model.checkLink) { model.checkPageText = ""; readFailed = false }
        // A check counts for achievements once you stop typing for a moment.
        .task(id: [model.checkText, model.checkLink, model.checkCompany, model.checkPageText].joined(separator: "\u{1}")) {
            let r = checkJob(text: model.checkText + "\n" + model.checkPageText, link: model.checkLink, company: model.checkCompany)
            guard r.verdict != .empty, model.checkText.count + model.checkLink.count >= 20 else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            model.noteCheck(key: (model.checkText + "|" + model.checkLink + "|" + model.checkCompany).hashValue, scam: r.verdict == .danger)
        }
        .task {
            if model.checkReadPageNext { model.checkReadPageNext = false; await readPage() }
        }
    }

    /// Reads the job's page, so the check covers the whole posting and not just what was pasted.
    @ViewBuilder private var pageRow: some View {
        HStack(spacing: 8) {
            if reading {
                ProgressView().controlSize(.small)
                Text("Reading the page…").foregroundStyle(.secondary)
            } else if !model.checkPageText.isEmpty {
                Image(systemName: "doc.text.magnifyingglass").foregroundStyle(.green)
                Text("Also checking the page (\(model.checkPageText.split(separator: " ").count) words)").foregroundStyle(.secondary)
                Button("Don't include") { model.checkPageText = "" }.buttonStyle(.link)
            } else {
                Button { Task { await readPage() } } label: { Label("Read the link's page too", systemImage: "doc.text.magnifyingglass") }
                    .help("JobPerch downloads the page's text (nothing is clicked or submitted) and checks the whole posting")
                if readFailed { Text("Couldn't read a supported public HTTPS page. Paste the posting instead.").font(.sCaption).foregroundStyle(.secondary) }
            }
            Spacer()
        }
        .font(.sCallout)
    }

    private func readPage() async {
        let link = model.checkLink.trimmed
        guard !link.isEmpty, !reading else { return }
        reading = true; readFailed = false
        let text = await readJobPage(link)
        reading = false
        guard model.checkLink.trimmed == link else { return }   // the link changed while reading
        if let t = text { model.checkPageText = t } else { readFailed = true }
    }

    private func paste() {
        guard let s = NSPasteboard.general.string(forType: .string), !s.trimmed.isEmpty else { model.show("Nothing to paste: copy the message first"); return }
        model.checkText = s.trimmed
    }
}

private struct ResultCard: View {
    @Environment(AppModel.self) private var model
    let result: JobCheckResult

    var body: some View {
        let l = look
        let icon = l.0, color = l.1, title = l.2, advice = l.3
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon).font(.system(size: 34)).foregroundStyle(color)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.sTitle2.bold())
                    Text(advice).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !result.redFlags.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Warning signs").font(.sHeadline)
                    ForEach(result.redFlags, id: \.self) { f in
                        Label { Text(f).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                    }
                }
            }
            let good = goodSigns
            if !good.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(result.redFlags.isEmpty ? "Good signs" : "Also noticed").font(.sHeadline)
                    ForEach(good, id: \.self) { g in
                        Label { Text(g).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    }
                }
            }
            if let name = result.claimedEmployer, let site = result.officialSites.first {
                Text("Real \(name) jobs are only on \(result.officialSites.joined(separator: " or ")) (or a hiring site those link to). Look the job up there yourself instead of using links in a message.")
                    .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button { model.open("https://www.google.com/search?q=" + enc("\(name) careers remote site:\(site)")) } label: {
                    Label("Find real \(name) jobs", systemImage: "magnifyingglass")
                }.buttonStyle(.borderedProminent)
            } else if !company.isEmpty {
                HStack {
                    if isMyCompany {
                        Button { model.companySheet = CompanyRef(name: myCompanyName) } label: { Label("Browse \(company)'s listings", systemImage: "building.2") }
                            .buttonStyle(.borderedProminent)
                    }
                    Button { model.open("https://www.google.com/search?q=" + enc("\(company) careers")) } label: {
                        Label("Find \(company)'s careers site", systemImage: "magnifyingglass")
                    }
                }
            }
            HStack {
                Spacer()
                Button { copyReport() } label: { Label("Copy this check", systemImage: "doc.on.doc") }
                    .help("Copy the result, to send to a friend or attach to a report")
            }
        }
        .padding(16)
        .glassCard()
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(color.opacity(0.45), lineWidth: 1.5))
        .animation(.easeInOut(duration: 0.2), value: result.verdict)
    }

    private var company: String { model.checkCompany.trimmed }
    private var myCompanyName: String { model.companies.first { $0.name.lowercased() == company.lowercased() }?.name ?? company }
    private var isMyCompany: Bool { !company.isEmpty && model.companies.contains { $0.name.lowercased() == company.lowercased() } }
    private var goodSigns: [String] {
        var g = result.goodSigns
        if isMyCompany { g.insert("\(company) is one of your companies, so you can compare with its other listings", at: 0) }
        return g
    }

    private var look: (String, Color, String, String) {
        switch result.verdict {
        case .danger: return ("xmark.shield.fill", .red, "Likely a scam",
                              "Don't reply, click its links, pay anything, or share your Social Security number or bank details.")
        case .caution: return ("exclamationmark.shield.fill", .orange, "Be careful",
                               "Some warning signs. Find the job on the company's own website before you go any further.")
        default: return ("shield", .secondary, "No obvious warning signs found",
                         "This does not verify the listing. Find the opening on the employer’s official careers site before you apply.")
        }
    }

    private func copyReport() {
        let l = look
        let title = l.2, advice = l.3
        var lines = ["JobPerch job check: \(title)", advice]
        if !result.redFlags.isEmpty { lines.append(""); lines.append("Warning signs:"); lines += result.redFlags.map { "• " + $0 } }
        if !goodSigns.isEmpty { lines.append(""); lines.append("Good signs:"); lines += goodSigns.map { "• " + $0 } }
        if !result.links.isEmpty { lines.append(""); lines.append("Links: " + result.links.joined(separator: ", ")) }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        model.show("Check copied")
    }

    private func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }
}

private struct TipsCard: View {
    @AppStorage("checkTipsOpen") private var open = true

    private let tips: [(String, String)] = [
        ("creditcard.trianglebadge.exclamationmark", "Real employers never charge you: no fees for training, equipment, background checks or a \"starter kit\"."),
        ("banknote", "Never deposit a check they send and pass money on. The check bounces days later and you owe the bank."),
        ("bubble.left.and.text.bubble.right", "Real interviews happen by phone or video, not by text on WhatsApp, Telegram or Google Chat."),
        ("list.number", "\"Complete tasks to unlock your commission\" jobs (rating apps, boosting products) are always scams, and always end with you paying in."),
        ("magnifyingglass", "Find the job yourself on the company's own website. Don't trust links or phone numbers in a message."),
        ("person.text.rectangle", "Share your Social Security number and bank details only in the company's own onboarding system, after a real offer."),
        ("timer", "Pressure to decide today, or pay that seems too high for easy work, is a warning sign on its own."),
    ]

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(tips.indices, id: \.self) { i in
                    let t = tips[i]
                    Label { Text(t.1).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: t.0).foregroundStyle(.teal) }
                }
            }
            .padding(.top, 8)
        } label: {
            Text("How to spot a job scam").font(.sHeadline)
        }
        .padding(14).glassCard()
    }
}

private extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
