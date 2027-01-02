// 验证阶段三 CoreHashing、SystemTimeData.makeCurrent 时区格式化及 DesktopStateService 边界约束回归。
import CryptoKit
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖阶段三公共哈希工具、系统时间时区格式化与权威状态服务错误边界的回归测试套件。
@Suite
@MainActor
struct Phase3CoreRegressionTests {
    /// 验证 CoreHashing 的 FNV-1a 稳定性、SHA-256 摘要编码与大小写敏感度开关。
    @Test
    func coreHashingProducesDeterministicFNVAndSHA256AndRespectsCaseFlag() {
        let hashA1 = CoreHashing.fnv1a64Hex(CoreTestConstants.phase3FNVSampleA)
        let hashA2 = CoreHashing.fnv1a64Hex(CoreTestConstants.phase3FNVSampleA)
        let hashB = CoreHashing.fnv1a64Hex(CoreTestConstants.phase3FNVSampleB)
        let emptyHash = CoreHashing.fnv1a64Hex("")
        #expect(hashA1 == hashA2)
        #expect(hashA1 != hashB)
        #expect(hashA1.count == CoreTestConstants.phase3FNVExpectedLength)
        #expect(emptyHash.count == CoreTestConstants.phase3FNVExpectedLength)

        let data = Data(CoreTestConstants.phase3SHA256Input.utf8)
        let hexFromData = CoreHashing.sha256Hex(of: data)
        let hexFromDigest = CoreHashing.sha256Hex(of: SHA256.hash(data: data))
        #expect(hexFromData == CoreTestConstants.phase3SHA256ExpectedLower)
        #expect(hexFromDigest == CoreTestConstants.phase3SHA256ExpectedLower)

        #expect(CoreHashing.isValidSHA256Hex(CoreTestConstants.phase3SHA256ExpectedLower))
        #expect(!CoreHashing.isValidSHA256Hex(CoreTestConstants.phase3SHA256ExpectedUpper, lowercaseOnly: true))
        #expect(CoreHashing.isValidSHA256Hex(CoreTestConstants.phase3SHA256ExpectedUpper, lowercaseOnly: false))
        #expect(!CoreHashing.isValidSHA256Hex(CoreTestConstants.phase3SHA256InvalidChar, lowercaseOnly: false))
        #expect(!CoreHashing.isValidSHA256Hex(CoreTestConstants.phase3SHA256ShortHex, lowercaseOnly: false))
    }

    /// 验证 SystemTimeData.makeCurrent 在跨日时区下准确输出时间戳、时区标识与公历 ISO 日期。
    @Test
    func systemTimeDataMakeCurrentFormatsTimezoneAndDateAccurately() throws {
        let instant = Date(timeIntervalSince1970: CoreTestConstants.phase3RolloverDateSeconds)
        let cases: [(String, String)] = [
            (CoreTestConstants.phase3UTCIdentifier, CoreTestConstants.phase3ExpectedUTCDate),
            (CoreTestConstants.phase3ShanghaiIdentifier, CoreTestConstants.phase3ExpectedShanghaiDate),
            (CoreTestConstants.phase3NewYorkIdentifier, CoreTestConstants.phase3ExpectedNewYorkDate),
        ]
        for (tzId, expectedDate) in cases {
            let tz = try #require(TimeZone(identifier: tzId))
            let timeData = SystemTimeData.makeCurrent(nowDate: instant, timeZone: tz)
            #expect(timeData.now == CoreTestConstants.phase3RolloverDateMs)
            #expect(timeData.timezone == tzId)
            #expect(timeData.isoDate == expectedDate)
        }
    }

    /// 验证 DesktopStateService 拒绝越界网格放置与无存储权限组件的私有状态写入。
    @Test
    func desktopStateServiceRejectsOutOfBoundsPlacementAndUnauthorizedState() throws {
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory())
        let outOfBoundsX = GridRect(
            x: CoreTestConstants.outOfBoundsGridX,
            y: 0,
            w: CoreTestConstants.outOfBoundsGridW,
            h: 1
        )
        let outOfBoundsY = GridRect(
            x: 0,
            y: CoreTestConstants.outOfBoundsGridY,
            w: 1,
            h: CoreTestConstants.outOfBoundsGridH
        )
        #expect {
            _ = try service.updatePlacement(widgetId: M1SeedConstants.quickNoteId, grid: outOfBoundsX, locked: true)
        } throws: { ($0 as? SmartDesktopError)?.code == .invalidParams }
        #expect {
            _ = try service.updatePlacement(widgetId: M1SeedConstants.quickNoteId, grid: outOfBoundsY, locked: true)
        } throws: { ($0 as? SmartDesktopError)?.code == .invalidParams }
        #expect {
            _ = try service.updateState(
                widgetId: M1SeedConstants.projectPodsId,
                state: [CoreConstants.quickNoteStateKey: .string(CoreTestConstants.updatedNoteContent)]
            )
        } throws: { ($0 as? SmartDesktopError)?.code == .capabilityDenied }
    }

    /// 验证满屏锁定组件占满网格时恢复归档组件安全抛出 layoutNoSpace 错误。
    @Test
    func desktopStateServiceThrowsLayoutNoSpaceWhenLockedBlockersFillGrid() throws {
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory())
        let grid = service.currentSnapshot().grid
        let halfRows = max(1, grid.rows / 2)
        let blockers = [
            makeSandboxWidget(
                id: CoreTestConstants.phase3BlockerTopId,
                rect: GridRect(x: 0, y: 0, w: grid.columns, h: halfRows),
                locked: true
            ),
            makeSandboxWidget(
                id: CoreTestConstants.phase3BlockerBottomId,
                rect: GridRect(x: 0, y: halfRows, w: grid.columns, h: grid.rows - halfRows),
                locked: true
            ),
        ]
        let archived = makeSandboxWidget(
            id: CoreTestConstants.phase3ArchivedTargetId,
            rect: GridRect(x: 0, y: 0, w: CoreTestConstants.movedGridW, h: CoreTestConstants.movedGridH),
            locked: false
        )
        let checkpoint = DesktopCheckpoint(
            activeWidgets: blockers,
            archivedWidgets: [archived],
            capturedAtMs: CoreTestConstants.initialClockMs
        )
        _ = try service.restoreCheckpoint(checkpoint, updatedAtMs: CoreTestConstants.initialClockMs)
        #expect {
            _ = try service.restoreWidget(widgetId: CoreTestConstants.phase3ArchivedTargetId, locked: false)
        } throws: { ($0 as? SmartDesktopError)?.code == .layoutNoSpace }
    }

    /// 构造用于满屏锁定回归验证的最小沙箱组件夹具。
    private func makeSandboxWidget(id: String, rect: GridRect, locked: Bool) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: id,
            source: .userPrompt,
            status: .active,
            locked: locked,
            sizeHint: .medium,
            grid: rect,
            priorityScore: 0.5,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: [:],
            version: 1,
            createdAt: CoreTestConstants.initialClockMs,
            updatedAt: CoreTestConstants.initialClockMs,
            lastInteractedAt: CoreTestConstants.initialClockMs,
            payload: .sandbox(
                SandboxMetadata(
                    html: CoreTestConstants.phase3SampleSandboxHTML,
                    auditedAt: CoreTestConstants.initialClockMs,
                    contentHash: CoreTestConstants.sampleSandboxHash
                )
            )
        )
    }
}
