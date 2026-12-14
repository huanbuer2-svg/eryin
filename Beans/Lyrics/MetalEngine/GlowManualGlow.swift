import Foundation

// MARK: - 手动高光匹配（1:1 翻译自 src/core/lyrics/manualGlow.ts）

enum MetalManualGlowMarkState: Equatable {
    case all
    case indices(Set<Int>)

    func contains(_ index: Int) -> Bool {
        switch self {
        case .all: return true
        case .indices(let set): return set.contains(index)
        }
    }
}

final class MetalManualGlowResolver {
    struct Occurrence {
        let line: MetalLyricLine
        let text: String
        let index: Int
    }

    struct LineChoice {
        let text: String
        var occurrences: [Occurrence]
    }

    private static let textKeyPrefix = "text:"

    private static func syllableText(_ s: MetalLyricSyllable) -> String {
        s.text + (s.hasTrailingSpace ? " " : "")
    }

    /// 等价 JS `normalizeManualGlowText`，按 UTF-16/Character 序列保留源偏移映射
    static func normalize(_ text: String, sourceOffsets: inout [Int]?) -> String {
        let chars = Array(text)
        var out = ""
        var i = 0
        while i < chars.count {
            if chars[i].unicodeScalars.allSatisfy({ CharacterSet.whitespacesAndNewlines.contains($0) }) {
                let start = i
                while i < chars.count && chars[i].unicodeScalars.allSatisfy({ CharacterSet.whitespacesAndNewlines.contains($0) }) {
                    i += 1
                }
                let prevHan = start > 0 && MetalUnicode.containsHan(String(chars[start - 1]))
                let nextHan = i < chars.count && MetalUnicode.containsHan(String(chars[i]))
                if start == 0 || i == chars.count || (prevHan && nextHan) {
                    continue
                }
                out.append(" ")
                sourceOffsets?.append(start)
            } else {
                out.append(chars[i])
                sourceOffsets?.append(i)
                i += 1
            }
        }
        return out
    }

    static func normalize(_ text: String) -> String {
        var ignored: [Int]? = nil
        return normalize(text, sourceOffsets: &ignored)
    }

    static func buildLineChoices(from lines: [MetalLyricLine]) -> [String: LineChoice] {
        var choices: [String: LineChoice] = [:]
        for (idx, line) in lines.enumerated() {
            if line.id.hasPrefix("placeholder-") { continue }
            let text = line.syllables.map(syllableText).joined()
            let normalized = normalize(text)
            if normalized.isEmpty { continue }
            let key = textKeyPrefix + normalized
            if var existing = choices[key] {
                existing.occurrences.append(Occurrence(line: line, text: text, index: idx))
                choices[key] = existing
            } else {
                choices[key] = LineChoice(
                    text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                    occurrences: [Occurrence(line: line, text: text, index: idx)]
                )
            }
        }
        return choices
    }

    static func resolveGlyphs(
        choices: [String: LineChoice],
        marks: [ManualGlowMark]
    ) -> [ObjectIdentifier: MetalManualGlowMarkState] {
        var glyphs: [ObjectIdentifier: MetalManualGlowMarkState] = [:]
        for mark in marks {
            let lineKey = mark.lineKey.hasPrefix(textKeyPrefix) ? mark.lineKey : (textKeyPrefix + normalize(mark.lineKey))
            guard let choice = choices[lineKey] else { continue }
            let normalizedPhrase = normalize(mark.phrase)
            for occ in choice.occurrences {
                markOccurrence(&glyphs, occurrence: occ, phrase: normalizedPhrase)
            }
        }
        return glyphs
    }

    private static func markOccurrence(
        _ glyphs: inout [ObjectIdentifier: MetalManualGlowMarkState],
        occurrence: Occurrence,
        phrase: String
    ) {
        if phrase.isEmpty {
            for syl in occurrence.line.syllables {
                glyphs[ObjectIdentifier(syl)] = .all
            }
            return
        }

        var offsetsOpt: [Int]? = []
        let normalized = normalize(occurrence.text, sourceOffsets: &offsetsOpt)
        guard let sourceOffsets = offsetsOpt else { return }

        let normChars = Array(normalized)
        let phraseChars = Array(phrase)
        guard !phraseChars.isEmpty, normChars.count >= phraseChars.count else { return }

        var charOffsets = Set<Int>()
        for start in 0...(normChars.count - phraseChars.count) {
            var matched = true
            for k in 0..<phraseChars.count {
                if normChars[start + k] != phraseChars[k] {
                    matched = false
                    break
                }
            }
            if matched {
                for k in 0..<phraseChars.count {
                    charOffsets.insert(sourceOffsets[start + k])
                }
            }
        }
        guard !charOffsets.isEmpty else { return }

        var offset = 0
        for syl in occurrence.line.syllables {
            let oid = ObjectIdentifier(syl)
            let sylChars = Array(syl.text)
            if case .all = glyphs[oid] {
                // already all
            } else {
                var indices: Set<Int>
                if case .indices(let existing) = glyphs[oid] {
                    indices = existing
                } else {
                    indices = []
                }
                for idx in 0..<sylChars.count {
                    if charOffsets.contains(offset + idx) {
                        indices.insert(idx)
                    }
                }
                if !indices.isEmpty {
                    glyphs[oid] = .indices(indices)
                }
            }
            offset += sylChars.count + (syl.hasTrailingSpace ? 1 : 0)
        }
    }
}
