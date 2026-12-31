// 按会话隔离管理多轮精简对话历史、十轮检查点撤销栈与跨轮待确认锁定态。
import Foundation
import SmartDesktopCore

/// 并发安全地按 sessionId 隔离维护对话历史、撤销检查点栈与待确认锁定操作状态。
public actor AgentSessionStore {
    private var sessions: [String: AgentSessionState] = [:]
    private let maxHistoryTurns: Int
    private let maxCheckpoints: Int

    /// 使用最大历史轮数与最大撤销检查点上限初始化会话状态存储。
    public init(
        maxHistoryTurns: Int = LLMConstants.agentMaxHistoryTurns,
        maxCheckpoints: Int = LLMConstants.agentMaxCheckpoints
    ) {
        self.maxHistoryTurns = max(1, maxHistoryTurns)
        self.maxCheckpoints = max(1, maxCheckpoints)
    }

    /// 读取指定会话保留的最近多轮对话精简历史记录。
    public func history(for sessionId: String) -> [AgentConversationTurn] {
        sessions[sessionId]?.history ?? []
    }

    /// 读取指定会话当前挂起的上一轮锁定组件二次确认上下文。
    public func awaitingConfirmation(for sessionId: String) -> PendingLockedAction? {
        sessions[sessionId]?.awaitingLockedConfirmation
    }

    /// 更新或清空指定会话的锁定组件二次确认挂起状态。
    public func setAwaitingConfirmation(_ action: PendingLockedAction?, for sessionId: String) {
        var state = sessions[sessionId] ?? AgentSessionState()
        state.awaitingLockedConfirmation = action
        sessions[sessionId] = state
    }

    /// 追加一条完成轮次记录并在超过十二轮上限时先进先出裁剪最早记录。
    public func appendTurn(_ turn: AgentConversationTurn, for sessionId: String) {
        var state = sessions[sessionId] ?? AgentSessionState()
        state.history.append(turn)
        if state.history.count > maxHistoryTurns {
            state.history.removeFirst(state.history.count - maxHistoryTurns)
        }
        sessions[sessionId] = state
    }

    /// 将写操作前检查点压入指定会话的十轮撤销栈，超限时先进先出淘汰最早检查点。
    public func pushCheckpoint(_ record: AgentTurnCheckpointRecord, for sessionId: String) {
        var state = sessions[sessionId] ?? AgentSessionState()
        state.checkpoints.append(record)
        if state.checkpoints.count > maxCheckpoints {
            state.checkpoints.removeFirst(state.checkpoints.count - maxCheckpoints)
        }
        sessions[sessionId] = state
    }

    /// 仅当目标轮次检查点尚未记录原壁纸路径时补充写入首次原壁纸以锁定同轮初始状态。
    public func attachPreviousWallpaperPathIfUnset(
        _ path: String,
        turnId: String,
        for sessionId: String
    ) {
        guard !path.isEmpty,
              var state = sessions[sessionId],
              let index = state.checkpoints.lastIndex(where: { $0.turnId == turnId }),
              state.checkpoints[index].checkpoint.previousWallpaperPath == nil
        else {
            return
        }
        let existing = state.checkpoints[index].checkpoint
        let updated = DesktopCheckpoint(
            activeWidgets: existing.activeWidgets,
            archivedWidgets: existing.archivedWidgets,
            capturedAtMs: existing.capturedAtMs,
            previousWallpaperPath: path
        )
        state.checkpoints[index] = AgentTurnCheckpointRecord(turnId: turnId, checkpoint: updated)
        sessions[sessionId] = state
    }

    /// 弹出指定会话的最近或目标轮次检查点，并一并清理其后已失效的更新检查点。
    public func popCheckpoint(for sessionId: String, turnId: String?) -> AgentTurnCheckpointRecord? {
        guard var state = sessions[sessionId], !state.checkpoints.isEmpty else {
            return nil
        }
        let popped: AgentTurnCheckpointRecord
        if let turnId {
            guard let index = state.checkpoints.lastIndex(where: { $0.turnId == turnId }) else {
                return nil
            }
            popped = state.checkpoints[index]
            state.checkpoints.removeSubrange(index...)
        } else {
            popped = state.checkpoints.removeLast()
        }
        sessions[sessionId] = state
        return popped
    }

    /// 查询指定会话当前撤销栈中是否仍存在可回滚的桌面检查点。
    public func hasCheckpoint(for sessionId: String) -> Bool {
        !(sessions[sessionId]?.checkpoints.isEmpty ?? true)
    }

    /// 返回指定会话当前撤销栈中保存的检查点数量。
    public func checkpointCount(for sessionId: String) -> Int {
        sessions[sessionId]?.checkpoints.count ?? 0
    }

    /// 返回所有会话撤销检查点栈中仍引用的组件背景图资产标识集合以保护孤儿回收。
    public func referencedWidgetAssetRefs() -> Set<String> {
        var refs: Set<String> = []
        for state in sessions.values {
            for record in state.checkpoints {
                let widgets = record.checkpoint.activeWidgets + record.checkpoint.archivedWidgets
                for widget in widgets {
                    if let assetRef = widget.appearance?.referencedBackdropAssetRef {
                        refs.insert(assetRef)
                    }
                }
            }
        }
        return refs
    }

    /// 彻底清空指定会话的多轮对话历史、待确认锁定态与全部内存撤销检查点。
    public func reset(sessionId: String) {
        sessions.removeValue(forKey: sessionId)
    }
}

/// 封装单个对话会话在内存中维护的历史、检查点栈与锁定确认状态。
private struct AgentSessionState {
    var history: [AgentConversationTurn] = []
    var checkpoints: [AgentTurnCheckpointRecord] = []
    var awaitingLockedConfirmation: PendingLockedAction?
}
