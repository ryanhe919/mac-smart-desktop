// 扩展 DesktopStateService 提供本地优先用户偏好记忆的缓存查询、规范化写入、删除与清空能力。
import Foundation

/// 为 DesktopStateService 扩展面向本地 SQLite user_memories 表的偏好记忆权威管理方法。
public extension DesktopStateService {
    /// 返回当前已缓存的全部本地用户偏好记忆条目（按更新时间倒序）。
    func currentUserMemories() -> [UserMemoryItem] {
        userMemories
    }

    /// 规范化裁剪键值长度并原子写入单条用户偏好记忆，超出容量上限时按 LRU 淘汰最旧项。
    @discardableResult
    func upsertUserMemory(key: String, value: String) throws -> [UserMemoryItem] {
        let normalizedKey = Self.normalizeMemoryField(key, maxLength: CoreConstants.userMemoryMaxKeyLength)
        let normalizedValue = Self.normalizeMemoryField(value, maxLength: CoreConstants.userMemoryMaxValueLength)
        guard !normalizedKey.isEmpty, !normalizedValue.isEmpty else {
            throw SmartDesktopError.invalidParams("User memory key and value must be non-empty")
        }
        try userMemoryRepository.upsert(
            key: normalizedKey,
            value: normalizedValue,
            updatedAt: clock.nowTimestampMs(),
            maxEntries: CoreConstants.userMemoryMaxEntries
        )
        userMemories = try userMemoryRepository.fetchAll()
        return userMemories
    }

    /// 按规范化语义键名删除单条本地用户偏好记忆并刷新内存缓存。
    @discardableResult
    func deleteUserMemory(key: String) throws -> [UserMemoryItem] {
        let normalizedKey = Self.normalizeMemoryField(key, maxLength: CoreConstants.userMemoryMaxKeyLength)
        guard !normalizedKey.isEmpty else {
            throw SmartDesktopError.invalidParams("User memory key must be non-empty")
        }
        try userMemoryRepository.delete(key: normalizedKey)
        userMemories = try userMemoryRepository.fetchAll()
        return userMemories
    }

    /// 清空全部本地持久化用户偏好记忆并同步重置内存缓存。
    @discardableResult
    func clearUserMemories() throws -> [UserMemoryItem] {
        try userMemoryRepository.clearAll()
        userMemories = []
        return []
    }

    /// 折叠空白换行并按协议上限截断单条偏好记忆键或值文本。
    private static func normalizeMemoryField(_ raw: String, maxLength: Int) -> String {
        let collapsed = raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(collapsed.prefix(maxLength))
    }
}
