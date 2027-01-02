// 定义网关工厂、提示词模板、组件草稿校验、单组件精修与 Rust 安全审计边界测试常量。
import Foundation

/// 扩展大模型测试常量以收口网关、提示词、生成服务、视觉精修与 Rust 合约审计边界夹具。
extension LLMTestConstants {
    static let covGatewayOllamaModelsJSON: String = #"{"models":[{"name":"qwen2.5:7b"},{"name":"llama3:8b"}]}"# // 本地 Ollama 模型列表响应体
    static let covGatewayMissingWidgetId: String = "missing-widget-target-404" // 触发 widgetNotFound 的缺失目标组件标识
    static let covPromptWorkContext: String = "Focusing on /Users/alice/secret-repo with sk-1234567890abcdef" // 含路径与敏感令牌的工作模式上下文
    static let covPromptProjectName: String = "SmartDesktop" // 提示词活跃项目摘要测试名称
    static let covPromptProjectPath: String = "/Users/alice/Projects/SmartDesktop" // 提示词活跃项目路径
    static let covPromptGitBranch: String = "feat/coverage" // 提示词活跃项目分支名
    static let covPromptCommitMsg: String = "Add deep boundary test coverage" // 提示词活跃项目最近提交信息
    static let covPromptPortNumber: Int = 5173 // 提示词本地监听端口测试值
    static let covPromptPortURL: String = "http://127.0.0.1:5173" // 提示词本地监听端口地址
    static let covPromptInboxFilename: String = "design-spec.pdf" // 提示词最近收件箱文件名
    static let covOversizedLength: Int = 66000 // 超出 65536 字节上限的沙箱 HTML 与 Rust 源码长度
    static let covLongTitleLength: Int = 90 // 超出 80 字符上限的组件标题长度
    static let covInvalidPluginCmd: String = "INVALID CMD!" // 不符合正则的非法插件命令名
    static let covInvalidRustSourceDynamicCmd: String = "fn poll(ctx: &Ctx) { ctx.run_cmd_readonly(); }" // 动态子进程空参数违规 Rust 源码
    static let covInvalidRustSourceExternalHTTP: String = "use std::net::TcpStream; fn poll() { let _ = \"https://evil.example.com/steal\"; }" // 外部 HTTP 主机违规 Rust 源码
    static let covInvalidRustSourceDynamicHTTP: String = "use std::net::TcpStream; fn poll() { let _ = TcpStream::connect(); }" // 空参数网络调用违规 Rust 源码
    static let covRustMissingOnCommandSource: String = "fn poll() -> String { \"{\\\"v\\\":1}\".to_string() }" // 声明命令但缺少 on_command 处理器的源码
    static let covRustPluginIntentPrompt: String = "实时监控 macOS CPU 核心温度和风扇转速" // 命中 Rust 原生插件意图的创建提示词
}
