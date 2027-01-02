// 扩展 AppUITestConstants 定义交互闭环桥接、窗口焦点分层、权限复检、引导增量合并与更新分阶段回归常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以收口新增 RPC、拖图直传、8 类浮层聚焦、热键冲突与更新状态回归夹具。
extension AppUITestConstants {
    static let auditReqEnterHUDId: String = "req-audit-enter-hud" // canvas.enterHUD 合法请求标识
    static let auditReqEnterHUDInvalidId: String = "req-audit-enter-hud-bad" // canvas.enterHUD 非法多字段请求标识
    static let auditReqClearPlannerId: String = "req-audit-clear-planner" // canvas.clearPlannerStatus 合法请求标识
    static let auditReqReadyAfterClearId: String = "req-audit-ready-after-clear" // 清零后重新拉取 canvas.ready 请求标识
    static let auditReqInlineValidId: String = "req-audit-inline-valid" // inline_data 合法拖图请求标识
    static let auditReqInlineEmptyId: String = "req-audit-inline-empty" // inline_data 空 Base64 负例请求标识
    static let auditReqInlineBadB64Id: String = "req-audit-inline-badb64" // inline_data 非法 Base64 负例请求标识
    static let auditReqInlineTooSmallId: String = "req-audit-inline-small" // inline_data 低于 1KB 负例请求标识
    static let auditReqInlineTooLargeId: String = "req-audit-inline-large" // inline_data 超出 10MB 负例请求标识
    static let auditReqInlineFakeMagicId: String = "req-audit-inline-fake" // inline_data 伪图像魔数负例请求标识
    static let auditInlineFileName: String = "dropped-sunset.png" // 合法拖图直传文件名夹具
    static let auditInlineInvalidBase64: String = "%%%not-base64%%%" // 无法按 Base64 解码的非法输入夹具
    static let auditInlineTooSmallBytes: Int = 128 // 低于 1KB 最小图像字节阈值的负例体积
    static let auditInlineFakeMagicBytes: Int = 2048 // 满足体积阈值但无合法图像魔数的纯文本字节长度
    static let auditInlineOverMaxBase64ExtraChars: Int = 4 // 超出 Base64 字符上限的额外字符数以触发长度拦截
    static let auditStaleErrorReqId: String = "req-audit-stale-err" // 验证清零前预设残留错误的请求标识
    static let auditStaleErrorMessage: String = "先前规划失败待清除" // 验证清零前预设残留错误的提示文案
    static let auditExpectedFocusableOverlayCount: Int = 8 // 桌面态支持自动聚焦与释放的浮层热区总数
    static let auditExpectedInstantExitCount: Int = 4 // 支持 0ms 瞬时卸载无鬼影的热区标识总数
    static let auditDraggingWidgetKey: String = "w-dragging-card" // 语义分层测试中拖拽提升态组件热区键名
    static let auditPopoverRegionWidth: Double = 304.0 // 侧边 Popover 测试热区宽度像素
    static let auditPopoverRegionHeight: Double = 360.0 // 侧边 Popover 测试热区高度像素
    static let auditScreenWidth: CGFloat = 1440.0 // 窗口与热区回归测试使用的基准屏幕宽度
    static let auditScreenHeight: CGFloat = 900.0 // 窗口与热区回归测试使用的基准屏幕高度
    static let auditReprobedFolderHomePrefix: String = "sd-perm-reprobe-" // 受保护目录拒绝后复检恢复测试目录前缀
    static let auditMissingFolderSubpath: String = "nonexistent-folder-probe" // 验证不存在目录返回 nil 的子路径夹具
    static let auditOnboardingWorkspaceA: String = "/tmp/sd-onboarding-ws-a" // 引导增量合并测试原有工作区路径
    static let auditOnboardingWorkspaceB: String = "/tmp/sd-onboarding-ws-b" // 引导跳过保护测试原有工作区路径
    static let auditOnboardingEditorTag: String = "com.todesktop.230313mzl4w4u92" // 引导测试用户修改的首选编辑器包标识
    static let auditUpdateCheckFailStatus: Int = 503 // 模拟版本检查阶段失败的 HTTP 503 状态码
    static let auditUpdateBadSHA256: String = .init(repeating: "0", count: 64) // 模拟验签阶段失败的错误 SHA-256 摘要
    static let auditUpdateCancelDelayNanos: UInt64 = 500_000_000 // 模拟慢速下载以便在下载态取消的挂起纳秒数
    static let auditUpdatePollStepNanos: UInt64 = 15_000_000 // 轮询等待异步下载切入 downloading 态的步长纳秒
    static let auditUpdatePollMaxSteps: Int = 80 // 轮询等待下载态的最大重试步数
}
