// 验证 OffscreenVisualVerifier 单组件裁剪矩形留白夹紧、坍塌尺寸回退与按目标组件过滤 DOM 缺陷。
import CoreGraphics
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 覆盖原生离屏验证器单组件特写裁剪几何夹紧与目标 DOM 缺陷过滤规则的测试套件。
@Suite
struct OffscreenWidgetCaptureTests {
    /// 验证正常内部与边缘矩形在 16px 留白下准确夹紧至 1280x800 视口边界内。
    @Test
    func offscreenVerifierClampsInteriorAndEdgeWidgetCropRects() {
        let interior = cropRect(
            x: AppUITestConstants.cropInteriorX,
            y: AppUITestConstants.cropInteriorY,
            width: AppUITestConstants.cropInteriorW,
            height: AppUITestConstants.cropInteriorH
        )
        #expect(interior == CGRect(x: 84, y: 104, width: 332, height: 232))

        let topLeftClamped = cropRect(
            x: AppUITestConstants.cropNearOriginX,
            y: AppUITestConstants.cropNearOriginY,
            width: AppUITestConstants.cropInteriorW,
            height: AppUITestConstants.cropInteriorH
        )
        #expect(topLeftClamped == CGRect(x: 0, y: 0, width: 322, height: 224))

        let bottomRightClamped = cropRect(
            x: AppUITestConstants.cropNearEdgeX,
            y: AppUITestConstants.cropNearEdgeY,
            width: AppUITestConstants.cropInteriorW,
            height: AppUITestConstants.cropInteriorH
        )
        #expect(bottomRightClamped == CGRect(x: 984, y: 604, width: 296, height: 196))
    }

    /// 验证宽高低于最小阈值或含非有限数值的坍塌矩形返回 nil 以安全回退全屏截图。
    @Test
    func offscreenVerifierFallsBackToNilOnCollapsedOrNonFiniteRect() {
        let collapsed = cropRect(
            x: 20,
            y: 20,
            width: AppUITestConstants.cropCollapsedSizePx,
            height: AppUITestConstants.cropInteriorH
        )
        #expect(collapsed == nil)

        let nanRect = cropRect(
            x: .nan,
            y: 20,
            width: AppUITestConstants.cropInteriorW,
            height: AppUITestConstants.cropInteriorH
        )
        #expect(nanRect == nil)
    }

    /// 验证 filterDOMIssues 在指定目标组件时保留自身与涉及该标识的碰撞缺陷并过滤无关条目。
    @Test
    func offscreenVerifierFiltersDOMIssuesByTargetWidgetId() {
        let ownIssue = DOMVisualIssue(
            widgetId: AppUITestConstants.cropTargetWidgetId,
            kind: .overflowClipping,
            detail: "text clipped"
        )
        let overlapWithTarget = DOMVisualIssue(
            widgetId: AppUITestConstants.cropOtherWidgetId,
            kind: .domOverlap,
            detail: "overlaps with \(AppUITestConstants.cropTargetWidgetId)"
        )
        let unrelatedIssue = DOMVisualIssue(
            widgetId: AppUITestConstants.cropUnrelatedWidgetId,
            kind: .blankRender,
            detail: "empty body"
        )
        let allIssues = [ownIssue, overlapWithTarget, unrelatedIssue]

        #expect(OffscreenVisualVerifier.filterDOMIssues(allIssues, for: nil) == allIssues)
        let filtered = OffscreenVisualVerifier.filterDOMIssues(
            allIssues,
            for: AppUITestConstants.cropTargetWidgetId
        )
        #expect(filtered == [ownIssue, overlapWithTarget])
    }

    /// 使用标准 1280x800 视口与 16px 留白调用 OffscreenVisualVerifier.clampedWidgetCropRect。
    private func cropRect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> CGRect? {
        OffscreenVisualVerifier.clampedWidgetCropRect(
            from: CGRect(x: x, y: y, width: width, height: height),
            viewportWidth: AppUITestConstants.cropViewportWidth,
            viewportHeight: AppUITestConstants.cropViewportHeight,
            padding: AppUITestConstants.cropPaddingPx
        )
    }
}
