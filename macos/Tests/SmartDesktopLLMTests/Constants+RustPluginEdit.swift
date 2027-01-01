// 扩展 LLMTestConstants 收口 Rust 插件原地增量修改、能力保留、路由分流与 Agent 工具测试常量。
import Foundation

/// 扩展大模型测试常量以集中管理 Rust 插件原地增量编辑与 Agent 第 17 工具测试夹具。
extension LLMTestConstants {
    static let editPluginWidgetId: String = "w-rust-edit-target" // 绑定 Rust 插件的待增量修改桌面卡片标识
    static let editPluginWidgetTitle: String = "芯片温度雷达" // 绑定 Rust 插件卡片原始标题
    static let editPluginUpdatedWidgetTitle: String = "芯片与内存雷达" // 原地增量修改后的卡片标题
    static let editPluginUITweakedTitle: String = "芯片温度大字版" // 纯前端微调后的卡片标题
    static let editPluginId: String = "gpu-thermal" // 绑定测试卡片的锁定 Rust 插件标识
    static let editPluginTamperedId: String = "gpu-thermal-v2" // 模型擅自篡改插件标识触发审计纠错的负例标识
    static let editPluginCargoId: String = "disk-cargo-plugin" // 模拟本地 Cargo 多文件插件的标识
    static let editPluginCargoWidgetId: String = "w-cargo-plugin-target" // 绑定本地 Cargo 多文件插件的桌面卡片标识
    static let editPluginTopic: String = "plugin.gpu-thermal.cpu-temp" // 绑定插件原始信号主题
    static let editPluginExtraTopic: String = "plugin.gpu-thermal.mem-load" // 增量修改或前端微调新增的插件信号主题
    static let editPluginCommandPrimary: String = "refresh" // 绑定插件原始主双向指令名
    static let editPluginCommandSecondary: String = "reset_peak" // 绑定插件第二个双向指令名
    static let editPluginInvalidCommandUppercase: String = "RefreshNow" // 含大写字母应被拒绝的非法插件命令负例
    static let editPluginInvalidCommandSpace: String = "refresh now" // 含空格应被拒绝的非法插件命令负例
    static let editPluginIntervalMs: Int = 2_000 // 绑定插件原始采样间隔毫秒数
    static let editPluginUpdatedIntervalMs: Int = 5_000 // 增量修改后新的 5 秒采样间隔毫秒数
    static let editPluginInitialVersion: Int = 3 // 绑定插件卡片增量修改前的初始版本号
    static let editPluginCreatedAtMs: Int64 = 1_798_500_000_000 // 绑定插件卡片不可变的原始创建时间戳
    static let editPluginAccentHex: String = "#0A84FF" // 绑定插件卡片自定义外观强调色覆盖值
    static let editPluginPromptBackend: String = "把采集频率改成 5 秒并增加内存字段" // 命中 Rust 插件增量编辑路由的后端修改提示词
    static let editPluginPromptUIOnly: String = "把字体调大一点、改个配色" // 不命中插件后端路由的纯前端微调提示词
    static let editPluginRequestId: String = "req-rust-edit-01" // Prompt Bar 路由分流测试请求标识
    static let editPluginMissingWidgetId: String = "w-does-not-exist-99" // 验证组件不存在错误边界的未知组件标识
    static let editPluginSensitiveHomeDir: String = "/Users/secret-dev" // 验证提示词脱敏替换的模拟用户主目录
    static let editPluginSecretToken: String = "sk-testSecretToken1234567890abcdef" // 验证 get_widget_detail 与 editExisting 默认脱敏器拦截的模拟密钥
    static let editPluginExistingRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct ThermalSensor;
    impl Plugin for ThermalSensor {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            let note = "/Users/secret-dev/cache/metrics.log";
            let token = "sk-testSecretToken1234567890abcdef";
            let _ = (note, token);
            ctx.emit("plugin.gpu-thermal.cpu-temp", json!({ "tempC": 55.0, "gpuLoad": 38 }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(json!({ "ok": true })) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }
    sd_plugin_sdk::run!(ThermalSensor);
    """ // 磁盘既有 Rust 插件主入口源码（含待脱敏路径与密钥样本）
    static let editPluginUpdatedRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct ThermalSensorV2;
    impl Plugin for ThermalSensorV2 {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.gpu-thermal.cpu-temp", json!({ "tempC": 56.5, "gpuLoad": 41, "memPercent": 64 }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(json!({ "ok": true })) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }
    sd_plugin_sdk::run!(ThermalSensorV2);
    """ // 增量修改并增加内存字段后的合规 Rust 插件源码
    static let editPluginRepairedRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};
    struct ThermalSensorRepaired;
    impl Plugin for ThermalSensorRepaired {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> { Ok(Self) }
        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.gpu-thermal.cpu-temp", json!({ "tempC": 57.0, "gpuLoad": 42, "memPercent": 66 }))
        }
        fn on_command(&mut self, cmd: &str, _p: &JsonValue, ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh" => { self.on_tick(ctx)?; Ok(json!({ "ok": true })) }
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }
    sd_plugin_sdk::run!(ThermalSensorRepaired);
    """ // 编译修复闭环仅替换 Rust 源码后的合规版本
    static let editPluginExistingHTML: String = """
    <div class="sd-widget-root"><div class="sd-hero-value" id="t">--</div><button class="sd-btn" id="b">Refresh</button></div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d){ document.getElementById('t').textContent = String(d.tempC); }); document.getElementById('b').addEventListener('click', function(){ window.SmartDesktop.plugin.invoke('refresh', {}); });</script>
    """ // 绑定插件卡片既有的沙箱 HTML 内容
    static let editPluginUpdatedHTML: String = """
    <div class="sd-widget-root"><div class="sd-hero-value" id="t">--</div><div class="sd-sub-label" id="m">--</div><button class="sd-btn" id="b">Refresh</button></div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d){ document.getElementById('t').textContent = String(d.tempC); document.getElementById('m').textContent = String(d.memPercent) + '% ' + String(d.gpuLoad); }); document.getElementById('b').addEventListener('click', function(){ window.SmartDesktop.plugin.invoke('refresh', {}); });</script>
    """ // 增量修改增加内存字段展示后的合规沙箱 HTML 内容
    static let editPluginUITweakedHTML: String = """
    <div class="sd-widget-root"><div class="sd-hero-value" style="font-size:32px" id="t">--</div><button class="sd-btn" id="b">Refresh</button></div><script>window.SmartDesktop.subscribe('plugin.gpu-thermal.cpu-temp', function(d){ document.getElementById('t').textContent = String(d.tempC); }); document.getElementById('b').addEventListener('click', function(){ window.SmartDesktop.plugin.invoke('refresh', {}); });</script>
    """ // 纯前端调大字号后的合规沙箱 HTML 内容
    static let editPluginUIPureHTML: String = """
    <div class="sd-widget-root"><div class="sd-hero-value" style="font-size:32px" id="t">GPU</div><button class="sd-btn" id="b">Refresh</button></div><script>document.getElementById('b').addEventListener('click', function(){ window.SmartDesktop.plugin.invoke('refresh', {}); });</script>
    """ // 仅含按钮交互与样式调整且模型漏填能力字段时的合规纯 UI 沙箱 HTML 样本
    static let editPluginAgentCallId: String = "call-edit-rust-01" // Agent 调用第 17 工具使用的调用标识
    static let editPluginDetailCallId: String = "call-detail-rust-01" // Agent 调用 get_widget_detail 查看插件源码使用的调用标识
    static let editPluginTargetGridX: Int = 4 // 目标重排网格 X 坐标
    static let editPluginTargetGridY: Int = 2 // 目标重排网格 Y 坐标
    static let editPluginTargetGridW: Int = 4 // 目标重排网格宽度
    static let editPluginTargetGridH: Int = 3 // 目标重排网格高度
    static let editPluginOriginalGridX: Int = 4 // 原始网格 X 坐标
    static let editPluginOriginalGridY: Int = 0 // 原始网格 Y 坐标
    static let editPluginOriginalGridW: Int = 4 // 原始网格宽度
    static let editPluginOriginalGridH: Int = 2 // 原始网格高度
    static let editPluginSampleTempC: Double = 56.5 // 增量编辑草稿示例温度值
    static let editPluginSampleGpuLoad: Int64 = 41 // 增量编辑草稿示例 GPU 负载值
    static let editPluginSampleMemPercent: Int64 = 64 // 增量编辑草稿示例内存占比值
    static let editPluginLargeHTMLPaddingChunk: String =
        "<div class=\"sd-row\"><span class=\"sd-sub-label\">slot</span><span class=\"sd-mono-tabular\">00</span></div>" // 用于构造超过 12KB 与 36KB 合规沙箱 HTML 的重复液态玻璃行片段
    static let editPluginLargeHTML20KRepeatCount: Int = 210 // 构造约 20KB 沙箱 HTML 的重复片段次数
    static let editPluginLargeHTML36KRepeatCount: Int = 365 // 构造约 36KB 沙箱 HTML 的重复片段次数
    static let editPluginLargeHTMLMinBytes20K: Int = 20_000 // 验证 20KB 级沙箱 HTML 体积下界字节数
    static let editPluginLargeHTMLMinBytes36K: Int = 36_000 // 验证 36KB 级沙箱 HTML 体积下界字节数
    static let editPluginLargeHTMLLegacyCutoffBytes: Int = 12_288 // 旧版 12KB 截断阈值字节数
    static let editPluginLargeHTMLTailScriptSentinel: String = "SD_TAIL_SCRIPT_INTACT_36KB_MARKER" // 置于大尺寸 HTML 末尾脚本中的防截断哨兵标记
    static let editPluginClosingScriptTag: String = "</script>" // 验证末尾脚本闭合标签完整保留的标记字符串
    static let editPluginWhitespaceOnlyString: String = "   \n\t  " // 验证增量草稿将纯空白字符串视作未改动回填的样本
    static let editPluginInvalidIdForEditDraft: String = "Invalid_Plugin_ID!" // 验证增量草稿拒绝非法插件标识的负例值
    static let editPluginForeignTopicForEditDraft: String = "plugin.other-plugin.cpu-temp" // 验证增量草稿拒绝跨插件命名空间主题的负例值
    static let editPluginDualNullIntervalMs: Int = 7_500 // 验证双边 null 仅改元数据时的新采样间隔毫秒数
    static let editPluginUnilateralRustOnlyIntervalMs: Int = 6_000 // 验证 html 为 null 单边改 Rust 时的新采样间隔毫秒数
    static let editPluginCustomVersion: String = "2.4.1" // 验证跨增量编辑与编译自愈保留的自定义语义化版本号
    static let editPluginConfigFieldKey: String = "pollMode" // 验证跨增量编辑保留的自定义配置项键名
    static let editPluginConfigFieldLabel: String = "采样模式" // 验证跨增量编辑保留的自定义配置项展示标签
    static let editPluginConfigFieldDefault: String = "balanced" // 验证跨增量编辑保留的自定义配置项默认值
    static let editPluginConfigFieldOptions: [String] = ["balanced", "aggressive"] // 验证跨增量编辑保留的自定义配置项枚举候选列表
    static let editPluginConfigFieldDescription: String = "控制本地插件采样深度" // 验证跨增量编辑保留的自定义配置项说明文案
    static let editPluginJSONKeyRustSource: String = "rustSource" // 增量编辑草稿 JSON 中的 Rust 源码键名
    static let editPluginJSONKeyHTML: String = "html" // 增量编辑草稿 JSON 中的沙箱前端 HTML 键名
}
