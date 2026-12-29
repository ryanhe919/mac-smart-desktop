// 在单一信任边界执行安全动作能力白名单、本地路径规范化与 URL 协议守卫校验。
import Foundation
import SmartDesktopCore

/// 标识路径守卫校验时对目标文件系统条目类型的期望约束。
public enum ActionPathExpectation: Sendable, Equatable {
    case directory
    case regularFile
    case fileOrDirectory
}

/// 表示已通过能力白名单与安全边界校验的可直接执行强类型原生动作。
public enum ValidatedSafeAction: Sendable, Equatable {
    case openProjectEditor(directoryURL: URL, editorId: String?)
    case openInITerm2(directoryURL: URL)
    case openInChrome(url: URL)
    case revealInFinder(targetURL: URL, isDirectory: Bool)
    case quickLookFile(fileURL: URL)
    case copyText(text: String)
}

/// 负责在动作执行边界一次性完成能力声明校验、路径越界拦截与安全协议检查。
public struct ActionPathGuard: Sendable {
    private let authorizedRootPaths: [String]

    /// 使用可选授权工作区根目录列表初始化安全动作路径守卫。
    public init(authorizedRoots: [URL] = []) {
        authorizedRootPaths = authorizedRoots.map { Self.canonicalPath(for: $0) }
    }

    /// 校验组件能力白名单及参数安全边界并返回强类型已验证安全动作。
    public func validate(
        action: SafeAction,
        capabilities: WidgetCapabilities
    ) throws -> ValidatedSafeAction {
        guard capabilities.actions.contains(action.actionType) else {
            throw SmartDesktopError.capabilityDenied(
                "Widget lacks capability '\(action.actionType.rawValue)'"
            )
        }
        switch action {
        case let .openProjectEditor(projectPath, editorId):
            let resolved = try validatePath(projectPath, expectedKind: .directory)
            return .openProjectEditor(directoryURL: resolved.url, editorId: editorId)
        case let .openInITerm2(directoryPath):
            let resolved = try validatePath(directoryPath, expectedKind: .directory)
            return .openInITerm2(directoryURL: resolved.url)
        case let .openInChrome(rawURL):
            return .openInChrome(url: try validateHTTPURL(rawURL))
        case let .revealInFinder(filePath):
            let resolved = try validatePath(filePath, expectedKind: .fileOrDirectory)
            return .revealInFinder(targetURL: resolved.url, isDirectory: resolved.isDirectory)
        case let .quickLookFile(filePath):
            let resolved = try validatePath(filePath, expectedKind: .regularFile)
            return .quickLookFile(fileURL: resolved.url)
        case let .copyText(text):
            return .copyText(text: try validateClipboardText(text))
        }
    }

    /// 校验并规范化本地绝对路径、检查存在性及可选授权根目录边界。
    public func validatePath(
        _ rawPath: String,
        expectedKind: ActionPathExpectation
    ) throws -> (url: URL, isDirectory: Bool) {
        guard rawPath.hasPrefix(ActionsConstants.pathRootPrefix),
              !containsForbiddenCharacters(rawPath) else {
            throw SmartDesktopError.actionForbidden("Action path must be a safe absolute path")
        }
        let resolvedURL = URL(fileURLWithPath: rawPath).standardizedFileURL.resolvingSymlinksInPath()
        guard isWithinAuthorizedRoots(resolvedURL.path) else {
            throw SmartDesktopError.actionForbidden("Action path is outside authorized workspace roots")
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolvedURL.path, isDirectory: &isDirectory) else {
            throw SmartDesktopError.actionFailed("Target path does not exist on disk")
        }
        try verifyPathKind(isDirectory: isDirectory.boolValue, expectedKind: expectedKind)
        return (resolvedURL, isDirectory.boolValue)
    }

    /// 校验浏览器跳转链接仅允许 HTTP 与 HTTPS 协议且长度在安全阈值内。
    public func validateHTTPURL(_ rawURL: String) throws -> URL {
        guard !rawURL.isEmpty,
              rawURL.count <= ActionsConstants.maxURLCharacterLength,
              !containsForbiddenCharacters(rawURL),
              let parsed = URL(string: rawURL),
              let scheme = parsed.scheme?.lowercased(),
              ActionsConstants.allowedURLSchemes.contains(scheme),
              let host = parsed.host,
              !host.isEmpty else {
            throw SmartDesktopError.actionForbidden("Only valid http:// and https:// URLs are allowed")
        }
        return parsed
    }

    /// 将路径安全包裹为 POSIX 单引号字面量以杜绝 Shell 命令注入。
    public static func posixShellSingleQuoted(_ value: String) -> String {
        let escaped = value.replacingOccurrences(
            of: ActionsConstants.shellSingleQuote,
            with: ActionsConstants.shellEscapedSingleQuote
        )
        return "\(ActionsConstants.shellSingleQuote)\(escaped)\(ActionsConstants.shellSingleQuote)"
    }

    /// 转义字符串中的反斜杠与双引号以便安全嵌入 AppleScript 字符串字面量。
    public static func appleScriptStringEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(
                of: ActionsConstants.appleScriptBackslash,
                with: ActionsConstants.appleScriptEscapedBackslash
            )
            .replacingOccurrences(
                of: ActionsConstants.appleScriptDoubleQuote,
                with: ActionsConstants.appleScriptEscapedDoubleQuote
            )
    }

    /// 校验写入剪贴板的文本非空且未超出协议长度上限。
    private func validateClipboardText(_ text: String) throws -> String {
        guard !text.isEmpty, text.count <= ActionsConstants.maxClipboardTextLength else {
            throw SmartDesktopError.actionForbidden("Clipboard text length out of allowed range")
        }
        return text
    }

    /// 核对目标路径实际目录属性是否满足当前动作的类型要求。
    private func verifyPathKind(isDirectory: Bool, expectedKind: ActionPathExpectation) throws {
        switch expectedKind {
        case .directory:
            guard isDirectory else {
                throw SmartDesktopError.actionForbidden("Target path must be a directory")
            }
        case .regularFile:
            guard !isDirectory else {
                throw SmartDesktopError.actionForbidden("Target path must be a regular file")
            }
        case .fileOrDirectory:
            break
        }
    }

    /// 判断规范化后的路径是否落在已配置的授权根目录范围内。
    private func isWithinAuthorizedRoots(_ path: String) -> Bool {
        guard !authorizedRootPaths.isEmpty else {
            return true
        }
        return authorizedRootPaths.contains { root in
            path == root || path.hasPrefix(root + ActionsConstants.pathRootPrefix)
        }
    }

    /// 检测字符串中是否包含空字节或换行等控制字符。
    private func containsForbiddenCharacters(_ value: String) -> Bool {
        value.contains { ActionsConstants.forbiddenPathCharacters.contains($0) }
    }

    /// 统一规范化并解析目录符号链接路径用于边界前缀匹配。
    private static func canonicalPath(for url: URL) -> String {
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath().path
        if resolved.count > 1 && resolved.hasSuffix(ActionsConstants.pathRootPrefix) {
            return String(resolved.dropLast())
        }
        return resolved
    }
}
