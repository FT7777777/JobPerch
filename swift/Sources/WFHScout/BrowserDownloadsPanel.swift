import SwiftUI
import AppKit

struct BrowserCompletedDownload: Identifiable {
    let id = UUID()
    let file: URL
    let completedAt = Date()
}

/// Session-local file references only; never opens or deletes downloaded files.
struct BrowserDownloadsPanel: View {
    @ObservedObject var session: ApplicationWebSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Downloads", systemImage: "arrow.down.circle")
                    .font(.sTitle2.bold())
                Spacer()
                Button("Clear list") { session.clearRecentDownloads() }
                    .disabled(session.recentDownloads.isEmpty)
            }
            if session.downloading {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(session.downloadStatus ?? "Downloading…").font(.sCallout)
                    Spacer()
                    Button("Cancel") { session.cancelDownload() }
                }
            }
            if session.recentDownloads.isEmpty {
                Text("Completed downloads from this window appear here.")
                    .foregroundStyle(.secondary).font(.sCallout)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(session.recentDownloads) { item in
                            HStack(spacing: 8) {
                                Image(systemName: "doc").foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.file.lastPathComponent)
                                        .font(.sCallout.weight(.medium)).lineLimit(2)
                                    Text(item.completedAt.formatted(date: .omitted, time: .shortened))
                                        .font(.sCaption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.file])
                                } label: {
                                    Image(systemName: "folder")
                                }.help("Show in Finder")
                                    .disabled(!FileManager.default.fileExists(atPath: item.file.path))
                            }
                        }
                    }
                }
            }
            Text("This list is kept only while this browser window is open. Clearing it does not delete files. Downloaded files remain on your Mac.")
                .font(.sCaption).foregroundStyle(.secondary)
        }.padding(16).frame(width: 360, height: 320)
    }
}
