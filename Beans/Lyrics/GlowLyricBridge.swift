import Foundation

/// 歌词文本格式（阶段 1：数据层）
enum GlowLyricFormat {
    case lrc
    case yrc
    case ttml
    case auto
}

/// GlowMusic 歌词引擎的数据层适配：
/// - 输入平台原始歌词（LRC / 增强 LRC / YRC / TTML）与翻译歌词
/// - 输出逐字时间轴 `MetalLyricLine`，再转成 贰音 现有的 `[LyricLine]`
enum GlowLyricBridge {

    /// 解析并转换成 App 现有模型；解析失败返回空数组，由调用方回退到旧解析器
    static func parseBeansLyrics(raw: String, translationRaw: String? = nil) -> [LyricLine] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var lines = MetalLyricParser.parseAuto(content: trimmed, format: detectFormat(trimmed))
        guard !lines.isEmpty else { return [] }
        if let translationRaw, !translationRaw.isEmpty {
            lines = MetalLyricParser.attachTranslationLrc(lines, translationLrc: translationRaw)
        }

        let offset = declaredOffsetSeconds(in: raw)
        let converted: [LyricLine] = lines.compactMap { line in
            let text = line.syllables.map(\.text).joined()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            var words: [LyricWord] = []
            for syllable in line.syllables {
                let piece = syllable.text
                guard !piece.isEmpty else { continue }
                words.append(
                    LyricWord(
                        text: piece,
                        start: max(syllable.startTime + offset, 0),
                        duration: max(syllable.endTime - syllable.startTime, 0.001)
                    )
                )
            }
            return LyricLine(
                time: max(line.startTime + offset, 0),
                text: text,
                translation: line.translation?.trimmingCharacters(in: .whitespacesAndNewlines),
                words: words.isEmpty ? nil : words
            )
        }

        BeansLogger.shared.log(
            "歌词解析(glow) 行数=\(converted.count) 逐字行=\(converted.filter { $0.words != nil }.count)",
            level: .debug
        )
        return converted
    }

    /// `[offset:-500]` 表示歌词整体提前 0.5s，单位毫秒
    private static func declaredOffsetSeconds(in raw: String) -> Double {
        guard let regex = try? NSRegularExpression(pattern: "\\[offset:////s*([+-]?////d+)////]", options: [.caseInsensitive]) else { return 0 }
        let ns = raw as NSString
        guard let match = regex.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)),
              let range = Range(match.range(at: 1), in: raw),
              let milliseconds = Double(raw[range]) else { return 0 }
        return milliseconds / 1000.0
    }

    private static func detectFormat(_ text: String) -> GlowLyricFormat {
        if text.hasPrefix("<?xml") || text.contains("<tt ") { return .ttml }
        if let regex = try? NSRegularExpression(pattern: "^\\[\\d+,\\d+\\]\\(\\d+,\\d+,\\d+\\)", options: [.anchorsMatchLines]),
           regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil {
            return .yrc
        }
        return .lrc
    }
}
