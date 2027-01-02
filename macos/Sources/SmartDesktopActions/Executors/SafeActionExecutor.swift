// 执行已通过安全边界校验的六类 macOS 原生受控白名单动作，并支持标签页复用与原生预览。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 抽象执行已校验原生安全动作的外部系统交互依赖接口。
@MainActor
public protocol SafeActionExecuting: AnyObject {
    /// 执行单条已通过安全边界校验的强类型受控动作。
    func execute(_ action: ValidatedSafeAction) throws
}

/// 面向 macOS 原生工作区、终端、浏览器、Finder、Quick Look 与剪贴板的安全动作执行器。
@MainActor
public final class SafeActionExecutor: SafeActionExecuting {
    public var defaultPreferredEditorId: String?
    public var reuseITerm2Tabs: Bool
    public var reuseChromeTabs: Bool

    private let actionGuard: ActionPathGuard
    private let tabReuseCoordinator: SmartTabReuseCoordinator
    private let quickLookPresenter: any QuickLookPresenting
    private let isAppRunningProvider: @Sendable (String) -> Bool
    private let workspaceOpener: (@MainActor (URL, URL?) -> Bool)?
    private let logger = AppLogger.logger(for: .actions)

    /// 使用路径守卫、默认编辑器与外部 I/O 依赖初始化原生安全动作执行器。
    public init(
        actionGuard: ActionPathGuard = ActionPathGuard(),
        defaultPreferredEditorId: String? = nil,
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        quickLookPresenter: any QuickLookPresenting = NativeQuickLookPresenter(),
        isAppRunningProvider: @escaping @Sendable (String) -> Bool = SafeActionExecutor.isAppCurrentlyRunning,
        workspaceOpener: (@MainActor (URL, URL?) -> Bool)? = nil,
        reuseITerm2Tabs: Bool = false,
        reuseChromeTabs: Bool = false
    ) {
        self.actionGuard = actionGuard
        self.defaultPreferredEditorId = defaultPreferredEditorId
        tabReuseCoordinator = SmartTabReuseCoordinator(processRunner: processRunner)
        self.quickLookPresenter = quickLookPresenter
        self.isAppRunningProvider = isAppRunningProvider
        self.workspaceOpener = workspaceOpener
        self.reuseITerm2Tabs = reuseITerm2Tabs
        self.reuseChromeTabs = reuseChromeTabs
    }

    /// 检测指定 Bundle Identifier 的 macOS 应用当前是否处于活跃运行状态。
    public nonisolated static func isAppCurrentlyRunning(_ bundleId: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == bundleId && !$0.isTerminated
        }
    }

    /// 优先选用动作显式指定的编辑器标识，缺省时回退用户偏好默认编辑器标识。
    public static func effectiveEditorId(actionEditorId: String?, preferredEditorId: String?) -> String? {
        if let actionEditorId, !actionEditorId.isEmpty {
            return actionEditorId
        }
        if let preferredEditorId, !preferredEditorId.isEmpty {
            return preferredEditorId
        }
        return nil
    }

    /// 等待当前全部异步 AppleScript 标签页复用与回退任务执行完毕。
    public func waitForPendingAutomation() async {
        await tabReuseCoordinator.waitForPendingTasks()
    }

    /// 一次性校验组件能力与安全边界后执行原始受控动作。
    public func execute(action: SafeAction, capabilities: WidgetCapabilities) throws {
        let validated = try actionGuard.validate(action: action, capabilities: capabilities)
        try execute(validated)
    }

    /// 直接分发并执行已通过安全边界校验的强类型原生安全动作。
    public func execute(_ action: ValidatedSafeAction) throws {
        switch action {
        case let .openProjectEditor(directoryURL, editorId):
            try openProjectEditor(at: directoryURL, editorId: editorId)
        case let .openInITerm2(directoryURL):
            try openInITerm2(at: directoryURL)
        case let .openInChrome(url):
            try openInChrome(url)
        case let .revealInFinder(targetURL, isDirectory):
            try revealInFinder(at: targetURL, isDirectory: isDirectory)
        case let .quickLookFile(fileURL):
            try quickLookFile(at: fileURL)
        case let .copyText(text):
            try copyTextToPasteboard(text)
        }
    }

    /// 使用指定、用户偏好或自动探测到的受信任代码编辑器打开项目目录，未命中时回退系统默认打开。
    private func openProjectEditor(at directoryURL: URL, editorId: String?) throws {
        let effectiveId = Self.effectiveEditorId(
            actionEditorId: editorId,
            preferredEditorId: defaultPreferredEditorId
        )
        if let appURL = try resolveEditorAppURL(preferredId: effectiveId) {
            guard openWithWorkspace(targetURL: directoryURL, applicationURL: appURL) else {
                throw SmartDesktopError.actionFailed("Failed to open project in editor")
            }
            logger.info("Opened project in editor: \(appURL.lastPathComponent, privacy: .public)")
            return
        }
        guard openWithWorkspace(targetURL: directoryURL, applicationURL: nil) else {
            throw SmartDesktopError.actionFailed("Failed to open project directory")
        }
    }

    /// 在开启复用且 iTerm2 运行时优先聚焦匹配目录会话，否则回退工作区打开终端目录。
    private func openInITerm2(at directoryURL: URL) throws {
        if reuseITerm2Tabs, isAppRunningProvider(ActionsConstants.iTerm2BundleId) {
            tabReuseCoordinator.focusTabOrFallback(
                script: ActionsConstants.iTerm2FocusTabAppleScript,
                argument: directoryURL.path,
                appLabel: ActionsConstants.iTerm2LogLabel
            ) { [weak self] in
                self?.runITerm2FallbackLoggingErrors(at: directoryURL)
            }
            return
        }
        try openInITerm2ViaWorkspace(at: directoryURL)
    }

    /// 在异步复用未命中后于主线程执行 iTerm2 工作区回退打开并记录潜在错误。
    private func runITerm2FallbackLoggingErrors(at directoryURL: URL) {
        do {
            try openInITerm2ViaWorkspace(at: directoryURL)
        } catch {
            logger.error("Fallback opening iTerm2 failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 通过系统工作区在 iTerm2 中打开目标目录，未安装时回退 macOS 自带终端。
    private func openInITerm2ViaWorkspace(at directoryURL: URL) throws {
        let workspace = NSWorkspace.shared
        guard let iTerm2URL = workspace.urlForApplication(
            withBundleIdentifier: ActionsConstants.iTerm2BundleId
        ) else {
            try openInFallbackTerminal(at: directoryURL)
            return
        }
        guard openWithWorkspace(targetURL: directoryURL, applicationURL: iTerm2URL) else {
            throw SmartDesktopError.actionFailed("Failed opening directory in iTerm2")
        }
        logger.info("Opened directory in iTerm2")
    }

    /// 在未安装 iTerm2 时回退至 macOS 自带终端打开目录。
    private func openInFallbackTerminal(at directoryURL: URL) throws {
        let workspace = NSWorkspace.shared
        guard let terminalURL = workspace.urlForApplication(
            withBundleIdentifier: ActionsConstants.terminalBundleId
        ) else {
            throw SmartDesktopError.actionFailed("No supported terminal application installed")
        }
        guard openWithWorkspace(targetURL: directoryURL, applicationURL: terminalURL) else {
            throw SmartDesktopError.actionFailed("Failed opening directory in Terminal fallback")
        }
        logger.info("Opened directory in Terminal fallback")
    }

    /// 在开启复用且 Chrome 运行时优先聚焦已有匹配标签页，否则通过工作区打开目标链接。
    private func openInChrome(_ url: URL) throws {
        if reuseChromeTabs, isAppRunningProvider(ActionsConstants.chromeBundleId) {
            tabReuseCoordinator.focusTabOrFallback(
                script: ActionsConstants.chromeFocusTabAppleScript,
                argument: url.absoluteString,
                appLabel: ActionsConstants.chromeLogLabel
            ) { [weak self] in
                self?.runChromeFallbackLoggingErrors(url)
            }
            return
        }
        try openInChromeViaWorkspace(url)
    }

    /// 在异步复用未命中后于主线程执行 Chrome 工作区回退打开并记录潜在错误。
    private func runChromeFallbackLoggingErrors(_ url: URL) {
        do {
            try openInChromeViaWorkspace(url)
        } catch {
            logger.error("Fallback opening Chrome failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 使用 Google Chrome 或系统默认浏览器打开已校验的 HTTP/HTTPS 网址。
    private func openInChromeViaWorkspace(_ url: URL) throws {
        let chromeURL = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: ActionsConstants.chromeBundleId
        )
        guard openWithWorkspace(targetURL: url, applicationURL: chromeURL) else {
            throw SmartDesktopError.actionFailed("Failed opening URL in browser")
        }
        logger.info("Opened URL in browser")
    }

    /// 目录显式交由访达打开进入，常规文件及应用包在访达中高亮选中定位。
    private func revealInFinder(at targetURL: URL, isDirectory: Bool) throws {
        if isDirectory {
            let finderURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: ActionsConstants.finderBundleId
            )
            if finderURL != nil || workspaceOpener != nil {
                guard openWithWorkspace(targetURL: targetURL, applicationURL: finderURL) else {
                    throw SmartDesktopError.actionFailed("Failed opening directory in Finder")
                }
                logger.info("Opened directory in Finder")
                return
            }
        }
        NSWorkspace.shared.activateFileViewerSelecting([targetURL])
        logger.info("Revealed file in Finder")
    }

    /// 委托原生 Quick Look 预览器即时悬浮预览目标本地文件。
    private func quickLookFile(at fileURL: URL) throws {
        try quickLookPresenter.previewFile(at: fileURL)
        logger.info("Triggered Quick Look file preview")
    }

    /// 将已校验文本写入 macOS 系统通用剪贴板。
    private func copyTextToPasteboard(_ text: String) throws {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            throw SmartDesktopError.actionFailed("Failed writing text to clipboard")
        }
        logger.info("Copied text to clipboard")
    }

    /// 通过可注入工作区打开闭包或系统 NSWorkspace 打开目标文件或网址。
    private func openWithWorkspace(targetURL: URL, applicationURL: URL?) -> Bool {
        if let workspaceOpener {
            return workspaceOpener(targetURL, applicationURL)
        }
        if let applicationURL {
            NSWorkspace.shared.open(
                [targetURL],
                withApplicationAt: applicationURL,
                configuration: NSWorkspace.OpenConfiguration()
            )
            return true
        }
        return NSWorkspace.shared.open(targetURL)
    }

    /// 校验显式编辑器标识后按预设键、白名单包标识与本机安装探测顺序解析受信任编辑器应用路径。
    private func resolveEditorAppURL(preferredId: String?) throws -> URL? {
        let workspace = NSWorkspace.shared
        if let preferredId {
            let bundleId = try actionGuard.validateEditorId(
                preferredId,
                additionalAllowedIds: allowedDefaultEditorIds()
            )
            if let explicitURL = workspace.urlForApplication(withBundleIdentifier: bundleId) {
                return explicitURL
            }
        }
        for candidateId in ActionsConstants.editorProbeOrder {
            if let detectedURL = workspace.urlForApplication(withBundleIdentifier: candidateId) {
                return detectedURL
            }
        }
        return workspace.urlForApplication(withBundleIdentifier: ActionsConstants.defaultEditorBundleId)
    }

    /// 提取用户当前配置的默认编辑器标识作为附加允许集合供编辑器白名单校验使用。
    private func allowedDefaultEditorIds() -> Set<String> {
        guard let raw = defaultPreferredEditorId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return []
        }
        return [raw]
    }
}
