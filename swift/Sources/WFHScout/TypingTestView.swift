import SwiftUI
import ScoutCore

/// A one-minute typing test. The result becomes your typing speed, which WFHbook compares with what
/// each job asks for ("Typing 45+ WPM").
struct TypingTestView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var passage = typingPassages.randomElement() ?? ""
    @State private var typed = ""
    @State private var started: Date?
    @State private var now = Date()
    @State private var result: TypingResult?
    @FocusState private var focused: Bool
    private let length: Double = 60
    private let tick = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var elapsed: Double { started.map { min(now.timeIntervalSince($0), length) } ?? 0 }
    private var live: TypingResult { typingScore(target: passage, typed: typed, seconds: max(elapsed, 1)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Typing test", systemImage: "keyboard").font(.sTitle2.bold())
                Spacer()
                if model.settings.myWPM > 0 {
                    Text("Your speed: \(model.settings.myWPM) WPM").foregroundStyle(.secondary)
                }
            }
            Text("Type the passage below as fast and as accurately as you can. The timer starts with your first key and stops after one minute or when you finish the passage.")
                .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            passageView
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

            if let r = result {
                resultView(r)
            } else {
                TextEditor(text: $typed)
                    .font(.system(size: 16 * TextScale.factor))
                    .frame(height: 110)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.4)))
                    .focused($focused)
                    .disableAutocorrection(true)
                    .onChange(of: typed) { _, v in
                        if started == nil, !v.isEmpty { started = Date(); now = Date() }
                        if v.count >= passage.count { finish() }
                    }
                HStack(spacing: 18) {
                    stat("Time left", "\(Int((length - elapsed).rounded(.up)))s")
                    stat("Speed", started == nil ? "–" : "\(live.wpm) WPM")
                    stat("Accuracy", started == nil ? "–" : "\(live.accuracy)%")
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(24)
        .frame(width: 620)
        .onAppear { focused = true }
        .onReceive(tick) { t in
            guard started != nil, result == nil else { return }
            now = t
            if elapsed >= length { finish() }
        }
    }

    /// The passage, with what you've typed so far colored: green when right, red when wrong.
    private var passageView: some View {
        let t = Array(passage), y = Array(typed)
        var out = AttributedString()
        for (i, ch) in t.enumerated() {
            var a = AttributedString(String(ch))
            if i < y.count {
                a.foregroundColor = y[i] == ch ? .green : .red
                if y[i] != ch { a.backgroundColor = .red.opacity(0.15) }
            } else if i == y.count {
                a.underlineStyle = .single
            }
            out += a
        }
        return Text(out).font(.system(size: 16 * TextScale.factor)).lineSpacing(4).textSelection(.disabled)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.sCaption).foregroundStyle(.secondary)
            Text(value).font(.sTitle3.monospacedDigit().bold())
        }
    }

    private func finish() {
        guard result == nil else { return }
        result = typingScore(target: passage, typed: typed, seconds: max(elapsed, 1))
    }

    private func resultView(_ r: TypingResult) -> some View {
        let jobs = model.typingJobsCount(upTo: r.wpm)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(r.wpm)").font(.system(size: 48 * TextScale.factor, weight: .bold, design: .rounded))
                Text("words per minute").font(.sTitle3)
                Text("· \(r.accuracy)% accurate").font(.sTitle3).foregroundStyle(.secondary)
            }
            if r.accuracy < 90 {
                Label("Employers usually count only correct words, so slowing down a little to make fewer mistakes often gives a better score.", systemImage: "lightbulb")
                    .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if jobs.total > 0 {
                Text("Of \(jobs.total) job\(jobs.total == 1 ? "" : "s") in your list that ask for a typing speed, you're fast enough for \(jobs.fits).")
                    .font(.sCallout)
            }
            HStack {
                Button("Try again") {
                    passage = typingPassages.filter { $0 != passage }.randomElement() ?? passage
                    typed = ""; started = nil; result = nil; focused = true
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save \(r.wpm) WPM as my speed") {
                    model.setTypingSpeed(r.wpm)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(r.wpm == 0)
            }
        }
    }
}
