// 回归验证 HitRegionEvaluator 悬停 1.02 倍外扩判定与双存储 clearPlannerStatus 清零防旧错复活。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖核心层热区悬停外扩与规划器错误状态清零回归的测试套件。
@MainActor
struct HitRegionHoverAndPlannerStatusTests {
    /// 验证 isHovered 为 true 时按 1.02 倍加滞回边距外扩判定边界，非悬停态严格守原始矩形。
    @Test
    func hitRegionEvaluatorExpandsBoundsOnHoverAndKeepsExactBaseRectWhenIdle() {
        let evaluator = HitRegionEvaluator()
        let idleRegion = HitRegion(
            x: CoreTestConstants.hoverBaseX,
            y: CoreTestConstants.hoverBaseY,
            width: CoreTestConstants.hoverBaseWidth,
            height: CoreTestConstants.hoverBaseHeight,
            isHovered: false
        )
        let hoveredRegion = HitRegion(
            x: CoreTestConstants.hoverBaseX,
            y: CoreTestConstants.hoverBaseY,
            width: CoreTestConstants.hoverBaseWidth,
            height: CoreTestConstants.hoverBaseHeight,
            isHovered: true
        )

        let leftInside = ViewportPoint(
            x: CoreTestConstants.hoverBaseX - CoreTestConstants.hoverExpectedExpandX + CoreTestConstants.hoverEdgeInsideEpsilon,
            y: CoreTestConstants.hoverBaseY + CoreTestConstants.hoverBaseHeight / 2
        )
        let rightInside = ViewportPoint(
            x: CoreTestConstants.hoverBaseX + CoreTestConstants.hoverBaseWidth + CoreTestConstants.hoverExpectedExpandX - CoreTestConstants.hoverEdgeInsideEpsilon,
            y: CoreTestConstants.hoverBaseY + CoreTestConstants.hoverBaseHeight / 2
        )
        let topInside = ViewportPoint(
            x: CoreTestConstants.hoverBaseX + CoreTestConstants.hoverBaseWidth / 2,
            y: CoreTestConstants.hoverBaseY - CoreTestConstants.hoverExpectedExpandY + CoreTestConstants.hoverEdgeInsideEpsilon
        )
        let bottomOutside = ViewportPoint(
            x: CoreTestConstants.hoverBaseX + CoreTestConstants.hoverBaseWidth / 2,
            y: CoreTestConstants.hoverBaseY + CoreTestConstants.hoverBaseHeight + CoreTestConstants.hoverExpectedExpandY + CoreTestConstants.hoverEdgeOutsideEpsilon
        )

        #expect(!evaluator.contains(leftInside, in: idleRegion))
        #expect(!evaluator.contains(rightInside, in: idleRegion))
        #expect(!evaluator.contains(topInside, in: idleRegion))
        #expect(evaluator.contains(leftInside, in: hoveredRegion))
        #expect(evaluator.contains(rightInside, in: hoveredRegion))
        #expect(evaluator.contains(topInside, in: hoveredRegion))
        #expect(!evaluator.contains(bottomOutside, in: hoveredRegion))
    }

    /// 验证 DesktopStateService 与 M0SnapshotStore 调用 clearPlannerStatus 后后续快照永不复活旧错误。
    @Test
    func clearPlannerStatusResetsAuthoritativeErrorAcrossBothStores() throws {
        let errorStatus = PlannerStatusPayload(
            state: .error,
            requestId: CoreTestConstants.plannerStaleErrorReqId,
            targetWidgetId: nil,
            message: CoreTestConstants.plannerStaleErrorMsg,
            errorCode: .llmUnavailable
        )

        let db = try SQLiteDatabase.inMemory()
        let service = try DesktopStateService(database: db)
        _ = service.updatePlannerStatus(errorStatus)
        #expect(service.currentSnapshot().plannerStatus.state == .error)
        let clearedServiceStatus = service.clearPlannerStatus()
        #expect(clearedServiceStatus.state == .idle)
        #expect(clearedServiceStatus.message == nil)
        #expect(clearedServiceStatus.errorCode == nil)
        #expect(service.currentSnapshot().plannerStatus.state == .idle)

        let m0Store = M0SnapshotStore()
        _ = m0Store.updatePlannerStatus(errorStatus)
        #expect(m0Store.currentSnapshot().plannerStatus.state == .error)
        let clearedM0 = m0Store.clearPlannerStatus()
        #expect(clearedM0.state == .idle)
        #expect(m0Store.currentSnapshot().plannerStatus.state == .idle)
    }
}
