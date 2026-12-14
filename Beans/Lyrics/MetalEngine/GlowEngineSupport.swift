import SwiftUI
import UIKit
import simd

// MARK: - 阶段 2 支撑类型（GlowMusic 引擎需要、但原项目定义在别处的部分）

/// 歌词文本格式（解析器与宿主共用）
enum LyricFormat {
    case lrc
    case yrc
    case ttml
    case auto
}

/// 渲染器配置别名（移植自 GlowMusic 的 EngineConfig）
typealias EngineConfigModel = EngineConfig

/// 渲染档位
enum StageRenderProfile {
    case balanced
    case cool
    case ultra
}

/// 繁体/简体转换模式（阶段 2 不启用转换，保留接口）
enum ChineseScriptMode {
    case original
    case simplified
    case traditional
}

/// 专辑封面 6 色调色板
struct AlbumPalette: Equatable {
    var colors: [Color]
    var highlight: Color
    var highlightHex: String

    static let defaultDarkVelvet: AlbumPalette = {
        let base: [Color] = [
            Color(red: 0.10, green: 0.13, blue: 0.18),
            Color(red: 0.14, green: 0.20, blue: 0.26),
            Color(red: 0.18, green: 0.26, blue: 0.33),
            Color(red: 0.22, green: 0.33, blue: 0.40),
            Color(red: 0.28, green: 0.41, blue: 0.48),
            Color(red: 0.36, green: 0.50, blue: 0.57)
        ]
        return AlbumPalette(colors: base, highlight: Color(red: 0.85, green: 0.93, blue: 1.0), highlightHex: "#D9EDFF")
    }()
}

/// 渲染器需要的归一化颜色
struct MetalExtractedPalette: Equatable {
    var colors: [SIMD3<Float>]
    var highlightColor: SIMD3<Float>

    static let fallback = MetalExtractedPalette(
        colors: AlbumPalette.defaultDarkVelvet.colors.map { Self.simd($0) },
        highlightColor: Self.simd(AlbumPalette.defaultDarkVelvet.highlight)
    )

    static func fromAlbumPalette(_ palette: AlbumPalette) -> MetalExtractedPalette {
        let colors = palette.colors.isEmpty
            ? AlbumPalette.defaultDarkVelvet.colors
            : palette.colors
        var normalized = colors.prefix(6).map { Self.simd($0) }
        while normalized.count < 6 {
            normalized.append(normalized.last ?? SIMD3<Float>(0.2, 0.25, 0.3))
        }
        return MetalExtractedPalette(colors: normalized, highlightColor: Self.simd(palette.highlight))
    }

    private static func simd(_ color: Color) -> SIMD3<Float> {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return SIMD3<Float>(Float(r), Float(g), Float(b))
    }
}

/// 宿主内部会调用封面提取器；阶段 2 直接返回默认调色板，避免再移植一套图片管线
actor ArtworkCacheActor {
    static let shared = ArtworkCacheActor()

    nonisolated static func extractPalette(from image: UIImage) -> AlbumPalette {
        AlbumPalette.defaultDarkVelvet
    }
}

extension MetalLyricParser {
    /// 阶段 2 不启用繁简转换，保留接口以免宿主分支失效
    static func applyChineseScript(to lines: [MetalLyricLine], mode: ChineseScriptMode) {
        guard mode != .original else { return }
    }
}
