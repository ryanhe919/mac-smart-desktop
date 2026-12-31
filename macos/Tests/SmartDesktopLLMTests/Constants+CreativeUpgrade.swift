// 扩展 LLMTestConstants 收口 L1-L4 创造型路由、提示词、偏好记忆、提案裁剪、自愈精修与 Rust 复合能力测试常量。
import Foundation

/// 扩展大模型测试常量以集中管理全链路智能体系升级测试夹具与断言样本。
extension LLMTestConstants {
    static let creativeTempSandbox: Double = 0.55 // 沙箱与 Rust 高创意代码合成任务预期温度
    static let creativeTempAgent: Double = 0.35 // 对话编排与跨源洞察简报任务预期温度
    static let creativeTempDeterministic: Double = 0.20 // 确定性结构排版、Schema 与视觉审校任务预期温度
    static let creativeTempTolerance: Double = 0.0001 // 浮点采样温度断言容差

    static let pluginSubValidTopicA: String = "plugin.gpu-thermal.metrics" // 合法插件订阅主题正例一
    static let pluginSubValidTopicB: String = "plugin.docker-stats.containers" // 合法插件订阅主题正例二
    static let pluginSubInvalidPrefix: String = "system.gpu.metrics" // 非 plugin 前缀非法插件主题负例
    static let pluginSubInvalidUppercase: String = "plugin.GpuThermal.metrics" // 含大写字符非法插件主题负例
    static let pluginSubInvalidTwoSegments: String = "plugin.onlytwo" // 少于三段的非法插件主题负例

    static let inferCustomDashboardPrompt: String = "给我做一个 Git 冲刺看板与实时进度追踪仪表盘" // 自定义交互仪表盘需求样本
    static let inferTodoCheckinPrompt: String = "帮我做一个每日打卡和待办清单" // 待办打卡自定义需求样本
    static let inferExplicitBuiltinPrompt: String = "添加一个活跃项目舱" // 显式指定内置模板需求样本
    static let inferExplicitStaticBlocksPrompt: String = "做一个纯静态 blocks 卡片" // 显式指定静态 blocks 需求样本
    static let inferTweakSandboxWithStaticWord: String = "把这个改得更紧凑像纯静态卡片一样简洁" // 微调既有沙箱含静态词样本

    static let promptAllowedChromeTitle: String = "Swift Concurrency Guide" // 应注入提示词的合法 Chrome 资料标题
    static let promptAllowedChromeDomain: String = "docs.swift.org" // 应注入提示词的合法 Chrome 资料域名
    static let promptAllowedChromeURL: String = "https://docs.swift.org/concurrency" // 应注入提示词的合法 Chrome 链接
    static let promptBlockedChromeTitle: String = "1Password Vault" // 应被过滤屏蔽的隐私 Chrome 标题
    static let promptBlockedChromeDomain: String = "1password.com" // 应被过滤屏蔽的隐私 Chrome 域名
    static let promptBlockedChromeURL: String = "https://vault.1password.com/secret" // 应被过滤屏蔽的隐私 Chrome 链接
    static let promptMemorySecretKey: String = "editor_pref" // 含敏感凭据测试的记忆键名
    static let promptMemorySecretValue: String = "优先使用 /Users/alice/Tools 和 sk-proj1234567890abcdefgh" // 待脱敏原始记忆值
    static let promptMemoryExpectedRedacted: String = "~/Tools" // 脱敏后预期出现的主目录替换片段

    static let memoryToolPrefKey: String = "visual_style" // 第 15 号工具测试保存的偏好键名
    static let memoryToolRawValue: String = "偏爱极简深色布局，目录在 /Users/alice/Work，密钥 AIzaSyD-1234567890abcdefghijkLMNOP" // 含路径与密钥待脱敏偏好值
    static let memoryToolCleanValue: String = "偏爱高信息密度 Liquid Glass" // 第 15 号工具常规覆盖偏好值
    static let memoryToolSecondKey: String = "pomodoro_minutes" // 第 15 号工具次条测试偏好键名
    static let memoryToolSecondValue: String = "25 分钟专注 5 分钟休息" // 第 15 号工具次条测试偏好值

    static let suggestionOverlongLabelLength: Int = 52 // 超出 40 字符上限的提案短标签长度
    static let suggestionOverlongPromptLength: Int = 340 // 超出 300 字符上限的提案指令长度
    static let suggestionDuplicatePrompt: String = "帮我添加一个极简番茄钟组件" // 验证按 prompt 去重使用的重复指令
    static let suggestionLabelA: String = "添加番茄钟" // 提案裁剪测试第一项标签
    static let suggestionLabelADup: String = "重复番茄钟" // 与第一项指令重复应被去重的第二项标签
    static let suggestionLabelB: String = "Git 冲刺看板" // 提案裁剪测试有效第二项标签
    static let suggestionPromptB: String = "创建一个 Git 分支与提交状态冲刺看板" // 提案裁剪测试有效第二项指令
    static let suggestionLabelC: String = "第四项超限提案" // 超出三条上限应被截断的提案标签
    static let suggestionPromptC: String = "创建一个第四项超出上限的提案卡片" // 超出三条上限应被截断的提案指令

    static let selfHealRuntimeErrorDetail: String = "ReferenceError: metricValue is not defined at line 4" // 沙箱运行期 P0 异常描述
    static let selfHealBrokenWidgetTitle: String = "冲刺监视器初版" // 首轮触发运行期异常的沙箱组件标题
    static let selfHealFixedWidgetTitle: String = "冲刺监视器修复版" // 自愈精修后通过离屏复检的沙箱组件标题
    static let selfHealBrokenDraftJSON: String = """
    {
      "title": "冲刺监视器初版",
      "renderMode": "sandbox",
      "sizeHint": "S",
      "capabilities": { "subscriptions": ["system.time"], "actions": [], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-bento-tile\\"><span id=\\"v\\">--</span></div><script>document.getElementById('v').textContent=metricValue;</script>",
      "rationale": "Initial draft with runtime reference error."
    }
    """ // 首轮通过静态审计但运行期抛出 sandbox_runtime_error 的草稿 JSON
    static let selfHealFixedDraftJSON: String = """
    {
      "title": "冲刺监视器修复版",
      "renderMode": "sandbox",
      "sizeHint": "S",
      "capabilities": { "subscriptions": ["system.time"], "actions": [], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-bento-tile\\"><span id=\\"v\\">--</span></div><script>window.SmartDesktop.subscribe('system.time',function(d){document.getElementById('v').textContent=(d&&d.isoDate)||'--';});</script>",
      "rationale": "Fixed undefined variable and guarded payload."
    }
    """ // 自愈精修后修复运行期异常的安全草稿 JSON

    static let rustCompositeHTML: String = """
    <div class="sd-bento-tile"><span id="g">--</span><button id="c" class="sd-btn">Copy</button></div>
    <script>
      window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d) {
        document.getElementById('g').textContent = (d && d.tempC) || '--';
      });
      window.SmartDesktop.subscribe('projects.recent', function() {});
      document.getElementById('c').addEventListener('click', function() {
        var prev = window.SmartDesktop.storage.get() || {};
        window.SmartDesktop.storage.set({ unit: prev.unit === 'F' ? 'C' : 'F' });
        window.SmartDesktop.action('copy_text', { text: 'gpu' });
      });
    </script>
    """ // 组合使用插件主题、内置信号、安全动作与私有存储的合规 Rust 插件前端 HTML
    static let rustRunShellHTML: String = """
    <div class="sd-bento-tile">bad</div>
    <script>
      window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function() {});
      window.SmartDesktop.action('run_shell', { cmd: 'whoami' });
    </script>
    """ // 违规尝试在 Rust 插件前端调用 run_shell 的攻防测试 HTML
    static let rustUndeclaredBuiltinSubHTML: String = """
    <div class="sd-bento-tile">bad</div>
    <script>
      window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function() {});
      window.SmartDesktop.subscribe('ports.listening', function() {});
    </script>
    """ // 违规订阅未声明内置信号主题的 Rust 插件前端测试 HTML
}
