// 验证单组件聚焦美学评估对中央呼吸区解除误杀封顶，并保持越界重叠与整桌硬阻断保底。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 LayoutAestheticEvaluator.evaluateFocusedWidget 与整桌评估在中央呼吸区及硬缺陷上的差异化判定。
@Suite
struct FocusedWidgetAestheticTests {
    /// 验证左右轨占满且聚焦组件落在中央呼吸区时正常扣分并提示，但总分高于六十五分不再误封顶。
    @Test
    func focusedWidgetInCenterBreathingZonePenalizesWithoutSixtyFiveCap() {
        let evaluator = LayoutAestheticEvaluator()
        let focused = makeWidget(
            id: CoreTestConstants.focusedCenterWidgetId,
            rect: makeCenterRect()
        )
        let widgets = makeFullSideRailsWidgets() + [focused]

        let report = evaluator.evaluateFocusedWidget(
            grid: .defaultConfig,
            widgets: widgets,
            focusWidgetId: focused.id
        )

        #expect(report.breathingScore < CoreConstants.aestheticMaxBreathingScore)
        #expect(report.issues.contains { $0.contains(CoreTestConstants.focusedBreathingKeyword) })
        #expect(report.overallScore > CoreTestConstants.aestheticHardBlockerCap)
    }

    /// 验证聚焦组件自身越界或与其他活跃组件重叠时仍被六十五分封顶并判定不通过。
    @Test
    func focusedWidgetCapsAtSixtyFiveWhenOutOfBoundsOrOverlapping() {
        let evaluator = LayoutAestheticEvaluator()
        let rails = makeFullSideRailsWidgets()

        let outOfBounds = makeWidget(
            id: CoreTestConstants.focusedOutOfBoundsWidgetId,
            rect: GridRect(
                x: CoreTestConstants.outOfBoundsGridX,
                y: CoreTestConstants.focusedCenterY,
                w: CoreTestConstants.outOfBoundsGridW,
                h: CoreTestConstants.focusedCenterH
            )
        )
        let oobReport = evaluator.evaluateFocusedWidget(
            grid: .defaultConfig,
            widgets: rails + [outOfBounds],
            focusWidgetId: outOfBounds.id
        )
        #expect(!oobReport.passed)
        #expect(oobReport.overallScore <= CoreTestConstants.aestheticHardBlockerCap)
        #expect(oobReport.issues.contains { $0.contains(CoreTestConstants.focusedOutOfBoundsKeyword) })

        let overlapping = makeWidget(
            id: CoreTestConstants.focusedOverlapWidgetId,
            rect: GridRect(
                x: CoreTestConstants.focusedOverlapX,
                y: CoreTestConstants.focusedCenterY,
                w: CoreTestConstants.focusedCenterW,
                h: CoreTestConstants.focusedCenterH
            )
        )
        let overlapReport = evaluator.evaluateFocusedWidget(
            grid: .defaultConfig,
            widgets: rails + [overlapping],
            focusWidgetId: overlapping.id
        )
        #expect(!overlapReport.passed)
        #expect(overlapReport.overallScore <= CoreTestConstants.aestheticHardBlockerCap)
        #expect(overlapReport.issues.contains { $0.contains(CoreTestConstants.focusedOverlapKeyword) })
    }

    /// 验证整桌 evaluate 面对中央呼吸区重度侵入时仍严格触发六十五分硬封顶并判定不通过。
    @Test
    func fullDesktopEvaluationStillCapsCenterInvasionAtSixtyFive() {
        let evaluator = LayoutAestheticEvaluator()
        let centerWidget = makeWidget(
            id: CoreTestConstants.focusedCenterWidgetId,
            rect: makeCenterRect()
        )
        let report = evaluator.evaluate(grid: .defaultConfig, widgets: [centerWidget])
        #expect(!report.passed)
        #expect(report.overallScore <= CoreTestConstants.aestheticHardBlockerCap)
        #expect(report.issues.contains { $0.contains(CoreTestConstants.focusedBreathingKeyword) })
    }

    /// 返回标准中央壁纸呼吸区四乘二网格矩形夹具。
    private func makeCenterRect() -> GridRect {
        GridRect(
            x: CoreTestConstants.focusedCenterX,
            y: CoreTestConstants.focusedCenterY,
            w: CoreTestConstants.focusedCenterW,
            h: CoreTestConstants.focusedCenterH
        )
    }

    /// 构造将左右四列轨道全部占满的六张活跃基准组件集合。
    private func makeFullSideRailsWidgets() -> [WidgetInstance] {
        let w = CoreTestConstants.focusedRailWidth
        let rightX = CoreTestConstants.aestheticRightRailX
        return [
            makeWidget(id: "w-rail-l1", rect: GridRect(x: 0, y: 0, w: w, h: CoreTestConstants.focusedTopRowH)),
            makeWidget(id: "w-rail-l2", rect: GridRect(x: 0, y: CoreTestConstants.focusedMidRowY, w: w, h: CoreTestConstants.focusedStandardRowH)),
            makeWidget(id: "w-rail-l3", rect: GridRect(x: 0, y: CoreTestConstants.focusedBottomRowY, w: w, h: CoreTestConstants.focusedBottomRowH)),
            makeWidget(id: "w-rail-r1", rect: GridRect(x: rightX, y: 0, w: w, h: CoreTestConstants.focusedTopRowH)),
            makeWidget(id: "w-rail-r2", rect: GridRect(x: rightX, y: CoreTestConstants.focusedMidRowY, w: w, h: CoreTestConstants.focusedStandardRowH)),
            makeWidget(id: "w-rail-r3", rect: GridRect(x: rightX, y: CoreTestConstants.focusedBottomRowY, w: w, h: CoreTestConstants.focusedBottomRowH)),
        ]
    }

    /// 构造指定标识与网格矩形的活跃便签小组件夹具实例。
    private func makeWidget(id: String, rect: GridRect) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: LayoutSolver.inferredSizeHint(for: rect),
            grid: rect,
            priorityScore: CoreTestConstants.focusedDefaultPriority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: CoreTestConstants.focusedDefaultVersion,
            createdAt: CoreTestConstants.initialClockMs,
            updatedAt: CoreTestConstants.initialClockMs,
            lastInteractedAt: CoreTestConstants.initialClockMs,
            payload: .schema(
                .quickNote(
                    QuickNoteConfig(
                        placeholder: CoreTestConstants.focusedNotePlaceholder,
                        monospace: true,
                        copyable: true
                    )
                )
            )
        )
    }
}
