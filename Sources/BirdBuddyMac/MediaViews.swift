import AppKit
import AVFoundation
import AVKit
import SwiftUI

struct MediaThumbnail: View {
    var media: MediaItem
    var size: CGFloat = 120
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack {
                AsyncImage(url: media.thumbnail) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    ZStack {
                        Color.secondary.opacity(0.15)
                        Image(systemName: "bird")
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: size, height: size)
                .clipped()
                if media.isVideo {
                    VStack {
                        Spacer()
                        Label("Video", systemImage: "play.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.65), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(.bottom, 6)
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .help(media.isVideo ? "Play video" : "View photo")
    }
}

/// AppKit video player. SwiftUI's VideoPlayer crashed opening Bird Buddy
/// clips, so playback goes through AVPlayerView instead.
struct VideoPlayerView: NSViewRepresentable {
    var url: URL

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        let player = AVPlayer(url: url)
        view.player = player
        player.play()
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {}

    static func dismantleNSView(_ nsView: AVPlayerView, coordinator: ()) {
        nsView.player?.pause()
        nsView.player = nil
    }
}

/// Full-size photo / video viewer, presented as a sheet.
struct MediaViewer: View {
    var media: MediaItem
    var title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.headline)
                if let date = media.createdDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let url = media.videoURL ?? media.content {
                    Button("Open Externally") { NSWorkspace.shared.open(url) }
                }
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
            Divider()
            Group {
                if media.isVideo {
                    if let url = media.videoURL {
                        VideoPlayerView(url: url)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "video.slash")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("This video has no playable URL yet — try Refresh.")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    AsyncImage(url: media.content) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        ProgressView()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.9))
        }
        .frame(minWidth: 720, minHeight: 560)
    }
}

struct MediaStrip: View {
    var medias: [MediaItem]
    var title: String
    @StateObject private var selected = ViewState<MediaItem?>(nil)

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(medias.sorted { $0.isVideo && !$1.isVideo }) { media in
                    MediaThumbnail(media: media) { selected.value = media }
                }
            }
            .padding(.vertical, 2)
        }
        .sheet(item: $selected.value) { media in
            MediaViewer(media: media, title: title)
        }
    }
}
