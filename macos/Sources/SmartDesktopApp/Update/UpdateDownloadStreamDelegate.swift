// 基于 URLSessionDataDelegate 实现分块直写磁盘、逐跳重定向拦截与协程协同取消的流式更新下载代理。
import Foundation
import SmartDesktopCore

/// 封装单个更新下载任务在分块写入或完成阶段的外部回调动作。
private enum StreamChunkAction {
    case none
    case reportProgress(Double)
    case abort(error: any Error, continuation: CheckedContinuation<URL, any Error>?, task: URLSessionDataTask?)
}

/// 封装更新下载任务终止时需在锁外执行的续体恢复结果。
private enum StreamCompletionAction {
    case ignore
    case success(URL, CheckedContinuation<URL, any Error>?)
    case failure(any Error, CheckedContinuation<URL, any Error>?)
}

/// 通过分块流式写入 FileHandle、逐跳重定向守卫与原子取消控制执行安全更新包下载。
final class UpdateDownloadStreamDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let maxBytes: Int64
    private let onProgress: @Sendable (Double) -> Void
    private let redirectGuard = UpdateRedirectGuard(allowAPIGitHub: false)
    private let lock = NSLock()

    private var dataTask: URLSessionDataTask?
    private var continuation: CheckedContinuation<URL, any Error>?
    private var tempURL: URL?
    private var fileHandle: FileHandle?
    private var expectedLength: Int64 = 0
    private var receivedBytes: Int64 = 0
    private var lastReportedProgress: Double = 0
    private var isFinished: Bool = false
    private var isCancelled: Bool = false

    /// 使用最大字节数上限与下载进度回调初始化流式分块下载代理。
    init(maxBytes: Int64, onProgress: @escaping @Sendable (Double) -> Void) {
        self.maxBytes = maxBytes
        self.onProgress = onProgress
        super.init()
    }

    /// 绑定续体与底层数据任务并在未提前取消时挂载代理并启动下载。
    func start(task: URLSessionDataTask, continuation: CheckedContinuation<URL, any Error>) {
        let alreadyCancelled: Bool = lock.withLock {
            if isCancelled {
                isFinished = true
                return true
            }
            dataTask = task
            self.continuation = continuation
            return false
        }
        if alreadyCancelled {
            task.cancel()
            continuation.resume(throwing: CancellationError())
            return
        }
        task.delegate = self
        task.resume()
    }

    /// 响应协程取消，立即中止网络任务、清理半成品临时文件并唤醒挂起续体。
    func cancelFromTask() {
        let (taskToCancel, pendingContinuation): (URLSessionDataTask?, CheckedContinuation<URL, any Error>?) =
            lock.withLock {
                isCancelled = true
                let activeTask = dataTask
                dataTask = nil
                guard !isFinished else {
                    return (activeTask, nil)
                }
                isFinished = true
                closeAndDeleteTempFileLocked()
                let activeContinuation = continuation
                continuation = nil
                return (activeTask, activeContinuation)
            }
        taskToCancel?.cancel()
        pendingContinuation?.resume(throwing: CancellationError())
    }

    /// 将每一跳 HTTP 重定向交由逐跳重定向守卫校验以阻断非受信任主机与明文降级。
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        redirectGuard.urlSession(
            session,
            task: task,
            willPerformHTTPRedirection: response,
            newRequest: request,
            completionHandler: completionHandler
        )
    }

    /// 校验响应头、最终受信任域、状态码与预期体积上限，通过后创建受控临时文件并放行流式接收。
    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        if let validationError = validateHTTPResponse(response) {
            finishWithError(validationError)
            completionHandler(.cancel)
            return
        }
        let expected = response.expectedContentLength
        let openError = openTempFileLockedIfActive(expectedLength: expected)
        if let openError {
            finishWithError(openError)
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    /// 将网络层送达的完整数据分块直接写入 FileHandle，强制执行体积上限并节流汇报进度。
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let action: StreamChunkAction = lock.withLock {
            guard !isFinished, !isCancelled, let handle = fileHandle else {
                return .none
            }
            receivedBytes += Int64(data.count)
            if receivedBytes > maxBytes {
                return abortLocked(error: SmartDesktopError.actionFailed(UpdateSettingsText.errorArchiveTooLarge))
            }
            do {
                try handle.write(contentsOf: data)
            } catch {
                return abortLocked(error: error)
            }
            guard expectedLength > 0 else {
                return .none
            }
            let ratio = min(1.0, max(0.0, Double(receivedBytes) / Double(expectedLength)))
            guard ratio - lastReportedProgress >= AppConstants.updateProgressEmitStep else {
                return .none
            }
            lastReportedProgress = ratio
            return .reportProgress(ratio)
        }
        switch action {
        case .none:
            return
        case let .reportProgress(ratio):
            onProgress(ratio)
        case let .abort(error, pendingContinuation, activeTask):
            activeTask?.cancel()
            pendingContinuation?.resume(throwing: error)
        }
    }

    /// 在传输完成或出错时关闭文件句柄、清理失败残留并唯一一次恢复挂起续体。
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let action: StreamCompletionAction = lock.withLock {
            guard !isFinished else {
                return .ignore
            }
            isFinished = true
            dataTask = nil
            closeFileHandleLocked()
            let pendingContinuation = continuation
            continuation = nil
            return resolveCompletionLocked(error: error, continuation: pendingContinuation)
        }
        switch action {
        case .ignore:
            return
        case let .success(url, pendingContinuation):
            onProgress(1.0)
            pendingContinuation?.resume(returning: url)
        case let .failure(finalError, pendingContinuation):
            pendingContinuation?.resume(throwing: finalError)
        }
    }

    /// 校验响应类型、重定向拦截标志、最终受信任域、HTTP 状态码与预期长度上限。
    private func validateHTTPResponse(_ response: URLResponse) -> (any Error)? {
        guard !redirectGuard.didRejectUntrustedRedirect else {
            return SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            return SmartDesktopError.actionFailed(UpdateSettingsText.errorNetwork)
        }
        guard let finalURL = httpResponse.url, GitHubReleaseParser.isTrustedUpdateURL(finalURL) else {
            return SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect)
        }
        guard (CoreConstants.updateHTTPStatusOKMin ... CoreConstants.updateHTTPStatusOKMax)
            .contains(httpResponse.statusCode) else {
            return SmartDesktopError.actionFailed(
                String(format: UpdateSettingsText.errorServerFormat, httpResponse.statusCode)
            )
        }
        if httpResponse.expectedContentLength > maxBytes {
            return SmartDesktopError.actionFailed(UpdateSettingsText.errorArchiveTooLarge)
        }
        return nil
    }

    /// 在活动未取消状态下创建受控临时压缩包文件并打开可写 FileHandle。
    private func openTempFileLockedIfActive(expectedLength: Int64) -> (any Error)? {
        lock.withLock {
            guard !isFinished, !isCancelled else {
                return CancellationError()
            }
            let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(
                "\(AppConstants.updateStagingDirectoryPrefix)\(UUID().uuidString)\(AppConstants.updateDownloadFileSuffix)"
            )
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
            do {
                fileHandle = try FileHandle(forWritingTo: fileURL)
                tempURL = fileURL
                self.expectedLength = expectedLength
                return nil
            } catch {
                try? FileManager.default.removeItem(at: fileURL)
                return error
            }
        }
    }

    /// 在锁外以指定错误终止当前下载并安全恢复等待中的续体。
    private func finishWithError(_ error: any Error) {
        let pendingContinuation: CheckedContinuation<URL, any Error>? = lock.withLock {
            guard !isFinished else {
                return nil
            }
            isFinished = true
            dataTask = nil
            closeAndDeleteTempFileLocked()
            let activeContinuation = continuation
            continuation = nil
            return activeContinuation
        }
        pendingContinuation?.resume(throwing: error)
    }

    /// 在持锁状态下标记失败中止、清理临时文件并提取需在锁外取消的任务与续体。
    private func abortLocked(error: any Error) -> StreamChunkAction {
        isFinished = true
        let activeTask = dataTask
        dataTask = nil
        closeAndDeleteTempFileLocked()
        let activeContinuation = continuation
        continuation = nil
        return .abort(error: error, continuation: activeContinuation, task: activeTask)
    }

    /// 在持锁状态下根据重定向拒绝、取消标记与底层错误组装最终续体恢复结果。
    private func resolveCompletionLocked(
        error: (any Error)?,
        continuation: CheckedContinuation<URL, any Error>?
    ) -> StreamCompletionAction {
        if redirectGuard.didRejectUntrustedRedirect {
            deleteTempFileLocked()
            return .failure(SmartDesktopError.actionFailed(UpdateSettingsText.errorUntrustedRedirect), continuation)
        }
        if isCancelled || (error as? URLError)?.code == .cancelled {
            deleteTempFileLocked()
            return .failure(CancellationError(), continuation)
        }
        if let error {
            deleteTempFileLocked()
            return .failure(error, continuation)
        }
        guard let completedURL = tempURL else {
            return .failure(SmartDesktopError.actionFailed(UpdateSettingsText.errorNetwork), continuation)
        }
        tempURL = nil
        return .success(completedURL, continuation)
    }

    /// 在持锁状态下关闭当前打开的临时文件写入句柄。
    private func closeFileHandleLocked() {
        try? fileHandle?.close()
        fileHandle = nil
    }

    /// 在持锁状态下删除尚未交付上层的临时下载文件。
    private func deleteTempFileLocked() {
        if let fileURL = tempURL {
            try? FileManager.default.removeItem(at: fileURL)
            tempURL = nil
        }
    }

    /// 在持锁状态下同时关闭写入句柄并删除半成品临时文件。
    private func closeAndDeleteTempFileLocked() {
        closeFileHandleLocked()
        deleteTempFileLocked()
    }
}
