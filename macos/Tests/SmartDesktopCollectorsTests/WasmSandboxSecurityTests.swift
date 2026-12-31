// 实测 WasmSandboxEvaluator、WasmMemoryResourceLimiter 与 WasmWASICapabilityPolicy 四重真沙箱防线。
import Foundation
import SmartDesktopCore
import Testing
import WasmKit
import WasmKitWASI
@testable import SmartDesktopCollectors

/// 覆盖 Fuel 步数限流、32MB 内存上限、Epoch 超时中断与 WASI 能力白名单隔离的真沙箱安全测试套件。
@Suite
struct WasmSandboxSecurityTests {
    /// 验证死循环 .wasm 模块在小 Fuel 预算下确定性触发 Out-of-Fuel Trap 并快速终止。
    @Test
    func fuelMeteringDeterministicallyTrapsInfiniteLoop() async {
        let config = WasmSandboxConfiguration(
            fuelBudgetPerStep: CollectorsTestConstants.wasmFuelTightBudget,
            stepTimeoutSeconds: CollectorsConstants.wasmStepTimeoutSeconds
        )
        do {
            _ = try await WasmSandboxEvaluator.evaluate(
                wasmBytes: CollectorsTestConstants.wasmInfiniteLoopModuleBytes,
                exportName: CollectorsTestConstants.wasmExportSpinName,
                configuration: config
            )
            Issue.record("Expected Out-of-Fuel trap for infinite loop module")
        } catch {
            let description = String(describing: error).lowercased()
            #expect(description.contains("fuel"))
        }
    }

    /// 验证初始内存声明超过 32MB 的 .wasm 模块在实例化阶段即被 WasmMemoryResourceLimiter 拒绝。
    @Test
    func oversizedInitialMemoryIsRejectedAtInstantiation() async {
        let limiter = WasmMemoryResourceLimiter(
            maxMemoryBytes: CollectorsConstants.wasmMemoryLimitBytes,
            maxTableElements: CollectorsTestConstants.wasmCustomTableLimit
        )
        #expect((try? limiter.limitMemoryGrowth(to: CollectorsConstants.wasmMemoryLimitBytes)) == true)
        #expect((try? limiter.limitMemoryGrowth(to: CollectorsConstants.wasmMemoryLimitBytes + 1)) == false)
        #expect((try? limiter.limitTableGrowth(to: CollectorsTestConstants.wasmCustomTableLimit)) == true)
        #expect((try? limiter.limitTableGrowth(to: CollectorsTestConstants.wasmCustomTableLimit + 1)) == false)

        do {
            _ = try await WasmSandboxEvaluator.evaluate(
                wasmBytes: CollectorsTestConstants.wasmOversizedInitialMemoryBytes,
                exportName: CollectorsTestConstants.wasmExportNoopName,
                configuration: WasmSandboxConfiguration()
            )
            Issue.record("Expected instantiation failure for >32MB initial memory")
        } catch {
            #expect(!String(describing: error).isEmpty)
        }
    }

    /// 验证动态 memory.grow 在上限内正常放行并在突破自定义上限与 32MB 硬上限时返回 -1 拒绝增长。
    @Test
    func dynamicMemoryGrowRespectsCustomAnd32MBLimits() async throws {
        let customConfig = WasmSandboxConfiguration(
            memoryLimitBytes: CollectorsTestConstants.wasmCustomMemoryLimitBytes
        )
        let okGrow = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.wasmMemoryGrowModuleBytes,
            exportName: CollectorsTestConstants.wasmExportGrowName,
            i32Arguments: [CollectorsTestConstants.wasmGrowOnePage],
            configuration: customConfig
        )
        #expect(okGrow.i32Values == [CollectorsTestConstants.wasmGrowOnePage])
        #expect(okGrow.memoryByteCount == CollectorsTestConstants.wasmCustomMemoryLimitBytes)

        let deniedCustom = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.wasmMemoryGrowModuleBytes,
            exportName: CollectorsTestConstants.wasmExportGrowName,
            i32Arguments: [CollectorsTestConstants.wasmGrowExceedCustomPages],
            configuration: customConfig
        )
        #expect(deniedCustom.i32Values == [CollectorsTestConstants.wasmGrowDeniedSentinel])
        #expect(deniedCustom.memoryByteCount == CollectorsTestConstants.wasmPageSizeBytes)

        let deniedDefault = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.wasmMemoryGrowModuleBytes,
            exportName: CollectorsTestConstants.wasmExportGrowName,
            i32Arguments: [CollectorsTestConstants.wasmGrowExceed32MBPages],
            configuration: WasmSandboxConfiguration()
        )
        #expect(deniedDefault.i32Values == [CollectorsTestConstants.wasmGrowDeniedSentinel])
        #expect(deniedDefault.memoryByteCount == CollectorsTestConstants.wasmPageSizeBytes)
    }

    /// 验证高 Fuel 预算配合短 Epoch 超时下死循环被定时器确定性打断且在限定时长内返回。
    @Test
    func epochInterruptionBreaksInfiniteLoopWithinShortTimeout() async {
        let config = WasmSandboxConfiguration(
            fuelBudgetPerStep: CollectorsTestConstants.wasmFuelHighBudget,
            stepTimeoutSeconds: CollectorsTestConstants.wasmEpochShortTimeoutSeconds
        )
        let start = Date()
        do {
            _ = try await WasmSandboxEvaluator.evaluate(
                wasmBytes: CollectorsTestConstants.wasmInfiniteLoopModuleBytes,
                exportName: CollectorsTestConstants.wasmExportSpinName,
                configuration: config
            )
            Issue.record("Expected Epoch interruption trap for infinite loop module")
        } catch {
            let elapsed = Date().timeIntervalSince(start)
            let description = String(describing: error).lowercased()
            #expect(description.contains("epoch"))
            #expect(elapsed < CollectorsTestConstants.wasmEpochMaxElapsedSeconds)
        }
    }

    /// 验证 WASI 能力白名单永不含 sockets、按需链接 fileSystem、过滤危险路径且 sock_accept 返回 ENOSYS。
    @Test
    func wasiCapabilityPolicyIsolatesSocketsFiltersDangerousPathsAndStubsSockAccept() async throws {
        let emptyCaps = WasmWASICapabilityPolicy.allowedCapabilities(for: [])
        #expect(emptyCaps.count == CollectorsTestConstants.wasmBaseCapabilityCount)

        let safeDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CollectorsTestConstants.wasmTempPreopenPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: safeDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: safeDir) }

        let mixedPaths = [
            CollectorsTestConstants.wasmInvalidTraversalPath,
            CollectorsTestConstants.wasmDeniedEtcPath,
            CollectorsTestConstants.wasmDeniedSystemPath,
            CollectorsTestConstants.wasmDeniedSystemSubPath,
            safeDir.path,
            safeDir.path,
        ]
        let validPreopens = WasmWASICapabilityPolicy.validPreopenPaths(for: mixedPaths)
        #expect(validPreopens == [safeDir.standardizedFileURL.path])

        let withDirCaps = WasmWASICapabilityPolicy.allowedCapabilities(for: mixedPaths)
        #expect(withDirCaps.count == CollectorsTestConstants.wasmWithFSCapabilityCount)

        try assertSocketsNotLinkedWhenStubsDisabled(readFilesystemPaths: mixedPaths)

        let sockResult = try await WasmSandboxEvaluator.evaluate(
            wasmBytes: CollectorsTestConstants.wasmSockAcceptModuleBytes,
            exportName: CollectorsTestConstants.wasmExportTrySocketName,
            configuration: WasmSandboxConfiguration()
        )
        #expect(sockResult.i32Values == [CollectorsTestConstants.wasmWasiEnosysCode])
    }

    /// 在关闭桩填充模式下验证白名单能力集合未链接 wasi_snapshot_preview1.sock_accept 导入。
    private func assertSocketsNotLinkedWhenStubsDisabled(readFilesystemPaths: [String]) throws {
        let engine = Engine()
        let store = Store(engine: engine)
        let module = try parseWasm(bytes: CollectorsTestConstants.wasmSockAcceptModuleBytes)
        let wasi = try WasmWASICapabilityPolicy.makeWASIBridge(
            args: [],
            environment: [:],
            readFilesystemPaths: readFilesystemPaths
        )
        defer { try? wasi.close() }
        var imports = Imports()
        let capabilities = WasmWASICapabilityPolicy.allowedCapabilities(for: readFilesystemPaths)
        wasi.link(to: &imports, store: store, capabilities: capabilities, stubUnlinked: false)
        do {
            _ = try module.instantiate(store: store, imports: imports)
            Issue.record("Expected missing import error when sockets capability is absent")
        } catch {
            #expect(!String(describing: error).isEmpty)
        }
    }
}
