// 回归验证 DF-02 更新取消重试代际守卫与分块流式下载取消时的临时文件清理。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 编排两代并发下载竞争以验证取消后立即重试时过期代际绝不覆写状态并自动清理残余临时文件的传输桩。
private final class Phase2GenerationRaceTransport: UpdateHTTPTransport, @unchecked Sendable {
    private let releaseData: Data
    private let retryPayload: Data
    private let stalePayload: Data
    private let lock = NSLock()
    private var downloadCallIndex: Int = 0
    private var gen1StartedContinuation: AsyncStream<Void>.Continuation?
    private var gen1ReleaseContinuation: CheckedContinuation<Void, Never>?
    private var gen1PendingRelease: Bool = false
    private var gen1TempURL: URL?

    let gen1StartedStream: AsyncStream<Void>

    /// 使用版本检查 JSON 与两代下载负载初始化代际竞态传输桩。
    init(releaseData: Data, retryPayload: Data, stalePayload: Data) {
        self.releaseData = releaseData
        self.retryPayload = retryPayload
        self.stalePayload = stalePayload
        var captured: AsyncStream<Void>.Continuation?
        gen1StartedStream = AsyncStream<Void> { continuation in
            captured = continuation
        }
        gen1StartedContinuation = captured
    }

    /// 响应最新正式版本元数据拉取。
    func fetchData(from request: URLRequest) async throws -> (Data, Int) {
        _ = request
        return (releaseData, AppUITestConstants.updateHTTPStatusOK)
    }

    /// 第 1 代下载挂起等待显式放行后再吐出过期进度与临时包，第 2 代立即返回校验合法压缩包。
    func downloadFile(
        from request: URLRequest,
        maxBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        _ = request
        _ = maxBytes
        let callIndex = lock.withLock { () -> Int in
            downloadCallIndex += 1
            return downloadCallIndex
        }
        if callIndex == 1 {
            return try await runStaleFirstGenerationDownload(onProgress: onProgress)
        }
        let retryURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.updateTempZipPrefix)\(UUID().uuidString)\(AppConstants.updateDownloadFileSuffix)"
        )
        try retryPayload.write(to: retryURL)
        onProgress(AppUITestConstants.updateFullProgress)
        return retryURL
    }

    /// 放行处于挂起态的第 1 代过期下载以模拟其迟到回调与返回。
    func releaseFirstGeneration() {
        let continuation: CheckedContinuation<Void, Never>? = lock.withLock {
            gen1PendingRelease = true
            let pending = gen1ReleaseContinuation
            gen1ReleaseContinuation = nil
            return pending
        }
        continuation?.resume()
    }

    /// 返回第 1 代过期下载创建的临时压缩包文件路径供校验清理。
    func recordedStaleTempURL() -> URL? {
        lock.withLock { gen1TempURL }
    }

    /// 执行第 1 代挂起下载并在放行后有意发出过期进度与临时文件路径。
    private func runStaleFirstGenerationDownload(
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let startCont = lock.withLock { () -> AsyncStream<Void>.Continuation? in
            let cont = gen1StartedContinuation
            gen1StartedContinuation = nil
            return cont
        }
        startCont?.yield()
        startCont?.finish()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let shouldResumeImmediately = lock.withLock { () -> Bool in
                if gen1PendingRelease {
                    return true
                }
                gen1ReleaseContinuation = continuation
                return false
            }
            if shouldResumeImmediately {
                continuation.resume()
            }
        }
        let staleURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.phase2UpdateStaleZipPrefix)\(UUID().uuidString)\(AppConstants.updateDownloadFileSuffix)"
        )
        try stalePayload.write(to: staleURL)
        lock.withLock { gen1TempURL = staleURL }
        onProgress(AppUITestConstants.phase2UpdateStaleProgress)
        return staleURL
    }
}

/// 线程安全记录分块取消测试用 URLProtocol 生命周期事件的状态容器。
private final class Phase2ChunkedProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false

    /// 重置协议停止观测标志。
    func reset() {
        lock.withLock { stopped = false }
    }

    /// 记录 URLSession 已中止当前网络加载。
    func markStopped() {
        lock.withLock { stopped = true }
    }

    /// 返回协议是否收到取消停止回调。
    func wasStopped() -> Bool {
        lock.withLock { stopped }
    }
}

/// 下发响应头与首个数据块后保持打开直至取消的自定义 URLProtocol，用于测试真实流式下载取消清理。
private final class Phase2ChunkedCancelURLProtocol: URLProtocol {
    static let state = Phase2ChunkedProtocolState()

    /// 拦截测试临时会话中的全部更新下载请求。
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    /// 原样返回规范化请求对象。
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    /// 立即返回带 Content-Length 的 200 响应头并推送首块字节后挂起等待取消。
    override func startLoading() {
        guard let url = request.url else {
            return
        }
        let headers = ["Content-Length": "\(AppUITestConstants.phase2UpdateChunkedTotalBytes)"]
        if let response = HTTPURLResponse(
            url: url,
            statusCode: AppUITestConstants.updateHTTPStatusOK,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        ) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        let chunk = Data(
            repeating: AppUITestConstants.phase2UpdateChunkFillByte,
            count: AppUITestConstants.phase2UpdateChunkBytes
        )
        client?.urlProtocol(self, didLoad: chunk)
    }

    /// 在 URLSessionDataTask 被取消时记录停止标记。
    override func stopLoading() {
        Self.state.markStopped()
    }
}

/// 覆盖 DF-02 更新代际防覆写与真实分块流式下载取消清理的回归测试套件。
@Suite(.serialized)
@MainActor
struct Phase2UpdateGenerationAndCancelTests {
    /// 验证 AppUpdateService 取消后立即重试时过期第 1 代任务绝不覆写重试结果且清理自身临时文件。
    @Test
    func appUpdateCancelThenImmediateRetryGenerationGuardProtectsRetryState() async throws {
        let retryPayload = Data(AppUITestConstants.phase2UpdateRetryPayloadText.utf8)
        let stalePayload = Data(AppUITestConstants.phase2UpdateStalePayloadText.utf8)
        let expectedHash = UpdateTestFixtures.sha256Hex(of: retryPayload)
        let releaseData = try UpdateTestFixtures.makeReleaseJSON(inlineSHA256: expectedHash)
        let transport = Phase2GenerationRaceTransport(
            releaseData: releaseData,
            retryPayload: retryPayload,
            stalePayload: stalePayload
        )
        let installer = MockAppUpdateInstaller(selfReplaceAllowed: true)
        let service = AppUpdateService(
            currentVersion: SemanticVersion(major: 0, minor: 1, patch: 0),
            architecture: .arm64,
            bundleURL: URL(fileURLWithPath: AppUITestConstants.updateStagedAppPath),
            transport: transport,
            installer: installer,
            clock: FixedUpdateClock(timestampMs: AppUITestConstants.updateClockFixedMs)
        )

        await service.checkForUpdates(manual: true)
        guard case .available = service.status else {
            Issue.record("Expected available status before download")
            return
        }

        service.startDownloadAndPrepare()
        var startedIter = transport.gen1StartedStream.makeAsyncIterator()
        _ = await startedIter.next()

        service.cancelDownload()
        guard case .available = service.status else {
            Issue.record("Expected available status immediately after cancelDownload")
            return
        }

        service.startDownloadAndPrepare()
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations {
            if case .readyToInstall = service.status {
                break
            }
            try await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
        guard case let .readyToInstall(release, stagedPath) = service.status else {
            Issue.record("Expected readyToInstall status after retry completed")
            return
        }

        transport.releaseFirstGeneration()
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations {
            if let staleURL = transport.recordedStaleTempURL(),
               !FileManager.default.fileExists(atPath: staleURL.path) {
                break
            }
            try await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }

        #expect(service.status == .readyToInstall(release: release, stagedAppPath: stagedPath))
        #expect(service.lastFailureStage == nil)
        let staleURL = try #require(transport.recordedStaleTempURL())
        #expect(!FileManager.default.fileExists(atPath: staleURL.path))
    }

    /// 验证 URLSessionUpdateTransport.downloadFile 分块接收中途取消时中止网络任务并彻底清理临时文件。
    @Test
    func urlSessionUpdateTransportChunkedDownloadCleansTempFileOnCancellation() async throws {
        Phase2ChunkedCancelURLProtocol.state.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Phase2ChunkedCancelURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let transport = URLSessionUpdateTransport(session: session)

        let url = try #require(URL(string: AppUITestConstants.updateAssetDownloadURL))
        let existingTempFiles = listUpdateTempDownloadFiles()
        let (progressStream, progressContinuation) = AsyncStream<Double>.makeStream()

        let downloadTask = Task<URL, Error> {
            try await transport.downloadFile(
                from: URLRequest(url: url),
                maxBytes: CoreConstants.updateMaxArchiveBytes
            ) { progress in
                progressContinuation.yield(progress)
            }
        }
        var progressIter = progressStream.makeAsyncIterator()
        let reportedProgress = try #require(await progressIter.next())
        #expect(reportedProgress > 0.0)

        let createdDuringDownload = listUpdateTempDownloadFiles().subtracting(existingTempFiles)
        #expect(!createdDuringDownload.isEmpty)

        downloadTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await downloadTask.value
        }
        progressContinuation.finish()

        for filePath in createdDuringDownload {
            #expect(!FileManager.default.fileExists(atPath: filePath))
        }
        for _ in 0 ..< AppUITestConstants.asyncPollMaxIterations where !Phase2ChunkedCancelURLProtocol.state.wasStopped() {
            try await Task.sleep(nanoseconds: AppUITestConstants.asyncPollStepNanoseconds)
        }
        #expect(Phase2ChunkedCancelURLProtocol.state.wasStopped())
    }

    /// 枚举当前临时目录中所有由更新下载器创建的临时压缩包完整路径集合。
    private func listUpdateTempDownloadFiles() -> Set<String> {
        let tempDir = FileManager.default.temporaryDirectory
        let names = (try? FileManager.default.contentsOfDirectory(atPath: tempDir.path)) ?? []
        return Set(
            names
                .filter {
                    $0.hasPrefix(AppConstants.updateStagingDirectoryPrefix)
                        && $0.hasSuffix(AppConstants.updateDownloadFileSuffix)
                }
                .map { tempDir.appendingPathComponent($0).path }
        )
    }
}
