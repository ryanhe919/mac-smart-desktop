// 覆盖 WasmPluginRunner 实例化失败、Trap 熔断、Epoch 超时、超限输入输出、帧路由与错误格式化边界。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopCollectors

/// 线程安全记录 WasmPluginRunner 发射信号、控制帧、丢帧告警与退出事件的测试容器。
private final class WasmRunnerEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var signals: [PluginSignalData] = []
    private var frames: [PluginInboundFrame] = []
    private var warnings: [String] = []
    private var exits: [(UInt64, Int32, String?, Bool)] = []

    /// 记录单条插件信号帧。
    func addSignal(_ frame: PluginSignalData) {
        lock.withLock { signals.append(frame) }
    }

    /// 记录单条控制帧。
    func addFrame(_ frame: PluginInboundFrame) {
        lock.withLock { frames.append(frame) }
    }

    /// 记录单条丢帧告警。
    func addWarning(_ message: String) {
        lock.withLock { warnings.append(message) }
    }

    /// 记录一次退出回调。
    func addExit(generation: UInt64, code: Int32, error: String?, intentional: Bool) {
        lock.withLock { exits.append((generation, code, error, intentional)) }
    }

    /// 返回当前已记录的全部事件快照。
    func snapshot() -> (signals: [PluginSignalData], frames: [PluginInboundFrame], warnings: [String], exits: [(UInt64, Int32, String?, Bool)]) {
        lock.withLock { (signals, frames, warnings, exits) }
    }
}

/// 极简 WebAssembly Reactor 测试模块字节码构造器。
private enum MiniWasmReactorBuilder {
    /// 构造包含 memory、sd_wasm_alloc、sd_wasm_dealloc 与自定义 sd_wasm_step 函数体的合法字节码。
    static func build(allocReturnPtr: Int32, stepBody: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00]
        let typePayload: [UInt8] = [
            0x03,
            0x60, 0x01, 0x7F, 0x01, 0x7F,
            0x60, 0x02, 0x7F, 0x7F, 0x00,
            0x60, 0x02, 0x7F, 0x7F, 0x01, 0x7E,
        ]
        bytes.append(contentsOf: section(id: 1, payload: typePayload))
        bytes.append(contentsOf: section(id: 3, payload: [0x03, 0x00, 0x01, 0x02]))
        bytes.append(contentsOf: section(id: 5, payload: [0x01, 0x00, 0x01]))
        var exportPayload: [UInt8] = [0x04]
        exportPayload.append(contentsOf: exportEntry(name: "memory", kind: 0x02, index: 0))
        exportPayload.append(contentsOf: exportEntry(name: "sd_wasm_alloc", kind: 0x00, index: 0))
        exportPayload.append(contentsOf: exportEntry(name: "sd_wasm_dealloc", kind: 0x00, index: 1))
        exportPayload.append(contentsOf: exportEntry(name: "sd_wasm_step", kind: 0x00, index: 2))
        bytes.append(contentsOf: section(id: 7, payload: exportPayload))

        let allocBody: [UInt8] = [0x00, 0x41] + encodeSLEB128(Int64(allocReturnPtr)) + [0x0B]
        let deallocBody: [UInt8] = [0x00, 0x0B]
        let fullStepBody: [UInt8] = [0x00] + stepBody + [0x0B]
        var codePayload: [UInt8] = [0x03]
        codePayload.append(contentsOf: encodeULEB128(UInt64(allocBody.count)) + allocBody)
        codePayload.append(contentsOf: encodeULEB128(UInt64(deallocBody.count)) + deallocBody)
        codePayload.append(contentsOf: encodeULEB128(UInt64(fullStepBody.count)) + fullStepBody)
        bytes.append(contentsOf: section(id: 10, payload: codePayload))
        return bytes
    }

    /// 将单个 WASM 段载荷封装为带段编号与长度前缀的字节序列。
    private static func section(id: UInt8, payload: [UInt8]) -> [UInt8] {
        [id] + encodeULEB128(UInt64(payload.count)) + payload
    }

    /// 构造单条 WASM 导出表项字节序列。
    private static func exportEntry(name: String, kind: UInt8, index: UInt8) -> [UInt8] {
        let utf8 = Array(name.utf8)
        return encodeULEB128(UInt64(utf8.count)) + utf8 + [kind, index]
    }

    /// 对无符号整数执行标准 WebAssembly ULEB128 编码。
    static func encodeULEB128(_ value: UInt64) -> [UInt8] {
        var remaining = value
        var out: [UInt8] = []
        repeat {
            var byte = UInt8(remaining & 0x7F)
            remaining >>= 7
            if remaining != 0 {
                byte |= 0x80
            }
            out.append(byte)
        } while remaining != 0
        return out
    }

    /// 对有符号 64 位整数执行标准 WebAssembly SLEB128 编码。
    static func encodeSLEB128(_ value: Int64) -> [UInt8] {
        var remaining = value
        var out: [UInt8] = []
        var more = true
        while more {
            var byte = UInt8(truncatingIfNeeded: remaining & 0x7F)
            remaining >>= 7
            let signBitSet = (byte & 0x40) != 0
            if (remaining == 0 && !signBitSet) || (remaining == -1 && signBitSet) {
                more = false
            } else {
                byte |= 0x80
            }
            out.append(byte)
        }
        return out
    }
}

/// 覆盖 WasmPluginRunner 异常二进制、缺导出、分配失败、Trap、超时、超长输出与帧路由边界的测试套件。
@Suite
struct CoverageWasmRunnerTests {
    /// 验证未启动早退、损坏字节码、缺失必需 Reactor 导出以及 alloc 返回零时的安全拒绝。
    @Test
    func wasmRunnerRejectsInvalidBinariesMissingExportsAndZeroAlloc() async throws {
        let dir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: dir) }

        let badURL = dir.appendingPathComponent("corrupt.wasm")
        try Data([0x00, 0x01, 0x02]).write(to: badURL)
        let badRunner = makeWasmRunner(wasmURL: badURL, recorder: WasmRunnerEventRecorder())
        #expect(!badRunner.sendFrame(.tick(ts: CoveragePluginTestConstants.clockBaseMs)))
        #expect(!badRunner.sendConfigUpdate(config: [:], intervalMs: 1000))
        await #expect(throws: SmartDesktopError.self) {
            _ = try await badRunner.sendCommand(command: "x", params: [:], timeoutMs: 500)
        }
        #expect(throws: Error.self) {
            try badRunner.start()
        }
        await badRunner.stopGracefully(reason: "unstarted")

        let noExportURL = dir.appendingPathComponent("no-exports.wasm")
        try Data(CollectorsTestConstants.wasmInfiniteLoopModuleBytes).write(to: noExportURL)
        let noExportRunner = makeWasmRunner(wasmURL: noExportURL, recorder: WasmRunnerEventRecorder())
        #expect(throws: SmartDesktopError.self) {
            try noExportRunner.start()
        }

        let zeroAllocURL = dir.appendingPathComponent("zero-alloc.wasm")
        let zeroAllocBytes = MiniWasmReactorBuilder.build(allocReturnPtr: 0, stepBody: [0x42, 0x00])
        try Data(zeroAllocBytes).write(to: zeroAllocURL)
        let recorder = WasmRunnerEventRecorder()
        let zeroAllocRunner = makeWasmRunner(wasmURL: zeroAllocURL, recorder: recorder)
        try zeroAllocRunner.start()
        #expect(zeroAllocRunner.sendFrame(.tick(ts: CoveragePluginTestConstants.clockBaseMs)))
        let trapped = await waitUntil { !recorder.snapshot().exits.isEmpty }
        #expect(trapped)
        #expect(recorder.snapshot().exits.first?.1 == 1)
        #expect(recorder.snapshot().exits.first?.2?.contains("allocation failed") == true)
    }

    /// 验证 Wasm 沙箱 Trap 熔断、Epoch 命令超时、空响应命令报错以及超 64KB 输入和超 512KB 输出拦截。
    @Test
    func wasmRunnerHandlesTrapTimeoutEmptyResponseAndSizeLimits() async throws {
        let dir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: dir) }

        let trapURL = dir.appendingPathComponent("trap.wasm")
        try Data(MiniWasmReactorBuilder.build(allocReturnPtr: 16, stepBody: [0x00])).write(to: trapURL)
        let trapRecorder = WasmRunnerEventRecorder()
        let trapRunner = makeWasmRunner(wasmURL: trapURL, recorder: trapRecorder)
        try trapRunner.start()
        trapRunner.v2ReadyState = true
        await #expect(throws: SmartDesktopError.self) {
            _ = try await trapRunner.sendCommand(command: "boom", params: [:], timeoutMs: 500)
        }
        #expect(await waitUntil { !trapRecorder.snapshot().exits.isEmpty })

        let loopURL = dir.appendingPathComponent("loop.wasm")
        let loopBody: [UInt8] = [0x03, 0x40, 0x0C, 0x00, 0x0B, 0x42, 0x00]
        try Data(MiniWasmReactorBuilder.build(allocReturnPtr: 16, stepBody: loopBody)).write(to: loopURL)
        let loopConfig = WasmSandboxConfiguration(fuelBudgetPerStep: 1_000_000_000, stepTimeoutSeconds: 0.1)
        let loopRunner = makeWasmRunner(wasmURL: loopURL, config: loopConfig, recorder: WasmRunnerEventRecorder())
        try loopRunner.start()
        loopRunner.v2ReadyState = true
        await #expect(throws: SmartDesktopError.self) {
            _ = try await loopRunner.sendCommand(command: "spin", params: [:], timeoutMs: 100)
        }

        let emptyURL = dir.appendingPathComponent("empty.wasm")
        try Data(MiniWasmReactorBuilder.build(allocReturnPtr: 16, stepBody: [0x42, 0x00])).write(to: emptyURL)
        let emptyRunner = makeWasmRunner(wasmURL: emptyURL, recorder: WasmRunnerEventRecorder())
        try emptyRunner.start()
        emptyRunner.v2ReadyState = true
        await #expect(throws: SmartDesktopError.self) {
            _ = try await emptyRunner.sendCommand(command: "no_reply", params: [:], timeoutMs: 500)
        }
        let oversizedParams: JSONObject = ["blob": .string(String(repeating: "z", count: 70_000))]
        await #expect(throws: SmartDesktopError.self) {
            _ = try await emptyRunner.sendCommand(command: "huge", params: oversizedParams, timeoutMs: 500)
        }
        await emptyRunner.stopGracefully(reason: "done")

        let bigOutURL = dir.appendingPathComponent("bigout.wasm")
        let packedBig: Int64 = (Int64(16) << 32) | Int64(CollectorsConstants.wasmMaxOutputBytes + 16)
        let bigBody: [UInt8] = [0x42] + MiniWasmReactorBuilder.encodeSLEB128(packedBig)
        try Data(MiniWasmReactorBuilder.build(allocReturnPtr: 16, stepBody: bigBody)).write(to: bigOutURL)
        let bigRecorder = WasmRunnerEventRecorder()
        let bigRunner = makeWasmRunner(wasmURL: bigOutURL, recorder: bigRecorder)
        try bigRunner.start()
        #expect(bigRunner.sendFrame(.tick(ts: CoveragePluginTestConstants.clockBaseMs)))
        #expect(await waitUntil { bigRecorder.snapshot().warnings.contains { $0.contains("512KB") } })
        await bigRunner.stopGracefully(reason: "done")
    }

    /// 验证 WasmPluginRunner 帧路由、响应规范化、全部错误格式化组合与丢帧告警限流。
    @Test
    func wasmRunnerRoutingNormalizesResponsesFormatsErrorsAndDropsMalformedFrames() async throws {
        let dir = try makeTempPluginsRoot()
        defer { try? FileManager.default.removeItem(at: dir) }

        let emptyURL = dir.appendingPathComponent("route.wasm")
        try Data(MiniWasmReactorBuilder.build(allocReturnPtr: 16, stepBody: [0x42, 0x00])).write(to: emptyURL)
        let recorder = WasmRunnerEventRecorder()
        let runner = makeWasmRunner(wasmURL: emptyURL, recorder: recorder)
        try runner.start()

        #expect(runner.routeOutputFrames(Data(), expectedCommandReqId: nil) == nil)
        let mixed = [
            "",
            "not-json\r",
            #"{"v":2,"type":"ready","protocolVersion":2,"capabilities":["commands"]}"#,
            #"{"v":2,"type":"signal","topic":"\#(CoveragePluginTestConstants.wasmTopic)","data":{"ok":true},"ts":1798700000000}"#,
            #"{"v":2,"type":"kv.set","key":"a","value":1}"#,
            #"{"v":2,"type":"kv.delete","key":"a"}"#,
            #"{"v":2,"type":"log","level":"info","message":"hello"}"#,
            #"{"v":2,"type":"pong","seq":1,"ts":1798700000000}"#,
            #"{"v":2,"type":"response","reqId":"r-ok","ok":true,"data":42}"#,
        ].joined(separator: "\n")
        let matched = runner.routeOutputFrames(Data(mixed.utf8), expectedCommandReqId: "r-ok")
        #expect(matched?.ok == true)
        #expect(PluginRunnerSupport.normalizeResponseObject(matched?.data) == ["value": .int(42)])
        #expect(PluginRunnerSupport.normalizeResponseObject(nil).isEmpty)
        #expect(PluginRunnerSupport.normalizeResponseObject(.null).isEmpty)
        #expect(PluginRunnerSupport.normalizeResponseObject(.object(["k": .bool(true)])) == ["k": .bool(true)])

        #expect(PluginRunnerSupport.formatCommandError(code: "E1", message: "bad") == "E1: bad")
        #expect(PluginRunnerSupport.formatCommandError(code: nil, message: "only msg") == "only msg")
        #expect(PluginRunnerSupport.formatCommandError(code: "ONLY_CODE", message: nil) == "ONLY_CODE")
        #expect(PluginRunnerSupport.formatCommandError(code: nil, message: nil) == "Plugin command failed")
        #expect(runner.isEpochTimeoutError(NSError(domain: "WasmKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "epoch deadline"])))
        #expect(!runner.isEpochTimeoutError(NSError(domain: "WasmKit", code: 2, userInfo: [NSLocalizedDescriptionKey: "other"])))

        let snap = recorder.snapshot()
        #expect(snap.warnings.count == 1)
        #expect(snap.signals.count == 1)
        #expect(snap.frames.count >= 5)
        await runner.stopGracefully(reason: "done")
    }

    /// 构造带确定性时钟与记录器的 WasmPluginRunner 实例。
    private func makeWasmRunner(
        wasmURL: URL,
        config: WasmSandboxConfiguration = WasmSandboxConfiguration(),
        recorder: WasmRunnerEventRecorder
    ) -> WasmPluginRunner {
        WasmPluginRunner(
            pluginId: CoveragePluginTestConstants.wasmPluginId,
            generation: 1,
            startedAtMs: CoveragePluginTestConstants.clockBaseMs,
            wasmURL: wasmURL,
            allowedTopics: [CoveragePluginTestConstants.wasmTopic],
            intervalMs: 1000,
            sandboxConfiguration: config,
            homeDirectoryPath: CoveragePluginTestConstants.fakeHomeDir,
            clock: FixedPluginClock(seconds: CoveragePluginTestConstants.clockBaseSeconds),
            onSignal: { recorder.addSignal($0) },
            onFrame: { recorder.addFrame($0) },
            onDropWarning: { recorder.addWarning($0) },
            onExit: { recorder.addExit(generation: $0, code: $1, error: $2, intentional: $3) }
        )
    }

    /// 按固定步长轮询等待异步条件达成。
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
