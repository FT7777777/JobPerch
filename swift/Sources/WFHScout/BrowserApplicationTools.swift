import SwiftUI
import ScoutCore

/// A local drafting workspace; no website scripts or automated form submission.
struct BrowserApplicationTools: View {
    let job: Job
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @Binding var workspace: BrowserDraftWorkspace
    @State private var feedback = ""
    @State private var confirmReset = false

    private var selected: String { workspace.selected }
    private var draft: String { workspace.drafts[selected] ?? "" }
    private var draftBinding: Binding<String> {
        Binding(get: { draft }, set: { text in
            workspace.edit(text)
            feedback = ""
        })
    }

    private var questions: [ApplicationQuestion] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return applicationQuestions.filter { term.isEmpty || $0.question.localizedCaseInsensitiveContains(term) }
    }

    private func originalDraft(_ key: String) -> String {
        if key == "cover" { return coverNote(job, model) }
        if let q = applicationQuestions.first(where: { $0.key == key }) {
            return model.answer(q, for: job)
        }
        return ""
    }

    private func loadDraft(_ key: String) {
        workspace.select(key, initial: originalDraft(key))
        feedback = ""
    }

    private func resetDraft() {
        workspace.resetCurrent(to: originalDraft(selected))
        feedback = "Draft reset."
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
                Text("Cover note" + (workspace.edited.contains("cover") ? " · Edited" : "")).tag("cover")
                if selected != "cover", !questions.contains(where: { $0.key == selected }),
                   let current = applicationQuestions.first(where: { $0.key == selected }) {
                    Text(current.question).tag(current.key)
                }
                ForEach(questions) { q in
                    Text(q.question + (workspace.edited.contains(q.key) ? " · Edited" : "")).tag(q.key)
                }
            }
            Text("Review and edit before copying. Make sure the statements accurately describe your experience, availability and qualifications.")
                .font(.sCaption).foregroundStyle(.secondary)
            TextEditor(text: draftBinding)
                .font(.sCallout)
                .frame(minHeight: 150)
                .padding(5)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Editable application draft")
            HStack {
                Text("\(draft.split(whereSeparator: \.isWhitespace).count) words · \(draft.count) characters")
                    .font(.sCaption2).foregroundStyle(.secondary)
                Spacer()
                if workspace.edited.contains(selected) {
                    Label("Edited", systemImage: "pencil").font(.sCaption2).foregroundStyle(.secondary)
                }
            }
            if draft.contains("___") || draft.contains("[Your name]") {
                Label("Complete the placeholders before using this draft.", systemImage: "exclamationmark.triangle")
                    .font(.sCaption).foregroundStyle(.orange)
            }
            HStack {
                Button("Reset draft…") { confirmReset = true }
                    .disabled(!workspace.edited.contains(selected))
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
            Text("Edits survive switching questions and reopening this panel, but disappear when the browser window closes. Nothing is automatically inserted or submitted.")
                .font(.sCaption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 440)
        .onAppear { loadDraft(selected) }
        .confirmationDialog("Reset this draft?", isPresented: $confirmReset) {
            Button("Reset draft", role: .destructive) { resetDraft() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only this draft's edits will be discarded.")
        }
    }
}
