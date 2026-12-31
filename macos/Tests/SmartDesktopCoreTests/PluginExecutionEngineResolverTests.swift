// 验证 PluginExecutionEngineResolver 双模权限路由矩阵与 executionEngine/wasmTargetAvailable 编解码无损性。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 P2 双模执行引擎路由解析器全矩阵以及插件摘要与工具链状态新增字段编解码的测试套件。
@Suite
struct PluginExecutionEngineResolverTests {
    /// 验证显式偏好 native 或请求任一高危系统权限时始终强制回落至原生进程引擎。
    @Test
    func resolverForcesNativeForExplicitPreferenceOrHighRiskPermissions() {
        let minimal = PluginPermissions()
        #expect(
            PluginExecutionEngineResolver.resolve(
                permissions: minimal,
                preferred: .native,
                wasmTargetAvailable: true
            ) == .native
        )

        let highRiskCases: [PluginPermissions] = [
            PluginPermissions(spawnSubprocess: true),
            PluginPermissions(networkLocalhost: true),
            PluginPermissions(readSystemMetrics: true),
            PluginPermissions(
                readSystemMetrics: true,
                readFilesystemPaths: [CoreTestConstants.wasmResolverReadDirPath],
                networkLocalhost: true,
                spawnSubprocess: true
            ),
        ]
        for permissions in highRiskCases {
            for preferred in [nil, PluginExecutionEngine.wasm, PluginExecutionEngine.native] {
                let resolved = PluginExecutionEngineResolver.resolve(
                    permissions: permissions,
                    preferred: preferred,
                    wasmTargetAvailable: true
                )
                #expect(resolved == .native)
            }
        }
    }

    /// 验证无高危权限插件在 wasmTargetAvailable 为 true 时路由至 WASM 沙箱并在为 false 时优雅回退原生进程。
    @Test
    func resolverSelectsWasmWhenEligibleAndFallsBackToNativeWhenTargetUnavailable() {
        let eligibleCases: [PluginPermissions] = [
            PluginPermissions(),
            PluginPermissions(readFilesystemPaths: [CoreTestConstants.wasmResolverReadDirPath]),
        ]
        for permissions in eligibleCases {
            #expect(
                PluginExecutionEngineResolver.resolve(
                    permissions: permissions,
                    preferred: nil,
                    wasmTargetAvailable: true
                ) == .wasm
            )
            #expect(
                PluginExecutionEngineResolver.resolve(
                    permissions: permissions,
                    preferred: .wasm,
                    wasmTargetAvailable: true
                ) == .wasm
            )
            #expect(
                PluginExecutionEngineResolver.resolve(
                    permissions: permissions,
                    preferred: nil,
                    wasmTargetAvailable: false
                ) == .native
            )
            #expect(
                PluginExecutionEngineResolver.resolve(
                    permissions: permissions,
                    preferred: .wasm,
                    wasmTargetAvailable: false
                ) == .native
            )
        }
    }

    /// 验证 RustPluginSummary.executionEngine 为 nil 时编码不输出 null 且 native/wasm 往返编解码无损。
    @Test
    func rustPluginSummaryOmitsNilExecutionEngineAndRoundTripsValues() throws {
        let omitted = makeSummary(executionEngine: nil)
        let omittedData = try JSONEncoder().encode(omitted)
        let omittedObject = try JSONDecoder().decode(JSONObject.self, from: omittedData)
        #expect(omittedObject[CoreTestConstants.wasmExecutionEngineKey] == nil)
        #expect(try JSONDecoder().decode(RustPluginSummary.self, from: omittedData) == omitted)

        for engine in PluginExecutionEngine.allCases {
            let summary = makeSummary(executionEngine: engine)
            let data = try JSONEncoder().encode(summary)
            let object = try JSONDecoder().decode(JSONObject.self, from: data)
            #expect(object[CoreTestConstants.wasmExecutionEngineKey] == .string(engine.rawValue))
            #expect(try JSONDecoder().decode(RustPluginSummary.self, from: data) == summary)
        }
    }

    /// 验证 RustToolchainStatus.wasmTargetAvailable 为 nil 时编码省略该键且布尔值往返编解码无损。
    @Test
    func rustToolchainStatusOmitsNilWasmTargetAvailableAndRoundTripsBooleans() throws {
        let omitted = makeToolchainStatus(wasmTargetAvailable: nil)
        let omittedData = try JSONEncoder().encode(omitted)
        let omittedObject = try JSONDecoder().decode(JSONObject.self, from: omittedData)
        #expect(omittedObject[CoreTestConstants.wasmTargetAvailableKey] == nil)
        #expect(try JSONDecoder().decode(RustToolchainStatus.self, from: omittedData) == omitted)

        for available in [true, false] {
            let status = makeToolchainStatus(wasmTargetAvailable: available)
            let data = try JSONEncoder().encode(status)
            let object = try JSONDecoder().decode(JSONObject.self, from: data)
            #expect(object[CoreTestConstants.wasmTargetAvailableKey] == .bool(available))
            #expect(try JSONDecoder().decode(RustToolchainStatus.self, from: data) == status)
        }
    }

    /// 验证 RustPluginManifest.withExecutionEngine 无损保留原字段并更新目标执行引擎。
    @Test
    func manifestWithExecutionEnginePreservesFields() throws {
        let manifest = RustPluginManifest(
            id: CoreTestConstants.pluginSampleId,
            name: CoreTestConstants.pluginSampleName,
            description: CoreTestConstants.pluginSampleDesc,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoreTestConstants.pluginSampleTopic],
            permissions: PluginPermissions(readFilesystemPaths: [CoreTestConstants.wasmResolverReadDirPath]),
            intervalMs: CoreTestConstants.pluginSampleIntervalMs,
            executionEngine: nil
        )
        let wasmManifest = manifest.withExecutionEngine(.wasm)
        #expect(wasmManifest.executionEngine == .wasm)
        #expect(wasmManifest.id == manifest.id)
        #expect(wasmManifest.permissions == manifest.permissions)
        let data = try JSONEncoder().encode(wasmManifest)
        #expect(try JSONDecoder().decode(RustPluginManifest.self, from: data) == wasmManifest)
    }

    /// 构造指定 executionEngine 的最小合法 RustPluginSummary 测试夹具。
    private func makeSummary(executionEngine: PluginExecutionEngine?) -> RustPluginSummary {
        RustPluginSummary(
            id: CoreTestConstants.pluginSampleId,
            name: CoreTestConstants.pluginSampleName,
            description: CoreTestConstants.pluginSampleDesc,
            version: CoreTestConstants.pluginSampleVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoreTestConstants.pluginSampleTopic],
            permissions: PluginPermissions(),
            intervalMs: CoreTestConstants.pluginSampleIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: CoreTestConstants.pluginSampleHash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: CoreTestConstants.pluginSampleTsMs,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginSampleTsMs,
            executionEngine: executionEngine
        )
    }

    /// 构造指定 wasmTargetAvailable 的最小合法 RustToolchainStatus 测试夹具。
    private func makeToolchainStatus(wasmTargetAvailable: Bool?) -> RustToolchainStatus {
        RustToolchainStatus(
            available: true,
            rustcPath: CoreTestConstants.wasmSampleRustcPath,
            rustcVersion: CoreTestConstants.wasmSampleRustcVersion,
            cargoPath: nil,
            cargoVersion: nil,
            checkedAt: CoreTestConstants.pluginSampleTsMs,
            source: .system,
            diagnostic: nil,
            wasmTargetAvailable: wasmTargetAvailable
        )
    }
}
