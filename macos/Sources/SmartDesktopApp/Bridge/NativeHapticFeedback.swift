// 封装 macOS 原生 Force Touch 触控板微震反馈与减弱动效及无头环境静默守卫。
import AppKit
import Foundation

/// 定义桌面高频原生触控板微震反馈的三档模式。
public enum NativeHapticKind: Sendable, Equatable, CaseIterable {
    case alignment
    case generic
    case levelChange

    /// 返回当前微震档位对应的 AppKit 触觉反馈模式。
    public var feedbackPattern: NSHapticFeedbackManager.FeedbackPattern {
        switch self {
        case .alignment: .alignment
        case .generic: .generic
        case .levelChange: .levelChange
        }
    }
}

/// 在主线程安全调用系统触觉反馈并严格遵守无障碍与测试环境静默守卫。
public enum NativeHapticFeedback {
    /// 判定在当前减弱动效设置与运行环境条件下是否允许触发触觉反馈。
    public static func shouldTrigger(
        reducedMotion: Bool,
        isSystemReducedMotion: Bool,
        isHeadlessOrTesting: Bool
    ) -> Bool {
        !reducedMotion && !isSystemReducedMotion && !isHeadlessOrTesting
    }

    /// 探测当前进程是否处于单元测试或无头 CI 运行环境。
    public static func isHeadlessOrTestingEnvironment(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        hasXCTestClass: Bool = NSClassFromString(AppConstants.xcTestCaseClassName) != nil
    ) -> Bool {
        if AppConstants.headlessEnvKeys.contains(where: { environment[$0] != nil }) {
            return true
        }
        if arguments.contains(AppConstants.headlessLaunchArgument) {
            return true
        }
        return hasXCTestClass
    }

    /// 在主线程按指定档位触发一次触控板微震，命中静默守卫条件时直接返回。
    @MainActor
    public static func perform(_ kind: NativeHapticKind, reducedMotion: Bool = false) {
        let isHeadlessOrTesting = isHeadlessOrTestingEnvironment()
        let isSystemReducedMotion = (reducedMotion || isHeadlessOrTesting)
            ? false
            : NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard shouldTrigger(
            reducedMotion: reducedMotion,
            isSystemReducedMotion: isSystemReducedMotion,
            isHeadlessOrTesting: isHeadlessOrTesting
        ) else {
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(kind.feedbackPattern, performanceTime: .now)
    }
}
