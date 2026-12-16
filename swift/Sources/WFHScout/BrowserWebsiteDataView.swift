import SwiftUI
import WebKit

/// Inspect only WebKit's stored website record names. No cookie values,
/// login credentials, form fields or website storage contents are exposed.
@MainActor
struct BrowserWebsiteDataView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var records: [WKWebsiteDataRecord] = []
    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var loading = true
    @State private var confirmRemoval = false

    private var displayed: [WKWebsiteDataRecord] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return records.filter { term.isEmpty || $0.displayName.localizedCaseInsensitiveContains(term) }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private func refresh() {
        loading = true
        WKWebsiteDataStore.default().fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { result in
            Task { @MainActor in
                records = result
                selected.formIntersection(Set(result.map(\.displayName)))
                loading = false
            }
        }
    }

    private func removeSelected() {
        let targets = records.filter { selected.contains($0.displayName) }
        guard !targets.isEmpty, model.beginBrowserDataRemoval() else { return }
        loading = true
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                for: targets) {
            Task { @MainActor in
                selected.removeAll()
                model.clearingBrowserData = false
                refresh()
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Website data", systemImage: "externaldrive")
                    .font(.sTitle2.bold())
                Spacer()
                Button("Done") { dismiss() }.disabled(model.clearingBrowserData)
            }
            Text("Manage saved website data for JobPerch’s embedded browser. Removing selected records can sign you out of those websites. Other browsers, bookmarks and application records are not changed.")
                .font(.sCaption).foregroundStyle(.secondary)
            TextField("Search website records", text: $query).textFieldStyle(.roundedBorder)
            if loading {
                Spacer()
                ProgressView("Reading website data…").frame(maxWidth: .infinity)
                Spacer()
            } else if displayed.isEmpty {
                Spacer()
                Text(records.isEmpty ? "No stored website data." : "No matching websites.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                List {
                    ForEach(Array(displayed.enumerated()), id: \.offset) { item in
                        let record = item.element
                        Toggle(isOn: Binding(
                            get: { selected.contains(record.displayName) },
                            set: { value in
                                if value { selected.insert(record.displayName) }
                                else { selected.remove(record.displayName) }
                            })) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(record.displayName).font(.sHeadline)
                                    Text("\(record.dataTypes.count) stored data types").font(.sCaption)
                                        .foregroundStyle(.secondary)
                                }
                            }.toggleStyle(.checkbox)
                    }
                }
            }
            HStack {
                Text("\(records.count) records · \(selected.count) selected")
                    .font(.sCaption).foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") { refresh() }.disabled(loading || model.clearingBrowserData)
                Button("Remove selected…", role: .destructive) { confirmRemoval = true }
                    .disabled(selected.isEmpty || loading || model.clearingBrowserData)
            }
        }
        .padding(20)
        .frame(width: 520, height: 440)
        .interactiveDismissDisabled(model.clearingBrowserData)
        .onAppear { refresh() }
        .confirmationDialog("Remove selected website data?", isPresented: $confirmRemoval) {
            Button("Close applications and remove data", role: .destructive) { removeSelected() }
        } message: {
            Text("All open embedded application windows will close to prevent sites recreating removed data. Unsaved forms may be lost. Only the selected website records will be removed.")
        }
    }
}
