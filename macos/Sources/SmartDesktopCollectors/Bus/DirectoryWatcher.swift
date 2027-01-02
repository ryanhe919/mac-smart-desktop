// 封装 CoreServices FSEvents 目录监听、噪声路径过滤与防风暴去抖调度器。
import CoreServices
import Foundation
import OSLog
import SmartDesktopCore

/// 监听多个本地目录的文件变更并在噪声过滤与去抖窗口后回调业务采集器。
final class DirectoryWatcher: @unchecked Sendable {
    private let queue: DispatchQueue
    private let debounceSeconds: TimeInterval
    private let ignoredSegments: [String]
    private let onChangedPaths: (@Sendable ([String]) -> Void)?
    private let onChange: @Sendable () -> Void
    private let logger = AppLogger.logger(for: .collectors)

    private var streamRef: FSEventStreamRef?
    private var pendingWorkItem: DispatchWorkItem?
    private var isStopped = false

    /// 使用队列标识、去抖秒数、忽略路径片段、可选路径回调与防抖后回调初始化目录监听器。
    init(
        label: String,
        debounceSeconds: TimeInterval,
        ignoredSegments: [String] = CollectorsConstants.defaultIgnoredDirectories,
        onChangedPaths: (@Sendable ([String]) -> Void)? = nil,
        onChange: @escaping @Sendable () -> Void
    ) {
        queue = DispatchQueue(label: CollectorsConstants.fsWatcherQueuePrefix + label, qos: .utility)
        self.debounceSeconds = max(0, debounceSeconds)
        self.ignoredSegments = ignoredSegments
        self.onChangedPaths = onChangedPaths
        self.onChange = onChange
    }

    /// 在实例销毁前确保底层事件流已彻底停止与释放。
    deinit {
        stop()
    }

    /// 开始监听指定本地目录列表的文件系统变更事件。
    func start(paths: [String]) {
        let uniquePaths = Array(Set(paths.filter { !$0.isEmpty })).sorted()
        queue.sync {
            teardownStreamLocked()
            guard !uniquePaths.isEmpty else {
                return
            }
            isStopped = false
            streamRef = createAndStartStreamLocked(paths: uniquePaths)
        }
    }

    /// 在串行队列中构造并启动底层 CoreServices FSEventStream 句柄。
    private func createAndStartStreamLocked(paths: [String]) -> FSEventStreamRef? {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes |
                kFSEventStreamCreateFlagFileEvents |
                kFSEventStreamCreateFlagNoDefer
        )
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            directoryWatcherCallback,
            &context,
            paths as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            CollectorsConstants.fsEventLatencySeconds,
            flags
        ) else {
            logger.error("Failed creating FSEventStream for \(paths.count) directories")
            return nil
        }
        FSEventStreamSetDispatchQueue(stream, queue)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            logger.error("Failed starting FSEventStream")
            return nil
        }
        return stream
    }

    /// 停止文件监听流、取消待触发的去抖任务并释放系统句柄。
    func stop() {
        queue.sync {
            isStopped = true
            teardownStreamLocked()
        }
    }

    /// 判断事件批次中的路径是否包含至少一条非忽略业务文件变更。
    static func containsRelevantPath(_ paths: [String], ignoredSegments: [String]) -> Bool {
        paths.contains { isRelevantPath($0, ignoredSegments: ignoredSegments) }
    }

    /// 处理 FSEvents 底层投递的一批变更路径并在有效变更时通知路径回调与重置去抖定时器。
    fileprivate func handleEventPaths(_ paths: [String]) {
        guard !isStopped, Self.containsRelevantPath(paths, ignoredSegments: ignoredSegments) else {
            return
        }
        if let onChangedPaths {
            let relevantPaths = paths.filter { Self.isRelevantPath($0, ignoredSegments: ignoredSegments) }
            onChangedPaths(relevantPaths)
        }
        pendingWorkItem?.cancel()
        let callback = onChange
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, !self.isStopped else {
                return
            }
            callback()
        }
        pendingWorkItem = workItem
        queue.asyncAfter(deadline: .now() + debounceSeconds, execute: workItem)
    }

    /// 判断单条路径是否未命中任一高噪忽略目录片段。
    private static func isRelevantPath(_ path: String, ignoredSegments: [String]) -> Bool {
        !ignoredSegments.contains { segment in
            path.contains("/\(segment)/") || path.hasSuffix("/\(segment)")
        }
    }

    /// 在串行队列内安全取消去抖定时器并销毁底层 FSEventStream 句柄。
    private func teardownStreamLocked() {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil
        if let activeStream = streamRef {
            FSEventStreamStop(activeStream)
            FSEventStreamInvalidate(activeStream)
            FSEventStreamRelease(activeStream)
            streamRef = nil
        }
    }
}

/// 桥接 CoreServices FSEvents C 回调函数并将变更路径数组转发给监听器实例。
private func directoryWatcherCallback(
    _: ConstFSEventStreamRef,
    clientCallBackInfo: UnsafeMutableRawPointer?,
    _: Int,
    eventPaths: UnsafeMutableRawPointer,
    _: UnsafePointer<FSEventStreamEventFlags>,
    _: UnsafePointer<FSEventStreamEventId>
) {
    guard let clientCallBackInfo else {
        return
    }
    let watcher = Unmanaged<DirectoryWatcher>.fromOpaque(clientCallBackInfo).takeUnretainedValue()
    let cfPaths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
    guard let paths = cfPaths as? [String] else {
        return
    }
    watcher.handleEventPaths(paths)
}
