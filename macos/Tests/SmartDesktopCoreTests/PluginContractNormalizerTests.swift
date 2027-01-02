// 验证 PluginContractNormalizer 与 RustPluginSummary 契约边界截断、回退、钳位、清洗与原样保留。
import Foundation
import SmartDesktopCore
import Testing

/// 覆盖 RustPluginSummary 构造与 PluginContractNormalizer 全字段契约边界规范化的测试套件。
@Suite
struct PluginContractNormalizerTests {
    /// 验证 244 字符 agent-office 简介构造 RustPluginSummary 后截断至 240 字符并保留合法前缀，同时截断超长名称与版本。
    @Test
    func overlongAgentOfficeDescriptionNameAndVersionTruncateToContractLimits() {
        let paddingCount = CoreTestConstants.normalizerAgentOfficeDescLength
            - CoreTestConstants.normalizerAgentOfficeDescPrefix.count
        let rawDescription = CoreTestConstants.normalizerAgentOfficeDescPrefix
            + String(repeating: CoreTestConstants.normalizerFillCharD, count: paddingCount)
        let rawName = String(
            repeating: CoreTestConstants.normalizerFillCharN,
            count: CoreTestConstants.normalizerOverlongNameLength
        )
        let rawVersion = String(
            repeating: CoreTestConstants.normalizerFillCharV,
            count: CoreTestConstants.normalizerOverlongVersionLength
        )
        #expect(rawDescription.count == CoreTestConstants.normalizerAgentOfficeDescLength)

        let summary = makeSummary(
            id: CoreTestConstants.normalizerAgentOfficeId,
            name: rawName,
            description: rawDescription,
            version: rawVersion
        )
        #expect(summary.description.count == CoreConstants.pluginMaxDescriptionLength)
        #expect(summary.description == String(rawDescription.prefix(CoreConstants.pluginMaxDescriptionLength)))
        #expect(summary.description.hasPrefix(CoreTestConstants.normalizerAgentOfficeDescPrefix))
        #expect(summary.name.count == CoreConstants.pluginMaxNameLength)
        #expect(summary.name == String(rawName.prefix(CoreConstants.pluginMaxNameLength)))
        #expect(summary.version.count == CoreConstants.pluginMaxVersionLength)
        #expect(summary.version == String(rawVersion.prefix(CoreConstants.pluginMaxVersionLength)))
    }

    /// 验证空与纯空白 name、description、version 按 name->id、description->normalizedName、version->1.0.0 级联回退。
    @Test
    func blankIdentityFieldsCascadeFallbacksDeterministically() {
        let allBlank = makeSummary(
            id: CoreTestConstants.normalizerAgentOfficeId,
            name: CoreTestConstants.normalizerBlankText,
            description: "",
            version: CoreTestConstants.normalizerBlankText
        )
        #expect(allBlank.name == CoreTestConstants.normalizerAgentOfficeId)
        #expect(allBlank.description == CoreTestConstants.normalizerAgentOfficeId)
        #expect(allBlank.version == CoreConstants.pluginDefaultVersion)

        let blankDescAndVersion = makeSummary(
            id: CoreTestConstants.normalizerAgentOfficeId,
            name: CoreTestConstants.normalizerPaddedName,
            description: CoreTestConstants.normalizerBlankText,
            version: ""
        )
        #expect(blankDescAndVersion.name == CoreTestConstants.normalizerTrimmedName)
        #expect(blankDescAndVersion.description == CoreTestConstants.normalizerTrimmedName)
        #expect(blankDescAndVersion.version == CoreConstants.pluginDefaultVersion)

        let overlongNameBlankDesc = makeSummary(
            id: CoreTestConstants.normalizerAgentOfficeId,
            name: String(
                repeating: CoreTestConstants.normalizerFillCharN,
                count: CoreTestConstants.normalizerOverlongNameLength
            ),
            description: "",
            version: CoreTestConstants.pluginSampleVersion
        )
        #expect(overlongNameBlankDesc.name.count == CoreConstants.pluginMaxNameLength)
        #expect(overlongNameBlankDesc.description == overlongNameBlankDesc.name)
    }

    /// 验证 intervalMs、snapshotCount 越界钳位以及 sourcePreview、lastError 超长截断。
    @Test
    func numericBoundsClampAndOptionalTextsTruncate() {
        let longPreview = String(
            repeating: CoreTestConstants.normalizerFillCharP,
            count: CoreTestConstants.normalizerOverlongPreviewLength
        )
        let longError = String(
            repeating: CoreTestConstants.normalizerFillCharE,
            count: CoreTestConstants.normalizerOverlongLastErrorLength
        )

        let lowClamped = makeSummary(
            intervalMs: CoreTestConstants.normalizerIntervalTooLow,
            sourcePreview: longPreview,
            lastError: longError,
            snapshotCount: CoreTestConstants.normalizerSnapshotCountTooLow
        )
        #expect(lowClamped.intervalMs == CoreConstants.pluginMinIntervalMs)
        #expect(lowClamped.snapshotCount == CoreConstants.pluginSnapshotCountMin)
        #expect(lowClamped.sourcePreview?.count == CoreConstants.pluginMaxSourcePreviewLength)
        #expect(lowClamped.sourcePreview == String(longPreview.prefix(CoreConstants.pluginMaxSourcePreviewLength)))
        #expect(lowClamped.lastError?.count == CoreConstants.pluginMaxLastErrorLength)
        #expect(lowClamped.lastError == String(longError.prefix(CoreConstants.pluginMaxLastErrorLength)))

        let highClamped = makeSummary(
            intervalMs: CoreTestConstants.normalizerIntervalTooHigh,
            snapshotCount: CoreTestConstants.normalizerSnapshotCountTooHigh
        )
        #expect(highClamped.intervalMs == CoreConstants.pluginMaxIntervalMs)
        #expect(highClamped.snapshotCount == CoreConstants.pluginSnapshotCountMax)
    }

    /// 验证 permissions.readFilesystemPaths 清洗空白、单条 512 截断、保序去重与 16 条上限截断。
    @Test
    func permissionsFilesystemPathsTrimTruncateDeduplicateAndCapInOrder() {
        let baseLongA = makeOverlongPath(prefix: CoreTestConstants.normalizerLongPathPrefixA, char: CoreTestConstants.normalizerFillCharA, extra: 0)
        let longPathB = makeOverlongPath(
            prefix: CoreTestConstants.normalizerLongPathPrefixB,
            char: CoreTestConstants.normalizerFillCharB,
            extra: CoreTestConstants.normalizerLongPathExtraLength
        )
        var rawPaths = [
            "",
            CoreTestConstants.normalizerBlankText,
            CoreTestConstants.normalizerPaddedFirstPath,
            CoreTestConstants.normalizerCleanFirstPath,
            baseLongA + CoreTestConstants.normalizerCollisionSuffixA,
            baseLongA + CoreTestConstants.normalizerCollisionSuffixB,
            longPathB,
        ]
        for idx in 0 ..< CoreTestConstants.normalizerExtraUniquePathCount {
            rawPaths.append("\(CoreTestConstants.normalizerIndexedPathPrefix)\(idx)")
        }
        let perms = PluginPermissions(
            readSystemMetrics: true,
            readFilesystemPaths: rawPaths,
            networkLocalhost: true,
            spawnSubprocess: true
        )

        let summary = makeSummary(permissions: perms)
        let normalizedPaths = summary.permissions.readFilesystemPaths
        #expect(normalizedPaths.count == CoreConstants.pluginMaxFilesystemPaths)
        #expect(normalizedPaths[0] == CoreTestConstants.normalizerCleanFirstPath)
        #expect(normalizedPaths[1] == baseLongA)
        #expect(normalizedPaths[1].count == CoreConstants.pluginMaxPathLength)
        #expect(normalizedPaths[2] == String(longPathB.prefix(CoreConstants.pluginMaxPathLength)))
        #expect(normalizedPaths[2].count == CoreConstants.pluginMaxPathLength)
        #expect(normalizedPaths[3] == "\(CoreTestConstants.normalizerIndexedPathPrefix)0")
        #expect(Set(normalizedPaths).count == normalizedPaths.count)
        #expect(summary.permissions.readSystemMetrics && summary.permissions.networkLocalhost && summary.permissions.spawnSubprocess)
    }

    /// 验证 commands 过滤非法命令名、规范化空或超长标签说明、钳位 timeoutMs 并递归规范化 paramsSchema。
    @Test
    func commandsFilterInvalidNamesNormalizeFieldsClampTimeoutsAndRecurseParams() throws {
        let overlongKey = repeatChar(CoreTestConstants.normalizerFillCharK, count: CoreTestConstants.normalizerOverlongFieldKeyLength)
        let overlongLabel = repeatChar(CoreTestConstants.normalizerFillCharL, count: CoreTestConstants.normalizerOverlongFieldLabelLength)
        let overlongDesc = repeatChar(CoreTestConstants.normalizerFillCharD, count: CoreTestConstants.normalizerOverlongFieldDescLength)
        let invalidSpecs = CoreTestConstants.normalizerInvalidCommandNames.map {
            PluginCommandSpec(name: $0, label: CoreTestConstants.normalizerParamLabelValid)
        }
        let refreshCommand = makeDirtyRefreshCommand(overlongKey: overlongKey, overlongDesc: overlongDesc)
        let resetCommand = PluginCommandSpec(
            name: CoreTestConstants.normalizerValidCommandReset,
            label: overlongLabel,
            description: nil,
            mutating: true,
            paramsSchema: nil,
            timeoutMs: CoreTestConstants.normalizerCommandTimeoutTooHigh
        )

        let summary = makeSummary(commands: invalidSpecs + [refreshCommand, resetCommand])
        let commands = try #require(summary.commands)
        #expect(commands.count == 2)
        assertNormalizedRefreshCommand(commands[0], overlongKey: overlongKey, overlongDesc: overlongDesc)
        #expect(commands[1].name == CoreTestConstants.normalizerValidCommandReset)
        #expect(commands[1].label == String(overlongLabel.prefix(CoreConstants.pluginFieldLabelMaxLength)))
        #expect(commands[1].description == nil)
        #expect(commands[1].paramsSchema == nil)
        #expect(commands[1].timeoutMs == CoreConstants.pluginCommandMaxTimeoutMs)
    }

    /// 验证 configSchema 过滤空键、截断超长 key/label/description、清洗 options 空串并支持独立入口方法。
    @Test
    func configSchemaFiltersBlankKeysTruncatesFieldsAndFiltersBlankOptions() throws {
        let overlongKey = repeatChar(CoreTestConstants.normalizerFillCharK, count: CoreTestConstants.normalizerOverlongFieldKeyLength)
        let overlongLabel = repeatChar(CoreTestConstants.normalizerFillCharL, count: CoreTestConstants.normalizerOverlongFieldLabelLength)
        let overlongDesc = repeatChar(CoreTestConstants.normalizerFillCharD, count: CoreTestConstants.normalizerOverlongFieldDescLength)
        let rawSpecs = makeDirtyConfigSpecs(overlongKey: overlongKey, overlongLabel: overlongLabel, overlongDesc: overlongDesc)

        let summary = makeSummary(configSchema: rawSpecs)
        let direct = PluginContractNormalizer.normalizeFieldSpecs(
            rawSpecs,
            pluginId: CoreTestConstants.pluginSampleId,
            fieldPath: CoreConstants.pluginContractFieldConfigSchema
        )
        #expect(summary.configSchema == direct)

        let specs = try #require(summary.configSchema)
        #expect(specs.count == 1)
        #expect(specs[0].key == String(overlongKey.prefix(CoreConstants.pluginFieldKeyMaxLength)))
        #expect(specs[0].label == String(overlongLabel.prefix(CoreConstants.pluginFieldLabelMaxLength)))
        #expect(specs[0].description == String(overlongDesc.prefix(CoreConstants.pluginFieldDescMaxLength)))
        #expect(specs[0].options == [CoreTestConstants.normalizerOptionFast, CoreTestConstants.normalizerOptionSlow])
        #expect(specs[0].required == true)
        #expect(specs[0].defaultValue == .string(CoreTestConstants.normalizerOptionFast))
        #expect(specs[0].min == CoreTestConstants.normalizerConfigMin)
        #expect(specs[0].max == CoreTestConstants.normalizerConfigMax)
    }

    /// 验证合法基础输入构造 RustPluginSummary 100% 原样保留且全部 nil 可选字段保持 nil。
    @Test
    func validMinimalInputPreservesValuesVerbatimAndKeepsNilOptionalsNil() {
        let minimal = makeSummary(
            id: CoreTestConstants.pluginSampleId,
            name: CoreTestConstants.pluginSampleName,
            description: CoreTestConstants.pluginSampleDesc,
            version: CoreTestConstants.pluginSampleVersion,
            permissions: PluginPermissions(
                readSystemMetrics: true,
                readFilesystemPaths: [CoreTestConstants.normalizerCleanFirstPath]
            ),
            intervalMs: CoreTestConstants.pluginSampleIntervalMs,
            sourcePreview: nil,
            lastError: nil,
            commands: nil,
            configSchema: nil,
            snapshotCount: nil
        )
        #expect(minimal.name == CoreTestConstants.pluginSampleName)
        #expect(minimal.description == CoreTestConstants.pluginSampleDesc)
        #expect(minimal.version == CoreTestConstants.pluginSampleVersion)
        #expect(minimal.intervalMs == CoreTestConstants.pluginSampleIntervalMs)
        #expect(minimal.permissions.readFilesystemPaths == [CoreTestConstants.normalizerCleanFirstPath])
        #expect(minimal.sourcePreview == nil)
        #expect(minimal.lastError == nil)
        #expect(minimal.lastSignalAt == nil)
        #expect(minimal.commands == nil)
        #expect(minimal.configSchema == nil)
        #expect(minimal.snapshotCount == nil)
    }

    /// 验证含完整合法可选字段与边界合法值的输入构造 RustPluginSummary 后 100% 原样保留。
    @Test
    func validPopulatedBoundaryInputPreservesAllOptionalFieldsVerbatim() {
        let validCommand = makeValidCommandSpec()
        let validConfig = [makeValidConfigFieldSpec()]
        let populated = makeSummary(
            intervalMs: CoreConstants.pluginMaxIntervalMs,
            sourcePreview: CoreTestConstants.pluginSampleDesc,
            lastError: CoreTestConstants.pluginLastErrorSample,
            commands: [validCommand],
            configSchema: validConfig,
            snapshotCount: CoreConstants.pluginSnapshotCountMax
        )
        #expect(populated.intervalMs == CoreConstants.pluginMaxIntervalMs)
        #expect(populated.sourcePreview == CoreTestConstants.pluginSampleDesc)
        #expect(populated.lastError == CoreTestConstants.pluginLastErrorSample)
        #expect(populated.commands == [validCommand])
        #expect(populated.configSchema == validConfig)
        #expect(populated.snapshotCount == CoreConstants.pluginSnapshotCountMax)
        #expect(
            PluginContractNormalizer.normalizeCommands([validCommand], pluginId: CoreTestConstants.pluginSampleId)
                == [validCommand]
        )
    }

    /// 构造合法双向指令规格测试样本用于验证原样保留。
    private func makeValidCommandSpec() -> PluginCommandSpec {
        PluginCommandSpec(
            name: CoreTestConstants.normalizerValidCommandRefresh,
            label: CoreTestConstants.normalizerParamLabelValid,
            description: CoreTestConstants.normalizerParamDescValid,
            mutating: false,
            paramsSchema: [
                PluginFieldSpec(
                    key: CoreTestConstants.normalizerParamKeyValid,
                    label: CoreTestConstants.normalizerParamLabelValid,
                    type: .enum,
                    required: false,
                    options: [CoreTestConstants.normalizerOptionFast, CoreTestConstants.normalizerOptionSlow],
                    description: CoreTestConstants.normalizerParamDescValid
                ),
            ],
            timeoutMs: CoreTestConstants.normalizerCommandTimeoutValid
        )
    }

    /// 构造合法配置字段规格测试样本用于验证原样保留。
    private func makeValidConfigFieldSpec() -> PluginFieldSpec {
        PluginFieldSpec(
            key: CoreTestConstants.normalizerConfigKeyValid,
            label: CoreTestConstants.normalizerConfigLabelValid,
            type: .number,
            required: true,
            defaultValue: .double(CoreTestConstants.normalizerConfigDefault),
            min: CoreTestConstants.normalizerConfigMin,
            max: CoreTestConstants.normalizerConfigMax,
            options: nil,
            description: CoreTestConstants.normalizerConfigDescValid
        )
    }

    /// 按指定长度重复单字符构造定长测试字符串。
    private func repeatChar(_ char: String, count: Int) -> String {
        String(repeating: char, count: count)
    }

    /// 构造达到或超出 512 字符路径长度上限的测试文件系统路径。
    private func makeOverlongPath(prefix: String, char: String, extra: Int) -> String {
        prefix + repeatChar(char, count: CoreConstants.pluginMaxPathLength - prefix.count + extra)
    }

    /// 构造含空标签、超长说明、越界超时与脏参数规格的刷新指令测试样本。
    private func makeDirtyRefreshCommand(overlongKey: String, overlongDesc: String) -> PluginCommandSpec {
        PluginCommandSpec(
            name: CoreTestConstants.normalizerValidCommandRefresh,
            label: CoreTestConstants.normalizerBlankText,
            description: overlongDesc,
            mutating: false,
            paramsSchema: [
                PluginFieldSpec(key: CoreTestConstants.normalizerBlankText, label: "Drop", type: .string),
                PluginFieldSpec(
                    key: "  \(overlongKey)  ",
                    label: "",
                    type: .enum,
                    required: true,
                    options: [
                        "",
                        CoreTestConstants.normalizerOptionFast,
                        CoreTestConstants.normalizerBlankText,
                        CoreTestConstants.normalizerOptionSlow,
                    ],
                    description: overlongDesc
                ),
            ],
            timeoutMs: CoreTestConstants.normalizerCommandTimeoutTooLow
        )
    }

    /// 构造含空键与超长键值及空选项的配置字段规格数组样本。
    private func makeDirtyConfigSpecs(
        overlongKey: String,
        overlongLabel: String,
        overlongDesc: String
    ) -> [PluginFieldSpec] {
        [
            PluginFieldSpec(key: "", label: "Empty", type: .string),
            PluginFieldSpec(key: CoreTestConstants.normalizerBlankText, label: "Spaces", type: .boolean),
            PluginFieldSpec(
                key: "  \(overlongKey)  ",
                label: overlongLabel,
                type: .enum,
                required: true,
                defaultValue: .string(CoreTestConstants.normalizerOptionFast),
                min: CoreTestConstants.normalizerConfigMin,
                max: CoreTestConstants.normalizerConfigMax,
                options: [
                    CoreTestConstants.normalizerBlankText,
                    CoreTestConstants.normalizerOptionFast,
                    "",
                    CoreTestConstants.normalizerOptionSlow,
                ],
                description: overlongDesc
            ),
        ]
    }

    /// 断言规范化后的首条合法刷新指令满足标签回退、说明截断、超时钳位与参数规格递归规范化。
    private func assertNormalizedRefreshCommand(
        _ command: PluginCommandSpec,
        overlongKey: String,
        overlongDesc: String
    ) {
        let expectedKey = String(overlongKey.prefix(CoreConstants.pluginFieldKeyMaxLength))
        let expectedDesc = String(overlongDesc.prefix(CoreConstants.pluginFieldDescMaxLength))
        #expect(command.name == CoreTestConstants.normalizerValidCommandRefresh)
        #expect(command.label == CoreTestConstants.normalizerValidCommandRefresh)
        #expect(command.description == expectedDesc)
        #expect(command.timeoutMs == CoreConstants.pluginCommandMinTimeoutMs)
        #expect(command.paramsSchema?.count == 1)
        #expect(command.paramsSchema?[0].key == expectedKey)
        #expect(command.paramsSchema?[0].label == expectedKey)
        #expect(command.paramsSchema?[0].description == expectedDesc)
        #expect(
            command.paramsSchema?[0].options
                == [CoreTestConstants.normalizerOptionFast, CoreTestConstants.normalizerOptionSlow]
        )
    }

    /// 构造用于边界规范化验证的 RustPluginSummary 测试样本。
    private func makeSummary(
        id: String = CoreTestConstants.pluginSampleId,
        name: String = CoreTestConstants.pluginSampleName,
        description: String = CoreTestConstants.pluginSampleDesc,
        version: String = CoreTestConstants.pluginSampleVersion,
        permissions: PluginPermissions = PluginPermissions(readSystemMetrics: true),
        intervalMs: Int = CoreTestConstants.pluginSampleIntervalMs,
        sourcePreview: String? = nil,
        lastError: String? = nil,
        commands: [PluginCommandSpec]? = nil,
        configSchema: [PluginFieldSpec]? = nil,
        snapshotCount: Int? = nil
    ) -> RustPluginSummary {
        RustPluginSummary(
            id: id,
            name: name,
            description: description,
            version: version,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [CoreTestConstants.normalizerAgentOfficeTopic],
            permissions: permissions,
            intervalMs: intervalMs,
            approvalState: .pending,
            enabled: false,
            status: .pendingApproval,
            sourceHash: CoreTestConstants.pluginSampleHash,
            sourcePreview: sourcePreview,
            lastError: lastError,
            lastSignalAt: nil,
            createdAt: CoreTestConstants.pluginSampleTsMs,
            updatedAt: CoreTestConstants.pluginSampleTsMs,
            commands: commands,
            configSchema: configSchema,
            snapshotCount: snapshotCount
        )
    }
}
