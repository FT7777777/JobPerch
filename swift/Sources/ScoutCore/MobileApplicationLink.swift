#if os(iOS)
import SwiftUI
import SafariServices
import WebKit

private struct ApplicationSafari: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.barCollapsingEnabled = false
        let browser = SFSafariViewController(url: url, configuration: config)
        browser.dismissButtonStyle = .done
        return browser
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

public struct MobileApplicationLink: View {
    let url: URL
    let title: String
    let onOpen: (() -> Void)?
    @AppStorage("jobperch.embeddedBrowser") private var embedded = true
    @AppStorage("jobperch.webControls") private var webControls = false
    @AppStorage("jobperch.keepLaunchHistory") private var remember = false
    @AppStorage("jobperch.browserBookmarks") private var bookmarks = Data()
    @AppStorage("jobperch.launchHistory") private var history = Data()
    @State private var showing = false
    @State private var privateSession = false
    @Environment(\.openURL) private var openURL

    public init(_ title: String, url: URL, onOpen: (() -> Void)? = nil) {
        self.onOpen = onOpen
        self.title = title
        self.url = url
    }

    public var body: some View {
        if applicationBrowserURLAllowed(url) {
            Button {
                onOpen?()
                if embedded {
                    if remember {
                        let entries = (try? JSONDecoder().decode([BrowserHistoryEntry].self, from: history)) ?? []
                        let updated = updatedBrowserHistory(entries, visit: url, limit: 75)
                        if let data = try? JSONEncoder().encode(updated) { history = data }
                    }
                    showing = true
                } else { openURL(url) }
            } label: {
                Label(title, systemImage: embedded ? "safari" : "arrow.up.right.square")
            }
            .contextMenu {
                Button("Open in private session", systemImage: "eye.slash") {
                    onOpen?()
                    privateSession = true
                }
                if let address = browserHistoryAddress(url) {
                    let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                    if saved.contains(where: { $0.url == address }) {
                        Button("Remove bookmark", role: .destructive) {
                            if let data = try? JSONEncoder().encode(saved.filter { $0.url != address }) { bookmarks = data }
                        }
                    } else {
                        Button("Bookmark without parameters") {
                            if let next = updatedBrowserBookmarks(saved, url: url, name: title),
                               let data = try? JSONEncoder().encode(next) { bookmarks = data }
                        }
                    }
                }
                Button("Open externally") { onOpen?(); openURL(url) }
            }
            .fullScreenCover(isPresented: $showing) {
                if webControls { MobileWebBrowser(url: url, temporary: false) }
                else { ApplicationSafari(url: url).ignoresSafeArea() }
            }
            .fullScreenCover(isPresented: $privateSession) { MobileWebBrowser(url: url, temporary: true) }
        }
    }
}

public struct MobileBrowserPreferences: View {
    @AppStorage("jobperch.embeddedBrowser") private var embedded = true
    @AppStorage("jobperch.webControls") private var webControls = false
    @AppStorage("jobperch.keepLaunchHistory") private var remember = false
    @AppStorage("jobperch.keepPageHistory") private var rememberPages = false
    @AppStorage("jobperch.browserBookmarks") private var bookmarks = Data()
    @AppStorage("jobperch.launchHistory") private var history = Data()
    @State private var query = ""
    @State private var address = ""
    @AppStorage("jobperch.blockWebTrackers") private var blockTrackers = true
    @State private var period: BrowserHistoryPeriod = .all
    @State private var confirmClear = false
    @State private var clearWeb = false
    @State private var clearingWeb = false
    @State private var clearedWeb = false
    @State private var renameID: String?
    @State private var name = ""

    public init() {}
    public var body: some View {
        let entries = (try? JSONDecoder().decode([BrowserHistoryEntry].self, from: history)) ?? []
        List {
            Section {
                Toggle("Open applications in JobPerch", isOn: $embedded)
                if embedded {
                    Toggle("Use JobPerch browser controls", isOn: $webControls)
                    Text("Adds page zoom, Find, bookmarks and site change notices. Uses a separate sign-in session from Safari. Long-press an application link for a temporary session without launch history.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Block selected third-party trackers in JobPerch web views", isOn: $blockTrackers)
                Button(clearingWeb ? "Clearing…" : "Clear JobPerch website data", role: .destructive) { clearWeb = true }
                    .disabled(clearingWeb)
                    .confirmationDialog("Sign out of sites and clear cookies and cache in JobPerch web views? Safari and bookmarks are unchanged.", isPresented: $clearWeb, titleVisibility: .visible) {
                        Button("Clear website data", role: .destructive) {
                            clearingWeb = true
                            clearedWeb = false
                            WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
                                clearingWeb = false
                                clearedWeb = true
                            }
                        }
                    }
                if clearedWeb { Text("Website data cleared.").font(.caption) }
                Toggle("Remember opened links", isOn: $remember)
                    .onChange(of: remember) { _, enabled in if !enabled { history = Data(); rememberPages = false } }
                Toggle("Remember visited pages", isOn: $rememberPages).disabled(!remember || !webControls)
            } footer: {
                Text("Saves up to 75 launch links locally, and visited pages when enabled for JobPerch browser controls. Private sessions are excluded. Query parameters and fragments are removed; shortened links may not reopen. Turning link history off clears the list.")
            }
            Section("Open a site") {
                TextField("Address or bookmark", text: $address)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                let options = browserAddressSuggestions(query: address, bookmarks: saved, history: remember ? entries : [], limit: 4)
                if !address.isEmpty {
                    ForEach(options) { option in
                        Button { address = option.url } label: {
                            VStack(alignment: .leading) {
                                Label(option.title, systemImage: option.isBookmark ? "bookmark" : "clock")
                                Text(option.url).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }.buttonStyle(.borderless)
                    }
                }
                if let url = parsedApplicationBrowserAddress(address) {
                    MobileApplicationLink("Open " + (url.host ?? "site"), url: url)
                } else if !address.isEmpty && options.isEmpty {
                    Text("Enter a supported HTTPS address.").font(.caption)
                }
            }
            bookmarksSection
            if remember { historySection(entries) }
        }
        .searchable(text: $query, prompt: "Search bookmarks and history")
        .navigationTitle("Application browser")
        .alert("Rename bookmark", isPresented: Binding(get: { renameID != nil }, set: { if !$0 { renameID = nil } }), presenting: renameID) { id in
            TextField("Bookmark name", text: $name)
            Button("Save") {
                let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                if let next = editedBrowserBookmark(saved, id: id, name: name),
                   let data = try? JSONEncoder().encode(next) { bookmarks = data }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var bookmarksSection: some View {
            Section("Bookmarks") {
                let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                if saved.isEmpty { Text("Touch and hold a supported application link to bookmark it.").foregroundStyle(.secondary) }
                ForEach(matchingBrowserBookmarks(saved, query: query)) { item in
                    if let url = URL(string: item.url) {
                        MobileApplicationLink((item.isPinned ? "Pinned · " : "") + item.name, url: url)
                            .swipeActions(edge: .leading) {
                                Button("Rename") { name = item.name; renameID = item.id }.tint(.indigo)
                            }
                            .swipeActions {
                                Button(item.isPinned ? "Unpin" : "Pin") {
                                    if let next = editedBrowserBookmark(saved, id: item.id, pinned: !item.isPinned),
                                       let data = try? JSONEncoder().encode(next) { bookmarks = data }
                                }.tint(.teal)
                                Button("Delete", role: .destructive) {
                                    if let data = try? JSONEncoder().encode(saved.filter { $0.id != item.id }) { bookmarks = data }
                                }
                            }
                    }
                }
            }
    }

    @ViewBuilder private func historySection(_ entries: [BrowserHistoryEntry]) -> some View {
        let groups = groupedBrowserHistory(entries, query: query, period: period)
        Section("Recently opened") {
            Picker("Period", selection: $period) {
                ForEach(BrowserHistoryPeriod.allCases) { Text($0.title).tag($0) }
            }
            if groups.isEmpty { Text("No matching visits").foregroundStyle(.secondary) }
        }
        ForEach(groups) { group in
            Section(group.day.formatted(date: .abbreviated, time: .omitted)) {
                ForEach(group.entries) { entry in
                    if let url = URL(string: entry.url) {
                        MobileApplicationLink(entry.url, url: url)
                            .swipeActions {
                                Button("Delete", role: .destructive) {
                                    if let data = try? JSONEncoder().encode(entries.filter { $0.id != entry.id }) { history = data }
                                }
                            }
                    }
                }
            }
        }
        Button("Clear all link history", role: .destructive) { confirmClear = true }
            .disabled(entries.isEmpty)
            .confirmationDialog("Clear all visits, including hidden dates?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear all", role: .destructive) { history = Data() }
            }
    }
}
#endif
