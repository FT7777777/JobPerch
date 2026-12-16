import SwiftUI
import ScoutCore

/// A local drafting workspace; no website scripts or automated form submission.
struct BrowserApplicationTools: View {
    let job: Job
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var selected = "cover"
    @State private var draft = ""
    @State private var feedback = ""

    private var questions: [ApplicationQuestion] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return applicationQuestions.filter { term.isEmpty || $0.question.localizedCaseInsensitiveContains(term) }
    }

    private func loadDraft(_ key: String) {
        selected = key
        feedback = ""
        if key == "cover" { draft = coverNote(job, model) }
        else if let q = applicationQuestions.first(where: { $0.key == key }) {
            draft = model.answer(q, for: job)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Application assistant", systemImage: "text.bubble.fill")
                    .font(.sTitle2.bold())
                Spacer()
                SettingsLink { Image(systemName: "gearshape") }
                    .help("Edit saved application answers in Settings")
            }
            Text(job.title + " · " + job.company)
                .font(.sCaption).foregroundStyle(.secondary).lineLimit(2)
            TextField("Find an application question", text: $query)
                .textFieldStyle(.roundedBorder)
            Picker("Draft", selection: Binding(get: { selected }, set: { loadDraft($0) })) {
                Text("Cover note").tag("cover")
                if selected != "cover", !questions.contains(where: { $0.key == selected }),
                   let current = applicationQuestions.first(where: { $0.key == selected }) {
                    Text(current.question).tag(current.key)
                }
                ForEach(questions) { q in Text(q.question).tag(q.key) }
            }
            Text("Review and edit before copying. Make sure the statements accurately describe your experience, availability and qualifications.")
                .font(.sCaption).foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.sCallout)
                .frame(minHeight: 150)
                .padding(5)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Editable application draft")
            if draft.contains("___") || draft.contains("[Your name]") {
                Label("Complete the placeholders before using this draft.", systemImage: "exclamationmark.triangle")
                    .font(.sCaption).foregroundStyle(.orange)
            }
            HStack {
                Button("Reset draft") { loadDraft(selected) }
                Spacer()
                Button {
                    copyText(draft)
                    if selected == "cover" { model.tally(Counter.coverNotes) }
                    feedback = "Copied — paste into the application."
                } label: { Label("Copy draft", systemImage: "doc.on.doc") }
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Divider()
            Text("Saved personal details").font(.sHeadline)
            let fields = myDetailFields.filter { !(model.settings.myDetails[$0.key] ?? "").isEmpty }
            if fields.isEmpty {
                Text("Add your contact details in Settings → My details.")
                    .font(.sCaption).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(fields, id: \.key) { field in
                            Button {
                                copyText(model.settings.myDetails[field.key] ?? "")
                                feedback = field.label + " copied."
                            } label: {
                                HStack {
                                    Text(field.label)
                                    Spacer()
                                    Image(systemName: "doc.on.doc")
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(maxHeight: 105)
            }
            if !feedback.isEmpty {
                Label(feedback, systemImage: "checkmark.circle")
                    .font(.sCaption).foregroundStyle(.teal)
            }
            Text("Edits here are temporary. Nothing is automatically inserted into the website or submitted.")
                .font(.sCaption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 440)
        .onAppear { if draft.isEmpty { loadDraft(selected) } }
        .onChange(of: draft) { _, _ in feedback = "" }
    }
}
