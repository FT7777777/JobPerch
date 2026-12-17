#if os(iOS)
import SwiftUI
import SafariServices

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
    @AppStorage("jobperch.embeddedBrowser") private var embedded = true
    @AppStorage("jobperch.keepLaunchHistory") private var remember = false
    @AppStorage("jobperch.browserBookmarks") private var bookmarks = Data()
    @AppStorage("jobperch.launchHistory") private var history = Data()
    @State private var showing = false
    @Environment(\.openURL) private var openURL

    public init(_ title: String, url: URL) {
        self.title = title
        self.url = url
    }

    public var body: some View {
        if applicationBrowserURLAllowed(url) {
            Button {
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
                Button("Open externally") { openURL(url) }
            }
            .fullScreenCover(isPresented: $showing) { ApplicationSafari(url: url).ignoresSafeArea() }
        }
    }
}

public struct MobileBrowserPreferences: View {
    @AppStorage("jobperch.embeddedBrowser") private var embedded = true
    @AppStorage("jobperch.keepLaunchHistory") private var remember = false
    @AppStorage("jobperch.browserBookmarks") private var bookmarks = Data()
    @AppStorage("jobperch.launchHistory") private var history = Data()
    @State private var query = ""
    public init() {}
    public var body: some View {
        let entries = (try? JSONDecoder().decode([BrowserHistoryEntry].self, from: history)) ?? []
        List {
            Section {
                Toggle("Open applications in JobPerch", isOn: $embedded)
                Toggle("Remember opened links", isOn: $remember)
                    .onChange(of: remember) { _, enabled in if !enabled { history = Data() } }
            } footer: {
                Text("Saves up to 75 in-app launch links locally without query parameters or fragments. Shortened links may not reopen. Turning history off clears this list.")
            }
            Section("Bookmarks") {
                let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                if saved.isEmpty { Text("Touch and hold a supported application link to bookmark it.").foregroundStyle(.secondary) }
                ForEach(matchingBrowserBookmarks(saved, query: query)) { item in
                    if let url = URL(string: item.url) {
                        MobileApplicationLink(item.name, url: url)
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
            if remember {
                Section("Recently opened") {
                    ForEach(matchingBrowserHistory(entries, query: query)) { entry in
                        if let url = URL(string: entry.url) {
                            MobileApplicationLink(entry.url, url: url)
                        }
                    }
                    Button("Clear link history", role: .destructive) { history = Data() }.disabled(entries.isEmpty)
                }
            }
        }
        .searchable(text: $query, prompt: "Find an opened link")
        .navigationTitle("Application browser")
    }
}
#endif
