import SwiftUI
import ScoutCore

struct BrowserApplicationChecklist: View {
    let job: Job
    @ObservedObject var store: BrowserApplicationProgressStore
    @State private var notes = ""
    @State private var feedback = ""
    @State private var confirmReset = false
    private var item: BrowserApplicationProgress { store.entry(for: job.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Application checklist", systemImage: "checklist").font(.sTitle2.bold())
            Text(job.title + " · " + job.company).font(.sCaption).foregroundStyle(.secondary).lineLimit(2)
            HStack {
                ProgressView(value: Double(item.completed.count), total: Double(BrowserApplicationStep.allCases.count))
                    .tint(.teal)
                Text("\(item.completed.count)/\(BrowserApplicationStep.allCases.count)")
                    .font(.sHeadline.monospacedDigit())
            }
            ForEach(BrowserApplicationStep.allCases) { step in
                Toggle(step.title, isOn: Binding(
                    get: { item.completed.contains(step) },
                    set: { checked in
                        feedback = store.setStep(step, checked: checked, id: job.id) ? "" : "Could not save checklist."
                    }))
                    .toggleStyle(.checkbox)
            }
            Divider()
            Text("Your notes").font(.sHeadline)
            TextEditor(text: $notes).font(.sCallout).frame(height: 88)
                .accessibilityLabel("Application notes")
            Text("Use for reminders only. Do not include passwords, identity numbers or sensitive form answers.")
                .font(.sCaption).foregroundStyle(.secondary)
            HStack {
                Button("Reset…", role: .destructive) { confirmReset = true }
                Spacer()
                Text("\(min(notes.count, 2000))/2000").font(.sCaption2).foregroundStyle(.secondary)
                Button("Save notes") {
                    feedback = store.saveNotes(notes, id: job.id) ? "Notes saved." : "Could not save notes."
                }.buttonStyle(.borderedProminent)
                    .disabled(notes.count > 2000 || notes == item.notes)
            }
            if !feedback.isEmpty { Text(feedback).font(.sCaption).foregroundStyle(.secondary) }
            Text(store.memoryOnly ? "Private session: checklist and notes disappear when this window closes." : "Saved locally for this job. Checklist completion does not mark the job applied or submit anything.")
                .font(.sCaption).foregroundStyle(.secondary)
        }.padding(16).frame(width: 390)
            .onAppear { notes = item.notes }
            .confirmationDialog("Reset this checklist and notes?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) {
                    if store.reset(job.id) { notes = ""; feedback = "Checklist cleared." }
                    else { feedback = "Could not reset checklist." }
                }
            } message: { Text("This does not change your saved job or application records.") }
    }
}
