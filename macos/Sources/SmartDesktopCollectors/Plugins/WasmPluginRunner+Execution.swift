// 扩展 WasmPluginRunner 实现 WasmKit 实例化、线性内存步进读写、周期采样与 Trap 熔断清理。
import Foundation
import OSLog
import SmartDesktopCore
@_spi(Fuzzing) import WasmKit
import WasmKitWASI

/// 为 WasmPluginRunner 扩展专有串行线程上的沙箱实例化、单步调用、帧路由与定时采样逻辑。
extension WasmPluginRunner {
    /// 解析字节码、挂载 32MB 内存限制与 WASI 能力白名单并校验全部必需的 Reactor ABI 导出函数。
    func instantiateSandboxHandle(wasmBytes: [UInt8]) throws -> WasmPluginRuntimeHandle {
        let engine = Engine(
            configuration: EngineConfiguration(fuelMetering: true, epochInterruption: true)
        )
        let module = try parseWasm(bytes: wasmBytes)
        let store = Store(engine: engine)
        store.resourceLimiter = WasmMemoryResourceLimiter(
            maxMemoryBytes: sandboxConfiguration.memoryLimitBytes,
            maxTableElements: sandboxConfiguration.tableElementLimit
        )
        let env = PluginEnvironmentSanitizer.sanitizedEnvironment(pluginId: pluginId)
        let wasi = try WasmWASICapabilityPolicy.makeWASIBridge(
            args: [pluginId],
            environment: env,
            readFilesystemPaths: sandboxConfiguration.readFilesystemPaths,
            homeDirectoryPath: homeDirectoryPath
        )
        do {
            let instance = try linkAndInstantiate(module: module, store: store, wasi: wasi)
            let handle = try extractReactorExports(engine: engine, store: store, wasi: wasi, instance: instance)
            try initializeWASIReactor(handle: handle)
            return handle
        } catch {
            try? wasi.close()
            throw error
        }
    }

    /// 按最小权限白名单与只读守卫链接 WASI 导入并实例化 WebAssembly 模块。
    private func linkAndInstantiate(
        module: Module,
        store: Store,
        wasi: WASIBridgeToHost
    ) throws -> Instance {
        var imports = Imports()
        let capabilities = WasmWASICapabilityPolicy.allowedCapabilities(
            for: sandboxConfiguration.readFilesystemPaths,
            homeDirectoryPath: homeDirectoryPath
        )
        WasmWASICapabilityPolicy.linkReadOnly(
            wasi: wasi,
            to: &imports,
            store: store,
            capabilities: capabilities,
            stubUnlinked: true
        )
        return try module.instantiate(store: store, imports: imports)
    }

    /// 从实例化模块中提取线性内存与 Reactor 导出函数句柄，缺失关键导出时立即报错。
    private func extractReactorExports(
        engine: Engine,
        store: Store,
        wasi: WASIBridgeToHost,
        instance: Instance
    ) throws -> WasmPluginRuntimeHandle {
        guard let memory = instance.exports[memory: CollectorsConstants.wasmExportMemoryName],
              let allocFn = instance.exports[function: CollectorsConstants.wasmExportAllocName],
              let deallocFn = instance.exports[function: CollectorsConstants.wasmExportDeallocName],
              let stepFn = instance.exports[function: CollectorsConstants.wasmExportStepName] else {
            throw SmartDesktopError.actionFailed("WASM plugin '\(pluginId)' missing required Reactor ABI exports")
        }
        let freeOutputFn = instance.exports[function: CollectorsConstants.wasmExportFreeOutputName] ?? deallocFn
        return WasmPluginRuntimeHandle(
            engine: engine,
            store: store,
            wasi: wasi,
            instance: instance,
            memory: memory,
            allocFn: allocFn,
            deallocFn: deallocFn,
            freeOutputFn: freeOutputFn,
            stepFn: stepFn
        )
    }

    /// 在 Fuel 与 Epoch 限流保护下调用可选的 WASI Reactor _initialize 钩子。
    private func initializeWASIReactor(handle: WasmPluginRuntimeHandle) throws {
        let timer = WasmSandboxEvaluator.scheduleEpochTimeout(
            engine: handle.engine,
            timeoutSeconds: sandboxConfiguration.stepTimeoutSeconds
        )
        defer { timer.cancel() }
        handle.store.fuel = Fuel(remaining: sandboxConfiguration.fuelBudgetPerStep)
        handle.store.setEpochDeadline(ticksBeyondCurrent: 1)
        try handle.wasi.initialize(handle.instance)
    }

    /// 在专有串行线程上执行单次后台控制帧步进并在发生沙箱 Trap 时触发故障退出。
    func runBackgroundStep(lineData: Data) {
        guard let handle = activeHandleIfRunning() else {
            return
        }
        do {
            let outputData = try executeStep(
                handle: handle,
                inputData: lineData,
                timeoutSeconds: sandboxConfiguration.stepTimeoutSeconds
            )
            routeOutputFrames(outputData, expectedCommandReqId: nil)
        } catch {
            handleRuntimeTrap(error: error)
        }
    }

    /// 在专有串行线程上调度命令步进、捕获匹配 reqId 的响应帧并处理超时或沙箱 Trap。
    func dispatchCommandStep(
        reqId: String,
        lineData: Data,
        startedAtMs: Int64,
        timeoutMs: Int
    ) async throws -> (data: JSONObject, durationMs: Int) {
        try await withCheckedThrowingContinuation { continuation in
            executionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(
                        throwing: SmartDesktopError.pluginNotRunning("WASM plugin runner deallocated")
                    )
                    return
                }
                defer { self.releaseCommandSlot() }
                guard let handle = self.activeHandleIfRunning() else {
                    continuation.resume(
                        throwing: SmartDesktopError.pluginNotRunning("Plugin '\(self.pluginId)' is not running")
                    )
                    return
                }
                self.completeCommandOnExecutionQueue(
                    handle: handle,
                    reqId: reqId,
                    lineData: lineData,
                    startedAtMs: startedAtMs,
                    timeoutMs: timeoutMs,
                    continuation: continuation
                )
            }
        }
    }

    /// 执行单条命令对应的 sd_wasm_step 并将结果、业务错误或超时精准回传给调用方续体。
    private func completeCommandOnExecutionQueue(
        handle: WasmPluginRuntimeHandle,
        reqId: String,
        lineData: Data,
        startedAtMs: Int64,
        timeoutMs: Int,
        continuation: CheckedContinuation<(data: JSONObject, durationMs: Int), any Error>
    ) {
        let timeoutSec = Double(timeoutMs) / CoreConstants.millisecondsPerSecond
        do {
            let outputData = try executeStep(handle: handle, inputData: lineData, timeoutSeconds: timeoutSec)
            let matched = routeOutputFrames(outputData, expectedCommandReqId: reqId)
            let durationMs = max(0, Int(clock.nowTimestampMs() - startedAtMs))
            guard let matched else {
                continuation.resume(
                    throwing: SmartDesktopError.pluginCommandFailed("WASM plugin did not return a response frame")
                )
                return
            }
            if matched.ok {
                let normalized = PluginRunnerSupport.normalizeResponseObject(matched.data)
                continuation.resume(returning: (data: normalized, durationMs: durationMs))
            } else {
                let reason = PluginRunnerSupport.formatCommandError(
                    code: matched.errorCode,
                    message: matched.errorMessage
                )
                continuation.resume(throwing: SmartDesktopError.pluginCommandFailed(reason))
            }
        } catch {
            let trapText = describeTrap(error)
            let isTimeout = isEpochTimeoutError(error)
            handleRuntimeTrap(error: error)
            if isTimeout {
                continuation.resume(
                    throwing: SmartDesktopError.pluginCommandTimeout(
                        "Plugin '\(pluginId)' command timed out after \(timeoutMs)ms"
                    )
                )
            } else {
                continuation.resume(throwing: SmartDesktopError.pluginCommandFailed(trapText))
            }
        }
    }

    /// 通过 sd_wasm_alloc、sd_wasm_step 与 sd_wasm_free_output 完整执行一次受限步进并返回多行输出字节。
    func executeStep(
        handle: WasmPluginRuntimeHandle,
        inputData: Data,
        timeoutSeconds: TimeInterval
    ) throws -> Data {
        guard inputData.count <= CollectorsConstants.wasmMaxInputBytes else {
            throw SmartDesktopError.pluginCommandFailed("WASM step input exceeds 64KB limit")
        }
        let timer = WasmSandboxEvaluator.scheduleEpochTimeout(engine: handle.engine, timeoutSeconds: timeoutSeconds)
        defer { timer.cancel() }
        handle.store.fuel = Fuel(remaining: sandboxConfiguration.fuelBudgetPerStep)
        handle.store.setEpochDeadline(ticksBeyondCurrent: 1)

        let inLen = UInt32(inputData.count)
        let inPtr = try allocateGuestInput(handle: handle, inputData: inputData, length: inLen)
        let stepResults = try handle.stepFn.invoke([.i32(inPtr), .i32(inLen)])
        _ = try? handle.deallocFn.invoke([.i32(inPtr), .i32(inLen)])
        guard case let .i64(packed)? = stepResults.first, packed != 0 else {
            return Data()
        }
        return try readAndFreeGuestOutput(handle: handle, packed: packed)
    }

    /// 在客体线性内存中分配输入缓冲区并将 UTF-8 NDJSON 帧字节拷贝写入。
    private func allocateGuestInput(
        handle: WasmPluginRuntimeHandle,
        inputData: Data,
        length: UInt32
    ) throws -> UInt32 {
        let allocResults = try handle.allocFn.invoke([.i32(length)])
        guard case let .i32(ptr)? = allocResults.first, ptr != 0 else {
            throw SmartDesktopError.actionFailed("WASM guest allocation failed for \(length) bytes")
        }
        try handle.memory.withUnsafeMutableBufferPointer(offset: UInt(ptr), count: Int(length)) { dest in
            inputData.withUnsafeBytes { src in
                if let srcBase = src.baseAddress, let destBase = dest.baseAddress {
                    destBase.copyMemory(from: srcBase, byteCount: Int(length))
                }
            }
        }
        return ptr
    }

    /// 解包 (out_ptr << 32) | out_len 并从线性内存安全读取输出字节后释放客体输出缓冲。
    private func readAndFreeGuestOutput(handle: WasmPluginRuntimeHandle, packed: UInt64) throws -> Data {
        let outPtr = UInt32(truncatingIfNeeded: packed >> 32)
        let outLen = UInt32(truncatingIfNeeded: packed & 0xFFFF_FFFF)
        guard outPtr != 0, outLen > 0 else {
            return Data()
        }
        guard Int(outLen) <= CollectorsConstants.wasmMaxOutputBytes else {
            _ = try? handle.freeOutputFn.invoke([.i32(outPtr), .i32(outLen)])
            emitRateLimitedDropWarning("Dropped oversized WASM step output (>512KB)")
            return Data()
        }
        let copied: Data = try handle.memory.withUnsafeBufferPointer(offset: UInt(outPtr), count: Int(outLen)) { buf in
            Data(buf)
        }
        _ = try? handle.freeOutputFn.invoke([.i32(outPtr), .i32(outLen)])
        return copied
    }
}
