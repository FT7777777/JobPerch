import SwiftUI
import ScoutCore
import PDFKit
import UniformTypeIdentifiers

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("Jobs", systemImage: "briefcase") }
            SearchSettings().tabItem { Label("Searching", systemImage: "clock") }
            SourcesSettings().tabItem { Label("Companies & sources", systemImage: "building.2") }
            SafetySettings().tabItem { Label("Safety", systemImage: "shield.lefthalf.filled") }
            StarSettings().tabItem { Label("Stars", systemImage: "star") }
            AppearanceSettings().tabItem { Label("Appearance", systemImage: "paintpalette") }
            ResumeSettings().tabItem { Label("Resume", systemImage: "doc.text") }
        }
        .frame(width: 620, height: 560)
    }
}

/// Comma-separated words as an array.
func wordsBinding(_ b: Binding<[String]>) -> Binding<String> {
    Binding(get: { b.wrappedValue.joined(separator: ", ") },
            set: { b.wrappedValue = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } })
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            FiltersPanel().frame(maxWidth: .infinity)
            Section("Your own words") {
                TextField("Extra job titles to include (comma-separated)", text: wordsBinding(model.binding(\.extraKeywords)))
                TextField("Words to never show in a title", text: wordsBinding(model.binding(\.excludeWords)))
            }
        }.formStyle(.grouped)
    }
}

struct SearchSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("Automatic searches") {
                Picker("While WFH Scout is open", selection: model.binding(\.openSearchHours)) {
                    Text("Off").tag(0); Text("Every hour").tag(1); Text("Every 2 hours").tag(2); Text("Every 4 hours").tag(4)
                    Text("Every 8 hours").tag(8); Text("Once a day").tag(24)
                }
                Picker("Morning search, even when closed", selection: model.binding(\.dailySearchTime)) {
                    Text("Off").tag("off")
                    ForEach(["06:00", "07:00", "08:00", "09:00", "10:00", "12:00", "17:00"], id: \.self) { Text($0).tag($0) }
                }
                Toggle("Notify me about new jobs", isOn: model.binding(\.notify))
            }
            Section("Updates") {
                Toggle("Install updates automatically when WFH Scout opens", isOn: model.binding(\.autoUpdate))
                LabeledContent("Version", value: AppInfo.version)
                Button("Check for updates now") {
                    Task {
                        model.update = await model.updater.check()
                        if model.update.available { await model.installUpdate() } else { model.show("You're up to date") }
                    }
                }
            }
        }.formStyle(.grouped)
    }
}

struct SourcesSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let s = model.settings
        Form {
            Section("Adding companies automatically") {
                Toggle("Use the shared company list (updates every day)", isOn: model.binding(\.useCatalog))
                LabeledContent("Minimum reputation for shared-list companies") {
                    HStack { Slider(value: Binding(get: { Double(s.minReputation) }, set: { var x = model.settings; x.minReputation = Int($0); model.settings = x }), in: 0...100, step: 5); Text("\(s.minReputation)").frame(width: 34) }
                }
                Toggle("Add employers I find on job boards to my companies", isOn: model.binding(\.autoAddCompanies))
                Stepper("…once they have at least \(s.autoAddMinJobs) matching listing\(s.autoAddMinJobs == 1 ? "" : "s")", value: model.binding(\.autoAddMinJobs), in: 1...10)
                Button("Update shared list now") { Task { let n = await Catalog.refresh(model.store, force: true); model.reload(); model.show(n.isEmpty ? "Shared list is up to date" : "Added \(n.count) companies") } }
            }
            Section("Job boards") {
                ForEach(Catalog.activeSources(model.store), id: \.name) { src in
                    Toggle(isOn: Binding(get: { !model.settings.disabledBoards.contains(src.name) }, set: { on in
                        var x = model.settings
                        if on { x.disabledBoards.removeAll { $0 == src.name } } else { x.disabledBoards.append(src.name) }
                        model.settings = x
                    })) {
                        Text(src.name) + Text((src.requires ?? []).isEmpty ? "" : "  · needs a free key below").foregroundStyle(.secondary)
                    }
                }
            }
            Section("Free keys for more job boards") {
                TextField("USAJOBS email", text: model.binding(\.usajobsEmail))
                SecureField("USAJOBS key (developer.usajobs.gov)", text: model.binding(\.usajobsKey))
                TextField("Adzuna app ID", text: model.binding(\.adzunaId))
                SecureField("Adzuna app key (developer.adzuna.com)", text: model.binding(\.adzunaKey))
                SecureField("Jooble key (jooble.org/api/about)", text: model.binding(\.joobleKey))
            }
        }.formStyle(.grouped)
    }
}

struct SafetySettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("Scam filter") {
                Picker("How strict", selection: model.binding(\.scamLevel)) {
                    Text("Relaxed — only clear scams").tag("relaxed")
                    Text("Normal").tag("normal")
                    Text("Strict — any warning sign").tag("strict")
                }.pickerStyle(.radioGroup)
                Text("Checks job-board listings for interviews over Telegram or WhatsApp, check deposits, buying equipment, fees, reshipping, personal email recruiters, made-up pay ranges, entry-level pay bait and nameless companies.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Job-board listings must lead to the company's own application page", isOn: model.binding(\.requireDirectLink))
            }
            Section("Companies you marked as not a scam") {
                if model.settings.trustCompanies.isEmpty { Text("None").foregroundStyle(.secondary) }
                ForEach(model.settings.trustCompanies, id: \.self) { c in
                    HStack {
                        Text(c); Spacer()
                        Button("Remove") { var x = model.settings; x.trustCompanies.removeAll { $0 == c }; model.settings = x }
                    }
                }
            }
        }.formStyle(.grouped)
    }
}

struct StarSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("How much each part counts") {
                weight("Company reputation", \.weightCompany)
                weight("Pay", \.weightPay)
                weight("No degree needed", \.weightDegree)
                weight("How real the listing is", \.weightReal)
                weight("Fit (open to your state, fresh)", \.weightFit)
                Button("Reset to normal") {
                    var x = model.settings
                    x.weightCompany = 1; x.weightPay = 1; x.weightDegree = 1; x.weightReal = 1; x.weightFit = 1
                    model.settings = x
                }
            }
            Text("Changing these re-rates your current results right away.").font(.caption).foregroundStyle(.secondary)
        }.formStyle(.grouped)
    }
    private func weight(_ label: String, _ kp: WritableKeyPath<ScoutSettings, Double>) -> some View {
        LabeledContent(label) {
            HStack {
                Slider(value: model.binding(kp), in: 0...3, step: 0.25)
                Text(model.settings[keyPath: kp] == 0 ? "off" : "×" + model.settings[keyPath: kp].formatted()).frame(width: 44)
            }
        }
    }
}

struct AppearanceSettings: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Picker("Accent color", selection: model.binding(\.accent)) {
                ForEach(["pink", "purple", "indigo", "blue", "teal", "green", "orange"], id: \.self) { c in
                    Label(c.capitalized, systemImage: "circle.fill").foregroundStyle(appAccent(c)).tag(c)
                }
            }
            Toggle("Show a one-line description on each job", isOn: model.binding(\.showSummaries))
            Toggle("Compact rows", isOn: model.binding(\.compactRows))
            Picker("Sort jobs by", selection: model.binding(\.sortBy)) {
                Text("Most stars (all types together)").tag("stars"); Text("Newest first").tag("new"); Text("Highest pay").tag("pay"); Text("Company A–Z").tag("company")
            }
        }.formStyle(.grouped)
    }
}

struct ResumeSettings: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    var body: some View {
        Form {
            Section("Resume match") {
                Text("Add your resume and each job shows which of its skills you have. It stays on your Mac.").foregroundStyle(.secondary)
                if !model.state.resumeName.isEmpty {
                    LabeledContent("Resume", value: model.state.resumeName)
                    Text(model.state.resumeSkills.joined(separator: ", ")).font(.caption)
                }
                Button(model.state.resumeName.isEmpty ? "Choose resume…" : "Replace resume…") { importing = true }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .rtf, .plainText, .html, UTType(filenameExtension: "docx") ?? .data]) { r in
            guard let u = try? r.get(), u.startAccessingSecurityScopedResource() else { return }
            defer { u.stopAccessingSecurityScopedResource() }
            let text = resumeText(u)
            let skills = findSkills(text)
            model.store.write { _, s, _ in s.resumeName = u.lastPathComponent; s.resumeSkills = skills; s.counters[Counter.resume] = 1 }
            model.store.persist(); model.reload()
            model.show("Found \(skills.count) skills in your resume")
        }
    }
}

/// Plain text from a resume: PDF, Word (.docx), RTF, HTML or text.
func resumeText(_ u: URL) -> String {
    if u.pathExtension.lowercased() == "pdf" { return PDFDocument(url: u)?.string ?? "" }
    if let a = try? NSAttributedString(url: u, options: [:], documentAttributes: nil) { return a.string }
    return (try? String(contentsOf: u, encoding: .utf8)) ?? ""
}
