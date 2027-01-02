// 渲染原生 AI 设置页底部「AI 记忆与偏好」本地偏好透明查看、单条删除与一键清空卡片。
import SmartDesktopCore
import SwiftUI

/// 展示并透明管理 SQLite user_memories 表中全部本机用户偏好记忆的分组卡片视图。
struct AIMemoryCardView: View {
    let viewModel: SettingsViewModel
    @State private var isConfirmingClearAll: Bool = false

    /// 排布区块头、本机计数/清空动作、分组卡片记忆列表、错误提示与清空二次确认弹窗。
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(AIMemorySettingsText.sectionTitle) {
                headerTrailingControls
            }
            SettingsGroupCard {
                if viewModel.userMemories.isEmpty {
                    emptyStateView
                } else {
                    memoryListView
                }
                if let notice = viewModel.userMemoryNotice, !notice.isEmpty {
                    SettingsInsetDivider(hasIcon: false)
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: PresetSettingsText.symbolWarningTriangle)
                            .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                            .foregroundStyle(SettingsTheme.dangerCoral)
                            .padding(.top, 1)
                        Text(notice)
                            .font(.system(size: SettingsMetrics.font.mono))
                            .foregroundStyle(SettingsTheme.dangerCoral)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, SettingsMetrics.row.vPad)
                    .padding(.horizontal, SettingsMetrics.row.hPad)
                }
            }
        }
        .onAppear {
            viewModel.refreshUserMemories()
        }
        .alert(SettingsText.aiClearMemoryAlertTitle, isPresented: $isConfirmingClearAll) {
            Button(SettingsText.cancelButton, role: .cancel) {}
            Button(SettingsText.aiClearMemoryConfirmButton, role: .destructive) {
                viewModel.clearUserMemories()
            }
        } message: {
            Text(SettingsText.aiClearMemoryAlertMessage)
        }
    }

    /// 渲染区块头右侧的条数计数微标签与非空态一键清空按钮。
    private var headerTrailingControls: some View {
        HStack(spacing: AIMemorySettingsText.headerTrailingSpacing) {
            let countText = String(
                format: AIMemorySettingsText.countFormat,
                viewModel.userMemories.count,
                CoreConstants.userMemoryMaxEntries
            )
            SettingsMicroTag(text: countText, tone: .neutral)
            if !viewModel.userMemories.isEmpty {
                Button(AIMemorySettingsText.clearAllButton) {
                    isConfirmingClearAll = true
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            }
        }
    }

    /// 渲染尚未记住任何个人偏好时的居中友好空态引导行。
    private var emptyStateView: some View {
        HStack(spacing: SettingsMetrics.row.iconGap) {
            SettingsIconBadge(
                symbol: AIMemorySettingsText.emptySymbol,
                gradient: SettingsBadgeGradient(SettingsColors.grads.ai),
                size: .row
            )
            Text(AIMemorySettingsText.emptyHint)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, SettingsMetrics.cardPad.compactV)
        .padding(.horizontal, SettingsMetrics.cardPad.compactH)
    }

    /// 渲染包含键名胶囊、脱敏偏好内容与单条删除图标按钮的记忆列表。
    private var memoryListView: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(viewModel.userMemories.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    SettingsInsetDivider(hasIcon: false)
                }
                memoryRow(item)
            }
        }
    }

    /// 渲染单条包含语义键胶囊、值文案与删除操作按钮的记忆行。
    private func memoryRow(_ item: UserMemoryItem) -> some View {
        HStack(alignment: .center, spacing: AIMemorySettingsText.rowSpacing) {
            SettingsMicroTag(text: item.key, tone: .granted)
            Text(item.value)
                .font(.system(size: SettingsMetrics.font.body))
                .foregroundStyle(SettingsTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: AIMemorySettingsText.rowSpacing)
            Button {
                viewModel.deleteUserMemory(key: item.key)
            } label: {
                Image(systemName: AIMemorySettingsText.deleteSymbol)
                    .font(.system(size: AIMemorySettingsText.deleteIconSize, weight: .medium))
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            .accessibilityLabel("\(AIMemorySettingsText.deleteAccessibilityLabel)：\(item.key)")
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
    }
}
