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

/// 我的页上的实验入口（设置页不放，避免设置页新增内容引发崩溃）
struct MetalLyricExperimentCard: View {
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var player: PlayerManager
    @AppStorage("beans.lyrics.metalEngine") private var enabled = false
    @State private var showPreview = false

    var body: some View {
        VStack(spacing: 12) {
            Toggle(isOn: $enabled) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Metal 歌词引擎（实验）")
                        .font(BeansFont.appFont(14, .medium))
                        .foregroundStyle(Color.beansLabel)
                    Text("120Hz 逐字渲染，移植自 GlowMusic；先播放一首歌再预览")
                        .font(BeansFont.appFont(11))
                        .foregroundStyle(Color.beansComment)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Color.beansAmber)

            Button {
                BeansHaptics.tap()
                showPreview = true
            } label: {
                HStack {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                    Text("打开 Metal 歌词预览")
                        .font(BeansFont.appFont(14, .medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.beansComment.opacity(0.6))
                }
                .foregroundStyle(Color.beansLabel)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background { BeansSurface(shape: Capsule()) }
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.98))
        }
        .padding(14)
        .background {
            BeansGlass(shape: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .sheet(isPresented: $showPreview) {
            MetalLyricPreviewSheet()
                .environmentObject(player)
                .environmentObject(theme)
        }
    }
}
