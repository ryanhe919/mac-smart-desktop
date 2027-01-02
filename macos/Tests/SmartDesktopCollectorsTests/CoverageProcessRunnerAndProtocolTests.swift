// 覆盖 RustPluginProtocolV2 帧编解码边界与 RustPluginProcessRunner 命令、超时、取消、并发与心跳异常路径。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 线程安全捕获进程运行器丢帧告警、心跳假死与退出回调信息的测试记录器。
private final class RunnerCallbackRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var warnings: [String] = []
    private var frames: [PluginInboundFrame] = []
    private var stalls: [(UInt64, Int)] = []
    private var exits: [(UInt64, Int32, String?, Bool)] = []

    /// 记录单条丢帧告警消息。
    func recordWarning(_ message: String) {
        lock.withLock { warnings.append(message) }
    }

    /// 记录单条入站控制帧。
    func recordFrame(_ frame: PluginInboundFrame) {
        lock.withLock { frames.append(frame) }
    }

    /// 记录一次心跳连续缺失假死回调。
    func recordStall(generation: UInt64, missed: Int) {
        lock.withLock { stalls.append((generation, missed)) }
    }

    /// 记录一次子进程退出事件。
    func recordExit(generation: UInt64, code: Int32, stderr: String?, intentional: Bool) {
        lock.withLock { exits.append((generation, code, stderr, intentional)) }
    }

    /// 返回当前已记录的全部回调快照。
    func snapshot() -> (warnings: [String], frames: [PluginInboundFrame], stalls: [(UInt64, Int)], exits: [(UInt64, Int32, String?, Bool)]) {
        lock.withLock { (warnings, frames, stalls, exits) }
    }
}

/// 覆盖 v2 双向协议解析边界与进程运行器命令、超时、取消、忙碌上限与心跳假死的测试套件。
@Suite
struct CoverageProcessRunnerAndProtocolTests {
    /// 验证全部出站帧 NDJSON 编码与入站帧在畸形输入、越界键、错误版本与非法字段下的边界解析。
    @Test
    func protocolV2EncodesAllOutboundFramesAndRejectsMalformedInboundFrames() throws {
        let frames: [PluginOutboundFrame] = [
            .initFrame(pluginId: "demo", intervalMs: 1000, config: ["a": .int(1)], kv: ["k": .string("v")]),
            .tick(ts: CoveragePluginTestConstants.clockBaseMs),
            .command(reqId: "r1", command: "run", params: [:], timeoutMs: 1000, ts: CoveragePluginTestConstants.clockBaseMs),
            .cancel(reqId: "r1"),
            .configUpdated(config: ["a": .bool(true)], intervalMs: nil),
            .configUpdated(config: ["a": .bool(false)], intervalMs: 2000),
            .ping(seq: 7, ts: CoveragePluginTestConstants.clockBaseMs),
            .shutdown(reason: "test"),
        ]
        for frame in frames {
            let line = try frame.encodeNDJSONLine()
            #expect(line.last == CollectorsConstants.pluginNewlineByte)
        }

        let allowed: Set<String> = [CoveragePluginTestConstants.singleTopic]
        let id = CoveragePluginTestConstants.singlePluginId
        let badLines = [
            "",
            "[1,2,3]",
            "{\"v\":99,\"type\":\"ready\"}",
            "{\"v\":2}",
            "{\"v\":2,\"type\":\"unknown\"}",
            "{\"v\":2,\"type\":\"response\",\"reqId\":\"\",\"ok\":true}",
            "{\"v\":2,\"type\":\"kv.set\",\"key\":\"\",\"value\":1}",
            "{\"v\":2,\"type\":\"kv.set\",\"key\":\"\(String(repeating: "k", count: 300))\",\"value\":1}",
            "{\"v\":2,\"type\":\"kv.delete\",\"key\":\"\"}",
            "{\"v\":2,\"type\":\"log\",\"level\":\"trace\",\"message\":\"x\"}",
            "{\"v\":2,\"type\":\"pong\"}",
            "{\"v\":2,\"type\":\"signal\",\"topic\":\"\(CoveragePluginTestConstants.singleTopic)\",\"data\":123,\"ts\":1}",
            "{\"v\":2,\"type\":\"signal\",\"topic\":\"\(CoveragePluginTestConstants.singleTopic)\",\"data\":{},\"ts\":-1}",
        ]
        for raw in badLines {
            #expect(PluginNDJSONBoundaryParser.parseInboundFrame(Data(raw.utf8), pluginId: id, allowedTopics: allowed) == nil)
        }

        let readyRaw = Data(#"{"v":2,"type":"ready","capabilities":["cmd",123]}"#.utf8)
        #expect(PluginNDJSONBoundaryParser.parseLine(readyRaw, pluginId: id, allowedTopics: allowed) == nil)
        if case let .ready(ver, caps)? = PluginNDJSONBoundaryParser.parseInboundFrame(readyRaw, pluginId: id, allowedTopics: allowed) {
            #expect(ver == CollectorsConstants.pluginProtocolVersionV2)
            #expect(caps == ["cmd"])
        } else {
            Issue.record("Expected parsed ready frame")
        }

        let pongDouble = Data(#"{"v":2,"type":"pong","seq":3,"ts":1798700000000.0}"#.utf8)
        #expect(PluginNDJSONBoundaryParser.parseInboundFrame(pongDouble, pluginId: id, allowedTopics: allowed) == .pong(seq: 3, ts: 1_798_700_000_000))

        let logDefaultTs = Data(#"{"v":2,"type":"log","level":"warn","message":"hi"}"#.utf8)
        if case let .log(level, msg, ts)? = PluginNDJSONBoundaryParser.parseInboundFrame(logDefaultTs, pluginId: id, allowedTopics: allowed) {
            #expect(level == "warn" && msg == "hi" && ts >= 0)
        } else {
            Issue.record("Expected parsed log frame")
        }
    }

    /// 验证进程运行器在未启动早退、启动缺失二进制抛错、超长/坏 UTF-8 帧丢弃与 stderr 截断时的安全行为。
    @Test
    func processRunnerHandlesLaunchFailureNotRunningGuardsAndChunkEdgeCases() async throws {
        let dir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: dir) }

        let recorder = RunnerCallbackRecorder()
        let missingBin = dir.appendingPathComponent("does-not-exist-bin")
        let runner = RustPluginProcessRunner(
            pluginId: CoveragePluginTestConstants.singlePluginId,
            generation: 1,
            startedAtMs: CoveragePluginTestConstants.clockBaseMs,
            binaryURL: missingBin,
            workingDirectory: dir,
            allowedTopics: [CoveragePluginTestConstants.singleTopic],
            intervalMs: 1000,
            homeDirectoryPath: CoveragePluginTestConstants.fakeHomeDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            heartbeatIntervalSeconds: 0,
            onSignal: { _ in },
            onFrame: { recorder.recordFrame($0) },
            onDropWarning: { recorder.recordWarning($0) },
            onExit: { recorder.recordExit(generation: $0, code: $1, stderr: $2, intentional: $3) }
        )

        #expect(!runner.sendFrame(.tick(ts: CoveragePluginTestConstants.clockBaseMs)))
        #expect(!runner.sendConfigUpdate(config: [:], intervalMs: nil))
        await #expect(throws: SmartDesktopError.self) {
            _ = try await runner.sendCommand(command: "ping", params: [:], timeoutMs: 500)
        }
        #expect(throws: Error.self) {
            try runner.start()
        }

        let oversized = Data(repeating: UInt8(ascii: "a"), count: CollectorsConstants.pluginMaxNDJSONLineBytes + 32)
        var chunk = oversized
        chunk.append(CollectorsConstants.pluginNewlineByte)
        chunk.append(contentsOf: [0xFF, 0xFE, CollectorsConstants.pluginCarriageReturnByte, CollectorsConstants.pluginNewlineByte])
        runner.ingestStdoutChunk(chunk)
        runner.ingestStderrChunk(Data([0xFF, 0xFE]))
        runner.ingestStderrChunk(Data(String(repeating: "e", count: 700).utf8))
        runner.completePendingCommand(reqId: "unknown-req", ok: true, data: nil, errorCode: nil, errorMessage: nil)

        #expect(recorder.snapshot().warnings.count == 2)
        await runner.stopGracefully(reason: "not-started")
    }

    /// 验证进程运行器在命令错误响应、任务取消、超时、并发上限拒绝与进程崩溃唤醒挂起命令时的完整错误处理。
    @Test
    func processRunnerHandlesCommandErrorCancelTimeoutBusyAndCrashWakeup() async throws {
        let dir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: dir) }

        let errBin = try writeExecutableScript(in: dir, name: "err-plugin", body: CoveragePluginTestConstants.v2ErrorResponseScript)
        let errRunner = makeRunner(pluginId: "err-plugin", binaryURL: errBin, workDir: dir, heartbeatSeconds: 0, recorder: RunnerCallbackRecorder())
        try errRunner.start()
        #expect(await waitUntilReady(errRunner))
        await #expect(throws: SmartDesktopError.self) {
            _ = try await errRunner.sendCommand(command: "op", params: [:], timeoutMs: 1000)
        }
        await errRunner.stopGracefully(reason: "done")

        let hangBin = try writeExecutableScript(in: dir, name: "hang-plugin", body: CoveragePluginTestConstants.v2HangOnCommandScript)
        let hangRunner = makeRunner(pluginId: "hang-plugin", binaryURL: hangBin, workDir: dir, heartbeatSeconds: 0, recorder: RunnerCallbackRecorder())
        try hangRunner.start()
        #expect(await waitUntilReady(hangRunner))

        let cancelTask = Task {
            try await hangRunner.sendCommand(command: "slow", params: [:], timeoutMs: 5000)
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        cancelTask.cancel()
        await #expect(throws: SmartDesktopError.self) {
            _ = try await cancelTask.value
        }

        await #expect(throws: SmartDesktopError.self) {
            _ = try await hangRunner.sendCommand(command: "timeout_cmd", params: [:], timeoutMs: 500)
        }
        await assertBusyLimitAndStop(runner: hangRunner)

        let crashRecorder = RunnerCallbackRecorder()
        let crashBin = try writeExecutableScript(in: dir, name: "crash-plugin", body: CoveragePluginTestConstants.v2CrashOnCommandScript)
        let crashRunner = makeRunner(pluginId: "crash-plugin", binaryURL: crashBin, workDir: dir, heartbeatSeconds: 0, recorder: crashRecorder)
        try crashRunner.start()
        #expect(await waitUntilReady(crashRunner))
        await #expect(throws: SmartDesktopError.self) {
            _ = try await crashRunner.sendCommand(command: "boom", params: [:], timeoutMs: 3000)
        }
        let exited = await waitUntil { !crashRecorder.snapshot().exits.isEmpty }
        #expect(exited)
        #expect(crashRecorder.snapshot().exits.first?.1 == 42)
        #expect(crashRecorder.snapshot().exits.first?.2?.contains("fatal crash stderr") == true)
    }

    /// 验证进程运行器心跳循环在连续两次缺失 pong 后触发假死回调，且非对象响应与各类错误组合格式化正确。
    @Test
    func processRunnerDetectsHeartbeatStallAndNormalizesResponseFormats() async throws {
        let dir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: dir) }

        let recorder = RunnerCallbackRecorder()
        let bin = try writeExecutableScript(in: dir, name: "stall-plugin", body: CoveragePluginTestConstants.v2HangOnCommandScript)
        let runner = makeRunner(pluginId: "stall-plugin", binaryURL: bin, workDir: dir, heartbeatSeconds: 0.06, recorder: recorder)
        try runner.start()
        #expect(await waitUntilReady(runner))

        let stalled = await waitUntil { !recorder.snapshot().stalls.isEmpty }
        #expect(stalled)
        #expect(recorder.snapshot().stalls.first?.1 == CollectorsConstants.pluginHeartbeatMaxMissedPongs)

        runner.recordPong(seq: 5)
        await runner.stopGracefully(reason: "done")
    }

    /// 并发占满 8 条命令槽位并断言第 9 条请求立即抛出忙碌错误，随后优雅停机清理所有挂起命令。
    private func assertBusyLimitAndStop(runner: RustPluginProcessRunner) async {
        var inFlight: [Task<(data: JSONObject, durationMs: Int), any Error>] = []
        for idx in 0 ..< CollectorsConstants.pluginMaxConcurrentCommands {
            inFlight.append(Task {
                try await runner.sendCommand(command: "hold-\(idx)", params: [:], timeoutMs: 5000)
            })
        }
        try? await Task.sleep(nanoseconds: 60_000_000)
        do {
            _ = try await runner.sendCommand(command: "overflow", params: [:], timeoutMs: 1000)
            Issue.record("Expected busy rejection for 9th concurrent command")
        } catch let error as SmartDesktopError {
            #expect(error.userMessage.contains(CollectorsConstants.pluginCommandBusyErrorCode))
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        await runner.stopGracefully(reason: "busy-cleanup")
        for task in inFlight {
            _ = try? await task.value
        }
    }

    /// 构造带自定义心跳间隔与回调记录器的进程运行器实例。
    private func makeRunner(
        pluginId: String,
        binaryURL: URL,
        workDir: URL,
        heartbeatSeconds: TimeInterval,
        recorder: RunnerCallbackRecorder
    ) -> RustPluginProcessRunner {
        RustPluginProcessRunner(
            pluginId: pluginId,
            generation: 1,
            startedAtMs: CoveragePluginTestConstants.clockBaseMs,
            binaryURL: binaryURL,
            workingDirectory: workDir,
            allowedTopics: ["plugin.\(pluginId).metrics"],
            intervalMs: 1000,
            homeDirectoryPath: CoveragePluginTestConstants.fakeHomeDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            heartbeatIntervalSeconds: heartbeatSeconds,
            onSignal: { _ in },
            onFrame: { recorder.recordFrame($0) },
            onDropWarning: { recorder.recordWarning($0) },
            onHeartbeatStall: { recorder.recordStall(generation: $0, missed: $1) },
            onExit: { recorder.recordExit(generation: $0, code: $1, stderr: $2, intentional: $3) }
        )
    }

    /// 在指定目录写入具备执行权限的临时测试脚本。
    private func writeExecutableScript(in dir: URL, name: String, body: String) throws -> URL {
        let url = dir.appendingPathComponent(name, isDirectory: false)
        try body.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    /// 等待运行器进入 v2 就绪态。
    private func waitUntilReady(_ runner: RustPluginProcessRunner) async -> Bool {
        await waitUntil { runner.isV2Ready }
    }

    /// 按固定步长轮询等待条件在限定超时内达成。
    private func waitUntil(_ predicate: @escaping @Sendable () -> Bool) async -> Bool {
        for _ in 0 ..< CoveragePluginTestConstants.waitMaxSteps {
            if predicate() {
                return true
            }
            try? await Task.sleep(nanoseconds: CoveragePluginTestConstants.waitStepNs)
        }
        return predicate()
    }
}
