// 定义本地优先持久化用户偏好记忆条目与偏好变更动作模型。
import Foundation

/// 表示持久化存储在本地 SQLite user_memories 表中的单条脱敏用户偏好记忆。
public struct UserMemoryItem: Codable, Sendable, Equatable, Identifiable {
    public let key: String
    public let value: String
    public let updatedAt: Int64

    /// 返回用于列表与视图标识绑定的稳定偏好键名。
    public var id: String {
        key
    }

    /// 使用语义键名、脱敏偏好值与 Unix 毫秒更新时间初始化单条用户偏好记忆。
    public init(key: String, value: String, updatedAt: Int64) {
        self.key = key
        self.value = value
        self.updatedAt = updatedAt
    }
}

/// 枚举 save_user_preference 原子工具支持的三类本地偏好记忆操作动作。
public enum UserMemoryMutationAction: String, Codable, Sendable, CaseIterable, Equatable {
    case upsert
    case delete
    case clear
}
