// 验证插件白名单环境清洗 PATH 补全、sd_plugin_sdk 100KB 解析与 64KB 线帧守卫及 agent-office 示例实编实跑。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 记录单条原始 stdout NDJSON 行的文本与 UTF-8 字节长度供协议帧与线长校验使用。
private struct CapturedNDJSONLine: Sendable {
    let text: String
    let byteCount: Int
}

/// 在后台管道逐行收集插件子进程 stdout NDJSON 帧并支持异步谓词等待的线程安全收集器。
private final class AsyncNDJSONFrameCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private var lines: [CapturedNDJSONLine] = []

    /// 追加原始标准输出字节并按换行符切分保存完整非空行。
    func ingest(_ chunk: Data) {
        lock.withLock {
            buffer.append(chunk)
            while let newlineIdx = buffer.firstIndex(of: CollectorsConstants.pluginNewlineByte) {
                let lineData = Data(buffer[..<newlineIdx])
                buffer.removeSubrange(...newlineIdx)
                if let text = String(data: lineData, encoding: .utf8), !text.isEmpty {
                    lines.append(CapturedNDJSONLine(text: text, byteCount: lineData.count))
                }
            }
        }
    }

    /// 轮询等待直到收到满足谓词条件的 JSON 帧并返回解析对象及原始字节长度。
    func waitForFrame(
        timeoutSeconds: TimeInterval,
        matching predicate: (JSONObject) -> Bool
    ) async -> (object: JSONObject, byteCount: Int)? {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            let snapshot = lock.withLock { lines }
            for entry in snapshot {
                if let data = entry.text.data(using: .utf8),
                   let value = try? JSONDecoder().decode(JSONValue.self, from: data),
                   case let .object(obj) = value,
                   predicate(obj) {
                    return (obj, entry.byteCount)
                }
            }
            try? await Task.sleep(nanoseconds: CollectorsTestConstants.pluginPollStepNanos)
        }
        return nil
    }
}

/// 通过 terminationHandler 线程安全捕获退出码并提供非阻塞异步等待的进程协调器。
private final class NonBlockingExitWaiter: @unchecked Sendable {
    private let lock = NSLock()
    private var terminationStatus: Int32?
    private var isCancelled = false
    private var continuation: CheckedContinuation<Int32?, Never>?

    /// 返回当前已记录的进程退出码，未退出时返回 nil。
    func currentStatus() -> Int32? {
        lock.withLock { terminationStatus }
    }

    /// 记录子进程退出码并立即唤醒挂起中的异步等待者。
    func recordExit(status: Int32) {
        let pending = lock.withLock { () -> CheckedContinuation<Int32?, Never>? in
            terminationStatus = status
            let current = continuation
            continuation = nil
            return current
        }
        pending?.resume(returning: status)
    }

    /// 取消挂起中的异步等待并以 nil 唤醒等待者。
    func cancelWaiting() {
        let pending = lock.withLock { () -> CheckedContinuation<Int32?, Never>? in
            isCancelled = true
            let current = continuation
            continuation = nil
            return current
        }
        pending?.resume(returning: nil)
    }

    /// 挂起等待进程退出通知并在已退出或已取消时立即返回结果。
    func waitForExit() async -> Int32? {
        if let status = lock.withLock({ terminationStatus }) {
            return status
        }
        return await withCheckedContinuation { cont in
            let decision = lock.withLock { () -> (shouldResume: Bool, value: Int32?) in
                if let status = terminationStatus {
                    return (true, status)
                }
                if isCancelled {
                    return (true, nil)
                }
                continuation = cont
                return (false, nil)
            }
            if decision.shouldResume {
                cont.resume(returning: decision.value)
            }
        }
    }
}

/// 封装实编插件子进程、双向管道句柄、NDJSON 帧收集器与非阻塞退出等待器的测试会话。
private struct LivePluginProcessSession {
    let process: Process
    let stdin: FileHandle
    let stdoutReadHandle: FileHandle
    let collector: AsyncNDJSONFrameCollector
    let exitWaiter: NonBlockingExitWaiter

    /// 在超时窗口内以非阻塞方式等待子进程退出，超时后主动终止进程。
    func waitForExit(timeoutSeconds: TimeInterval) async -> Int32? {
        if let status = exitWaiter.currentStatus() {
            return status
        }
        let waiter = exitWaiter
        let timeoutTask = Task {
            try await Task.sleep(for: .seconds(max(timeoutSeconds, 0)))
            waiter.cancelWaiting()
        }
        defer { timeoutTask.cancel() }
        let exitCode = await withTaskCancellationHandler {
            await waiter.waitForExit()
        } onCancel: {
            waiter.cancelWaiting()
        }
        if exitCode == nil, process.isRunning {
            process.terminate()
        }
        return exitCode
    }

    /// 清理管道读取监听并在子进程仍存活时发送终止信号。
    func teardown() {
        stdoutReadHandle.readabilityHandler = nil
        try? stdin.close()
        if process.isRunning {
            process.terminate()
        }
    }
}

/// 覆盖环境清洗 PATH 补全去重、SDK 大 JSON 解析与 64KB 线帧守卫及 agent-office 实编实跑的测试套件。
@Suite
struct PluginEnvironmentAndSDKLimitsTests {
    /// 验证白名单清洗保留原有 PATH 顺序、去重追加兜底工具目录、剥离敏感密钥并注入协议标识。
    @Test
    func sanitizerPreservesExistingPATHAndAppendsDeduplicatedFallbacks() throws {
        let base: [String: String] = [
            CollectorsConstants.pluginEnvPATHKey: CollectorsTestConstants.envSanitizerExistingPATH,
            CollectorsTestConstants.envSanitizerSecretKey: CollectorsTestConstants.envSanitizerSecretValue,
        ]
        let sanitized = PluginEnvironmentSanitizer.sanitizedEnvironment(
            from: base,
            pluginId: CollectorsTestConstants.envSanitizerPluginId
        )
        let secretValue: String? = sanitized[CollectorsTestConstants.envSanitizerSecretKey]
        #expect(secretValue == nil)
        #expect(sanitized[CollectorsConstants.pluginEnvPluginIdKey] == CollectorsTestConstants.envSanitizerPluginId)
        #expect(sanitized[CollectorsConstants.pluginEnvProtocolVersionKey] == CollectorsConstants.pluginProtocolVersionV2String)

        let resolvedPATH = try #require(sanitized[CollectorsConstants.pluginEnvPATHKey])
        let entries = resolvedPATH.components(separatedBy: CollectorsConstants.pluginEnvPATHSeparator)
        let expected = [
            CollectorsTestConstants.envSanitizerCustomBinDir,
            CollectorsTestConstants.envSanitizerHomebrewBinDir,
            CollectorsTestConstants.envSanitizerUsrBinDir,
            CollectorsTestConstants.envSanitizerUsrLocalBinDir,
            CollectorsTestConstants.envSanitizerOrcaBinDir,
        ]
        #expect(entries == expected)
        let homebrewOccurrences = entries.filter { $0 == CollectorsTestConstants.envSanitizerHomebrewBinDir }.count
        #expect(homebrewOccurrences == 1)
    }

    /// 验证宿主环境缺失 PATH 或 PATH 为空串时按序注入基础系统目录与全部兜底工具目录且无重复。
    @Test
    func sanitizerSeedsDefaultSystemAndFallbackPATHWhenMissingOrEmpty() throws {
        let expected = CollectorsConstants.pluginEnvDefaultSystemPATHDirectories
            + CollectorsConstants.pluginEnvFallbackPATHDirectories
        let bases: [[String: String]] = [
            [:],
            [CollectorsConstants.pluginEnvPATHKey: ""],
        ]
        for base in bases {
            let sanitized = PluginEnvironmentSanitizer.sanitizedEnvironment(
                from: base,
                pluginId: CollectorsTestConstants.envSanitizerPluginId
            )
            let resolvedPATH = try #require(sanitized[CollectorsConstants.pluginEnvPATHKey])
            let entries = resolvedPATH.components(separatedBy: CollectorsConstants.pluginEnvPATHSeparator)
            #expect(entries == expected)
            #expect(Set(entries).count == entries.count)
        }
    }

    /// 验证实编 sd_plugin_sdk 插件可解析 100KB JSON 字符串且 ctx.emit 严格拒绝 >=64KB 线帧并优雅退出。
    @Test
    func sdkParsesOver64KBJsonWhileKeeping64KBWireFrameGuard() async throws {
        let toolchain = await RustToolchainDetector().detect()
        guard toolchain.available else {
            return
        }
        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let compiler = RustPluginCompiler(pluginsDirectoryURL: rootDir)
        let manifest = makeTestPluginManifest(
            id: CollectorsTestConstants.sdkLimitsPluginId,
            buildKind: .rustcSingle,
            topic: CollectorsTestConstants.sdkLimitsTopic
        )
        let compiled = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: CollectorsTestConstants.sdkLimitsPluginSource)
        )
        let session = try launchPluginSession(
            binaryURL: compiled.binaryURL,
            workDir: rootDir,
            pluginId: CollectorsTestConstants.sdkLimitsPluginId
        )
        defer { session.teardown() }

        try await assertSDKLimitsLifecycle(session: session)
    }

    /// 验证仓库内 examples/plugins/agent-office 示例插件实编实跑并响应 init、refresh_now 与 shutdown。
    @Test
    func agentOfficeExamplePluginCompilesAndEmitsValidRoomsSignal() async throws {
        let toolchain = await RustToolchainDetector().detect()
        guard toolchain.available else {
            return
        }
        let exampleDir = resolveRepoRootURL().appendingPathComponent(
            CollectorsTestConstants.agentOfficePluginDirRelPath,
            isDirectory: true
        )
        let manifestData = try Data(
            contentsOf: exampleDir.appendingPathComponent(CollectorsTestConstants.agentOfficeManifestFileName)
        )
        let manifest = try JSONDecoder().decode(RustPluginManifest.self, from: manifestData)
        let rustSource = try String(
            contentsOf: exampleDir.appendingPathComponent(CollectorsTestConstants.agentOfficeMainSourceRelPath),
            encoding: .utf8
        )

        let rootDir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let compiler = RustPluginCompiler(pluginsDirectoryURL: rootDir)
        let compiled = try await compiler.compile(
            RustPluginCompileRequest(manifest: manifest, rustSource: rustSource)
        )
        let session = try launchPluginSession(
            binaryURL: compiled.binaryURL,
            workDir: rootDir,
            pluginId: manifest.id
        )
        defer { session.teardown() }

        try await assertAgentOfficeLifecycle(session: session, manifest: manifest)
    }

    /// 验证 SDK 上下限内联插件完成握手、上报 100KB 解析与 64KB 线帧拦截结果并零码退出。
    private func assertSDKLimitsLifecycle(session: LivePluginProcessSession) async throws {
        let timeout = CollectorsTestConstants.sdkLimitsReadTimeoutSec
        try session.stdin.write(contentsOf: PluginOutboundFrame.initFrame(
            pluginId: CollectorsTestConstants.sdkLimitsPluginId,
            intervalMs: CollectorsTestConstants.pluginIntervalMs,
            config: [:],
            kv: [:]
        ).encodeNDJSONLine())

        let ready = await session.collector.waitForFrame(timeoutSeconds: timeout) { $0["type"] == .string("ready") }
        let readyVersion = ready?.object["protocolVersion"]
        #expect(readyVersion == .int(Int64(CollectorsConstants.pluginProtocolVersionV2)))

        let signal = await session.collector.waitForFrame(timeoutSeconds: timeout) { $0["type"] == .string("signal") }
        let signalObj = try #require(signal?.object)
        guard case let .object(dataObj)? = signalObj["data"] else {
            Issue.record("Expected signal data object from sdk-limits plugin")
            return
        }
        let parsedBytes: Int64
        if case let .int(bytes)? = dataObj["parsedBytes"] {
            parsedBytes = bytes
        } else {
            parsedBytes = 0
        }
        #expect(parsedBytes >= CollectorsTestConstants.sdkLimitsMinParsedBytes)
        #expect(dataObj["wireRejectOk"] == .bool(true))

        try session.stdin.write(contentsOf: PluginOutboundFrame.shutdown(
            reason: CollectorsConstants.pluginShutdownReasonDisabled
        ).encodeNDJSONLine())
        try? session.stdin.close()
        let exitCode = await session.waitForExit(timeoutSeconds: timeout)
        #expect(exitCode == 0)
    }

    /// 验证 agent-office 示例插件输出合法 <64KB rooms 信号帧、refresh_now 成功响应并零码退出。
    private func assertAgentOfficeLifecycle(
        session: LivePluginProcessSession,
        manifest: RustPluginManifest
    ) async throws {
        let timeout = CollectorsTestConstants.agentOfficeReadTimeoutSec
        try session.stdin.write(contentsOf: PluginOutboundFrame.initFrame(
            pluginId: manifest.id,
            intervalMs: manifest.intervalMs,
            config: [:],
            kv: [:]
        ).encodeNDJSONLine())

        let ready = await session.collector.waitForFrame(timeoutSeconds: timeout) { $0["type"] == .string("ready") }
        #expect(ready?.object["protocolVersion"] == .int(Int64(CollectorsConstants.pluginProtocolVersionV2)))

        try session.stdin.write(contentsOf: PluginOutboundFrame.command(
            reqId: CollectorsTestConstants.agentOfficeRefreshReqId,
            command: CollectorsTestConstants.agentOfficeRefreshCommand,
            params: [:],
            timeoutMs: CollectorsTestConstants.agentOfficeCommandTimeoutMs
        ).encodeNDJSONLine())

        let signalFrame = await session.collector.waitForFrame(timeoutSeconds: timeout) {
            $0["type"] == .string("signal") && $0["topic"] == .string(CollectorsTestConstants.agentOfficeExpectedTopic)
        }
        let signalEntry = try #require(signalFrame)
        #expect(signalEntry.byteCount < CollectorsConstants.pluginMaxNDJSONLineBytes)
        guard case let .object(dataObj)? = signalEntry.object["data"] else {
            Issue.record("Expected rooms signal data object from agent-office plugin")
            return
        }
        for key in CollectorsTestConstants.agentOfficeRequiredPayloadKeys {
            let present = dataObj[key] != nil
            #expect(present)
        }

        let responseFrame = await session.collector.waitForFrame(timeoutSeconds: timeout) {
            $0["type"] == .string("response") && $0["reqId"] == .string(CollectorsTestConstants.agentOfficeRefreshReqId)
        }
        #expect(responseFrame?.object["ok"] == .bool(true))

        try session.stdin.write(contentsOf: PluginOutboundFrame.shutdown(
            reason: CollectorsConstants.pluginShutdownReasonDisabled
        ).encodeNDJSONLine())
        try? session.stdin.close()
        let exitCode = await session.waitForExit(timeoutSeconds: timeout)
        #expect(exitCode == 0)
    }

    /// 以清洗环境拉起编译完成的原生 Rust 插件并挂载非阻塞 stdout 收集器与退出监听器。
    private func launchPluginSession(
        binaryURL: URL,
        workDir: URL,
        pluginId: String
    ) throws -> LivePluginProcessSession {
        let proc = Process()
        let inPipe = Pipe()
        let outPipe = Pipe()
        let collector = AsyncNDJSONFrameCollector()
        let exitWaiter = NonBlockingExitWaiter()
        proc.executableURL = binaryURL
        proc.currentDirectoryURL = workDir
        proc.environment = PluginEnvironmentSanitizer.sanitizedEnvironment(pluginId: pluginId)
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = Pipe()
        proc.terminationHandler = { terminated in
            exitWaiter.recordExit(status: terminated.terminationStatus)
        }
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            collector.ingest(chunk)
        }
        try proc.run()
        return LivePluginProcessSession(
            process: proc,
            stdin: inPipe.fileHandleForWriting,
            stdoutReadHandle: outPipe.fileHandleForReading,
            collector: collector,
            exitWaiter: exitWaiter
        )
    }

    /// 根据当前测试源码路径向上解析 SmartDesktop 仓库根目录路径。
    private func resolveRepoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
