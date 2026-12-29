// 验证 M0SnapshotStore 内存权威状态存储的锁定、排布、主题、窗口模式与时间刷新。
import Foundation
import SmartDesktopCore
import Testing

/// 为内存状态存储提供线程安全可控时间的测试时钟盒。
private final class MutableTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var currentSeconds: TimeInterval

    /// 使用指定初始时间戳秒数初始化可控时钟。
    init(initialSeconds: TimeInterval) {
        currentSeconds = initialSeconds
    }

    /// 读取当前测试时钟对应的日期对象。
    func now() -> Date {
        lock.withLock { Date(timeIntervalSince1970: currentSeconds) }
    }

    /// 将测试时钟推进到指定目标时间戳秒数。
    func set(seconds: TimeInterval) {
        lock.withLock { currentSeconds = seconds }
    }
}

/// 覆盖 M0SnapshotStore 核心状态读写与领域错误抛出的测试套件。
@Suite
@MainActor
struct M0SnapshotStoreTests {
    /// 验证初始种子快照包含 2 个默认组件、12×8 网格与注入时钟生成的系统时间信号。
    @Test
    func initializesSeedSnapshotWithInjectedClock() throws {
        let (store, _) = try makeStore()
        let snapshot = store.currentSnapshot()

        #expect(snapshot.widgets.count == CoreTestConstants.expectedSeedWidgetCount)
        #expect(snapshot.archivedWidgets.isEmpty)
        #expect(snapshot.grid == .defaultConfig)
        #expect(snapshot.windowMode == .desktop)
        #expect(snapshot.theme == .defaultDark)
        #expect(snapshot.generatedAt == CoreTestConstants.initialClockMs)
        #expect(snapshot.signals.systemTime.now == CoreTestConstants.initialClockMs)
        #expect(snapshot.signals.systemTime.timezone == CoreTestConstants.testTimeZoneIdentifier)
        #expect(snapshot.signals.systemTime.isoDate == CoreTestConstants.initialClockIsoDate)
        #expect(store.widget(id: M0SeedConstants.projectsWidgetId)?.locked == true)
        #expect(store.widget(id: M0SeedConstants.quickNoteWidgetId)?.locked == false)
    }

    /// 验证 setLocked 正确切换组件锁定状态、递增版本号并在未知组件时抛出 widgetNotFound。
    @Test
    func setLockedUpdatesWidgetAndRejectsUnknownId() throws {
        let (store, clock) = try makeStore()
        clock.set(seconds: CoreTestConstants.advancedClockSeconds)

        let lockedWidget = try store.setLocked(widgetId: M0SeedConstants.quickNoteWidgetId, locked: true)
        #expect(lockedWidget.locked == true)
        #expect(lockedWidget.version == CoreTestConstants.expectedVersionAfterFirstMutation)
        #expect(lockedWidget.updatedAt == CoreTestConstants.advancedClockMs)
        #expect(lockedWidget.lastInteractedAt == CoreTestConstants.advancedClockMs)
        #expect(store.currentSnapshot().generatedAt == CoreTestConstants.advancedClockMs)

        let unlockedWidget = try store.setLocked(widgetId: M0SeedConstants.quickNoteWidgetId, locked: false)
        #expect(unlockedWidget.locked == false)
        #expect(unlockedWidget.version == CoreTestConstants.expectedVersionAfterSecondMutation)

        #expect(throws: SmartDesktopError.widgetNotFound("Widget '\(CoreTestConstants.unknownWidgetId)' not found")) {
            _ = try store.setLocked(widgetId: CoreTestConstants.unknownWidgetId, locked: true)
        }
    }

    /// 验证 updatePlacement 正确回写合法网格位置、锁定状态与递增版本号。
    @Test
    func updatePlacementPersistsGridAndVersion() throws {
        let (store, clock) = try makeStore()
        clock.set(seconds: CoreTestConstants.advancedClockSeconds)
        let targetGrid = GridRect(
            x: CoreTestConstants.movedGridX,
            y: CoreTestConstants.movedGridY,
            w: CoreTestConstants.movedGridW,
            h: CoreTestConstants.movedGridH
        )

        let moved = try store.updatePlacement(
            widgetId: M0SeedConstants.quickNoteWidgetId,
            grid: targetGrid,
            locked: true
        )
        #expect(moved.grid == targetGrid)
        #expect(moved.locked == true)
        #expect(moved.version == CoreTestConstants.expectedVersionAfterFirstMutation)
        #expect(store.widget(id: M0SeedConstants.quickNoteWidgetId)?.grid == targetGrid)
    }

    /// 验证 updatePlacement 拒绝超出 12×8 网格边界的坐标与未知 widgetId。
    @Test
    func updatePlacementRejectsOutOfBoundsAndUnknownId() throws {
        let (store, _) = try makeStore()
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
        let validGrid = GridRect(
            x: CoreTestConstants.movedGridX,
            y: CoreTestConstants.movedGridY,
            w: CoreTestConstants.movedGridW,
            h: CoreTestConstants.movedGridH
        )

        #expect {
            _ = try store.updatePlacement(widgetId: M0SeedConstants.quickNoteWidgetId, grid: outOfBoundsX, locked: true)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
        #expect {
            _ = try store.updatePlacement(widgetId: M0SeedConstants.quickNoteWidgetId, grid: outOfBoundsY, locked: true)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
        #expect {
            _ = try store.updatePlacement(widgetId: CoreTestConstants.unknownWidgetId, grid: validGrid, locked: true)
        } throws: { error in
            (error as? SmartDesktopError)?.code == .widgetNotFound
        }
    }

    /// 验证 updateTheme、updateWindowMode 与 refreshSystemTime 同步刷新权威快照状态。
    @Test
    func updatesThemeWindowModeAndRefreshesSystemTime() throws {
        let (store, clock) = try makeStore()
        clock.set(seconds: CoreTestConstants.advancedClockSeconds)

        let lightTheme = ThemeState(
            appearance: .light,
            accentColor: CoreTestConstants.sampleLightAccentHex,
            wallpaperTone: .light,
            wallpaperLuminance: CoreTestConstants.sampleLightLuminance,
            reducedTransparency: true,
            reducedMotion: true
        )
        #expect(store.updateTheme(lightTheme) == lightTheme)
        #expect(store.currentSnapshot().theme == lightTheme)
        #expect(store.updateWindowMode(.hud) == .hud)
        #expect(store.currentSnapshot().windowMode == .hud)

        let refreshedTime = store.refreshSystemTime()
        #expect(refreshedTime.now == CoreTestConstants.advancedClockMs)
        #expect(refreshedTime.timezone == CoreTestConstants.testTimeZoneIdentifier)
        #expect(refreshedTime.isoDate == CoreTestConstants.advancedClockIsoDate)
        #expect(store.currentSnapshot().signals.systemTime == refreshedTime)
        #expect(store.currentSnapshot().generatedAt == CoreTestConstants.advancedClockMs)
    }

    /// 构造使用确定性注入时钟与固定时区的 M0 内存状态存储实例。
    private func makeStore() throws -> (M0SnapshotStore, MutableTestClock) {
        let clock = MutableTestClock(initialSeconds: CoreTestConstants.initialClockSeconds)
        let timeZone = try #require(TimeZone(identifier: CoreTestConstants.testTimeZoneIdentifier))
        let store = M0SnapshotStore(
            nowProvider: { clock.now() },
            timeZoneProvider: { timeZone }
        )
        return (store, clock)
    }
}
