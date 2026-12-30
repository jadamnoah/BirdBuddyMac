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

/// Full-size photo / video viewer, presented as a sheet.
struct MediaViewer: View {
    var media: MediaItem
    var title: String
    @Environment(\.dismiss) private var dismiss
    private let player: AVPlayer?

    init(media: MediaItem, title: String) {
        self.media = media
        self.title = title
        self.player = (media.isVideo ? media.content : nil).map { AVPlayer(url: $0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.headline)
                if let date = media.createdDate {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
            Divider()
            Group {
                if media.isVideo {
                    if let player {
                        VideoPlayer(player: player)
                    } else {
                        ProgressView()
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
        .onAppear { player?.play() }
        .onDisappear { player?.pause() }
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
