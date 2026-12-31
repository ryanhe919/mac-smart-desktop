// 验证 AI 布局原子清理归档的锁定保护、单活保底、恢复闭环与 SQLite 持久化一致性。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 DesktopStateService 与 M0SnapshotStore 的 applyAILayout 清理归档契约测试套件。
@Suite
struct AILayoutArchiveTests {
    /// 验证仅收纳合法活跃组件、忽略未知与重复标识并在局部模式绝对跳过已锁定锚点且落盘 SQLite。
    @Test
    @MainActor
    func applyAILayoutArchivesOnlyValidUnlockedWidgetsSkipsLockedAndPersistsSQLite() throws {
        let (tempDir, dbURL) = try makeTempSQLiteLocation()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let clock = AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs)
        let service = try DesktopStateService(database: SQLiteDatabase(url: dbURL), clock: clock)
        _ = try service.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        let lockedBefore = try #require(service.widget(id: M1SeedConstants.projectPodsId))
        let devPortsBefore = try #require(service.widget(id: M1SeedConstants.devPortsId))

        let requestedArchive = [
            CoreTestConstants.archiveUnknownWidgetId,
            M1SeedConstants.projectPodsId,
            M1SeedConstants.devPortsId,
            M1SeedConstants.devPortsId,
            M1SeedConstants.quickNoteId,
        ]
        let updated = try service.applyAILayout(
            placements: [
                M1SeedConstants.contextBriefId: GridRect(x: 8, y: 0, w: 4, h: 2),
                M1SeedConstants.inboxDockId: GridRect(x: 8, y: 2, w: 2, h: 2),
            ],
            archiveWidgetIds: requestedArchive,
            allowMovingLocked: false,
            updatedAtMs: CoreTestConstants.archiveUpdatedAtMs
        )

        #expect(updated.widgets.count == CoreTestConstants.archiveExpectedRetainedAfterTwoArchived)
        #expect(updated.archivedWidgets.count == CoreTestConstants.archiveExpectedArchivedAfterTwoArchived)
        let keptLocked = try #require(updated.widgets.first { $0.id == M1SeedConstants.projectPodsId })
        #expect(keptLocked.locked && keptLocked.grid == lockedBefore.grid)
        let archivedPorts = try #require(updated.archivedWidgets.first { $0.id == M1SeedConstants.devPortsId })
        #expect(archivedPorts.status == .archived && !archivedPorts.locked)
        #expect(archivedPorts.version == devPortsBefore.version + 1)
        #expect(archivedPorts.updatedAt == CoreTestConstants.archiveUpdatedAtMs)

        let reopened = try DesktopStateService(database: SQLiteDatabase(url: dbURL), clock: clock)
        #expect(reopened.currentSnapshot().widgets.count == CoreTestConstants.archiveExpectedRetainedAfterTwoArchived)
        #expect(reopened.currentSnapshot().archivedWidgets.map(\.id).contains(M1SeedConstants.devPortsId))
        #expect(reopened.currentSnapshot().archivedWidgets.map(\.id).contains(M1SeedConstants.quickNoteId))

        let restoredSnap = try reopened.restoreWidget(widgetId: M1SeedConstants.devPortsId, locked: false)
        #expect(restoredSnap.widgets.contains { $0.id == M1SeedConstants.devPortsId && $0.status == .active })
        #expect(!restoredSnap.archivedWidgets.contains { $0.id == M1SeedConstants.devPortsId })
    }

    /// 验证请求归档全部活跃组件时硬性保留至少一张活跃组件且归档原锁定组件后自动解除锁态。
    @Test
    @MainActor
    func applyAILayoutRetainsAtLeastOneActiveWidgetAndUnlocksArchivedLockedItem() throws {
        let service = try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs)
        )
        _ = try service.setLocked(widgetId: M1SeedConstants.projectPodsId, locked: true)
        let allIds = service.currentSnapshot().widgets.map(\.id)

        let updated = try service.applyAILayout(
            placements: [:],
            archiveWidgetIds: allIds,
            allowMovingLocked: true,
            updatedAtMs: CoreTestConstants.archiveUpdatedAtMs
        )

        #expect(updated.widgets.count == CoreConstants.layoutMinActiveWidgetsRetained)
        #expect(updated.widgets.first?.id == allIds.last)
        #expect(updated.archivedWidgets.count == allIds.count - CoreConstants.layoutMinActiveWidgetsRetained)
        #expect(updated.archivedWidgets.allSatisfy { $0.status == .archived && !$0.locked })
        let archivedPods = try #require(updated.archivedWidgets.first { $0.id == M1SeedConstants.projectPodsId })
        #expect(!archivedPods.locked)

        let restored = try service.restoreWidget(widgetId: M1SeedConstants.projectPodsId, locked: false)
        #expect(restored.widgets.contains { $0.id == M1SeedConstants.projectPodsId })
    }

    /// 验证当剩余组件坐标越界时整次归档与布局提交原子回滚不留脏状态，且内存存储保持同等语义。
    @Test
    @MainActor
    func applyAILayoutRollsBackArchiveOnInvalidPlacementAndMatchesM0Store() throws {
        let service = try DesktopStateService(
            database: SQLiteDatabase.inMemory(),
            clock: AutoPlanTestClock(initialMs: CoreTestConstants.initialClockMs)
        )
        let before = service.currentSnapshot()

        #expect {
            _ = try service.applyAILayout(
                placements: [
                    M1SeedConstants.contextBriefId: GridRect(
                        x: CoreTestConstants.outOfBoundsGridX,
                        y: 0,
                        w: CoreTestConstants.outOfBoundsGridW,
                        h: CoreTestConstants.layoutSmallSpan
                    ),
                ],
                archiveWidgetIds: [M1SeedConstants.devPortsId],
                allowMovingLocked: false,
                updatedAtMs: CoreTestConstants.archiveUpdatedAtMs
            )
        } throws: { error in
            (error as? SmartDesktopError)?.code == .invalidParams
        }
        #expect(service.currentSnapshot().widgets == before.widgets)
        #expect(service.currentSnapshot().archivedWidgets == before.archivedWidgets)

        let store = M0SnapshotStore(
            nowProvider: { Date(timeIntervalSince1970: CoreTestConstants.initialClockSeconds) }
        )
        let activeIds = store.currentSnapshot().widgets.map(\.id)
        let afterStore = try store.applyAILayout(
            placements: [:],
            archiveWidgetIds: activeIds,
            allowMovingLocked: true,
            updatedAtMs: CoreTestConstants.archiveUpdatedAtMs
        )
        #expect(afterStore.widgets.count == CoreConstants.layoutMinActiveWidgetsRetained)
        #expect(afterStore.archivedWidgets.count == activeIds.count - CoreConstants.layoutMinActiveWidgetsRetained)
    }

    /// 创建独立临时目录并返回 SQLite 磁盘持久化数据库文件地址。
    private func makeTempSQLiteLocation() throws -> (URL, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(CoreTestConstants.archiveSQLiteDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent(CoreTestConstants.archiveSQLiteFileName))
    }
}
