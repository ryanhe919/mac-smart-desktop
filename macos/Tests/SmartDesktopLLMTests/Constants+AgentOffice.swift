// 扩展 LLMTestConstants 收口 agent-office 意图路由、只读 CLI 蓝图与三审计器联合验收测试常量。
import Foundation

/// 扩展大模型测试常量以统一管理 agent-office 示例插件意图识别与全审计校验夹具。
extension LLMTestConstants {
    static let agentOfficePromptZh: String =
        "实时监控本地所有 AI Agent 的 session 和 subagent 工作小镇" // 验证中文 Agent 监控意图与只读 CLI 蓝图命中的提示词
    static let agentOfficePromptEn: String =
        "monitor local claude code, codex, and orca sessions" // 验证英文 Agent 监控意图与只读 CLI 蓝图命中的提示词
    static let agentOfficeExampleRelPath: String = "examples/plugins/agent-office" // 仓库内 agent-office 示例插件目录相对路径
    static let agentOfficeManifestFileName: String = "manifest.json" // agent-office 示例清单文件名
    static let agentOfficeRustSourceRelPath: String = "src/main.rs" // agent-office 示例 Rust 源码相对路径
    static let agentOfficeWidgetHTMLFileName: String = "widget.html" // agent-office 示例液态玻璃微组件 HTML 文件名
    static let agentOfficeTopic: String = "plugin.agent-office.rooms" // agent-office 示例信号主题名称
    static let agentOfficeWidgetTitle: String = "AI Agent Office" // 构造联合草稿使用的 agent-office 组件标题
    static let agentOfficeCmdRefresh: String = "refresh_now" // agent-office 声明的立即刷新双向指令名
    static let agentOfficeCmdRefreshLabel: String = "刷新房间" // agent-office 立即刷新指令展示标签
    static let agentOfficeCmdInspect: String = "inspect_room" // agent-office 声明的查看房间详情双向指令名
    static let agentOfficeCmdInspectLabel: String = "查看房间详情" // agent-office 查看房间详情指令展示标签
}
