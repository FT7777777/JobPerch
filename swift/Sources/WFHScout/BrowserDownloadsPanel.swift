import SwiftUI
import AppKit

struct BrowserCompletedDownload: Identifiable {
    let id = UUID()
    let file: URL
    let completedAt = Date()
    var sizeLabel: String? {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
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
            if let status = session.downloadStatus {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        if session.downloading { ProgressView().controlSize(.small) }
                        Text(status).font(.sCallout)
                        Spacer()
                        if session.downloading {
                            Button("Cancel") { session.cancelDownload() }
                        } else if session.canRetryDownload {
                            Button("Retry") { session.retryDownload() }
                        }
                    }
                    if let host = session.downloadSourceHost {
                        Text("From " + host).font(.sCaption).foregroundStyle(.secondary)
                    }
                    if let bytes = session.downloadExpectedBytes, session.downloading {
                        Text("Expected size: " + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                            .font(.sCaption).foregroundStyle(.secondary)
                    }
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
                                    Text(item.completedAt.formatted(date: .omitted, time: .shortened) + (item.sizeLabel.map { " · " + $0 } ?? ""))
                                        .font(.sCaption).foregroundStyle(.secondary)
                                    if !FileManager.default.fileExists(atPath: item.file.path) {
                                        Text("File moved or removed").font(.sCaption).foregroundStyle(.secondary)
                                    }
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
