// 提供基于 macOS Keychain 的 API Key 隔离读写协议与生产实现，确保凭据绝不落盘明文。
import Foundation
import Security
import SmartDesktopCore

/// 抽象 API Key 安全凭据存取接口，支持测试注入内存凭据桩并隔离真实 Keychain。
public protocol CredentialStoring: Sendable {
    /// 读取指定账户名托管的密钥明文，不存在时返回空值。
    func loadAPIKey(for account: String) throws -> String?

    /// 将指定账户名的密钥明文安全保存或更新至受保护凭据存储。
    func saveAPIKey(_ apiKey: String, for account: String) throws

    /// 从受保护凭据存储删除指定账户名的密钥记录。
    func deleteAPIKey(for account: String) throws
}

/// 为凭据存储协议提供 Google AI Studio API Key 的默认账户便捷读写扩展。
public extension CredentialStoring {
    /// 读取托管于默认账户的 Google AI Studio API Key。
    func loadGeminiAPIKey() throws -> String? {
        try loadAPIKey(for: LLMConstants.geminiAPIKeyAccount)
    }

    /// 保存或更新 Google AI Studio API Key 至默认托管账户。
    func saveGeminiAPIKey(_ apiKey: String) throws {
        try saveAPIKey(apiKey, for: LLMConstants.geminiAPIKeyAccount)
    }

    /// 删除默认账户下托管的 Google AI Studio API Key。
    func deleteGeminiAPIKey() throws {
        try deleteAPIKey(for: LLMConstants.geminiAPIKeyAccount)
    }

    /// 返回当前凭据存储中是否存在非空的 Google AI Studio API Key。
    func hasGeminiAPIKey() -> Bool {
        guard let value = try? loadGeminiAPIKey() else {
            return false
        }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 使用 macOS Security 框架将云端模型 API Key 严格隔离存储于系统钥匙串的凭据库。
public struct KeychainCredentialStore: CredentialStoring {
    private let service: String

    /// 使用指定钥匙串服务名初始化凭据存储实例。
    public init(service: String = LLMConstants.keychainServiceName) {
        self.service = service
    }

    /// 从 macOS Keychain 读取指定账户对应的 API Key，不存在时返回空值。
    public func loadAPIKey(for account: String) throws -> String? {
        var query = baseQuery(for: account)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw SmartDesktopError.internalError("Keychain read failed with OSStatus \(status)")
        }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw SmartDesktopError.internalError("Keychain returned malformed credential data")
        }
        return value
    }

    /// 将非空 API Key 写入或更新至 macOS Keychain，传入空白文本时移除已有凭据。
    public func saveAPIKey(_ apiKey: String, for account: String) throws {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            try deleteAPIKey(for: account)
            return
        }
        let encoded = Data(trimmed.utf8)
        let query = baseQuery(for: account)
        let attributes: [String: Any] = [
            kSecValueData as String: encoded,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = encoded
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw SmartDesktopError.internalError("Keychain add failed with OSStatus \(addStatus)")
            }
            return
        }
        throw SmartDesktopError.internalError("Keychain update failed with OSStatus \(updateStatus)")
    }

    /// 从 macOS Keychain 删除指定账户对应的 API Key，记录不存在时视为幂等成功。
    public func deleteAPIKey(for account: String) throws {
        let status = SecItemDelete(baseQuery(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SmartDesktopError.internalError("Keychain delete failed with OSStatus \(status)")
        }
    }

    /// 构造指向当前服务与账户名的基础 Keychain 通用密码查询字典。
    private func baseQuery(for account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
