// 通过 Carbon 热键接口同时注册并精准分发全局 HUD 呼出与一键隐身快捷键。
import Carbon
import Foundation
import OSLog
import SmartDesktopCore

/// 负责向系统注册双全局热键并在触发时按事件标识回调主线程处理逻辑。
@MainActor
public final class GlobalHotKeyController {
    public var onHotKeyTriggered: (() -> Void)?
    public var onStealthHotKeyTriggered: (() -> Void)?
    public private(set) var hudHotKeyConflictDisplay: String?
    public private(set) var stealthHotKeyConflictDisplay: String?

    /// 返回当前全部处于系统占用冲突状态的全局热键描述列表。
    public var activeConflictDescriptions: [String] {
        var conflicts: [String] = []
        if let hudConflict = hudHotKeyConflictDisplay {
            conflicts.append(String(format: AppConstants.hotKeyLabelHUDFormat, hudConflict))
        }
        if let stealthConflict = stealthHotKeyConflictDisplay {
            conflicts.append(String(format: AppConstants.hotKeyLabelStealthFormat, stealthConflict))
        }
        return conflicts
    }

    private let logger = AppLogger.logger(for: .window)
    private nonisolated(unsafe) var hudHotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var stealthHotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var eventHandlerRef: EventHandlerRef?

    /// 初始化双全局热键控制器。
    public init() {}

    /// 销毁控制器前依次注销全部 Carbon 热键并移除事件处理器，杜绝悬空回调指针。
    deinit {
        if let existingHUD = hudHotKeyRef {
            UnregisterEventHotKey(existingHUD)
        }
        if let existingStealth = stealthHotKeyRef {
            UnregisterEventHotKey(existingStealth)
        }
        if let existingHandler = eventHandlerRef {
            RemoveEventHandler(existingHandler)
        }
    }

    /// 按指定全局热键预设重新注册系统级 HUD 快捷键并返回是否注册成功。
    @discardableResult
    public func registerHotKey(preset: HUDHotKeyPreset) -> Bool {
        registerHotKey(
            keyCode: preset.carbonKeyCode,
            modifiers: preset.carbonModifiers,
            displayName: preset.displayName
        )
    }

    /// 注册默认的 Option+Space 全局 HUD 热键并返回是否注册成功。
    @discardableResult
    public func registerDefaultHotKey() -> Bool {
        registerHotKey(preset: .optionSpace)
    }

    /// 按指定虚拟键码与修饰键标志重新注册 HUD 全局热键且不影响一键隐身热键。
    @discardableResult
    public func registerHotKey(
        keyCode: UInt32,
        modifiers: UInt32,
        displayName: String = CoreConstants.defaultHotKeyDisplay
    ) -> Bool {
        unregisterHUDHotKey()
        guard let ref = registerCarbonHotKey(
            id: AppConstants.hotKeyIdentifier,
            keyCode: keyCode,
            modifiers: modifiers,
            displayName: displayName
        ) else {
            hudHotKeyConflictDisplay = displayName
            removeEventHandlerIfUnused()
            return false
        }
        hudHotKeyConflictDisplay = nil
        hudHotKeyRef = ref
        return true
    }

    /// 按指定隐身热键预设注册或注销全局一键隐身热键，关闭时不干扰 HUD 热键。
    @discardableResult
    public func registerStealthHotKey(preset: StealthHotKeyPreset) -> Bool {
        unregisterStealthHotKey()
        guard let keyCode = preset.carbonKeyCode,
              let modifiers = preset.carbonModifiers
        else {
            stealthHotKeyConflictDisplay = nil
            logger.info("Disabled global stealth hotkey")
            return true
        }
        guard let ref = registerCarbonHotKey(
            id: AppConstants.stealthHotKeyIdentifier,
            keyCode: keyCode,
            modifiers: modifiers,
            displayName: preset.displayName
        ) else {
            stealthHotKeyConflictDisplay = preset.displayName
            removeEventHandlerIfUnused()
            return false
        }
        stealthHotKeyConflictDisplay = nil
        stealthHotKeyRef = ref
        return true
    }

    /// 仅注销已注册的 HUD 全局热键并在无剩余热键时释放事件处理器。
    public func unregisterHUDHotKey() {
        if let existing = hudHotKeyRef {
            UnregisterEventHotKey(existing)
            hudHotKeyRef = nil
        }
        hudHotKeyConflictDisplay = nil
        removeEventHandlerIfUnused()
    }

    /// 仅注销已注册的一键隐身全局热键并在无剩余热键时释放事件处理器。
    public func unregisterStealthHotKey() {
        if let existing = stealthHotKeyRef {
            UnregisterEventHotKey(existing)
            stealthHotKeyRef = nil
        }
        stealthHotKeyConflictDisplay = nil
        removeEventHandlerIfUnused()
    }

    /// 注销全部已注册的全局热键并移除底层 Carbon 事件处理器。
    public func unregister() {
        if let existingHUD = hudHotKeyRef {
            UnregisterEventHotKey(existingHUD)
            hudHotKeyRef = nil
        }
        if let existingStealth = stealthHotKeyRef {
            UnregisterEventHotKey(existingStealth)
            stealthHotKeyRef = nil
        }
        hudHotKeyConflictDisplay = nil
        stealthHotKeyConflictDisplay = nil
        removeEventHandlerIfUnused()
    }

    /// 在主线程按 Carbon 热键标识精准派发 HUD 呼出或一键隐身回调。
    public func handleTriggered(hotKeyId: UInt32) {
        switch hotKeyId {
        case AppConstants.hotKeyIdentifier:
            onHotKeyTriggered?()
        case AppConstants.stealthHotKeyIdentifier:
            onStealthHotKeyTriggered?()
        default:
            logger.warning("Ignored unrecognized Carbon hotkey identifier: \(hotKeyId)")
        }
    }

    /// 按热键编号、键码与修饰键向 Carbon 分发器注册单个全局热键句柄。
    private func registerCarbonHotKey(
        id: UInt32,
        keyCode: UInt32,
        modifiers: UInt32,
        displayName: String
    ) -> EventHotKeyRef? {
        guard ensureCarbonEventHandler() else {
            return nil
        }
        let hotKeyId = EventHotKeyID(signature: AppConstants.hotKeySignature, id: id)
        var createdRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyId,
            GetEventDispatcherTarget(),
            0,
            &createdRef
        )
        guard status == noErr, let createdRef else {
            AppLogger.warning(
                category: .window,
                "Failed registering global hotkey \(displayName)",
                detail: "OSStatus=\(status)"
            )
            return nil
        }
        logger.info("Registered global hotkey \(displayName, privacy: .public)")
        return createdRef
    }

    /// 懒安装共享 Carbon 热键按下回调处理器，避免重复安装。
    private func ensureCarbonEventHandler() -> Bool {
        if eventHandlerRef != nil {
            return true
        }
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

    /// 当两类全局热键均已注销时释放底层 Carbon 事件处理器句柄。
    private func removeEventHandlerIfUnused() {
        guard hudHotKeyRef == nil, stealthHotKeyRef == nil, let existingHandler = eventHandlerRef else {
            return
        }
        RemoveEventHandler(existingHandler)
        eventHandlerRef = nil
    }
}

/// 桥接 Carbon C 回调函数，读取 EventHotKeyID 后转发至主线程控制器精准分发。
private func carbonHotKeyCallback(
    _: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData, let event else {
        return OSStatus(eventNotHandledErr)
    }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == AppConstants.hotKeySignature else {
        return OSStatus(eventNotHandledErr)
    }
    let identifier = hotKeyID.id
    let controller = Unmanaged<GlobalHotKeyController>.fromOpaque(userData).takeUnretainedValue()
    Task { @MainActor in
        controller.handleTriggered(hotKeyId: identifier)
    }
    return noErr
}
