import SwiftUI

/// ❄️ Melodic 主题专属播放页（复刻 Melodic v1.2.3 海报式全屏播放）：
/// 满屏封面模糊底 + 居中歌词 + 极简进度条 + 圆形磨砂播控。
struct MelodicPlayerView: View {
    @Binding var isPresented: Bool

    @EnvironmentObject private var player: PlayerManager
    @EnvironmentObject private var clock: PlaybackClock
    @EnvironmentObject private var favorites: FavoritesStore
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var auth: AuthStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var lyrics: [LyricLine] = []
    @State private var isLoadingLyrics = false
    @State private var lyricOffset = 0.0
    @State private var dragProgress: Double? = nil
    @State private var loadedSongKey = ""

    private var song: Song? { player.currentSong }
    private var duration: Double { max(clock.duration, 0.1) }
    private var progress: Double { dragProgress ?? min(max(clock.progress, 0), duration) }
    private var effectiveProgress: Double {
        LyricTiming.effectiveProgress(progress, userOffset: lyricOffset)
    }

    private var currentLineIndex: Int? {
        guard !lyrics.isEmpty else { return nil }
        var low = 0, high = lyrics.count - 1, answer: Int?
        while low <= high {
            let mid = (low + high) / 2
            if lyrics[mid].time <= effectiveProgress {
                answer = mid; low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return answer
    }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                coverArea
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 300)
                    .padding(.top, 8)

                titleArea
                    .padding(.top, 18)
                    .padding(.horizontal, 28)

                lyricsArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 6)

                progressArea
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)

                controls
                    .padding(.horizontal, 26)
                    .padding(.bottom, 22)
            }
        }
        .preferredColorScheme(colorScheme)
        .task(id: song?.identityKey) { await loadLyrics() }
    }

    // MARK: - 背景

    private var background: some View {
        GeometryReader { proxy in
            ZStack {
                Color(red: 0.96, green: 0.96, blue: 0.97)
                if let url = song?.coverURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .saturation(1.35)
                                .blur(radius: 46, opaque: true)
                                .scaleEffect(1.25)
                        } else {
                            Color.clear
                        }
                    }
                }
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [.black.opacity(0.25), .black.opacity(0.62), .black.opacity(0.86)]
                        : [.white.opacity(0.18), .white.opacity(0.55), .white.opacity(0.86)],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .ignoresSafeArea()
        }
    }

    // MARK: - 顶部

    private var topBar: some View {
        HStack {
            Button {
                BeansHaptics.tap()
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(labelPrimary)
                    .frame(width: 40, height: 40)
                    .background { Circle().fill(.ultraThinMaterial) }
                    .contentShape(Circle())
            }
            .accessibilityLabel("收起播放页")

            Spacer()

            Text("正在播放")
                .font(BeansFont.appFont(14, .medium))
                .foregroundStyle(labelSecondary)

            Spacer()

            Button {
                if let song { Task { _ = await favorites.toggle(song) } }
            } label: {
                Image(systemName: favorites.isLiked(song) ? "heart.fill" : "heart")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(labelPrimary)
                    .frame(width: 40, height: 40)
                    .background { Circle().fill(.ultraThinMaterial) }
                    .contentShape(Circle())
            }
            .accessibilityLabel("喜欢")
        }
    }

    // MARK: - 封面

    private var coverArea: some View {
        Group {
            if let url = song?.coverURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        RoundedRectangle(cornerRadius: 0).fill(labelPrimary.opacity(0.08))
                    }
                }
                .frame(maxWidth: .infinity)
                .clipped()
            } else {
                Color.clear
            }
        }
        .overlay(alignment: .bottom) {
            // 封面底边柔和过渡到下方模糊底
            LinearGradient(
                colors: [.clear, colorScheme == .dark ? .black.opacity(0.55) : .white.opacity(0.8)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 70)
            .allowsHitTesting(false)
        }
    }

    // MARK: - 标题

    private var titleArea: some View {
        VStack(spacing: 6) {
            Text(song?.name ?? "未在播放")
                .font(BeansFont.appFont(26, .bold))
                .foregroundStyle(labelPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(song?.artists ?? "—")
                .font(BeansFont.appFont(14, .medium))
                .foregroundStyle(labelSecondary)
                .lineLimit(1)
        }
        .multilineTextAlignment(.center)
    }

    // MARK: - 歌词

    private var lyricsArea: some View {
        Group {
            if isLoadingLyrics && lyrics.isEmpty {
                ProgressView().tint(labelSecondary)
            } else if lyrics.isEmpty {
                Text("纯音乐，请欣赏")
                    .font(BeansFont.appFont(15, .medium))
                    .foregroundStyle(labelSecondary)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 18) {
                            Color.clear.frame(height: 60).id("melodic-lyric-top")
                            ForEach(Array(lyrics.enumerated()), id: \.element.id) { index, line in
                                lyricLineView(line, index: index)
                                    .id(line.id)
                            }
                            Color.clear.frame(height: 60).id("melodic-lyric-bottom")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .onChange(of: currentLineIndex) { index in
                        guard let index, lyrics.indices.contains(index) else { return }
                        withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) {
                            proxy.scrollTo(lyrics[index].id, anchor: .center)
                        }
                    }
                    .onAppear {
                        if let index = currentLineIndex, lyrics.indices.contains(index) {
                            proxy.scrollTo(lyrics[index].id, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private func lyricLineView(_ line: LyricLine, index: Int) -> some View {
        let isCurrent = index == currentLineIndex
        let isNear = currentLineIndex.map { abs($0 - index) <= 1 } ?? false
        return VStack(spacing: 4) {
            Text(line.text)
                .font(BeansFont.appFont(isCurrent ? 21 : 17, isCurrent ? .bold : .medium))
                .foregroundStyle(
                    isCurrent ? labelPrimary
                    : (isNear ? labelPrimary.opacity(0.72) : labelPrimary.opacity(0.38))
                )
                .multilineTextAlignment(.center)
                .scaleEffect(isCurrent ? 1.0 : 0.96)
                .animation(.easeInOut(duration: 0.25), value: isCurrent)
            if let translation = line.translation, !translation.isEmpty {
                Text(translation)
                    .font(BeansFont.appFont(isCurrent ? 14 : 12, .regular))
                    .foregroundStyle(labelSecondary.opacity(isCurrent ? 0.9 : 0.55))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            BeansHaptics.tap()
            let target = LyricTiming.seekTime(for: line, userOffset: lyricOffset)
            player.seek(to: target)
        }
    }

    // MARK: - 进度

    private var progressArea: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let width = max(proxy.size.width, 1)
                let fraction = CGFloat(min(max(progress / duration, 0), 1))
                ZStack(alignment: .leading) {
                    Capsule().fill(labelPrimary.opacity(0.18)).frame(height: 4)
                    Capsule().fill(labelPrimary).frame(width: max(width * fraction, 4), height: 4)
                    Circle()
                        .fill(labelPrimary)
                        .frame(width: 12, height: 12)
                        .offset(x: min(max(width * fraction - 6, -6), width - 6))
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let frac = Double(min(max(value.location.x / width, 0), 1))
                            dragProgress = frac * duration
                        }
                        .onEnded { value in
                            let frac = Double(min(max(value.location.x / width, 0), 1))
                            let target = frac * duration
                            dragProgress = nil
                            player.seek(to: target)
                        }
                )
            }
            .frame(height: 24)

            HStack {
                Text(Self.timeText(progress))
                Spacer()
                Text(Self.timeText(duration))
            }
            .font(.custom("GeistMono-Regular", size: 11))
            .foregroundStyle(labelSecondary)
        }
    }

    // MARK: - 播控

    private var controls: some View {
        HStack(spacing: 22) {
            controlButton(icon: playModeIcon, size: 42) {
                let modes: [PlayMode] = [.sequential, .repeatAll, .repeatOne, .shuffle]
                if let index = modes.firstIndex(of: player.playMode) {
                    player.playMode = modes[(index + 1) % modes.count]
                }
            }

            controlButton(icon: "backward.end.fill", size: 52) {
                player.previous()
            }

            Button {
                BeansHaptics.tap()
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(labelPrimary)
                    .frame(width: 68, height: 68)
                    .background {
                        Circle()
                            .fill(.ultraThinMaterial)
                            .overlay {
                                Circle().fill(
                                    LinearGradient(
                                        colors: [.white.opacity(0.55), .white.opacity(0.08)],
                                        startPoint: .top, endPoint: .bottom
                                    )
                                )
                            }
                    }
                    .overlay {
                        Circle().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.85), .white.opacity(0.25)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                    }
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.14), radius: 14, y: 6)
            }
            .buttonStyle(GlassPressButtonStyle(scale: 0.93))
            .accessibilityLabel(player.isPlaying ? "暂停" : "播放")

            controlButton(icon: "forward.end.fill", size: 52) {
                player.next()
            }

            controlButton(icon: "quote.bubble", size: 42) {
                // 占位：歌词偏移快捷入口（长按重置）
                lyricOffset = 0
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var playModeIcon: String {
        switch player.playMode {
        case .sequential: return "repeat"
        case .repeatAll: return "repeat"
        case .repeatOne: return "repeat.1"
        case .shuffle: return "shuffle"
        }
    }

    private func controlButton(icon: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button {
            BeansHaptics.tap()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: size >= 60 ? 22 : (size >= 50 ? 17 : 14), weight: .semibold))
                .foregroundStyle(labelPrimary)
                .frame(width: size, height: size)
                .background {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay {
                            Circle().fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.45), .white.opacity(0.06)],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                        }
                }
                .overlay {
                    Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.7)
                }
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.4 : 0.12), radius: 10, y: 4)
        }
        .buttonStyle(GlassPressButtonStyle(scale: 0.93))
    }

    // MARK: - 颜色与工具

    private var labelPrimary: Color {
        colorScheme == .dark ? Color.white : Color(white: 0.07)
    }
    private var labelSecondary: Color {
        labelPrimary.opacity(0.62)
    }

    private static func timeText(_ seconds: Double) -> String {
        let total = max(Int(seconds.rounded()), 0)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: - 歌词加载

    private func loadLyrics() async {
        guard let song else { lyrics = []; return }
        let key = song.identityKey
        guard loadedSongKey != key else { return }
        loadedSongKey = key
        lyrics = []
        isLoadingLyrics = true
        defer { if loadedSongKey == key { isLoadingLyrics = false } }

        // 先看缓存（与播放页同一套 key）
        let cacheKey: String
        switch song.source {
        case .kugou: cacheKey = "kugou:\(song.kugouHash ?? song.identityKey)"
        case .qq: cacheKey = "qq:\(song.qqMid ?? song.identityKey)"
        case .kuwo, .migu: cacheKey = "\(song.source.rawValue):\(song.id)"
        case .qishui: cacheKey = "qishui:\(song.qishuiID ?? song.identityKey)"
        case .bilibili: cacheKey = "bilibili:\(song.bilibiliID ?? song.identityKey)"
        case .webdav: cacheKey = "webdav:\(song.identityKey)"
        case .netease: cacheKey = "netease:\(song.id)"
        }
        if let cached = LyricsCache.shared.value(for: cacheKey) {
            let parsed = LyricParser.parse(
                cached.lyric,
                translationRaw: cached.translation,
                wordRaw: cached.wordTiming,
                wordFormat: cached.wordFormat
            )
            if !parsed.isEmpty {
                lyrics = parsed
                return
            }
        }

        var raw: String?
        if song.source == .netease {
            raw = try? await NetEaseAPI.shared.lyric(id: song.id)
        } else if song.source == .qq, let mid = song.qqMid {
            raw = try? await QQMusicAPI.shared.lyric(songmid: mid)
        } else if song.source == .kugou, let hash = song.kugouHash {
            raw = await KugouMusicAPI.shared.lyric(hash: hash, duration: song.duration)
        }
        guard !Task.isCancelled, loadedSongKey == key, let raw, !raw.isEmpty else { return }
        let parsed = LyricParser.parse(raw)
        lyrics = parsed
        LyricsCache.shared.save(lyric: raw, translation: nil, for: cacheKey)
    }
}
