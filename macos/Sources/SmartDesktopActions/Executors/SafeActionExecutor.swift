// 执行已通过安全边界校验的六类 macOS 原生受控白名单动作。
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

/// 面向 macOS 原生工作区、终端、浏览器、Finder 与剪贴板的安全动作执行器。
@MainActor
public final class SafeActionExecutor: SafeActionExecuting {
    private let actionGuard: ActionPathGuard
    private let logger = AppLogger.logger(for: .actions)

    /// 使用可选路径守卫初始化原生安全动作执行器。
    public init(actionGuard: ActionPathGuard = ActionPathGuard()) {
        self.actionGuard = actionGuard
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

    /// 使用指定或自动探测到的代码编辑器打开项目目录，未命中时回退系统默认打开。
    private func openProjectEditor(at directoryURL: URL, editorId: String?) throws {
        if let appURL = resolveEditorAppURL(preferredId: editorId) {
            let configuration = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([directoryURL], withApplicationAt: appURL, configuration: configuration)
            logger.info("Opened project in editor: \(appURL.lastPathComponent, privacy: .public)")
            return
        }
        guard NSWorkspace.shared.open(directoryURL) else {
            throw SmartDesktopError.actionFailed("Failed to open project directory")
        }
    }

    /// 通过安全转义后的 AppleScript 在 iTerm2 中新建或激活标签页并切换至目标目录。
    private func openInITerm2(at directoryURL: URL) throws {
        let workspace = NSWorkspace.shared
        guard workspace.urlForApplication(withBundleIdentifier: ActionsConstants.iTerm2BundleId) != nil else {
            try openInFallbackTerminal(at: directoryURL)
            return
        }
        let quotedPath = ActionPathGuard.posixShellSingleQuoted(directoryURL.path)
        let cdCommand = "\(ActionsConstants.cdCommandPrefix)\(quotedPath)"
        let escapedCommand = ActionPathGuard.appleScriptStringEscaped(cdCommand)
        let scriptSource = ActionsConstants.iTerm2OpenScriptTemplate.replacingOccurrences(
            of: ActionsConstants.iTerm2CommandPlaceholder,
            with: escapedCommand
        )
        guard let script = NSAppleScript(source: scriptSource) else {
            throw SmartDesktopError.actionFailed("Failed compiling iTerm2 AppleScript")
        }
        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let reason = (errorInfo[ActionsConstants.appleScriptErrorMessageKey] as? String) ?? "AppleScript error"
            logger.warning("iTerm2 automation failed: \(reason, privacy: .public)")
            throw SmartDesktopError.actionFailed("Failed opening directory in iTerm2: \(reason)")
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
        workspace.open([directoryURL], withApplicationAt: terminalURL, configuration: NSWorkspace.OpenConfiguration())
        logger.info("Opened directory in Terminal fallback")
    }

    /// 使用 Google Chrome 或系统默认浏览器打开已校验的 HTTP/HTTPS 网址。
    private func openInChrome(_ url: URL) throws {
        let workspace = NSWorkspace.shared
        if let chromeURL = workspace.urlForApplication(withBundleIdentifier: ActionsConstants.chromeBundleId) {
            workspace.open([url], withApplicationAt: chromeURL, configuration: NSWorkspace.OpenConfiguration())
            logger.info("Opened URL in Google Chrome")
            return
        }
        guard workspace.open(url) else {
            throw SmartDesktopError.actionFailed("Failed opening URL in browser")
        }
    }

    /// 目录直接用 Finder 打开进入，常规文件在 Finder 中高亮选中定位。
    private func revealInFinder(at targetURL: URL, isDirectory: Bool) throws {
        if isDirectory {
            guard NSWorkspace.shared.open(targetURL) else {
                throw SmartDesktopError.actionFailed("Failed opening directory in Finder")
            }
            logger.info("Opened directory in Finder")
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([targetURL])
        logger.info("Revealed file in Finder")
    }

    /// 使用系统默认只读预览打开目标本地文件。
    private func quickLookFile(at fileURL: URL) throws {
        guard NSWorkspace.shared.open(fileURL) else {
            throw SmartDesktopError.actionFailed("Failed previewing file")
        }
        logger.info("Opened file for preview")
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

    /// 按显式配置键、Bundle ID 与本机安装探测顺序解析编辑器应用路径。
    private func resolveEditorAppURL(preferredId: String?) -> URL? {
        let workspace = NSWorkspace.shared
        if let preferredId {
            let bundleId = ActionsConstants.editorBundleIdsByKey[preferredId.lowercased()] ?? preferredId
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
}
