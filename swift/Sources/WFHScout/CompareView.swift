import SwiftUI
import ScoutCore

/// A small bar at the bottom of the window while jobs are picked for comparing.
struct CompareBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let n = model.compareList.count
        if n > 0 {
            HStack(spacing: 12) {
                Image(systemName: "rectangle.split.3x1.fill").foregroundStyle(.tint)
                Text(n == 1 ? "1 job picked: pick 1 or 2 more to compare" : "\(n) jobs picked").font(.sCallout.weight(.medium))
                Button("Compare") { model.showCompare = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(n < 2)
                Button { model.compareIDs = [] } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless).help("Clear")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().stroke(.secondary.opacity(0.25)))
            .shadow(radius: 8, y: 2)
            .padding(.bottom, 18).padding(.trailing, 18)
        }
    }
}

/// Up to three jobs side by side: pay, hours in your time, effort, benefits, requirements and deadlines.
struct CompareView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let jobs = model.compareList
        let rows = compareJobs(jobs, matches: jobs.map { model.match($0)?.percent }, myWPM: model.settings.myWPM, myKPH: model.settings.myKPH)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Compare jobs", systemImage: "rectangle.split.3x1").font(.sTitle2.bold())
                Spacer()
                Text("Green marks the better answer in each row").font(.sCaption).foregroundStyle(.secondary)
            }
            .padding(20)
            Divider()
            ScrollView {
                Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 0) {
                    // Job titles and actions.
                    GridRow {
                        Color.clear.frame(width: 150, height: 1)
                        ForEach(jobs) { j in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Image(systemName: categoryIcon(j.category)).foregroundStyle(.secondary)
                                    Text(j.company).font(.sCallout).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Text(j.title).font(.sHeadline).fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 8) {
                                    Button("Apply") { model.apply(j) }.buttonStyle(.borderedProminent)
                                    Button { model.toggleSaved(j) } label: { Image(systemName: model.isSaved(j) ? "bookmark.fill" : "bookmark") }
                                        .help("Save to apply later")
                                    Button { model.toggleCompare(j) } label: { Image(systemName: "xmark") }
                                        .buttonStyle(.borderless).help("Remove from this comparison")
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                        }
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        GridRow {
                            Label(r.label, systemImage: r.icon).font(.sCallout.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(width: 150, alignment: .leading)
                            ForEach(Array(r.values.enumerated()), id: \.offset) { k, v in
                                HStack(alignment: .top, spacing: 4) {
                                    if r.best.contains(k) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                    Text(v).font(.sBody).foregroundStyle(r.best.contains(k) ? Color.green : Color.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.vertical, 10)
                        if i < rows.count - 1 { Divider().gridCellUnsizedAxes(.horizontal) }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            Divider()
            HStack {
                Button("Clear comparison") { model.compareIDs = []; dismiss() }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(minWidth: 820, idealWidth: 960, minHeight: 600, idealHeight: 760)
        .onChange(of: model.compareList.count) { _, n in if n < 2 { dismiss() } }
    }
}
