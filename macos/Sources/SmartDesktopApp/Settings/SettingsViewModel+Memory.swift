// 扩展 SettingsViewModel 封装原生设置页本地 AI 偏好记忆的刷新、单条删除与一键清空动作。
import Foundation
import SmartDesktopCore

/// 为 SettingsViewModel 扩展面向 SQLite user_memories 表的偏好记忆交互控制方法。
public extension SettingsViewModel {
    /// 拉取最新本地持久化用户偏好记忆列表并同步刷新设置界面展示。
    func refreshUserMemories() {
        userMemories = onFetchUserMemories?() ?? []
        userMemoryNotice = nil
    }

    /// 按语义键名删除单条本地用户偏好记忆并更新列表状态。
    func deleteUserMemory(key: String) {
        userMemoryNotice = nil
        do {
            if let updated = try onDeleteUserMemory?(key) {
                userMemories = updated
            } else {
                userMemories.removeAll { $0.key == key }
            }
        } catch let error as SmartDesktopError {
            userMemoryNotice = error.userMessage
        } catch {
            userMemoryNotice = error.localizedDescription
        }
    }

    /// 一键清空全部本地保存的用户偏好记忆并同步重置展示列表。
    func clearUserMemories() {
        userMemoryNotice = nil
        do {
            userMemories = try onClearUserMemories?() ?? []
        } catch let error as SmartDesktopError {
            userMemoryNotice = error.userMessage
        } catch {
            userMemoryNotice = error.localizedDescription
        }
    }
}
