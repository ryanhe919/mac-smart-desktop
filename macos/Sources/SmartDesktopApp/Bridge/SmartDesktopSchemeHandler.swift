// 实现自定义 smartdesktop:// Scheme 静态资源服务与路径穿越安全拦截。
import Foundation
import OSLog
import SmartDesktopCore
import WebKit

/// 表示自定义 Scheme 解析本地画布静态资源时的失败分类。
public enum SchemeAssetError: Error, Sendable, Equatable {
    case invalidRequest
    case forbidden
    case notFound
}

/// 负责向透明 WKWebView 安全提供内嵌画布静态资源的协议处理器。
@MainActor
public final class SmartDesktopSchemeHandler: NSObject, WKURLSchemeHandler {
    private let logger = AppLogger.logger(for: .bridge)
    private let explicitRootDirectory: URL?

    /// 使用可选显式资源根目录初始化自定义 Scheme 处理器。
    public init(rootDirectory: URL? = nil) {
        explicitRootDirectory = rootDirectory
        super.init()
    }

    /// 校验请求协议、主机与路径边界后返回安全的本地静态资源文件地址。
    public func resolveAssetURL(for requestURL: URL) -> Result<URL, SchemeAssetError> {
        guard requestURL.scheme == CoreConstants.customSchemeName,
              requestURL.host == CoreConstants.customSchemeHost else {
            return .failure(.invalidRequest)
        }
        guard !containsUnsafePathSyntax(in: requestURL) else {
            return .failure(.forbidden)
        }
        guard let rootDirectory = locateCanvasRootDirectory() else {
            return .failure(.notFound)
        }
        let relativePath = normalizedRelativePath(from: requestURL)
        let resolvedRoot = rootDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = resolvedRoot
            .appendingPathComponent(relativePath)
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
        guard candidate.path.hasPrefix(rootPrefix) else {
            return .failure(.forbidden)
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            return .failure(.notFound)
        }
        return .success(candidate)
    }

    /// 根据文件扩展名返回对应的 HTTP MIME 类型字符串。
    public static func mimeType(for fileURL: URL) -> String {
        AppConstants.mimeTypesByExtension[fileURL.pathExtension.lowercased()] ?? AppConstants.defaultMimeType
    }

    /// 响应 WKWebView 发出的自定义 Scheme 静态资源加载任务。
    public func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url else {
            finishTask(urlSchemeTask, url: defaultFallbackURL(), statusCode: AppConstants.httpStatusForbidden)
            return
        }
        switch resolveAssetURL(for: requestURL) {
        case let .success(fileURL):
            serveFile(at: fileURL, for: requestURL, task: urlSchemeTask)
        case .failure(.invalidRequest), .failure(.forbidden):
            logger.warning("Blocked unsafe scheme resource request: \(requestURL.path, privacy: .public)")
            finishTask(urlSchemeTask, url: requestURL, statusCode: AppConstants.httpStatusForbidden)
        case .failure(.notFound):
            logger.warning("Scheme resource not found: \(requestURL.path, privacy: .public)")
            finishTask(urlSchemeTask, url: requestURL, statusCode: AppConstants.httpStatusNotFound)
        }
    }

    /// 在 WebView 提前中止资源任务时完成协议回调清理。
    public func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    /// 读取已校验的本地文件并向 WebView 写入成功响应与字节数据。
    private func serveFile(at fileURL: URL, for requestURL: URL, task: any WKURLSchemeTask) {
        do {
            let data = try Data(contentsOf: fileURL)
            let headers = [
                AppConstants.headerContentType: Self.mimeType(for: fileURL),
                AppConstants.headerContentLength: "\(data.count)",
                AppConstants.headerCacheControl: AppConstants.schemeCacheControl,
            ]
            guard let response = HTTPURLResponse(
                url: requestURL,
                statusCode: AppConstants.httpStatusOK,
                httpVersion: AppConstants.httpVersion,
                headerFields: headers
            ) else {
                finishTask(task, url: requestURL, statusCode: AppConstants.httpStatusNotFound)
                return
            }
            task.didReceive(response)
            task.didReceive(data)
            task.didFinish()
        } catch {
            logger.error("Failed reading scheme asset: \(error.localizedDescription, privacy: .public)")
            finishTask(task, url: requestURL, statusCode: AppConstants.httpStatusNotFound)
        }
    }

    /// 向失败的 Scheme 任务返回带状态码的空体响应并结束任务。
    private func finishTask(_ task: any WKURLSchemeTask, url: URL, statusCode: Int) {
        if let response = HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: AppConstants.httpVersion,
            headerFields: [AppConstants.headerCacheControl: AppConstants.schemeCacheControl]
        ) {
            task.didReceive(response)
        }
        task.didReceive(Data())
        task.didFinish()
    }

    /// 按显式注入、应用资源包与开发态相对目录顺序定位画布静态根目录。
    private func locateCanvasRootDirectory() -> URL? {
        if let explicitRootDirectory {
            return explicitRootDirectory
        }
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent(
            AppConstants.canvasBundleSubdirectory,
            isDirectory: true
        ), containsCanvasDirectory(at: bundled) {
            return bundled
        }
        return locateDevelopmentCanvasDirectory()
    }

    /// 沿当前工作目录及其祖先路径查找开发态 canvas/dist 产物目录。
    private func locateDevelopmentCanvasDirectory() -> URL? {
        var current = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        for _ in 0 ... AppConstants.maxAncestorSearchDepth {
            let candidate = current.appendingPathComponent(AppConstants.devCanvasDistRelativePath, isDirectory: true)
            if containsCanvasDirectory(at: candidate) {
                return candidate
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }

    /// 判断候选路径是否为存在的有效目录。
    private func containsCanvasDirectory(at url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// 检测原始或解码后的请求路径中是否包含路径穿越、反斜杠或空字节。
    private func containsUnsafePathSyntax(in requestURL: URL) -> Bool {
        let rawEncodedPath = URLComponents(url: requestURL, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? ""
        let decodedPath = requestURL.path
        let lowerEncoded = rawEncodedPath.lowercased()
        if lowerEncoded.contains("%2e") || lowerEncoded.contains("%5c") || lowerEncoded.contains("%00") {
            return true
        }
        if decodedPath.contains(AppConstants.backslashToken) || decodedPath.contains(AppConstants.nullCharacter) {
            return true
        }
        return requestURL.pathComponents.contains(AppConstants.pathTraversalToken)
    }

    /// 规范化请求路径并将空路径或根路径映射为画布入口文件。
    private func normalizedRelativePath(from requestURL: URL) -> String {
        let rawPath = requestURL.path
        let resolvedPath = rawPath.isEmpty || rawPath == "/" ? CoreConstants.canvasEntryPath : rawPath
        return resolvedPath.hasPrefix("/") ? String(resolvedPath.dropFirst()) : resolvedPath
    }

    /// 构造默认画布入口占位地址供异常响应回退使用。
    private func defaultFallbackURL() -> URL {
        URL(fileURLWithPath: CoreConstants.canvasEntryPath)
    }
}
