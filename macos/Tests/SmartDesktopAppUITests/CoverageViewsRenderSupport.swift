// 提供无头离屏 SwiftUI 渲染、合成鼠标点击交互控件、异步条件等待与测试夹具构造工具。
import AppKit
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 将视图覆盖率根套件并入 CoverageCoreRoot 统一串行执行，避免与离屏 WKWebView 校验抢占主线程。
extension CoverageCoreRoot {
    /// 串联执行全部 CoverageViews 视图覆盖率子套件以避免多离屏窗口并行抢占主线程。
    @Suite(.serialized)
    enum ViewsRoot {}
}

/// 保留 CoverageViewsRoot 别名以供全部视图覆盖率扩展文件复用统一串行根套件。
typealias CoverageViewsRoot = CoverageCoreRoot.ViewsRoot

/// 提供不触发真实系统登录项设置跳转的内存测试替身。
final class CoverageStubLaunchAtLoginService: LaunchAtLoginManaging, @unchecked Sendable {
    private let lock = NSLock()
    private var currentStatus: LaunchAtLoginStatus
    private(set) var openedSettingsCount: Int = 0

    /// 使用初始登录项状态初始化登录项测试替身。
    init(status: LaunchAtLoginStatus = .notRegistered) {
        currentStatus = status
    }

    /// 返回当前模拟的系统登录项注册状态。
    var status: LaunchAtLoginStatus {
        lock.withLock { currentStatus }
    }

    /// 切换模拟的登录项状态并返回更新结果。
    @discardableResult
    func setEnabled(_ enabled: Bool) throws -> LaunchAtLoginStatus {
        lock.withLock {
            currentStatus = enabled ? .enabled : .notRegistered
            return currentStatus
        }
    }

    /// 记录打开系统登录项设置页调用而不唤醒真实系统设置应用。
    func openSystemSettingsLoginItems() {
        lock.withLock { openedSettingsCount += 1 }
    }
}

/// 封装用于覆盖率视图测试的无头渲染宿主、合成交互点击与通用模型夹具工厂。
@MainActor
enum CoverageViewsRenderSupport {
    private static var hasDisabledTermination: Bool = false

    /// 禁用测试进程在最后一个离屏窗口关闭后的 macOS 自动退出行为。
    static func preventAutomaticTermination() {
        guard !hasDisabledTermination else {
            return
        }
        hasDisabledTermination = true
        ProcessInfo.processInfo.disableSuddenTermination()
        ProcessInfo.processInfo.disableAutomaticTermination("SmartDesktopCoverageViewsTests")
    }

    /// 创建并展示离屏 NSWindow 承载目标 SwiftUI 视图，完成布局绘制后执行校验闭包并自动释放窗口。
    static func renderOffscreen(
        _ view: some View,
        isDark: Bool = true,
        reducedTransparency: Bool = false,
        size: NSSize = NSSize(
            width: AppUITestConstants.covViewRenderWidth,
            height: AppUITestConstants.covViewRenderHeight
        ),
        inspect: ((NSWindow, NSView) -> Void)? = nil
    ) {
        let (window, hostingView) = makeOffscreenHost(
            view,
            isDark: isDark,
            reducedTransparency: reducedTransparency,
            size: size,
            shouldOrderFront: inspect != nil
        )
        defer {
            window.orderOut(nil)
            window.close()
        }
        inspect?(window, hostingView)
    }

    /// 创建并展示离屏 NSWindow 承载目标 SwiftUI 视图，在窗口存活期间执行异步校验闭包并自动释放窗口。
    static func renderOffscreenAsync(
        _ view: some View,
        isDark: Bool = true,
        reducedTransparency: Bool = false,
        size: NSSize = NSSize(
            width: AppUITestConstants.covViewRenderWidth,
            height: AppUITestConstants.covViewRenderHeight
        ),
        inspect: @MainActor (NSWindow, NSView) async -> Void
    ) async {
        let (window, hostingView) = makeOffscreenHost(
            view,
            isDark: isDark,
            reducedTransparency: reducedTransparency,
            size: size,
            shouldOrderFront: true
        )
        defer {
            window.orderOut(nil)
            window.close()
        }
        await inspect(window, hostingView)
    }

    /// 构造并完成首次布局绘制的离屏 NSWindow 与 NSHostingView 宿主对。
    private static func makeOffscreenHost(
        _ view: some View,
        isDark: Bool,
        reducedTransparency: Bool,
        size: NSSize,
        shouldOrderFront: Bool
    ) -> (NSWindow, NSView) {
        _ = NSApplication.shared
        preventAutomaticTermination()
        let wrapped = view
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .environment(\.sdReducedTransparency, reducedTransparency)
            .environment(\.sdReducedMotion, reducedTransparency)
            .preferredColorScheme(isDark ? .dark : .light)
        let hostingView = NSHostingView(rootView: wrapped)
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(
                x: AppUITestConstants.covViewOffscreenOrigin,
                y: AppUITestConstants.covViewOffscreenOrigin,
                width: size.width,
                height: size.height
            ),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.contentView = hostingView
        if shouldOrderFront {
            window.orderFront(nil)
        }
        window.layoutIfNeeded()
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        if shouldOrderFront {
            pumpRunLoop(seconds: AppUITestConstants.covViewRunLoopTickSeconds)
        }
        #expect(hostingView.bounds.width > 0)
        #expect(hostingView.bounds.height > 0)
        return (window, hostingView)
    }

    /// 推进主线程 RunLoop 处理待决事件以便 SwiftUI 状态与生命周期钩子完成调度。
    static func pumpRunLoop(seconds: TimeInterval = AppUITestConstants.covViewRunLoopTickSeconds) {
        _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(seconds))
    }

    /// 轮询等待异步条件在限定尝试次数内变为真。
    static func waitUntil(
        maxAttempts: Int = AppUITestConstants.covViewAsyncPollMaxAttempts,
        condition: @MainActor () -> Bool
    ) async -> Bool {
        for _ in 0 ..< maxAttempts {
            if condition() {
                return true
            }
            try? await Task.sleep(nanoseconds: AppUITestConstants.covViewAsyncPollIntervalNs)
        }
        return condition()
    }

    /// 判断目标子视图是否位于 NSScrollView 滚动容器内部以精确区分滚动区与固定底栏控件。
    static func isInsideScrollView(_ view: NSView) -> Bool {
        var cursor: NSView? = view.superview
        while let current = cursor {
            if current is NSScrollView {
                return true
            }
            cursor = current.superview
        }
        return false
    }

    /// 收集视图子树中全部 SwiftUI KeyViewProxy 按钮代理与 AppKit 开关控件（自动跳过文本输入框与下拉菜单）。
    static func collectInteractiveViews(in root: NSView) -> [NSView] {
        var excludedRects: [NSRect] = []
        collectExcludedControlRects(view: root, out: &excludedRects)
        var result: [NSView] = []
        collectInteractiveRecursive(view: root, excludedRects: excludedRects, out: &result)
        return result
    }

    /// 向目标窗口发送一次精确定位于指定子视图中心的合成鼠标按下与抬起事件。
    static func clickView(_ view: NSView, in window: NSWindow) {
        guard !view.isHiddenOrHasHiddenAncestor, view.bounds.width > 0, view.bounds.height > 0 else {
            return
        }
        let center = NSPoint(x: view.bounds.midX, y: view.bounds.midY)
        let winPt = view.convert(center, to: nil)
        let now = ProcessInfo.processInfo.systemUptime
        guard let down = NSEvent.mouseEvent(
                  with: .leftMouseDown,
                  location: winPt,
                  modifierFlags: [],
                  timestamp: now,
                  windowNumber: window.windowNumber,
                  context: nil,
                  eventNumber: 1,
                  clickCount: 1,
                  pressure: 1
              ),
              let up = NSEvent.mouseEvent(
                  with: .leftMouseUp,
                  location: winPt,
                  modifierFlags: [],
                  timestamp: now + 0.01,
                  windowNumber: window.windowNumber,
                  context: nil,
                  eventNumber: 2,
                  clickCount: 1,
                  pressure: 0
              ) else {
            return
        }
        window.sendEvent(down)
        window.sendEvent(up)
        pumpRunLoop(seconds: 0.008)
    }

    /// 按可选窗口坐标过滤条件依次点击容器内全部交互控件并返回实际点击数量。
    @discardableResult
    static func clickInteractiveControls(
        in root: NSView,
        window: NSWindow,
        where predicate: (NSView, NSRect) -> Bool = { _, _ in true }
    ) -> Int {
        let controls = collectInteractiveViews(in: root)
        var clicked = 0
        for control in controls {
            let winRect = control.convert(control.bounds, to: nil)
            if predicate(control, winRect) {
                clickView(control, in: window)
                clicked += 1
            }
        }
        return clicked
    }

    /// 构造指定外观、壁纸色调与降透降动效组合的 ThemeState 夹具。
    static func makeTheme(
        appearance: AppearanceMode = .dark,
        wallpaperTone: WallpaperTone = .dark,
        reducedTransparency: Bool = false
    ) -> ThemeState {
        ThemeState(
            appearance: appearance,
            accentColor: appearance == .dark
                ? AppUITestConstants.covThemeAccentDarkHex
                : AppUITestConstants.covThemeAccentLightHex,
            wallpaperTone: wallpaperTone,
            wallpaperLuminance: appearance == .dark
                ? AppUITestConstants.covThemeDarkLuminance
                : AppUITestConstants.covThemeLightLuminance,
            reducedTransparency: reducedTransparency,
            reducedMotion: reducedTransparency
        )
    }

    /// 构造用于设置视图渲染与视图模型测试的隔离 SettingsViewModel 实例。
    static func makeSettingsViewModel(
        isDark: Bool = true,
        reducedTransparency: Bool = false,
        preferences: UserPreferences = .defaultPreferences(),
        permissionStates: [SystemPermissionID: SystemPermissionState] = MockSystemPermissionService.allGrantedStates(),
        launchAtLoginService: any LaunchAtLoginManaging = CoverageStubLaunchAtLoginService()
    ) -> SettingsViewModel {
        SettingsViewModel(
            theme: makeTheme(
                appearance: isDark ? .dark : .light,
                wallpaperTone: isDark ? .dark : .light,
                reducedTransparency: reducedTransparency
            ),
            windowMode: .desktop,
            isSensingPaused: false,
            preferences: preferences,
            hasGeminiAPIKey: true,
            permissionService: MockSystemPermissionService(baseStates: permissionStates),
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            launchAtLoginService: launchAtLoginService
        )
    }

    /// 构造可自定义运行状态、构建方式、执行引擎、权限与错误文案的 RustPluginSummary 夹具。
    static func makePluginSummary(
        id: String,
        name: String,
        status: PluginRuntimeStatus,
        approvalState: PluginApprovalState,
        enabled: Bool,
        source: PluginSource = .aiGenerated,
        buildKind: PluginBuildKind = .rustcSingle,
        engine: PluginExecutionEngine? = .wasm,
        permissions: PluginPermissions = PluginPermissions(),
        lastError: String? = nil
    ) -> RustPluginSummary {
        RustPluginSummary(
            id: id,
            name: name,
            description: "描述 \(name)",
            version: "1.0.0",
            buildKind: buildKind,
            source: source,
            topics: ["plugin.\(id).metrics"],
            permissions: permissions,
            intervalMs: 5_000,
            approvalState: approvalState,
            enabled: enabled,
            status: status,
            sourceHash: AppUITestConstants.covUpdateSHA256,
            lastError: lastError,
            createdAt: AppUITestConstants.covPresetUpdatedAtMs,
            updatedAt: AppUITestConstants.covPresetUpdatedAtMs,
            executionEngine: engine
        )
    }

    /// 构造用于本地方案库卡片渲染与 ViewModel 测试的 LocalPresetSummary 夹具。
    static func makeLocalPresetSummary(
        id: String,
        name: String,
        description: String? = AppUITestConstants.covPresetDescription,
        fileSizeBytes: Int64 = AppUITestConstants.covPresetSmallBytes,
        pluginCount: Int = 1,
        hasWallpaper: Bool = true,
        includesWidgetState: Bool = true
    ) -> LocalPresetSummary {
        let previewCard = PresetPreviewCardItem(
            id: "card-\(id)",
            title: "核心遥测",
            renderMode: .sandbox,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            locked: true,
            pluginId: pluginCount > 0 ? AppUITestConstants.presetPluginId : nil,
            appearance: WidgetAppearance(preset: .auroraMesh)
        )
        return LocalPresetSummary(
            presetId: id,
            name: name,
            description: description,
            author: AppUITestConstants.covPresetAuthor,
            tags: ["glass"],
            scope: .desktopPreset,
            widgetCount: 3,
            pluginCount: pluginCount,
            hasWallpaper: hasWallpaper,
            includesWidgetState: includesWidgetState,
            fileSizeBytes: fileSizeBytes,
            createdAt: AppUITestConstants.covPresetUpdatedAtMs,
            updatedAt: AppUITestConstants.covPresetUpdatedAtMs,
            fileURL: URL(fileURLWithPath: "/tmp/\(id).sdpreset"),
            previewGrid: makeStandardGrid(),
            previewCards: [previewCard]
        )
    }

    /// 构造标准 12×8 桌面网格配置夹具。
    static func makeStandardGrid(columns: Int = 12, rows: Int = 8) -> GridConfig {
        GridConfig(
            columns: columns,
            rows: rows,
            cellGapPx: 14,
            safePaddingPx: 24,
            maxCoverageRatio: 0.72
        )
    }

    /// 构造带发布说明与体积信息的 AppReleaseInfo 测试夹具。
    static func makeReleaseInfo(
        releaseNotes: String = AppUITestConstants.covUpdateMarkdownNotes,
        sizeBytes: Int64 = AppUITestConstants.covUpdateSizeBytes
    ) -> AppReleaseInfo {
        let version = SemanticVersion(major: 0, minor: 9, patch: 5)
        let fallbackURL = URL(fileURLWithPath: "/")
        return AppReleaseInfo(
            tagName: AppUITestConstants.covUpdateTag,
            version: version,
            title: "SmartDesktop \(AppUITestConstants.covUpdateTag)",
            releaseNotes: releaseNotes,
            htmlURL: URL(string: AppUITestConstants.covUpdateReleaseURL) ?? fallbackURL,
            assetName: "SmartDesktop.zip",
            downloadURL: URL(string: AppUITestConstants.covUpdateAssetURL) ?? fallbackURL,
            assetSizeBytes: sizeBytes,
            expectedSHA256: AppUITestConstants.covUpdateSHA256,
            publishedAt: "2027-01-01T00:00:00Z"
        )
    }

    /// 创建隔离的临时测试目录。
    static func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(AppUITestConstants.covTempDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 收集所有下拉菜单按钮与文本输入框的窗口坐标区域以便排除重叠的键盘焦点代理。
    private static func collectExcludedControlRects(view: NSView, out: inout [NSRect]) {
        if view is NSPopUpButton || view is NSTextField {
            out.append(view.convert(view.bounds, to: nil))
        }
        for subview in view.subviews {
            collectExcludedControlRects(view: subview, out: &out)
        }
    }

    /// 递归遍历 AppKit 视图树提取全部可点击交互代理与非输入、非下拉菜单控件。
    private static func collectInteractiveRecursive(
        view: NSView,
        excludedRects: [NSRect],
        out: inout [NSView]
    ) {
        if view is NSPopUpButton || view is NSTextField {
            return
        }
        let typeName = String(describing: type(of: view))
        let isSwitchOrButton = (view is NSButton) || typeName.contains("Switch")
        if typeName.contains("KeyViewProxy") || isSwitchOrButton {
            let winRect = view.convert(view.bounds, to: nil)
            let overlapsExcluded = excludedRects.contains { $0.intersects(winRect) }
            if !overlapsExcluded {
                out.append(view)
            }
        }
        for subview in view.subviews {
            collectInteractiveRecursive(view: subview, excludedRects: excludedRects, out: &out)
        }
    }
}
