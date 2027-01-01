// 提供绑定稳定代码签名身份的受保护目录授权状态轻量持久化存储。
import Foundation

/// 基于 UserDefaults 存储与当前固定签名身份绑定的受保护目录授权记录，签名变更时自动失效。
@MainActor
public struct FolderPermissionStore {
    private let defaults: UserDefaults?

    /// 使用可选 UserDefaults 实例初始化目录授权存储，传 nil 时退化为纯内存无副作用模式。
    public init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    /// 按当前稳定签名身份键读取已确认授予的受保护目录权限状态，签名不匹配或失效时自动清空缓存。
    public func loadGrantedFolderStates(
        forIdentityKey identityKey: String?
    ) -> [SystemPermissionID: SystemPermissionState] {
        guard let defaults else {
            return [:]
        }
        guard let identityKey,
              !identityKey.isEmpty,
              let record = defaults.dictionary(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey),
              let storedKey = record[PermissionConstants.persistedFolderIdentityField] as? String,
              storedKey == identityKey else {
            defaults.removeObject(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey)
            return [:]
        }
        let rawIds = record[PermissionConstants.persistedFolderIdsField] as? [String] ?? []
        return decodeGrantedFolderStates(from: rawIds)
    }

    /// 将当前会话中已授予的受保护目录标识绑定当前稳定签名身份键写入持久化存储。
    public func saveFolderStates(
        _ states: [SystemPermissionID: SystemPermissionState],
        forIdentityKey identityKey: String?
    ) {
        guard let defaults else {
            return
        }
        guard let identityKey, !identityKey.isEmpty else {
            defaults.removeObject(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey)
            return
        }
        let grantedIds = states.compactMap { id, state in
            (id.isProtectedFolder && state == .granted) ? id.rawValue : nil
        }.sorted()
        guard !grantedIds.isEmpty else {
            defaults.removeObject(forKey: PermissionConstants.persistedFolderGrantsDefaultsKey)
            return
        }
        let payload: [String: Any] = [
            PermissionConstants.persistedFolderIdentityField: identityKey,
            PermissionConstants.persistedFolderIdsField: grantedIds,
        ]
        defaults.set(payload, forKey: PermissionConstants.persistedFolderGrantsDefaultsKey)
    }

    /// 将持久化原始标识字符串列表过滤映射为合法受保护目录的已授权状态表。
    private func decodeGrantedFolderStates(from rawIds: [String]) -> [SystemPermissionID: SystemPermissionState] {
        var result: [SystemPermissionID: SystemPermissionState] = [:]
        for rawId in rawIds {
            guard let id = SystemPermissionID(rawValue: rawId), id.isProtectedFolder else {
                continue
            }
            result[id] = .granted
        }
        return result
    }
}
