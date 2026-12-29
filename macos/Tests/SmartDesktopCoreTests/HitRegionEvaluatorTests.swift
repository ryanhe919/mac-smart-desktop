// 验证 AppKit 屏幕坐标翻转、热区边界命中与拖拽态强制捕获逻辑。
import SmartDesktopCore
import Testing

/// 覆盖点击穿透坐标换算与热区命中纯函数测试套件。
@Suite
struct HitRegionEvaluatorTests {
    private let evaluator = HitRegionEvaluator()
    private let standardWindow = ScreenRect(
        minX: CoreTestConstants.windowMinX,
        minY: CoreTestConstants.windowMinY,
        width: CoreTestConstants.windowWidth,
        height: CoreTestConstants.windowHeight
    )
    private let primaryRegion = HitRegion(
        x: CoreTestConstants.primaryRegionX,
        y: CoreTestConstants.primaryRegionY,
        width: CoreTestConstants.primaryRegionWidth,
        height: CoreTestConstants.primaryRegionHeight
    )
    private let secondaryRegion = HitRegion(
        x: CoreTestConstants.secondaryRegionX,
        y: CoreTestConstants.secondaryRegionY,
        width: CoreTestConstants.secondaryRegionWidth,
        height: CoreTestConstants.secondaryRegionHeight
    )

    /// 验证 AppKit 左下角屏幕坐标到 WebView 左上角视口坐标的 Y 轴翻转换算。
    @Test
    func flipsAppKitScreenCoordinatesToViewportCoordinates() {
        let topLeft = evaluator.viewportPoint(
            from: ScreenPoint(x: standardWindow.minX, y: standardWindow.maxY),
            in: standardWindow
        )
        #expect(topLeft == ViewportPoint(x: 0, y: 0))

        let bottomRight = evaluator.viewportPoint(
            from: ScreenPoint(x: standardWindow.maxX, y: standardWindow.minY),
            in: standardWindow
        )
        #expect(
            bottomRight == ViewportPoint(
                x: CoreTestConstants.windowWidth,
                y: CoreTestConstants.windowHeight
            )
        )

        let interior = evaluator.viewportPoint(
            from: ScreenPoint(x: CoreTestConstants.interiorScreenX, y: CoreTestConstants.interiorScreenY),
            in: standardWindow
        )
        #expect(
            interior == ViewportPoint(
                x: CoreTestConstants.expectedInteriorViewportX,
                y: CoreTestConstants.expectedInteriorViewportY
            )
        )

        let secondaryWindow = ScreenRect(
            minX: CoreTestConstants.secondaryMinX,
            minY: CoreTestConstants.secondaryMinY,
            width: CoreTestConstants.secondaryWidth,
            height: CoreTestConstants.secondaryHeight
        )
        let secondaryPoint = evaluator.viewportPoint(
            from: ScreenPoint(x: CoreTestConstants.secondaryScreenX, y: CoreTestConstants.secondaryScreenY),
            in: secondaryWindow
        )
        #expect(
            secondaryPoint == ViewportPoint(
                x: CoreTestConstants.expectedSecondaryViewportX,
                y: CoreTestConstants.expectedSecondaryViewportY
            )
        )
    }

    /// 验证点位于热区内部、四条边界与紧邻热区外侧时的精准命中判定。
    @Test
    func evaluatesInsideBoundaryAndOutsideSingleRegion() {
        let rightEdge = primaryRegion.x + primaryRegion.width
        let bottomEdge = primaryRegion.y + primaryRegion.height
        let center = ViewportPoint(
            x: primaryRegion.x + primaryRegion.width / 2,
            y: primaryRegion.y + primaryRegion.height / 2
        )

        #expect(evaluator.contains(center, in: primaryRegion) == true)
        #expect(evaluator.contains(ViewportPoint(x: primaryRegion.x, y: primaryRegion.y), in: primaryRegion) == true)
        #expect(evaluator.contains(ViewportPoint(x: rightEdge, y: primaryRegion.y), in: primaryRegion) == true)
        #expect(evaluator.contains(ViewportPoint(x: primaryRegion.x, y: bottomEdge), in: primaryRegion) == true)
        #expect(evaluator.contains(ViewportPoint(x: rightEdge, y: bottomEdge), in: primaryRegion) == true)

        let offset = CoreTestConstants.outsideOffsetPx
        #expect(evaluator.contains(ViewportPoint(x: primaryRegion.x - offset, y: center.y), in: primaryRegion) == false)
        #expect(evaluator.contains(ViewportPoint(x: rightEdge + offset, y: center.y), in: primaryRegion) == false)
        #expect(evaluator.contains(ViewportPoint(x: center.x, y: primaryRegion.y - offset), in: primaryRegion) == false)
        #expect(evaluator.contains(ViewportPoint(x: center.x, y: bottomEdge + offset), in: primaryRegion) == false)
    }

    /// 验证多热区命中、热区间空白穿透与零面积热区忽略逻辑。
    @Test
    func evaluatesMultipleAndZeroAreaRegions() {
        let regions = [primaryRegion, secondaryRegion]
        let secondCenter = ViewportPoint(
            x: secondaryRegion.x + secondaryRegion.width / 2,
            y: secondaryRegion.y + secondaryRegion.height / 2
        )
        let gapPoint = ViewportPoint(x: CoreTestConstants.gapPointX, y: CoreTestConstants.gapPointY)

        #expect(evaluator.shouldCaptureMouse(at: secondCenter, regions: regions, isDragging: false) == true)
        #expect(evaluator.shouldCaptureMouse(at: gapPoint, regions: regions, isDragging: false) == false)
        #expect(evaluator.shouldCaptureMouse(at: secondCenter, regions: [], isDragging: false) == false)

        let zeroWidth = HitRegion(
            x: CoreTestConstants.primaryRegionX,
            y: CoreTestConstants.primaryRegionY,
            width: CoreTestConstants.zeroDimension,
            height: CoreTestConstants.primaryRegionHeight
        )
        let zeroHeight = HitRegion(
            x: CoreTestConstants.primaryRegionX,
            y: CoreTestConstants.primaryRegionY,
            width: CoreTestConstants.primaryRegionWidth,
            height: CoreTestConstants.zeroDimension
        )
        let originPoint = ViewportPoint(x: CoreTestConstants.primaryRegionX, y: CoreTestConstants.primaryRegionY)
        #expect(evaluator.contains(originPoint, in: zeroWidth) == false)
        #expect(evaluator.contains(originPoint, in: zeroHeight) == false)
    }

    /// 验证屏幕指针落在窗口边界之外时拒绝捕获，在窗口热区内时正常捕获。
    @Test
    func evaluatesWindowBoundsGuard() {
        let regions = [primaryRegion, secondaryRegion]
        let outsideScreen = ScreenPoint(
            x: standardWindow.minX - CoreTestConstants.outsideOffsetPx,
            y: standardWindow.maxY - CoreTestConstants.primaryRegionY
        )
        let hitInsideScreen = ScreenPoint(
            x: standardWindow.minX + primaryRegion.x + CoreTestConstants.outsideOffsetPx,
            y: standardWindow.maxY - primaryRegion.y - CoreTestConstants.outsideOffsetPx
        )
        #expect(
            evaluator.shouldCaptureMouse(
                atScreenPoint: outsideScreen,
                windowFrame: standardWindow,
                regions: regions,
                isDragging: false
            ) == false
        )
        #expect(
            evaluator.shouldCaptureMouse(
                atScreenPoint: hitInsideScreen,
                windowFrame: standardWindow,
                regions: regions,
                isDragging: false
            ) == true
        )
    }

    /// 验证拖拽态即使指针移出全部热区与窗口边界外仍强制捕获鼠标以防拖拽中断。
    @Test
    func draggingAlwaysCapturesMouseEvenOutsideRegionsAndWindow() {
        let gapPoint = ViewportPoint(x: CoreTestConstants.gapPointX, y: CoreTestConstants.gapPointY)
        let farOutsideScreen = ScreenPoint(
            x: CoreTestConstants.farOutsideCoordinate,
            y: CoreTestConstants.farOutsideCoordinate
        )

        #expect(evaluator.shouldCaptureMouse(at: gapPoint, regions: [primaryRegion], isDragging: true) == true)
        #expect(evaluator.shouldCaptureMouse(at: gapPoint, regions: [], isDragging: true) == true)
        #expect(
            evaluator.shouldCaptureMouse(
                atScreenPoint: farOutsideScreen,
                windowFrame: standardWindow,
                regions: [primaryRegion],
                isDragging: true
            ) == true
        )
    }
}
