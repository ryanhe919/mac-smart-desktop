// 扩展 CoreTestConstants 定义隐身热键、多屏路由、偏好兼容与画布指令模型测试常量。
import Foundation

/// 扩展核心测试常量以收口第一批优化领域模型与边界测试夹具常量。
extension CoreTestConstants {
    static let expectedStealthPresetCount: Int = 4 // 一键隐身热键枚举预期档位总数
    static let expectedCanvasCommandCount: Int = 2 // 原生画布指令闭合枚举预期总数
    static let expectedCanvasCommandTopic: String = "canvas.command" // 画布控制指令事件主题预期原始值
    static let canvasCommandFieldKey: String = "command" // 画布控制指令载荷字典的唯一指令键名
    static let expectedOpenDrawerRawValue: String = "open_drawer" // 打开历史抽屉指令预期原始值
    static let expectedEnterEditModeRawValue: String = "enter_edit_mode" // 进入编辑模式指令预期原始值
    static let invalidCanvasCommandJSON: String = #"{"command":"toggle_stealth"}"# // 非法画布指令枚举解码负例
    static let missingCanvasCommandJSON: String = "{}" // 缺失必填 command 字段的画布指令解码负例
    static let legacyPreConveniencePrefsJSON: String = """
    {
      "workspaceRoots": ["/tmp/sd-legacy-m3"],
      "preferredEditorId": "cursor",
      "enableProjectGit": true,
      "enableDevPorts": true,
      "enableInbox": true,
      "enableActiveApp": true,
      "enableITerm2": true,
      "hudHotKeyPreset": "control_space",
      "ai": {
        "routeMode": "hybrid",
        "primaryCLI": "antigravity",
        "localProtocol": "ollama",
        "localBaseURL": "http://127.0.0.1:11434",
        "localModel": "qwen2.5-coder:7b",
        "geminiFastModel": "gemini-2.5-flash",
        "geminiProModel": "gemini-2.5-pro"
      },
      "enableChrome": true,
      "hasCompletedOnboarding": true
    }
    """ // 不含隐身热键、镜像自动隐身、HUD 跟随与首选屏幕四个新字段的旧版偏好 JSON
    static let customPreferredDisplayId: UInt32 = 202 // 偏好往返与多屏解析测试使用的外接显示器标识
    static let primaryDisplayId: UInt32 = 101 // 多屏解析测试使用的主显示器标识
    static let disconnectedDisplayId: UInt32 = 999 // 模拟已拔出外接显示器的不存在标识
    static let zeroAreaDisplayId: UInt32 = 303 // 零宽高退化显示器测试标识
    static let primaryDisplayName: String = "Built-in Retina Display" // 主显示器测试名称
    static let secondaryDisplayName: String = "Studio Display" // 外接副屏测试名称
    static let zeroAreaDisplayName: String = "Degenerate Display" // 退化显示器测试名称
    static let displayPrimaryWidth: Double = 1440.0 // 主显示器测试宽度
    static let displayPrimaryHeight: Double = 900.0 // 主显示器测试高度
    static let displayPrimaryVisibleY: Double = 40.0 // 主显示器可用工作区底缘偏移
    static let displayPrimaryVisibleH: Double = 835.0 // 主显示器可用工作区高度
    static let displaySecondaryX: Double = 1440.0 // 外接副屏紧邻主屏右缘的起始横坐标
    static let displaySecondaryWidth: Double = 1920.0 // 外接副屏测试宽度
    static let displaySecondaryHeight: Double = 1080.0 // 外接副屏测试高度
    static let displaySecondaryVisibleH: Double = 1055.0 // 外接副屏可用工作区高度
    static let mouseInsidePrimaryX: Double = 720.0 // 主屏内部光标横坐标
    static let mouseInsidePrimaryY: Double = 450.0 // 主屏内部光标纵坐标
    static let mouseInsideSecondaryX: Double = 2400.0 // 外接副屏内部光标横坐标
    static let mouseInsideSecondaryY: Double = 540.0 // 外接副屏内部光标纵坐标
    static let mouseJustBeforeSeamX: Double = 1439.9 // 主副屏垂直接缝左侧像素横坐标
    static let mouseOnSeamX: Double = 1440.0 // 主副屏垂直接缝重合像素横坐标
    static let mouseOuterRightEdgeX: Double = 3360.0 // 外接副屏最右缘闭区间边界横坐标
    static let mouseOuterTopEdgeY: Double = 1080.0 // 外接副屏最顶缘闭区间边界纵坐标
    static let mouseOutsideAllScreensX: Double = -500.0 // 远离所有显示器范围的越界光标横坐标
    static let mouseOutsideAllScreensY: Double = -500.0 // 远离所有显示器范围的越界光标纵坐标
}
