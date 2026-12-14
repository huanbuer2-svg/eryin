import SwiftUI
import UIKit

/// 控制器持有者（MetalLyricStageController 不是 ObservableObject）
@MainActor
final class GlowStageHolder: ObservableObject {
    let controller = MetalLyricStageController()
}

/// 阶段 2：GlowMusic Metal 歌词舞台的 SwiftUI 容器（实验性，默认关闭）
struct GlowMetalLyricsView: View {
    let lines: [LyricLine]
    let position: () -> Double
    let duration: Double
    let isPlaying: Bool
    let songKey: String

    @StateObject private var holder = GlowStageHolder()
    @State private var loadedKey: String = ""

    private var controller: MetalLyricStageController { holder.controller }

    var body: some View {
        MetalLyricStageView(controller: controller)
            .onAppear {
                controller.onReady = {
                    // 渲染器首次就绪后再装载一次，避免首帧前 setLines 丢失
                    loadedKey = ""
                    loadIfNeeded()
                    syncClock()
                }
                controller.onError = { code in
                    BeansLogger.shared.log("Metal 歌词渲染错误：\(code)", level: .warn)
                }
                controller.applyRenderProfile(.balanced)
                controller.updateOptions(
                    showTranslation: true,
                    lyricOffsetSec: 0,
                    pausedVisual: false
                )
                loadIfNeeded()
                syncClock()
            }
            .onChange(of: songKey) { _ in
                loadedKey = ""
                loadIfNeeded()
                syncClock()
            }
            .onChange(of: isPlaying) { playing in
                // 暂停时冻结 GPU 绘制，避免静止画面持续重绘
                controller.updateOptions(pausedVisual: !playing)
                syncClock()
            }
            .onDisappear {
                controller.updateOptions(pausedVisual: true)
            }
    }

    private func loadIfNeeded() {
        guard !lines.isEmpty, loadedKey != songKey else { return }
        loadedKey = songKey
        controller.loadTrack(
            id: songKey,
            durationSec: max(duration, 1),
            coverDataUrl: nil,
            lyricFormat: .auto,
            lyricContent: Self.lrcText(from: lines),
            translationLrc: Self.translationText(from: lines),
            manualGlowTrackKey: nil,
            albumPalette: nil,
            chineseScriptMode: .original
        )
    }

    private func syncClock() {
        controller.syncClock(
            trackKey: loadedKey,
            positionSec: position(),
            durationSec: max(duration, 1),
            isPlaying: isPlaying,
            timelineSeq: Int(Date().timeIntervalSince1970 * 2)
        )
    }

    // MARK: - 用现有歌词模型重建文本

    /// 有逐字时间轴时输出 YRC（逐字渲染），否则输出标准 LRC
    static func lrcText(from lines: [LyricLine]) -> String {
        lines.map { line in
            if let words = line.words, !words.isEmpty {
                let startMS = Int((line.time * 1000).rounded())
                let endMS = Int(((words.last.map { $0.start + $0.duration } ?? line.time + 3) * 1000).rounded())
                let tokens = words.map { word -> String in
                    let s = Int((word.start * 1000).rounded())
                    let d = Int((word.duration * 1000).rounded())
                    return "(\(s),\(max(d, 10)),0)\(word.text)"
                }.joined()
                return "[\(startMS),\(max(endMS - startMS, 100))]\(tokens)"
            }
            return "[\(Self.stamp(line.time))]\(line.text)"
        }.joined(separator: "\n")
    }

    static func translationText(from lines: [LyricLine]) -> String {
        lines.compactMap { line -> String? in
            guard let translation = line.translation, !translation.isEmpty else { return nil }
            return "[\(Self.stamp(line.time))]\(translation)"
        }.joined(separator: "\n")
    }

    private static func stamp(_ time: Double) -> String {
        let total = max(time, 0)
        let minutes = Int(total) / 60
        let seconds = total - Double(minutes * 60)
        return String(format: "%02d:%05.2f", minutes, seconds)
    }
}
