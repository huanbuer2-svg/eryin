import SwiftUI

/// 阶段 2 验收页：用 Metal 引擎渲染当前歌曲歌词（实验性）
struct MetalLyricPreviewSheet: View {
    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss

    @State private var lines: [LyricLine] = []
    @State private var loadedKey = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if lines.isEmpty {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("歌词加载中…（若一直空白，请先在播放页看过这首歌的歌词）")
                        .font(BeansFont.appFont(12))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !player.isPlaying)) { _ in
                    GlowMetalLyricsView(
                        lines: lines,
                        position: { player.currentPlaybackTime() },
                        duration: max(player.duration, 1),
                        isPlaying: player.isPlaying,
                        songKey: loadedKey
                    )
                }
                .ignoresSafeArea()
            }

            VStack {
                HStack {
                    Text(player.currentSong?.name ?? "Metal 歌词预览")
                        .font(BeansFont.appFont(14, .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                Spacer()
            }
        }
        .task { await loadLyrics() }
    }

    private func loadLyrics() async {
        guard let song = player.currentSong else { return }
        loadedKey = song.identityKey
        if let cached = Self.cachedLyrics(for: song) {
            lines = cached
            return
        }
    }

    static func cachedLyrics(for song: Song) -> [LyricLine]? {
        let key: String
        switch song.source {
        case .kugou: key = "kugou:\(song.kugouHash ?? song.identityKey)"
        case .qq: key = "qq:\(song.qqMid ?? song.identityKey)"
        case .kuwo, .migu: key = "\(song.source.rawValue):\(song.id)"
        case .qishui: key = "qishui:\(song.qishuiID ?? song.identityKey)"
        case .bilibili: key = "bilibili:\(song.bilibiliID ?? song.identityKey)"
        case .webdav: key = "webdav:" + song.identityKey
        case .netease: key = "netease:\(song.id)"
        }
        guard let cached = LyricsCache.shared.value(for: key) else { return nil }
        let parsed = LyricParser.parse(
            cached.lyric,
            translationRaw: cached.translation,
            wordRaw: cached.wordTiming,
            wordFormat: cached.wordFormat
        )
        return parsed.isEmpty ? nil : parsed
    }
}
