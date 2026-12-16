import SwiftUI
import ScoutCore

/// A one-minute typing test. The result becomes your typing speed, which JobPerch compares with what
/// each job asks for ("Typing 45+ WPM").
enum KeyTestMode: String, CaseIterable, Identifiable { case typing = "Typing", tenKey = "10-key"; var id: String { rawValue } }

struct TypingTestView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var mode: KeyTestMode = .typing
    @State private var passage = typingPassages.randomElement() ?? ""
    @State private var typed = ""
    @State private var started: Date?
    @State private var now = Date()
    @State private var result: TypingResult?
    @FocusState private var focused: Bool
    private let length: Double = 60
    private let tick = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var elapsed: Double { started.map { min(now.timeIntervalSince($0), length) } ?? 0 }
    private var live: TypingResult { score(max(elapsed, 1)) }
    private func score(_ seconds: Double) -> TypingResult {
        mode == .typing ? typingScore(target: passage, typed: typed, seconds: seconds)
                        : tenKeyScore(target: passage, typed: typed, seconds: seconds)
    }
    private var unit: String { mode == .typing ? "WPM" : "KPH" }
    private func speedText(_ n: Int) -> String { mode == .typing ? "\(n) WPM" : "\(kphText(n)) KPH" }
    private func newPassage() -> String {
        mode == .typing ? (typingPassages.filter { $0 != passage }.randomElement() ?? passage) : tenKeyPassage()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(mode == .typing ? "Typing test" : "10-key test", systemImage: mode == .typing ? "keyboard" : "number.square").font(.sTitle2.bold())
                Spacer()
                Picker("", selection: $mode) { ForEach(KeyTestMode.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if mode == .typing ? model.settings.myWPM > 0 : model.settings.myKPH > 0 {
                Text("Your saved speed: " + (mode == .typing ? "\(model.settings.myWPM) WPM" : "\(kphText(model.settings.myKPH)) KPH")).foregroundStyle(.secondary)
            }
            Text(mode == .typing
                 ? "Type the passage below as fast and as accurately as you can. The timer starts with your first key and stops after one minute or when you finish the passage."
                 : "Key in each number using your number pad, and press Enter after each one. The timer starts with your first key and stops after one minute. Employers count keystrokes per hour (KPH), including Enter.")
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
                    stat("Speed", started == nil ? "–" : speedText(live.wpm))
                    stat("Accuracy", started == nil ? "–" : "\(live.accuracy)%")
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(24)
        .frame(width: 620)
        .onAppear { focused = true }
        .onChange(of: mode) { _, _ in
            passage = newPassage(); typed = ""; started = nil; result = nil; focused = true
        }
        .onReceive(tick) { t in
            guard started != nil, result == nil else { return }
            now = t
            if elapsed >= length { finish() }
        }
    }

    /// The passage, with what you've typed so far colored: green when right, red when wrong.
    /// The 10-key test shows only the lines around where you are.
    private var passageView: some View {
        let t = Array(passage), y = Array(typed)
        var lo = 0, hi = t.count
        if mode == .tenKey {
            // Line starts, then a window from the line before yours to five after it.
            var starts = [0]
            for (i, ch) in t.enumerated() where ch == "\n" { starts.append(i + 1) }
            let line = min(y.filter { $0 == "\n" }.count, starts.count - 1)
            let first = max(0, line - 1), last = min(starts.count - 1, line + 5)
            lo = starts[first]
            hi = last + 1 < starts.count ? starts[last + 1] - 1 : t.count
        }
        var out = AttributedString()
        for i in lo..<hi {
            let ch = t[i]
            var a = AttributedString(String(ch))
            if i < y.count {
                a.foregroundColor = y[i] == ch ? .green : .red
                if y[i] != ch { a.backgroundColor = .red.opacity(0.15) }
            } else if i == y.count {
                a.underlineStyle = .single
            }
            out += a
        }
        return Text(out).font(.system(size: 16 * TextScale.factor, design: mode == .tenKey ? .monospaced : .default)).lineSpacing(4).textSelection(.disabled)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.sCaption).foregroundStyle(.secondary)
            Text(value).font(.sTitle3.monospacedDigit().bold())
        }
    }

    private func finish() {
        guard result == nil else { return }
        result = score(max(elapsed, 1))
    }

    private func resultView(_ r: TypingResult) -> some View {
        let jobs = mode == .typing ? model.typingJobsCount(upTo: r.wpm) : model.tenKeyJobsCount(upTo: r.wpm)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(mode == .typing ? "\(r.wpm)" : kphText(r.wpm)).font(.system(size: 48 * TextScale.factor, weight: .bold, design: .rounded))
                Text(mode == .typing ? "words per minute" : "keystrokes per hour").font(.sTitle3)
                Text("· \(r.accuracy)% accurate").font(.sTitle3).foregroundStyle(.secondary)
            }
            if mode == .tenKey {
                Text("Many data entry jobs ask for 8,000–10,000 KPH.").font(.sCallout).foregroundStyle(.secondary)
            }
            if r.accuracy < 90 {
                Label("Employers usually count only correct words, so slowing down a little to make fewer mistakes often gives a better score.", systemImage: "lightbulb")
                    .font(.sCallout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if jobs.total > 0 {
                Text("Of \(jobs.total) job\(jobs.total == 1 ? "" : "s") in your list that ask for a \(mode == .typing ? "typing" : "10-key") speed, you're fast enough for \(jobs.fits).")
                    .font(.sCallout)
            }
            HStack {
                Button("Try again") {
                    passage = newPassage()
                    typed = ""; started = nil; result = nil; focused = true
                }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save \(speedText(r.wpm)) as my speed") {
                    if mode == .typing { model.setTypingSpeed(r.wpm) } else { model.setTenKeySpeed(r.wpm) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(r.wpm == 0)
            }
        }
    }
}
