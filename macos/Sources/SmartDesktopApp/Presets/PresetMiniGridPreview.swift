// 根据方案网格基线与小组件列表实时绘制等比例 Apple Liquid Glass 迷你 Bento 缩略图。
import AppKit
import CoreGraphics
import ImageIO
import SmartDesktopCore
import SwiftUI

/// 渲染遵循源桌面网格比例的迷你液态玻璃 Bento 预览画布，供导出、导入与本地方案卡共用。
struct PresetMiniGridPreview: View {
    let grid: GridConfig
    let cards: [PresetPreviewCardItem]
    let theme: ThemeState
    var wallpaperImageData: Data?
    var height: CGFloat = PresetSettingsText.miniPreviewCardHeight
    var isCompact: Bool = false

    @State private var cachedWallpaperImage: NSImage?
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 叠加可选壁纸或主题渐变底图、微缩网格定位卡片与外层镜面描边。
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PresetSettingsText.miniPreviewCornerRadius, style: .continuous)
        ZStack {
            backdropLayer
            GeometryReader { proxy in
                let metrics = layoutMetrics(for: proxy.size)
                ZStack(alignment: .topLeading) {
                    ForEach(cards) { card in
                        miniWidgetTile(card: card, metrics: metrics)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.groupRimWidth)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: PresetSettingsText.badgeWidgetsFormat, cards.count))
        .task(id: wallpaperImageData) {
            await decodeWallpaperThumbnailIfNeeded()
        }
    }

    /// 渲染已缓存的配套壁纸缩略图或基于当前 ThemeState 壁纸色调构造的渐变背景层。
    @ViewBuilder
    private var backdropLayer: some View {
        if let nsImage = cachedWallpaperImage {
            let scrimOpacity = theme.appearance == .dark
                ? PresetSettingsText.miniPreviewWallpaperDarkScrim
                : PresetSettingsText.miniPreviewWallpaperLightScrim
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .overlay(Color.black.opacity(scrimOpacity))
        } else {
            SettingsTheme.wallpaperGradient(for: theme.wallpaperTone)
        }
    }

    /// 在后台线程按预览最大边长单次解码配套壁纸缩略图并缓存至视图状态，避免重复解码阻塞主线程。
    private func decodeWallpaperThumbnailIfNeeded() async {
        guard let data = wallpaperImageData, !data.isEmpty else {
            cachedWallpaperImage = nil
            return
        }
        let cgImage = await Task.detached(priority: .userInitiated) {
            Self.decodeWallpaperCGImage(from: data)
        }.value
        guard !Task.isCancelled else {
            return
        }
        cachedWallpaperImage = cgImage.map {
            NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height))
        }
    }

    /// 通过 ImageIO 从原始壁纸字节生成限定边长的轻量 CGImage 缩略图。
    private nonisolated static func decodeWallpaperCGImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: PresetSettingsText.miniPreviewWallpaperMaxPixelSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// 计算将网格列行映射到当前容器像素空间的单元格步长与边距。
    private func layoutMetrics(for size: CGSize) -> MiniGridMetrics {
        let inset = isCompact ? PresetSettingsText.miniPreviewCompactInset : PresetSettingsText.miniPreviewInset
        let gap = isCompact ? PresetSettingsText.miniPreviewCompactCellGap : PresetSettingsText.miniPreviewCellGap
        let cols = max(1, grid.columns)
        let rows = max(1, grid.rows)
        let usableW = max(1, size.width - inset * 2 - gap * CGFloat(cols - 1))
        let usableH = max(1, size.height - inset * 2 - gap * CGFloat(rows - 1))
        return MiniGridMetrics(
            inset: inset,
            gap: gap,
            cellW: usableW / CGFloat(cols),
            cellH: usableH / CGFloat(rows),
            columns: cols,
            rows: rows
        )
    }

    /// 按等比例坐标渲染单张迷你液态玻璃小组件瓦片及其沙箱、插件与锁定小徽标。
    private func miniWidgetTile(card: PresetPreviewCardItem, metrics: MiniGridMetrics) -> some View {
        let rect = metrics.frame(for: card.grid)
        let radius = isCompact ? PresetSettingsText.miniPreviewCompactTileRadius : PresetSettingsText.miniPreviewTileRadius
        let tileShape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let accent = tileAccentColor(for: card)
        let isDark = theme.appearance == .dark
        let fillColor = tileBackgroundColor(for: card, accent: accent, isDark: isDark)
        let inkColor = isDark ? Color.white : Color(rgbHex: SettingsColors.slateInk)
        let dotSize = isCompact ? PresetSettingsText.miniPreviewDotSizeCompact : PresetSettingsText.miniPreviewDotSizeRegular
        let padH = isCompact ? PresetSettingsText.miniPreviewTilePadHCompact : PresetSettingsText.miniPreviewTilePadHRegular
        let padV = isCompact ? PresetSettingsText.miniPreviewTilePadVCompact : PresetSettingsText.miniPreviewTilePadVRegular
        let borderOpacity = isDark
            ? PresetSettingsText.miniPreviewBorderDarkOpacity
            : PresetSettingsText.miniPreviewBorderLightOpacity
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Circle()
                    .fill(accent)
                    .frame(width: dotSize, height: dotSize)
                if !isCompact {
                    Text(card.title)
                        .font(.system(size: PresetSettingsText.miniPreviewTitleFontSize, weight: .semibold))
                        .foregroundStyle(inkColor.opacity(PresetSettingsText.miniPreviewTitleInkOpacity))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                miniTileBadges(for: card, inkColor: inkColor)
            }
            if !isCompact, rect.height >= PresetSettingsText.miniPreviewBarMinTileHeight {
                let barWidth = max(
                    PresetSettingsText.miniPreviewBarMinWidth,
                    rect.width * PresetSettingsText.miniPreviewBarWidthRatio
                )
                Capsule()
                    .fill(inkColor.opacity(PresetSettingsText.miniPreviewBarOpacity))
                    .frame(maxWidth: barWidth, maxHeight: PresetSettingsText.miniPreviewBarHeight)
            }
        }
        .padding(.horizontal, padH)
        .padding(.vertical, padV)
        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
        .background(fillColor, in: tileShape)
        .overlay(tileShape.strokeBorder(accent.opacity(borderOpacity), lineWidth: PresetSettingsText.miniPreviewBorderWidth))
        .offset(x: rect.minX, y: rect.minY)
    }

    /// 在非紧凑预览卡片右上角渲染锁定、沙箱与插件的微型图标标识。
    @ViewBuilder
    private func miniTileBadges(for card: PresetPreviewCardItem, inkColor: Color) -> some View {
        let iconSize = isCompact
            ? PresetSettingsText.miniPreviewBadgeFontCompact
            : PresetSettingsText.miniPreviewBadgeFontRegular
        HStack(spacing: 2) {
            if card.locked {
                Image(systemName: PresetSettingsText.symbolTileLock)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(SettingsTheme.brewAmber)
            }
            if card.renderMode == .sandbox {
                Image(systemName: PresetSettingsText.symbolTileSandbox)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(SettingsTheme.caskViolet)
            }
            if card.pluginId != nil {
                Image(systemName: PresetSettingsText.symbolTilePlugin)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(inkColor.opacity(PresetSettingsText.miniPreviewPluginIconOpacity))
            }
        }
    }

    /// 解析单张小组件在迷你预览中的语义强调色（优先外观自定义主色，再按风格预设回退）。
    private func tileAccentColor(for card: PresetPreviewCardItem) -> Color {
        if let override = card.appearance?.accentOverride {
            return Color(hexString: override)
        }
        switch card.appearance?.preset {
        case .auroraMesh:
            return SettingsTheme.caskViolet
        case .frostedPhoto:
            return SettingsTheme.storeIndigo
        case .neonTelemetry:
            return SettingsTheme.safeEmerald
        case .warmPaper:
            return SettingsTheme.brewAmber
        default:
            return Color(hexString: theme.accentColor)
        }
    }

    /// 按外观、降透模式与卡片样式计算迷你瓦片底色。
    private func tileBackgroundColor(for card: PresetPreviewCardItem, accent: Color, isDark: Bool) -> Color {
        if reducedTransparency {
            return Color(rgbHex: isDark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card)
        }
        if card.appearance?.preset == .tintedFrost || card.appearance?.preset == .auroraMesh {
            let alpha = isDark
                ? PresetSettingsText.miniPreviewTintedFillDarkOpacity
                : PresetSettingsText.miniPreviewTintedFillLightOpacity
            return accent.opacity(alpha)
        }
        let neutralAlpha = isDark
            ? PresetSettingsText.miniPreviewNeutralFillDarkOpacity
            : PresetSettingsText.miniPreviewNeutralFillLightOpacity
        return Color.white.opacity(neutralAlpha)
    }
}

/// 封装迷你网格缩略图单元格尺寸与矩形坐标换算参数。
private struct MiniGridMetrics {
    let inset: CGFloat
    let gap: CGFloat
    let cellW: CGFloat
    let cellH: CGFloat
    let columns: Int
    let rows: Int

    /// 将网格逻辑矩形映射为容器坐标系中的精确像素边界矩形。
    func frame(for rect: GridRect) -> CGRect {
        let clampedW = max(1, min(columns, rect.w))
        let clampedH = max(1, min(rows, rect.h))
        let clampedX = max(0, min(columns - clampedW, rect.x))
        let clampedY = max(0, min(rows - clampedH, rect.y))
        let originX = inset + CGFloat(clampedX) * (cellW + gap)
        let originY = inset + CGFloat(clampedY) * (cellH + gap)
        let width = max(PresetSettingsText.miniPreviewMinTileDimension, CGFloat(clampedW) * cellW + CGFloat(clampedW - 1) * gap)
        let height = max(PresetSettingsText.miniPreviewMinTileDimension, CGFloat(clampedH) * cellH + CGFloat(clampedH - 1) * gap)
        return CGRect(x: originX, y: originY, width: width, height: height)
    }
}

/// 渲染方案导出与导入弹窗共用的珊瑚红诊断错误提示横幅卡片。
struct PresetErrorBanner: View {
    let message: String

    /// 排布珊瑚红错误图标与诊断文案的高亮玻璃表面横幅。
    var body: some View {
        SettingsGlassSurfaceCard(
            padding: 12,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.dangerCoral,
            isHighlighted: true
        ) {
            HStack(spacing: 8) {
                Image(systemName: PresetSettingsText.symbolErrorOctagon)
                    .foregroundStyle(SettingsTheme.dangerCoral)
                Text(message)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.ink)
            }
        }
    }
}
