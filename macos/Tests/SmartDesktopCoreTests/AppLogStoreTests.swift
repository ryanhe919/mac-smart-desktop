// 验证 AppLogStore 隐私脱敏、受控字节配额轮转落盘、内存环形上限与 DiagnosticsRecorder 运行日志摘要导出。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 AppLogStore 脱敏规则、磁盘滚动轮转配额及 DiagnosticsRecorder 运行日志段落导出的测试套件。
@Suite
struct AppLogStoreTests {
    /// 验证 AppLogStore.redact 完整遮蔽五类敏感密钥令牌并将用户主目录路径替换为波浪号。
    @Test
    func redactMasksSecretsAndHomeDirectory() {
        let raw = [
            CoreTestConstants.logSampleGeminiKey,
            CoreTestConstants.logSampleOpenAIKey,
            CoreTestConstants.logSampleBearerToken,
            CoreTestConstants.logSampleAPIKeyKV,
            CoreTestConstants.logSampleTokenKV,
            CoreTestConstants.logSampleHomePath,
        ].joined(separator: " | ")

        let redacted = AppLogStore.redact(raw, homeDirectoryPath: CoreTestConstants.logTestHomeDirectory)

        for secret in CoreTestConstants.logSampleRawSecretTokens {
            #expect(!redacted.contains(secret))
        }
        #expect(redacted.contains(CoreConstants.appLogRedactedPlaceholder))
        #expect(redacted.contains("Bearer \(CoreConstants.appLogRedactedPlaceholder)"))
        #expect(redacted.contains("api_key=\(CoreConstants.appLogRedactedPlaceholder)"))
        #expect(redacted.contains("token=\(CoreConstants.appLogRedactedPlaceholder)"))
        #expect(redacted.contains(CoreTestConstants.logExpectedMaskedPath))
    }

    /// 验证 AppLogStore 在受限单文件字节与归档份数配额下自动轮转、不产生越界旧档并截断内存环形缓冲。
    @Test
    func persistsAndRotatesLogFilesUnderBoundedQuota() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.logTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AppLogStore(
            logsDirectoryURL: tempDir,
            maxFileBytes: CoreTestConstants.logRotationMaxFileBytes,
            maxRotatedFiles: CoreTestConstants.logRotationMaxRotatedFiles,
            maxMemoryEntries: CoreTestConstants.logRotationMaxMemoryEntries,
            persistToDisk: true,
            homeDirectoryPath: CoreTestConstants.logTestHomeDirectory
        )

        for index in 1 ... CoreTestConstants.logRotationRecordCount {
            store.record(
                level: index % 2 == 0 ? .warn : .info,
                category: .core,
                message: "\(CoreTestConstants.logRotationMessagePrefix)\(index)",
                detail: "\(CoreTestConstants.logRotationDetailPrefix)\(index)",
                timestampMs: CoreTestConstants.logRotationBaseTimestampMs + Int64(index * 1_000)
            )
        }
        store.flush()

        let fm = FileManager.default
        let activeFile = tempDir.appendingPathComponent(CoreConstants.appLogFileName)
        let rotated1 = tempDir.appendingPathComponent("\(CoreConstants.appLogFileName).1")
        let rotated2 = tempDir.appendingPathComponent("\(CoreConstants.appLogFileName).2")
        let overflow3 = tempDir.appendingPathComponent("\(CoreConstants.appLogFileName).3")
        #expect(fm.fileExists(atPath: activeFile.path))
        #expect(fm.fileExists(atPath: rotated1.path))
        #expect(fm.fileExists(atPath: rotated2.path))
        #expect(!fm.fileExists(atPath: overflow3.path))

        let recent = store.recentEntries()
        let tailText = store.exportTailText()
        #expect(recent.count == CoreTestConstants.logRotationMaxMemoryEntries)
        #expect(recent.first?.message.hasSuffix("16") == true)
        #expect(recent.last?.message.hasSuffix("20") == true)
        #expect(tailText.split(separator: "\n").count == CoreTestConstants.logRotationMaxMemoryEntries)
        #expect(tailText.contains("[core]") && tailText.contains("\(CoreTestConstants.logRotationMessagePrefix)20"))
    }

    /// 验证 DiagnosticsRecorder.exportRedactedSummary 在传入运行日志与日志路径时完整输出对应段落。
    @Test
    func diagnosticsSummaryIncludesRuntimeLogsAndLogPath() {
        let recorder = DiagnosticsRecorder()
        let logs = [
            AppLogEntry(
                timestampMs: CoreTestConstants.logRotationBaseTimestampMs,
                level: .info,
                category: .bridge,
                message: CoreTestConstants.logSummaryEntryMessageA
            ),
            AppLogEntry(
                timestampMs: CoreTestConstants.logRotationBaseTimestampMs + 500,
                level: .warn,
                category: .llm,
                message: CoreTestConstants.logSummaryEntryMessageB,
                detail: CoreTestConstants.logSummaryEntryDetailB
            ),
        ]

        let summary = recorder.exportRedactedSummary(
            runtimeLogs: logs,
            logFilePath: CoreConstants.appLogHomeTildePath
        )

        #expect(summary.contains("\(CoreTestConstants.logSummaryHeaderPrefix)\(CoreConstants.appLogHomeTildePath)"))
        #expect(summary.contains(CoreTestConstants.logSummaryRuntimeSectionTwo))
        #expect(summary.contains(CoreTestConstants.logSummaryEntryMessageA))
        #expect(summary.contains(CoreTestConstants.logSummaryEntryMessageB))
        #expect(summary.contains(CoreTestConstants.logSummaryEntryDetailB))
    }
}
