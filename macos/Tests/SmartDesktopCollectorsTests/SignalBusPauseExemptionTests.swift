// 回归验证 SignalBus 在全局暂停期间阻断常规感知信号同时放行 pluginStateChanged 控制事件。
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 覆盖 SignalBus 暂停隔离与插件状态控制通道免阻塞特性的回归测试套件。
struct SignalBusPauseExemptionTests {
    /// 验证总线处于暂停态时丢弃常规采集与插件遥测帧，但立即向订阅者投递 pluginStateChanged 事件。
    @Test
    func signalBusAllowsPluginStateChangedThroughWhilePausedAndBlocksSensingSignals() async {
        let bus = SignalBus()
        let stream = bus.subscribe()
        let collectorTask = Task<[CollectorSignal], Never> {
            var received: [CollectorSignal] = []
            for await item in stream {
                received.append(item)
            }
            return received
        }

        bus.setPaused(true)
        #expect(bus.isPaused)

        bus.publish(
            .activeAppChanged(
                bundleId: CollectorsTestConstants.pauseExemptAppBundleId,
                appName: CollectorsTestConstants.pauseExemptAppName
            )
        )
        bus.publish(
            .pluginSignalUpdated(
                PluginSignalData(
                    topic: CollectorsTestConstants.pauseExemptTopic,
                    data: .object(["ok": .bool(true)]),
                    ts: CollectorsTestConstants.pauseExemptTsMs
                )
            )
        )

        let expectedPayload = makePluginStateChangedPayload()
        bus.publish(.pluginStateChanged(expectedPayload))
        try? await Task.sleep(nanoseconds: CollectorsTestConstants.pauseExemptWaitNanos)
        bus.finishAll()

        let received = await collectorTask.value
        #expect(received == [.pluginStateChanged(expectedPayload)])
    }

    /// 构造包含单条已批准插件摘要与不可用工具链状态的插件状态变更载荷夹具。
    private func makePluginStateChangedPayload() -> PluginStateChangedPayload {
        let summary = RustPluginSummary(
            id: CollectorsTestConstants.pauseExemptPluginId,
            name: CollectorsTestConstants.pauseExemptPluginName,
            description: CollectorsTestConstants.pauseExemptPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CollectorsTestConstants.pauseExemptTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: CollectorsTestConstants.pauseExemptHash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: nil,
            createdAt: CollectorsTestConstants.pauseExemptTsMs,
            updatedAt: CollectorsTestConstants.pauseExemptTsMs
        )
        let toolchain = RustToolchainStatus(
            available: false,
            rustcPath: nil,
            rustcVersion: nil,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: CollectorsTestConstants.pauseExemptTsMs
        )
        return PluginStateChangedPayload(plugins: [summary], rustToolchain: toolchain)
    }
}
