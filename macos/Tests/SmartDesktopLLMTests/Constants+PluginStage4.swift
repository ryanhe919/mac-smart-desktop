// 扩展 LLMTestConstants 定义 Stage 4 commandContract 与 samplePayloads 映射测试常量。
import Foundation

/// 扩展大模型测试常量以收口 Stage 4 双向指令契约与样本载荷映射验证夹具。
extension LLMTestConstants {
    static let stage4MapPluginId: String = "s4-thermal" // Stage 4 映射测试合法插件标识
    static let stage4MapTopic: String = "plugin.s4-thermal.metrics" // Stage 4 映射测试合法信号主题
    static let stage4MapCmdRefresh: String = "refresh_now" // 首条合法双向指令名
    static let stage4MapCmdReset: String = "reset_peak" // 第二条合法写操作指令名
    static let stage4MapCmdInvalid: String = "BadCmd" // 应被 makeManifest 过滤的非法大写指令名
    static let stage4MapRefreshLabel: String = "立即刷新" // 首条指令中文展示标签
    static let stage4MapResetLabel: String = "重置峰值" // 第二条指令中文展示标签
    static let stage4MapResetDesc: String = "清空历史最高温度记录" // 第二条指令说明文案
    static let stage4MapSampleTemp: Double = 58.2 // 样本载荷温度浮点值
    static let stage4MapSamplePeak: Int64 = 72 // 样本载荷峰值温度整数值
    static let stage4MapRustSource: String = """
    use sd_plugin_sdk::{json, Context, JsonValue, Plugin, PluginError};

    struct ThermalPlugin;

    impl Plugin for ThermalPlugin {
        fn init(_ctx: &mut Context) -> Result<Self, PluginError> {
            Ok(Self)
        }

        fn on_tick(&mut self, ctx: &mut Context) -> Result<(), PluginError> {
            ctx.emit("plugin.s4-thermal.metrics", json!({ "tempC": 58.2, "peakC": 72 }))
        }

        fn on_command(&mut self, cmd: &str, _params: &JsonValue, _ctx: &mut Context) -> Result<JsonValue, PluginError> {
            match cmd {
                "refresh_now" => Ok(json!({ "tempC": 58.2 })),
                "reset_peak" => Ok(json!({ "peakC": 58 })),
                _ => Err(PluginError::unknown_command(cmd)),
            }
        }
    }

    sd_plugin_sdk::run!(ThermalPlugin);
    """ // 符合跨端契约与三层静态守卫的 Stage 4 双向插件 Rust 源码
    static let stage4MapHTML: String = """
    <div class="sd-bento-grid">
      <div class="sd-bento-tile">
        <span class="sd-sub-label">温度</span>
        <div class="sd-hero-value sd-mono-tabular" id="temp">--</div>
        <div class="sd-sub-label sd-mono-tabular" id="peak">--</div>
      </div>
      <button type="button" id="refreshBtn" class="sd-glass-pill">刷新</button>
      <button type="button" id="resetBtn" class="sd-glass-pill">重置</button>
    </div>
    <script>
      window.SmartDesktop.subscribe('plugin.s4-thermal.metrics', function(data) {
        document.getElementById('temp').textContent = String(data.tempC);
        document.getElementById('peak').textContent = String(data.peakC);
      });
      document.getElementById('refreshBtn').addEventListener('click', function() {
        window.SmartDesktop.plugin.invoke('refresh_now', {});
      });
      document.getElementById('resetBtn').addEventListener('click', function() {
        window.SmartDesktop.plugin.invoke('reset_peak', {});
      });
    </script>
    """ // 完整消费双字段与双指令的合规 Stage 4 沙箱组件 HTML
}
