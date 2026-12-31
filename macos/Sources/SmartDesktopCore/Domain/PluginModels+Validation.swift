// 提供 Rust 插件标识、信号主题命名空间、指令名与源码 SHA-256 哈希的统一边界格式校验器。
import Foundation

/// 提供 PluginId、PluginSignalTopic 与源码 SHA-256 哈希的统一边界格式校验器。
public enum PluginSignalTopicValidator {
    /// 校验字符串是否严格匹配规范小写插件标识符格式。
    public static func isValidPluginId(_ pluginId: String) -> Bool {
        guard !pluginId.isEmpty, pluginId.count <= CoreConstants.pluginIdMaxLength else {
            return false
        }
        return pluginId.range(
            of: CoreConstants.pluginIdRegexPattern,
            options: .regularExpression
        ) != nil
    }

    /// 校验字符串是否严格匹配 plugin.<pluginId>.<metric> 命名空间格式。
    public static func isValidPluginSignalTopic(_ topic: String) -> Bool {
        guard topic.count >= CoreConstants.pluginSignalTopicMinLength,
              topic.count <= CoreConstants.pluginSignalTopicMaxLength else {
            return false
        }
        return topic.range(
            of: CoreConstants.pluginSignalTopicRegexPattern,
            options: .regularExpression
        ) != nil
    }

    /// 校验插件信号主题格式合法且严格归属于指定插件标识前缀。
    public static func isTopic(_ topic: String, ownedBy pluginId: String) -> Bool {
        guard isValidPluginId(pluginId), isValidPluginSignalTopic(topic) else {
            return false
        }
        return topic.hasPrefix("\(CoreConstants.pluginSignalTopicPrefix)\(pluginId).")
    }

    /// 从合法插件信号主题中提取归属插件标识，非法主题返回空值。
    public static func extractPluginId(from topic: String) -> String? {
        guard isValidPluginSignalTopic(topic) else {
            return nil
        }
        let segments = topic.split(separator: ".")
        guard segments.count == 3 else {
            return nil
        }
        return String(segments[1])
    }

    /// 校验字符串是否为 64 位小写十六进制 SHA-256 摘要。
    public static func isValidSHA256Hex(_ value: String) -> Bool {
        guard value.count == CoreConstants.pluginSHA256HexLength else {
            return false
        }
        return value.range(
            of: CoreConstants.pluginSHA256RegexPattern,
            options: .regularExpression
        ) != nil
    }

    /// 校验字符串是否严格匹配插件双向指令名正则表达式契约。
    public static func isValidPluginCommandName(_ command: String) -> Bool {
        command.range(
            of: CoreConstants.pluginCommandNameRegexPattern,
            options: .regularExpression
        ) != nil
    }
}
