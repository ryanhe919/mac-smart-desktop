// 定义原生设置页「AI 记忆与偏好」区块的展示文案、图标符号与布局间距常量。
import CoreGraphics
import Foundation

/// 统一收口 AI 偏好记忆本地透明管理卡片使用的文案、符号与尺寸常量集合。
public enum AIMemorySettingsText {
    public static let sectionTitle: String = "AI 记忆与偏好" // AI 偏好记忆区块标题
    public static let localBadgeText: String = "100% 仅存本机" // 本地隐私存储徽章文案
    public static let emptyHint: String =
        "对话中告诉 AI 你的开发栈、审美或效率习惯后将自动记住，100% 仅存本机" // 无已存记忆时的空态引导文案
    public static let clearAllButton: String = "清空记忆" // 清空全部偏好记忆操作按钮文案
    public static let deleteAccessibilityLabel: String = "删除此偏好记忆" // 单条记忆删除按钮无障碍标签
    public static let countFormat: String = "%d / %d 条" // 当前已保存记忆条数与上限格式模板
    public static let emptySymbol: String = "brain.head.profile" // 空态引导展示的 SF Symbol 图标名
    public static let deleteSymbol: String = "trash" // 单条记忆删除按钮使用的 SF Symbol 图标名
    public static let rowSpacing: CGFloat = 10 // 单条记忆行内部横向间距
    public static let headerTrailingSpacing: CGFloat = 8 // 区块头右侧计数与清空按钮横向间距
    public static let deleteIconSize: CGFloat = 12 // 单条记忆删除图标字号
}
