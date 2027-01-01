// 扩展 LLMTestConstants 收口 OpenAI 与 Codex 严格 JSON Schema 守卫及能力向后兼容测试常量。
import Foundation

/// 扩展大模型测试常量以集中管理严格 Schema 递归校验关键字、负例夹具与能力解码样本。
extension LLMTestConstants {
    static let expectedStrictJSONSchemaCount: Int = 9 // SmartDesktopLLM 需纳入严格模式守卫的全部 JSON Schema 常量总数
    static let schemaNameVisualCritique: String = "visualCritiqueJSONSchema" // 视觉审校严格 Schema 名称标识
    static let schemaNameLayoutDesign: String = "layoutDesignJSONSchema" // AI 桌面布局规划严格 Schema 名称标识
    static let schemaNameGeneratedWidgetDraft: String = "generatedWidgetDraftJSONSchema" // 组件草稿生成严格 Schema 名称标识
    static let schemaNameContextBrief: String = "contextBriefJSONSchema" // 上下文简报严格 Schema 名称标识
    static let schemaNameAgentStepDecision: String = "agentStepDecisionJSONSchema" // 对话 Agent 单步决策严格 Schema 名称标识
    static let schemaNameRustPluginGeneration: String = "rustPluginGenerationJSONSchema" // Rust 插件生成严格 Schema 名称标识
    static let schemaNameRustPluginEdit: String = "rustPluginEditJSONSchema" // Rust 插件增量编辑严格 Schema 名称标识
    static let schemaNameWallpaperCLIOutput: String = "wallpaperCLIOutputJSONSchema" // CLI 壁纸生图输出严格 Schema 名称标识
    static let schemaNameVisualCritiqueDesktop: String = "visualCritiqueDesktopJSONSchema" // 整桌壁纸视觉审校严格 Schema 名称标识

    static let jsonSchemaKeyType: String = "type" // JSON Schema 节点类型字段键名
    static let jsonSchemaTypeObject: String = "object" // JSON Schema 对象类型名称值
    static let jsonSchemaKeyProperties: String = "properties" // JSON Schema 对象属性表键名
    static let jsonSchemaKeyRequired: String = "required" // JSON Schema 对象必填键列表键名
    static let jsonSchemaKeyAdditionalProperties: String = "additionalProperties" // JSON Schema 额外属性约束键名
    static let jsonSchemaKeyDescription: String = "description" // JSON Schema 属性描述说明键名
    static let jsonSchemaKeyItems: String = "items" // JSON Schema 数组元素子定义键名
    static let jsonSchemaKeyCapabilities: String = "capabilities" // 组件草稿能力对象属性名
    static let jsonSchemaKeyPluginSubscriptions: String = "pluginSubscriptions" // 组件插件主题订阅属性名
    static let jsonSchemaKeyRustSource: String = "rustSource" // Rust 插件草稿源码属性名
    static let jsonSchemaKeyHTML: String = "html" // Rust 插件草稿沙箱前端 HTML 属性名
    static let rustSchemaDescribedPropertyKeys: [String] = [
        "subscriptions",
        "storage",
        "dataContract",
        "commandContract",
    ] // Rust 插件生成与编辑 Schema 中必须包含非空 description 约束说明的关键字段列表
    static let rustPromptBuiltInSubscriptionsMarkers: [String] = [
        "ONLY built-in signal topics",
        "NEVER put `plugin.<pluginId>.<metric>` in `subscriptions`",
    ] // Rust 插件系统提示词必须显式声明 subscriptions 仅限内置主题的守卫词条
    static let rustPromptBooleanStorageMarkers: [String] = [
        "`storage`: boolean",
        "NEVER an array `[]`",
    ] // Rust 插件系统提示词必须显式声明 storage 为布尔或 null 禁传数组的守卫词条
    static let jsonSchemaNullableStringTypes: [String] = [
        "string",
        "null",
    ] // 增量编辑允许单边置空透传的可空字符串联合类型数组
    static let jsonSchemaMapSubschemaKeys: [String] = [
        "properties",
        "$defs",
        "definitions",
        "patternProperties",
        "dependentSchemas",
    ] // JSON Schema 中值为映射表且内含子 Schema 的关键字列表
    static let jsonSchemaArraySubschemaKeys: [String] = [
        "anyOf",
        "oneOf",
        "allOf",
        "prefixItems",
    ] // JSON Schema 中值为数组且内含子 Schema 分支的关键字列表
    static let jsonSchemaSingleSubschemaKeys: [String] = [
        "not",
        "if",
        "then",
        "else",
    ] // JSON Schema 中值为单个子 Schema 对象的关键字列表

    static let strictGuardFixtureMissingRequiredName: String = "missingRequiredFixture" // 缺失 required 键负例 Schema 名称
    static let strictGuardFixtureOpenObjectName: String = "openAdditionalPropsFixture" // 缺少 additionalProperties=false 负例名称
    static let strictGuardFixtureMissingRequiredSchema: String = """
    {"type":"object","additionalProperties":false,"required":["capabilities"],"properties":{"capabilities":{\
    "type":"object","additionalProperties":false,"required":["subscriptions","actions","storage"],\
    "properties":{"subscriptions":{"type":"array","items":{"type":"string"}},"pluginSubscriptions":{\
    "anyOf":[{"type":"null"},{"type":"array","items":{"type":"string"}}]},"actions":{"type":"array",\
    "items":{"type":"string"}},"storage":{"type":"boolean"}}}}}
    """ // 模拟历史遗漏 pluginSubscriptions 在 required 中的负例 Schema 文本
    static let strictGuardFixtureOpenObjectSchema: String = """
    {"type":"object","additionalProperties":false,"required":["nested"],"properties":{"nested":{"anyOf":[\
    {"type":"null"},{"type":"object","additionalProperties":true,"required":["id"],"properties":{"id":{\
    "type":"string"}}}]}}}
    """ // 模拟嵌套分支内对象未关闭 additionalProperties 的负例 Schema 文本

    static let capsExpectedPluginTopics: [String] = [
        "plugin.sys.cpu",
        "plugin.sys.mem",
    ] // 验证非空 pluginSubscriptions 准确解码与往返保真的预期主题数组
    static let capsExpectedSinglePluginTopic: String = "plugin.sys.cpu" // 完整草稿样本预期解码的单个插件订阅主题
    static let capsNullPluginSubscriptionsJSON: String = """
    {"subscriptions":["system.time"],"pluginSubscriptions":null,"actions":["copy_text"],"storage":false}
    """ // 严格模式模型显式返回 pluginSubscriptions 为 null 的能力声明 JSON 样本
    static let capsEmptyArrayPluginSubscriptionsJSON: String = """
    {"subscriptions":["system.time"],"pluginSubscriptions":[],"actions":["copy_text"],"storage":false}
    """ // 返回空数组 pluginSubscriptions 应归一化为 nil 的能力声明 JSON 样本
    static let capsNonEmptyPluginSubscriptionsJSON: String = """
    {"subscriptions":["projects.recent"],"pluginSubscriptions":["plugin.sys.cpu","plugin.sys.mem"],\
    "actions":["open_project_editor"],"storage":true}
    """ // 携带非空 pluginSubscriptions 数组的组件能力声明 JSON 样本
    static let capsLegacyMissingPluginSubscriptionsJSON: String = """
    {"subscriptions":["ports.listening"],"actions":["open_in_chrome"],"storage":false}
    """ // 不含 pluginSubscriptions 键的历史版本组件能力声明 JSON 样本

    static let draftNullPluginSubscriptionsJSON: String = """
    {"title":"严格模式空插件订阅时钟","renderMode":"sandbox","sizeHint":"S",\
    "capabilities":{"subscriptions":["system.time"],"pluginSubscriptions":null,"actions":["copy_text"],"storage":false},\
    "spec":null,"sandboxHtml":"<div class=\\"sd-widget-root\\"><span id=\\"t\\">--</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(d){document.getElementById('t').textContent=d.isoDate;});</script>",\
    "rationale":"strict schema null pluginSubscriptions"}
    """ // 含 pluginSubscriptions 为 null 的完整沙箱组件草稿 JSON 样本
    static let draftNonEmptyPluginSubscriptionsJSON: String = """
    {"title":"插件温度仪表","renderMode":"sandbox","sizeHint":"S",\
    "capabilities":{"subscriptions":["system.time"],"pluginSubscriptions":["plugin.sys.cpu"],"actions":[],"storage":false},\
    "spec":null,"sandboxHtml":"<div class=\\"sd-widget-root\\"><span id=\\"p\\">--</span></div>\
    <script>window.SmartDesktop.subscribe('plugin.sys.cpu',function(d){document.getElementById('p').textContent=String(d);});</script>",\
    "rationale":"strict schema non-empty pluginSubscriptions"}
    """ // 含非空 pluginSubscriptions 数组的完整沙箱组件草稿 JSON 样本
    static let draftLegacyMissingPluginSubscriptionsJSON: String = """
    {"title":"历史无插件字段时钟","renderMode":"sandbox","sizeHint":"S",\
    "capabilities":{"subscriptions":["system.time"],"actions":["copy_text"],"storage":false},\
    "spec":null,"sandboxHtml":"<div class=\\"sd-widget-root\\"><span id=\\"l\\">--</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(d){document.getElementById('l').textContent=d.isoDate;});</script>",\
    "rationale":"legacy missing pluginSubscriptions"}
    """ // 历史省略 pluginSubscriptions 键的完整沙箱组件草稿 JSON 样本
}
