// 实现 M3-06 隔离 Swift 压力测试：FSEvents 3000 写入风暴、LayoutSolver 千次求解与 SQLite 十万行压测。
import Darwin
import Foundation
@testable import SmartDesktopCollectors
import SmartDesktopCore
import Testing

/// 线程安全统计 FSEvents 去抖合批回调次数的轻量原子计数盒。
private final class CallbackCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var total: Int = 0

    /// 原子递增一次去抖合批回调计数。
    func increment() {
        lock.withLock { total += 1 }
    }

    /// 读取当前累计触发的去抖回调总次数。
    func value() -> Int {
        lock.withLock { total }
    }
}

/// 实现可复现高密度随机场景生成的确定性 SplitMix64 伪随机数生成器。
private struct SplitMix64RNG {
    private var state: UInt64

    /// 使用固定 64 位种子初始化确定性伪随机数生成器。
    init(seed: UInt64) {
        state = seed
    }

    /// 生成下一个 64 位无符号伪随机数。
    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 生成位于闭区间内的确定性整数。
    mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(nextUInt64() % span)
    }

    /// 生成位于 [0, 1) 区间内的双精度随机浮点数。
    mutating func nextUnitDouble() -> Double {
        Double(nextUInt64() >> 11) * (1.0 / Double(UInt64(1) << 53))
    }
}

/// 覆盖 M3-06 全部三项原生定量压力测试红线的物理隔离测试套件。
@Suite(.serialized)
struct SmartDesktopStressTests {
    /// 压测 FSEvents 3,000 次写入风暴下的去抖合批稳定性与采集进程低 CPU 红线。
    @Test
    func fseventsWriteStormStaysDebouncedAndLowCPU() async throws {
        let dir = try makeTempDir(prefix: StressConstants.fsStormTempDirPrefix)
        defer { try? FileManager.default.removeItem(at: dir) }

        let counter = CallbackCounter()
        let watcher = DirectoryWatcher(
            label: StressConstants.fsStormWatcherLabel,
            debounceSeconds: StressConstants.fsStormDebounceSeconds
        ) {
            counter.increment()
        }
        watcher.start(paths: [dir.path])
        defer { watcher.stop() }
        try await Task.sleep(nanoseconds: StressConstants.fsStormWarmupNanos)

        let startCPU = Self.processCPUSeconds()
        let startNanos = DispatchTime.now().uptimeNanoseconds
        let output = try await runExternalWriteStorm(in: dir)
        try await waitForStormCallbacks(counter: counter)
        let endNanos = DispatchTime.now().uptimeNanoseconds
        let endCPU = Self.processCPUSeconds()
        watcher.stop()

        let wallSeconds = max(
            StressConstants.minWallFloorSeconds,
            Double(endNanos - startNanos) / StressConstants.nanosPerSecond
        )
        let cpuSeconds = max(0.0, endCPU - startCPU)
        let cpuPercent = (cpuSeconds / wallSeconds) * StressConstants.percentScale
        let callbacks = counter.value()

        print(
            "[STRESS][FSEvents] writes=\(StressConstants.fsStormTotalWrites) "
                + "callbacks=\(callbacks) wall=\(Self.fmt(wallSeconds))s "
                + "selfCPU=\(Self.fmt(cpuSeconds))s cpuPct=\(Self.fmt(cpuPercent))%"
        )
        #expect(output.exitCode == 0 && !output.timedOut)
        #expect(callbacks >= 1 && callbacks <= StressConstants.fsStormMaxCallbacks)
        #expect(cpuPercent < StressConstants.fsStormMaxCPUPercent)
    }

    /// 压测 LayoutSolver 50 组高密度锁定锚点 × 20 次共 1,000 次求解的 P99 延迟与零违规率。
    @Test
    func layoutSolverThousandHighDensitySolvesMeetP99AndZeroViolations() {
        let solver = LayoutSolver()
        let grid = GridConfig.defaultConfig
        var rng = SplitMix64RNG(seed: StressConstants.layoutRngSeed)
        var latenciesMs: [Double] = []
        latenciesMs.reserveCapacity(StressConstants.layoutTotalSolves)
        var lockViolations = 0
        var overlapViolations = 0

        for groupIdx in 0 ..< StressConstants.layoutScenarioGroups {
            let lockedAnchors = Self.generateRandomLockedAnchors(grid: grid, groupIdx: groupIdx, rng: &rng)
            let baseCandidates = Self.generateUnlockedCandidates(grid: grid, groupIdx: groupIdx, rng: &rng)
            for solveIdx in 0 ..< StressConstants.layoutSolvesPerGroup {
                let widgets = Self.mutatePriorities(lockedAnchors + baseCandidates, rng: &rng)
                let prevActive = Set(widgets.filter { $0.status == .active }.map(\.id))
                let requested = Set(baseCandidates.prefix(solveIdx % 2).map(\.id))
                let t0 = DispatchTime.now().uptimeNanoseconds
                let plan = solver.solve(
                    grid: grid,
                    widgets: widgets,
                    newlyRequestedIds: requested,
                    previouslyActiveIds: prevActive
                )
                let t1 = DispatchTime.now().uptimeNanoseconds
                latenciesMs.append(Double(t1 - t0) / StressConstants.nanosPerMillisecond)
                lockViolations += Self.countLockViolations(expectedLocked: lockedAnchors, plan: plan)
                overlapViolations += Self.countOverlapOrBoundViolations(active: plan.activeWidgets, grid: grid)
            }
        }

        let sorted = latenciesMs.sorted()
        let p50Ms = Self.percentile(sorted, StressConstants.layoutP50Percentile)
        let p99Ms = Self.percentile(sorted, StressConstants.layoutP99Percentile)
        let maxMs = sorted.last ?? 0.0

        print(
            "[STRESS][LayoutSolver] solves=\(sorted.count) p50=\(Self.fmt(p50Ms))ms "
                + "p99=\(Self.fmt(p99Ms))ms max=\(Self.fmt(maxMs))ms "
                + "lockViolations=\(lockViolations) overlaps=\(overlapViolations)"
        )
        #expect(sorted.count == StressConstants.layoutTotalSolves)
        #expect(lockViolations == 0)
        #expect(overlapViolations == 0)
        #expect(p99Ms < StressConstants.layoutMaxP99Ms)
    }

    /// 压测 SQLite 100,000 行活动事件写入、近 7 天查询延迟与 14 天滚动清理性能。
    @Test
    func sqliteHundredThousandEventsQueryAndPruneMeetThresholds() throws {
        let dir = try makeTempDir(prefix: StressConstants.sqliteTempDirPrefix)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent(StressConstants.sqliteTempFileName)
        let database = try SQLiteDatabase(url: dbURL)
        let repository = ActivityRepository(database: database)

        let insertStart = DispatchTime.now().uptimeNanoseconds
        try Self.insertHundredThousandEvents(database: database)
        let insertMs = Double(DispatchTime.now().uptimeNanoseconds - insertStart) / StressConstants.nanosPerMillisecond

        let totalCount = try Self.countActivityRows(database: database)
        #expect(totalCount == StressConstants.sqliteTotalRows)

        let sevenDaysCutoff = StressConstants.sqliteBaseNowMs
            - StressConstants.sqliteRecentQueryDays * CoreConstants.millisecondsPerDay
        let queryStart = DispatchTime.now().uptimeNanoseconds
        let recent = try repository.fetchRecent(
            sinceMs: sevenDaysCutoff,
            limit: CoreConstants.defaultActivityFetchLimit
        )
        let queryMs = Double(DispatchTime.now().uptimeNanoseconds - queryStart) / StressConstants.nanosPerMillisecond

        let fourteenDaysCutoff = StressConstants.sqliteBaseNowMs
            - StressConstants.sqliteRetentionDays * CoreConstants.millisecondsPerDay
        let pruneStart = DispatchTime.now().uptimeNanoseconds
        let prunedCount = try repository.pruneOlderThan(cutoffMs: fourteenDaysCutoff)
        let pruneMs = Double(DispatchTime.now().uptimeNanoseconds - pruneStart) / StressConstants.nanosPerMillisecond
        let remainingCount = try Self.countActivityRows(database: database)

        print(
            "[STRESS][SQLite] rows=\(totalCount) insert=\(Self.fmt(insertMs))ms "
                + "query7d=\(Self.fmt(queryMs))ms returned=\(recent.count) "
                + "pruned=\(prunedCount) prune=\(Self.fmt(pruneMs))ms remaining=\(remainingCount)"
        )
        #expect(recent.count == CoreConstants.defaultActivityFetchLimit)
        #expect(recent.allSatisfy { $0.createdAt >= sevenDaysCutoff })
        #expect(queryMs < StressConstants.sqliteMaxQueryMs)
        #expect(prunedCount > 0)
        #expect(remainingCount == totalCount - prunedCount)
    }

    /// 在独立外部子进程中向目标目录执行 3,000 次突发文件写入。
    private func runExternalWriteStorm(in dir: URL) async throws -> ProcessOutput {
        try await LocalProcessRunner().run(
            executablePath: StressConstants.fsStormWriterExecutable,
            arguments: [
                "-c",
                StressConstants.fsStormWriterScript,
                dir.path,
                String(StressConstants.fsStormTotalWrites),
                String(StressConstants.fsStormFileSlots),
            ],
            currentDirectoryURL: nil,
            timeoutSeconds: StressConstants.fsStormWriterTimeoutSeconds
        )
    }

    /// 轮询等待写入风暴后的去抖回调落稳以保证回调计数与 CPU 采样完整。
    private func waitForStormCallbacks(counter: CallbackCounter) async throws {
        for _ in 0 ..< StressConstants.fsStormMaxWaitSteps {
            if counter.value() > 0 {
                break
            }
            try await Task.sleep(nanoseconds: StressConstants.fsStormPollStepNanos)
        }
        try await Task.sleep(nanoseconds: StressConstants.fsStormSettleNanos)
    }

    /// 读取当前进程累计用户态加内核态 CPU 耗时秒数（不含外部子进程）。
    private static func processCPUSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let userSec = Double(usage.ru_utime.tv_sec)
            + Double(usage.ru_utime.tv_usec) / StressConstants.microsPerSecond
        let sysSec = Double(usage.ru_stime.tv_sec)
            + Double(usage.ru_stime.tv_usec) / StressConstants.microsPerSecond
        return userSec + sysSec
    }

    /// 为单组高密度排版压测随机生成 3 至 5 个不重叠的已锁定锚点组件。
    private static func generateRandomLockedAnchors(
        grid: GridConfig,
        groupIdx: Int,
        rng: inout SplitMix64RNG
    ) -> [WidgetInstance] {
        let targetCount = rng.nextInt(in: StressConstants.layoutMinLockedAnchors ... StressConstants.layoutMaxLockedAnchors)
        var anchors: [WidgetInstance] = []
        let sizes: [(SizeHint, Int, Int)] = [(.small, 2, 2), (.medium, 4, 2), (.large, 4, 3)]
        for anchorIdx in 0 ..< targetCount {
            let pick = sizes[rng.nextInt(in: 0 ... (sizes.count - 1))]
            guard let rect = findNonOverlappingRandomRect(
                w: pick.1,
                h: pick.2,
                grid: grid,
                existing: anchors.map(\.grid),
                rng: &rng
            ) else {
                continue
            }
            anchors.append(makeWidget(
                id: "locked-\(groupIdx)-\(anchorIdx)",
                locked: true,
                sizeHint: pick.0,
                grid: rect,
                priority: 0.95
            ))
        }
        return anchors
    }

    /// 尝试为高密度随机锚点找到一个不与已有锁定矩形重叠的合法网格位置。
    private static func findNonOverlappingRandomRect(
        w: Int,
        h: Int,
        grid: GridConfig,
        existing: [GridRect],
        rng: inout SplitMix64RNG
    ) -> GridRect? {
        for _ in 0 ..< StressConstants.layoutMaxPlacementAttempts {
            let x = rng.nextInt(in: 0 ... (grid.columns - w))
            let y = rng.nextInt(in: 0 ... (grid.rows - h))
            let candidate = GridRect(x: x, y: y, w: w, h: h)
            if !existing.contains(where: { rectsOverlap($0, candidate) }) {
                return candidate
            }
        }
        return nil
    }

    /// 为单组高密度排版压测生成十个随机尺寸与初始优先级的未锁定候选组件。
    private static func generateUnlockedCandidates(
        grid: GridConfig,
        groupIdx: Int,
        rng: inout SplitMix64RNG
    ) -> [WidgetInstance] {
        let sizes: [(SizeHint, Int, Int)] = [(.small, 2, 2), (.medium, 4, 2), (.large, 4, 4)]
        return (0 ..< StressConstants.layoutUnlockedCandidates).map { idx in
            let pick = sizes[rng.nextInt(in: 0 ... (sizes.count - 1))]
            let x = rng.nextInt(in: 0 ... (grid.columns - pick.1))
            let y = rng.nextInt(in: 0 ... (grid.rows - pick.2))
            return makeWidget(
                id: "cand-\(groupIdx)-\(idx)",
                locked: false,
                sizeHint: pick.0,
                grid: GridRect(x: x, y: y, w: pick.1, h: pick.2),
                priority: rng.nextUnitDouble()
            )
        }
    }

    /// 对未锁定候选组件随机扰动优先级以驱动同一锚点组下连续 20 次差异化求解。
    private static func mutatePriorities(
        _ widgets: [WidgetInstance],
        rng: inout SplitMix64RNG
    ) -> [WidgetInstance] {
        widgets.map { item in
            guard !item.locked else {
                return item
            }
            var copy = item
            copy.priorityScore = rng.nextUnitDouble()
            return copy
        }
    }

    /// 统计单次排版求解中发生移动、解锁或移除的锁定锚点违规总数。
    private static func countLockViolations(expectedLocked: [WidgetInstance], plan: LayoutPlan) -> Int {
        let activeById = Dictionary(uniqueKeysWithValues: plan.activeWidgets.map { ($0.id, $0) })
        var violations = 0
        for anchor in expectedLocked {
            guard let actual = activeById[anchor.id],
                  actual.locked,
                  actual.status == .active,
                  actual.grid == anchor.grid else {
                violations += 1
                continue
            }
        }
        return violations
    }

    /// 统计单次排版求解输出活跃组件中的网格越界或两两重叠冲突次数。
    private static func countOverlapOrBoundViolations(active: [WidgetInstance], grid: GridConfig) -> Int {
        var violations = 0
        for i in 0 ..< active.count {
            let a = active[i].grid
            if a.x < 0 || a.y < 0 || a.x + a.w > grid.columns || a.y + a.h > grid.rows {
                violations += 1
            }
            for j in (i + 1) ..< active.count where rectsOverlap(a, active[j].grid) {
                violations += 1
            }
        }
        return violations
    }

    /// 判断两个网格矩形是否存在非零面积重叠。
    private static func rectsOverlap(_ a: GridRect, _ b: GridRect) -> Bool {
        a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y
    }

    /// 在单个 SQLite 原子事务中分批写入跨越 20 天的 100,000 条活动事件记录。
    private static func insertHundredThousandEvents(database: SQLiteDatabase) throws {
        let totalSpanMs = StressConstants.sqliteSpanDays * CoreConstants.millisecondsPerDay
        let stepMs = max(1, totalSpanMs / Int64(StressConstants.sqliteTotalRows))
        let startMs = StressConstants.sqliteBaseNowMs - totalSpanMs
        let batchSize = StressConstants.sqliteInsertBatchSize
        let placeholders = Array(repeating: "(?, ?, ?, ?)", count: batchSize).joined(separator: ",")
        let batchSQL = "INSERT INTO activity_events (source, entity_key, summary, created_at) VALUES \(placeholders);"

        try database.inTransaction { connection in
            var rowIndex = 0
            while rowIndex < StressConstants.sqliteTotalRows {
                var bindings: [SQLiteValue] = []
                bindings.reserveCapacity(batchSize * 4)
                for _ in 0 ..< batchSize {
                    let projectKey = "proj-\(rowIndex % StressConstants.sqliteDistinctProjects)"
                    let ts = startMs + Int64(rowIndex) * stepMs
                    bindings.append(.text(CoreConstants.activitySourceWidgetClick))
                    bindings.append(.text(projectKey))
                    bindings.append(.text("event-\(rowIndex)"))
                    bindings.append(.integer(ts))
                    rowIndex += 1
                }
                _ = try connection.runStatement(batchSQL, bindings: bindings)
            }
        }
    }

    /// 查询 activity_events 表当前存储的精确总行数。
    private static func countActivityRows(database: SQLiteDatabase) throws -> Int {
        let rows = try database.query("SELECT COUNT(*) FROM activity_events;") { $0.int(at: 0) }
        return rows.first ?? 0
    }

    /// 构造用于高密度排版求解压测的轻量小组件实例。
    private static func makeWidget(
        id: String,
        locked: Bool,
        sizeHint: SizeHint,
        grid: GridRect,
        priority: Double
    ) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: id,
            source: .auto,
            status: .active,
            locked: locked,
            sizeHint: sizeHint,
            grid: grid,
            priorityScore: priority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [.projectsRecent], actions: [], storage: false),
            state: [:],
            version: 1,
            createdAt: StressConstants.layoutBaseTimestampMs,
            updatedAt: StressConstants.layoutBaseTimestampMs,
            lastInteractedAt: StressConstants.layoutBaseTimestampMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "", monospace: false, copyable: false)))
        )
    }

    /// 从已排序样本数组中按目标分位点提取对应百分位延迟值。
    private static func percentile(_ sorted: [Double], _ ratio: Double) -> Double {
        guard !sorted.isEmpty else {
            return 0.0
        }
        let rawIndex = Int(ceil(Double(sorted.count) * ratio)) - 1
        let clamped = min(sorted.count - 1, max(0, rawIndex))
        return sorted[clamped]
    }

    /// 将浮点指标格式化为固定三位小数便于压测日志审阅。
    private static func fmt(_ value: Double) -> String {
        String(format: "%.3f", value)
    }

    /// 创建隔离压测使用的独立临时目录。
    private func makeTempDir(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(prefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
