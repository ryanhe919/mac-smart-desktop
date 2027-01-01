// 扩展 AppUITestConstants 收口 canvas.reportLog 桥接路由与诊断运行日志设置页测试常量。
import Foundation

/// 扩展原生外壳测试常量以管理 canvas.reportLog 边界请求与 DiagnosticsView 运行日志状态夹具。
extension AppUITestConstants {
    static let reqCanvasReportLogId: String = "req-canvas-report-log-1" // canvas.reportLog 合法路由请求编号
    static let reqCanvasReportLogBadScopeId: String = "req-canvas-report-log-bad-scope" // 空 scope 越界测试请求编号
    static let reqCanvasReportLogBadMsgId: String = "req-canvas-report-log-bad-msg" // 超长 message 越界测试请求编号
    static let reqCanvasReportLogBadDetailId: String = "req-canvas-report-log-bad-detail" // 超长 detail 越界测试请求编号
    static let canvasReportLogScope: String = "widgets.sandbox" // canvas.reportLog 正例作用域标识
    static let canvasReportLogMessage: String = "Canvas reportLog bridge test marker" // canvas.reportLog 正例消息文本
    static let canvasReportLogDetail: String = "{\"widgetId\":\"w-clock\"}" // canvas.reportLog 正例明细载荷
    static let canvasReportLogBlankScope: String = "   " // 用于触发 scope 非空拦截的空白作用域样本
    static let canvasReportLogOverlongMessageLen: Int = 1_025 // 超过 1024 上限的非法消息长度
    static let canvasReportLogOverlongDetailLen: Int = 2_049 // 超过 2048 上限的非法明细长度
    static let diagnosticsExpectedCategoryCount: Int = 4 // 开发者诊断页分段筛选器预期全部分类总数
    static let diagnosticsSampleTimestampMs: Int64 = 1_798_610_500_000 // 运行日志设置页测试样本时间戳
    static let diagnosticsSampleInfoMsg: String = "Canvas hydrated cleanly" // 运行日志设置页常规信息测试样本
    static let diagnosticsSampleErrorMsg: String = "Bridge decode failure" // 运行日志设置页错误告警测试样本
}
