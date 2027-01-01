// 扩展系统权限设置分页以渲染运行态代码签名风险告警卡、固定证书标识与自动化未运行辅助说明。
import SwiftUI

/// 为 PermissionsSettingsView 扩展代码签名健康横幅、固定身份标识与自动化状态提示视图。
extension PermissionsSettingsView {
    /// 渲染临时或不稳定签名态的珊瑚红高亮风险告警玻璃卡片。
    var signingRiskBannerCard: some View {
        SettingsGlassSurfaceCard(
            padding: SettingsMetrics.cardPad.hero,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.dangerCoral,
            isHighlighted: true
        ) {
            HStack(alignment: .top, spacing: PermissionConstants.signingBannerContentSpacing) {
                SettingsHeroIconTile(
                    symbol: PermissionConstants.signing.warningSymbol,
                    tint: SettingsTheme.dangerCoral
                )
                VStack(alignment: .leading, spacing: PermissionConstants.signingBannerTextSpacing) {
                    Text(PermissionConstants.signing.adHocBannerTitle)
                        .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                        .foregroundStyle(SettingsTheme.dangerCoral)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(PermissionConstants.signing.adHocBannerBody)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(PermissionConstants.signing.adHocBannerTitle)。\(PermissionConstants.signing.adHocBannerBody)")
    }

    /// 渲染固定证书签名态下展示于 Hero 卡副标题下方的等宽签名身份轻量标识行。
    func fixedSigningIdentityBadge(caption: String) -> some View {
        HStack(spacing: PermissionConstants.signingIdentityIconSpacing) {
            Image(systemName: PermissionConstants.signing.fixedSealSymbol)
                .font(.system(size: SettingsMetrics.font.mono, weight: .medium))
                .foregroundStyle(SettingsTheme.safeEmerald)
                .accessibilityHidden(true)
            Text(caption)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(SettingsTheme.detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, PermissionConstants.signingIdentityTopPadding)
    }

    /// 渲染自动化分组存在未运行目标应用时展示于分组底部的温和辅助说明行。
    var automationNotRunningHintFooter: some View {
        HStack(alignment: .top, spacing: PermissionConstants.automationHintSpacing) {
            Image(systemName: PermissionConstants.signing.infoSymbol)
                .font(.system(size: SettingsMetrics.font.mono, weight: .medium))
                .foregroundStyle(SettingsTheme.detail)
                .accessibilityHidden(true)
            Text(PermissionConstants.signing.automationNotRunningHint)
                .font(.system(size: SettingsMetrics.font.mono))
                .foregroundStyle(SettingsTheme.detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, SettingsMetrics.cardPad.compactH)
        .padding(.vertical, PermissionConstants.automationHintVerticalPadding)
        .accessibilityElement(children: .combine)
    }
}
