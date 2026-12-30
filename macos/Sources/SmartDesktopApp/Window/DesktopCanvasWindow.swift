// 定义承载桌面透明画布的无边框双态原生窗口子类。
import AppKit
import CoreGraphics

/// 无边框透明桌面画布窗口，按模式动态控制键盘焦点与桌面层级。
@MainActor
public final class DesktopCanvasWindow: NSWindow {
    public var allowsKeyFocus: Bool = false
    public var onEscapePressed: (() -> Bool)?

    /// 返回稳固位于桌面图标层之上且低于普通应用窗口的窗口层级。
    public static var desktopLayerLevel: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + AppConstants.desktopWindowLevelOffset)
    }

    /// 使用目标屏幕矩形创建透明无边框桌面画布窗口。
    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        configureDesktopAppearance()
    }

    /// 返回当前窗口是否允许成为接收键盘输入的焦点窗口。
    override public var canBecomeKey: Bool {
        allowsKeyFocus
    }

    /// 阻止无边框画布窗口抢占应用主窗口身份。
    override public var canBecomeMain: Bool {
        false
    }

    /// 保持桌面画布窗口在非聚焦态下依然维持活跃液态玻璃外观。
    @objc(_hasActiveAppearanceIgnoringKeyFocus)
    public var keepsActiveGlassAppearance: Bool {
        true
    }

    /// 保持无边框桌面画布按控制器计算的显示器可见矩形精确定位，禁止系统自动钳位偏移。
    override public func constrainFrameRect(_ frameRect: NSRect, to _: NSScreen?) -> NSRect {
        frameRect
    }

    /// 仅在控制器确认需要原生消费取消操作（如 HUD 态）时拦截，其余交由默认响应链透传。
    override public func cancelOperation(_ sender: Any?) {
        if onEscapePressed?() == true {
            return
        }
        super.cancelOperation(sender)
    }

    /// 仅在 Escape 按键由原生消费（如 HUD 态）时拦截，桌面编辑态交由默认响应链透传。
    override public func keyDown(with event: NSEvent) {
        if event.keyCode == AppConstants.escapeKeyCode, onEscapePressed?() == true {
            return
        }
        super.keyDown(with: event)
    }

    /// 配置透明背景、跨桌面空间集合行为、悬停响应与初始桌面层属性。
    private func configureDesktopAppearance() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        level = Self.desktopLayerLevel
        ignoresMouseEvents = true
    }
}
