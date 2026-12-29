// 通过 Carbon 热键接口注册并管理全局呼出 HUD 快捷键。
import Carbon
import Foundation
import OSLog
import SmartDesktopCore

/// 负责向系统注册默认全局热键并在触发时回调主线程处理逻辑。
@MainActor
public final class GlobalHotKeyController {
    public var onHotKeyTriggered: (() -> Void)?

    private let logger = AppLogger.logger(for: .window)
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    /// 初始化全局热键控制器。
    public init() {}

    /// 按指定全局热键预设重新注册系统级 HUD 快捷键并返回是否注册成功。
    @discardableResult
    public func registerHotKey(preset: HUDHotKeyPreset) -> Bool {
        registerHotKey(
            keyCode: preset.carbonKeyCode,
            modifiers: preset.carbonModifiers,
            displayName: preset.displayName
        )
    }

    /// 注册默认的 Option+Space 全局热键并返回是否注册成功。
    @discardableResult
    public func registerDefaultHotKey() -> Bool {
        registerHotKey(preset: .optionSpace)
    }

    /// 按指定虚拟键码与修饰键标志注册全局热键。
    @discardableResult
    public func registerHotKey(
        keyCode: UInt32,
        modifiers: UInt32,
        displayName: String = CoreConstants.defaultHotKeyDisplay
    ) -> Bool {
        unregister()
        guard installCarbonEventHandler() else {
            return false
        }
        let hotKeyId = EventHotKeyID(
            signature: AppConstants.hotKeySignature,
            id: AppConstants.hotKeyIdentifier
        )
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyId,
            GetEventDispatcherTarget(),
            0,
            &hotKeyRef
        )
        guard status == noErr else {
            logger.error("Failed to register global hotkey: \(status)")
            unregister()
            return false
        }
        logger.info("Registered global hotkey \(displayName, privacy: .public)")
        return true
    }

    /// 注销已注册的全局热键并移除底层事件处理器。
    public func unregister() {
        if let existingHotKey = hotKeyRef {
            UnregisterEventHotKey(existingHotKey)
            hotKeyRef = nil
        }
        if let existingHandler = eventHandlerRef {
            RemoveEventHandler(existingHandler)
            eventHandlerRef = nil
        }
    }

    /// 在主线程安全派发全局热键触发回调。
    fileprivate func handleTriggered() {
        onHotKeyTriggered?()
    }

    /// 向系统事件分发目标安装 Carbon 热键按下回调处理器。
    private func installCarbonEventHandler() -> Bool {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetEventDispatcherTarget(),
            carbonHotKeyCallback,
            1,
            &eventSpec,
            userData,
            &eventHandlerRef
        )
        guard status == noErr else {
            logger.error("Failed to install Carbon hotkey event handler: \(status)")
            return false
        }
        return true
    }
}

/// 桥接 Carbon C 回调函数并将热键事件转发至主线程控制器。
private func carbonHotKeyCallback(
    _: EventHandlerCallRef?,
    _: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData else {
        return OSStatus(eventNotHandledErr)
    }
    let controller = Unmanaged<GlobalHotKeyController>.fromOpaque(userData).takeUnretainedValue()
    Task { @MainActor in
        controller.handleTriggered()
    }
    return noErr
}
