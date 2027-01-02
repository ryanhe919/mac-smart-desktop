// 定义跨内存状态存储与 SQLite 持久化状态服务共享的权威快照存储协议。
import Foundation

/// 抽象 BridgeRouter 读写桌面权威状态快照与组件生命周期的核心存储接口。
@MainActor
public protocol SnapshotStoring: AnyObject, Sendable {
    /// 返回当前权威持有的完整桌面状态快照。
    func currentSnapshot() -> StateSnapshot

    /// 按唯一标识查找当前桌面活跃组件实例。
    func widget(id: String) -> WidgetInstance?

    /// 按唯一标识查询活跃组件声明的能力白名单。
    func capabilities(for widgetId: String) throws -> WidgetCapabilities

    /// 切换指定活跃小组件的锁定锚点状态并返回更新后的实例。
    func setLocked(widgetId: String, locked: Bool) throws -> WidgetInstance

    /// 更新指定活跃小组件的网格坐标与锁定状态并返回更新后的实例。
    func updatePlacement(widgetId: String, grid: GridRect, locked: Bool) throws -> WidgetInstance

    /// 校验存储权限后持久化指定活跃小组件的私有状态并返回更新结果。
    func updateState(widgetId: String, state: JSONObject) throws -> WidgetUpdateStateResult

    /// 更新指定活跃小组件（或全桌活跃小组件）外观配置并可选写入新建默认外观偏好。
    func updateWidgetAppearance(
        id: String,
        appearance: WidgetAppearance?,
        applyToAll: Bool,
        setAsDefault: Bool
    ) throws -> (widget: WidgetInstance, snapshot: StateSnapshot)

    /// 汇总全部活跃组件、历史抽屉与默认外观中引用的背景图资产标识供孤儿回收使用。
    func referencedWidgetAssetRefs() -> Set<String>

    /// 将指定活跃小组件收纳至历史抽屉并返回最新全量状态快照。
    func archiveWidget(widgetId: String) throws -> StateSnapshot

    /// 从历史抽屉恢复指定小组件至桌面活跃列表并返回最新全量状态快照。
    func restoreWidget(widgetId: String, locked: Bool) throws -> StateSnapshot

    /// 从活跃列表或历史抽屉永久删除指定小组件并返回最新全量状态快照。
    func deleteWidget(widgetId: String) throws -> StateSnapshot

    /// 落位新建生成组件或原地微调已有组件内容并持久化返回最新全量状态快照。
    func upsertGeneratedWidget(_ widget: WidgetInstance, isNew: Bool) throws -> StateSnapshot

    /// 按可选首选网格坐标落位新建生成组件或原地微调已有组件并持久化返回最新全量快照。
    func upsertGeneratedWidget(
        _ widget: WidgetInstance,
        isNew: Bool,
        preferredGrid: GridRect?
    ) throws -> StateSnapshot

    /// 原子提交经视觉验证的 AI 布局坐标变更与可选冗余组件收纳并按锁定契约保留既有内容。
    func applyAILayout(
        placements: [String: GridRect],
        archiveWidgetIds: [String],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot

    /// 按锚点安全局部重排策略提交目标坐标变更，自动轻推碰撞未锁定邻居并保留全部锁定标记。
    func applyPlacementWithLocalReflow(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot

    /// 原子恢复指定检查点中的活跃与历史抽屉全部组件并同步落盘与更新内存快照。
    func restoreCheckpoint(_ checkpoint: DesktopCheckpoint, updatedAtMs: Int64) throws -> StateSnapshot

    /// 更新快照中的主题与无障碍状态并返回生效的主题模型。
    @discardableResult
    func updateTheme(_ theme: ThemeState) -> ThemeState

    /// 更新快照中的窗口双态模式并返回生效的窗口模式。
    @discardableResult
    func updateWindowMode(_ mode: WindowMode) -> WindowMode

    /// 更新快照中的规划器执行进度状态并返回生效状态负载。
    @discardableResult
    func updatePlannerStatus(_ status: PlannerStatusPayload) -> PlannerStatusPayload

    /// 将权威状态快照中的规划器状态重置为空闲并返回最新状态负载。
    @discardableResult
    func clearPlannerStatus() -> PlannerStatusPayload

    /// 重新生成并写入最新系统时间信号负载。
    @discardableResult
    func refreshSystemTime() -> SystemTimeData

    /// 同步最新 Rust 插件摘要列表与工具链探测状态至内存快照并返回状态变更负载。
    @discardableResult
    func updatePluginState(
        plugins: [RustPluginSummary],
        rustToolchain: RustToolchainStatus
    ) -> PluginStateChangedPayload

    /// 将经单一信任边界校验的插件遥测信号帧写入内存快照缓存并更新对应插件最近信号时间。
    @discardableResult
    func updatePluginSignal(_ signal: PluginSignalData) -> PluginSignalData

    /// 清理被移除插件关联的内存信号缓存、插件条目及绑定桌面组件并返回权威快照。
    func removePluginData(pluginId: String, removeBoundWidgets: Bool) throws -> StateSnapshot

    /// 返回当前已加载的本地持久化用户偏好记忆列表（按最近更新时间倒序）。
    func currentUserMemories() -> [UserMemoryItem]

    /// 写入或更新单条本地用户偏好记忆并返回最新记忆列表。
    @discardableResult
    func upsertUserMemory(key: String, value: String) throws -> [UserMemoryItem]

    /// 按语义键名删除单条本地用户偏好记忆并返回最新记忆列表。
    @discardableResult
    func deleteUserMemory(key: String) throws -> [UserMemoryItem]

    /// 清空全部本地用户偏好记忆并返回空列表。
    @discardableResult
    func clearUserMemories() throws -> [UserMemoryItem]
}

/// 为 SnapshotStoring 提供缺省参数的向后兼容便利实现与安全默认降级。
public extension SnapshotStoring {
    /// 原子提交经视觉验证的 AI 布局坐标变更且不归档任何活跃组件。
    @discardableResult
    func applyAILayout(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        try applyAILayout(
            placements: placements,
            archiveWidgetIds: [],
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
    }

    /// 默认忽略首选网格参数并委托至基础生成组件持久化方法以兼容测试替身。
    func upsertGeneratedWidget(
        _ widget: WidgetInstance,
        isNew: Bool,
        preferredGrid _: GridRect?
    ) throws -> StateSnapshot {
        try upsertGeneratedWidget(widget, isNew: isNew)
    }

    /// 默认降级调用零重叠 AI 布局提交方法以兼容仅实现基础协议的测试替身。
    func applyPlacementWithLocalReflow(
        placements: [String: GridRect],
        allowMovingLocked: Bool,
        updatedAtMs: Int64
    ) throws -> StateSnapshot {
        try applyAILayout(
            placements: placements,
            archiveWidgetIds: [],
            allowMovingLocked: allowMovingLocked,
            updatedAtMs: updatedAtMs
        )
    }

    /// 默认通过将规划器状态更新为空闲实现状态清空以兼容内存存储与测试替身。
    @discardableResult
    func clearPlannerStatus() -> PlannerStatusPayload {
        updatePlannerStatus(
            PlannerStatusPayload(
                state: .idle,
                requestId: nil,
                targetWidgetId: nil,
                message: nil,
                errorCode: nil
            )
        )
    }

    /// 默认返回空记忆数组以兼容不持久化用户偏好记忆的测试替身。
    func currentUserMemories() -> [UserMemoryItem] {
        []
    }

    /// 默认空实现写入并返回空记忆数组以兼容不持久化用户偏好记忆的测试替身。
    @discardableResult
    func upsertUserMemory(key _: String, value _: String) throws -> [UserMemoryItem] {
        []
    }

    /// 默认空实现删除并返回空记忆数组以兼容不持久化用户偏好记忆的测试替身。
    @discardableResult
    func deleteUserMemory(key _: String) throws -> [UserMemoryItem] {
        []
    }

    /// 默认空实现清空并返回空记忆数组以兼容不持久化用户偏好记忆的测试替身。
    @discardableResult
    func clearUserMemories() throws -> [UserMemoryItem] {
        []
    }

    /// 默认抛出组件不存在错误以兼容未实现外观更新的轻量测试替身。
    func updateWidgetAppearance(
        id: String,
        appearance _: WidgetAppearance?,
        applyToAll _: Bool,
        setAsDefault _: Bool
    ) throws -> (widget: WidgetInstance, snapshot: StateSnapshot) {
        throw SmartDesktopError.widgetNotFound("Widget '\(id)' not found")
    }

    /// 默认扫描当前快照活跃与历史组件提取已引用的背景图资产标识集合。
    func referencedWidgetAssetRefs() -> Set<String> {
        let snapshot = currentSnapshot()
        return Set((snapshot.widgets + snapshot.archivedWidgets).compactMap { $0.appearance?.referencedBackdropAssetRef })
    }
}
