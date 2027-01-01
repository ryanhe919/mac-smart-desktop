// 永久守卫全部 SmartDesktopLLM JSON Schema 满足 OpenAI 与 Codex 严格模式及能力向后兼容解码。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 封装单个 JSON Schema 递归遍历校验后的对象节点计数与违例明细。
private struct StrictSchemaValidationSummary {
    let checkedObjectCount: Int
    let violations: [String]
}

/// 覆盖全部九个 LLM JSON Schema 严格模式守卫与 WidgetCapabilities 向后兼容解码的测试套件。
@Suite
struct StrictJSONSchemaGuardTests {
    /// 遍历校验 SmartDesktopLLM 全部九个 JSON Schema 的每个对象节点均关闭额外属性且 properties 与 required 键完全一致。
    @Test
    func allNineLLMJSONSchemasSatisfyOpenAIAndCodexStrictObjectRules() throws {
        let schemas: [(name: String, raw: String)] = [
            (LLMTestConstants.schemaNameVisualCritique, LLMConstants.visualCritiqueJSONSchema),
            (LLMTestConstants.schemaNameLayoutDesign, LLMConstants.layoutDesignJSONSchema),
            (LLMTestConstants.schemaNameGeneratedWidgetDraft, LLMConstants.generatedWidgetDraftJSONSchema),
            (LLMTestConstants.schemaNameContextBrief, LLMConstants.contextBriefJSONSchema),
            (LLMTestConstants.schemaNameAgentStepDecision, LLMConstants.agentStepDecisionJSONSchema),
            (LLMTestConstants.schemaNameRustPluginGeneration, LLMConstants.rustPluginGenerationJSONSchema),
            (LLMTestConstants.schemaNameRustPluginEdit, LLMConstants.rustPluginEditJSONSchema),
            (LLMTestConstants.schemaNameWallpaperCLIOutput, LLMConstants.wallpaperCLIOutputJSONSchema),
            (LLMTestConstants.schemaNameVisualCritiqueDesktop, LLMConstants.visualCritiqueDesktopJSONSchema),
        ]
        #expect(schemas.count == LLMTestConstants.expectedStrictJSONSchemaCount)

        for entry in schemas {
            let root = try parseJSONObject(entry.raw, name: entry.name)
            let summary = validateStrictSchema(root, path: entry.name)
            #expect(summary.checkedObjectCount > 0)
            #expect(summary.violations.isEmpty, Comment(rawValue: summary.violations.joined(separator: "\n")))
        }

        let draftRoot = try parseJSONObject(
            LLMConstants.generatedWidgetDraftJSONSchema,
            name: LLMTestConstants.schemaNameGeneratedWidgetDraft
        )
        let properties = try #require(draftRoot[LLMTestConstants.jsonSchemaKeyProperties] as? [String: Any])
        let capabilities = try #require(properties[LLMTestConstants.jsonSchemaKeyCapabilities] as? [String: Any])
        let required = try #require(capabilities[LLMTestConstants.jsonSchemaKeyRequired] as? [String])
        #expect(required.contains(LLMTestConstants.jsonSchemaKeyPluginSubscriptions))
    }

    /// 验证 rustPluginEditJSONSchema 将 rustSource 与 html 声明为必填可空字符串以支持严格模式单边透传。
    @Test
    func rustPluginEditJSONSchemaDeclaresNullableRustSourceAndHTML() throws {
        let editRoot = try parseJSONObject(
            LLMConstants.rustPluginEditJSONSchema,
            name: LLMTestConstants.schemaNameRustPluginEdit
        )
        let properties = try #require(editRoot[LLMTestConstants.jsonSchemaKeyProperties] as? [String: Any])
        let required = try #require(editRoot[LLMTestConstants.jsonSchemaKeyRequired] as? [String])
        #expect(required.contains(LLMTestConstants.jsonSchemaKeyRustSource))
        #expect(required.contains(LLMTestConstants.jsonSchemaKeyHTML))

        let rustSourceNode = try #require(properties[LLMTestConstants.jsonSchemaKeyRustSource] as? [String: Any])
        let htmlNode = try #require(properties[LLMTestConstants.jsonSchemaKeyHTML] as? [String: Any])
        #expect(rustSourceNode[LLMTestConstants.jsonSchemaKeyType] as? [String] == LLMTestConstants.jsonSchemaNullableStringTypes)
        #expect(htmlNode[LLMTestConstants.jsonSchemaKeyType] as? [String] == LLMTestConstants.jsonSchemaNullableStringTypes)
    }

    /// 验证 Rust 插件生成与编辑 Schema 关键字段均带非空 description 且系统提示词明确声明 subscriptions 与 storage 规则。
    @Test
    func rustPluginSchemasAndPromptsEnforceStrictDescriptionsAndRules() throws {
        let rustSchemas: [(name: String, raw: String)] = [
            (LLMTestConstants.schemaNameRustPluginGeneration, LLMConstants.rustPluginGenerationJSONSchema),
            (LLMTestConstants.schemaNameRustPluginEdit, LLMConstants.rustPluginEditJSONSchema),
        ]
        for entry in rustSchemas {
            let root = try parseJSONObject(entry.raw, name: entry.name)
            let properties = try #require(root[LLMTestConstants.jsonSchemaKeyProperties] as? [String: Any])
            for key in LLMTestConstants.rustSchemaDescribedPropertyKeys {
                let propertyNode = try #require(properties[key] as? [String: Any])
                let description = try #require(propertyNode[LLMTestConstants.jsonSchemaKeyDescription] as? String)
                #expect(!description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }

        let rustPrompts = [
            LLMConstants.rustPluginSystemPrompt,
            LLMConstants.rustPluginEditSystemPrompt,
        ]
        for prompt in rustPrompts {
            for marker in LLMTestConstants.rustPromptBuiltInSubscriptionsMarkers {
                #expect(prompt.contains(marker))
            }
            for marker in LLMTestConstants.rustPromptBooleanStorageMarkers {
                #expect(prompt.contains(marker))
            }
        }
    }

    /// 验证严格模式递归校验器能准确捕获嵌套对象漏填 required 键与未关闭 additionalProperties 的违规项。
    @Test
    func strictSchemaValidatorDetectsMissingRequiredKeyAndOpenAdditionalProperties() throws {
        let missingReqRoot = try parseJSONObject(
            LLMTestConstants.strictGuardFixtureMissingRequiredSchema,
            name: LLMTestConstants.strictGuardFixtureMissingRequiredName
        )
        let missingReqSummary = validateStrictSchema(
            missingReqRoot,
            path: LLMTestConstants.strictGuardFixtureMissingRequiredName
        )
        #expect(missingReqSummary.violations.count == 1)
        #expect(missingReqSummary.violations[0].contains(LLMTestConstants.jsonSchemaKeyCapabilities))
        #expect(missingReqSummary.violations[0].contains(LLMTestConstants.jsonSchemaKeyPluginSubscriptions))

        let openObjectRoot = try parseJSONObject(
            LLMTestConstants.strictGuardFixtureOpenObjectSchema,
            name: LLMTestConstants.strictGuardFixtureOpenObjectName
        )
        let openObjectSummary = validateStrictSchema(
            openObjectRoot,
            path: LLMTestConstants.strictGuardFixtureOpenObjectName
        )
        #expect(openObjectSummary.violations.count == 1)
        #expect(openObjectSummary.violations[0].contains(LLMTestConstants.jsonSchemaKeyAdditionalProperties))
    }

    /// 验证 WidgetCapabilities 对 pluginSubscriptions 为 null、空数组、非空数组与历史缺失四种输入均兼容解码。
    @Test
    func widgetCapabilitiesDecodesNullNonEmptyAndLegacyMissingPluginSubscriptions() throws {
        let decoder = JSONDecoder()
        let nullCaps = try decoder.decode(
            WidgetCapabilities.self,
            from: Data(LLMTestConstants.capsNullPluginSubscriptionsJSON.utf8)
        )
        #expect(nullCaps.subscriptions == [.systemTime])
        #expect(nullCaps.pluginSubscriptions == nil)
        #expect(nullCaps.actions == [.copyText])
        #expect(!nullCaps.storage)

        let reencodedNull = try JSONEncoder().encode(nullCaps)
        let reencodedDict = try #require(JSONSerialization.jsonObject(with: reencodedNull) as? [String: Any])
        #expect(reencodedDict[LLMTestConstants.jsonSchemaKeyPluginSubscriptions] == nil)

        let emptyCaps = try decoder.decode(
            WidgetCapabilities.self,
            from: Data(LLMTestConstants.capsEmptyArrayPluginSubscriptionsJSON.utf8)
        )
        #expect(emptyCaps.pluginSubscriptions == nil)

        let nonEmptyCaps = try decoder.decode(
            WidgetCapabilities.self,
            from: Data(LLMTestConstants.capsNonEmptyPluginSubscriptionsJSON.utf8)
        )
        #expect(nonEmptyCaps.subscriptions == [.projectsRecent])
        #expect(nonEmptyCaps.pluginSubscriptions == LLMTestConstants.capsExpectedPluginTopics)
        #expect(nonEmptyCaps.actions == [.openProjectEditor])
        #expect(nonEmptyCaps.storage)
        let roundTripped = try decoder.decode(WidgetCapabilities.self, from: JSONEncoder().encode(nonEmptyCaps))
        #expect(roundTripped == nonEmptyCaps)

        let legacyCaps = try decoder.decode(
            WidgetCapabilities.self,
            from: Data(LLMTestConstants.capsLegacyMissingPluginSubscriptionsJSON.utf8)
        )
        #expect(legacyCaps.subscriptions == [.portsListening])
        #expect(legacyCaps.pluginSubscriptions == nil)
        #expect(legacyCaps.actions == [.openInChrome])
        #expect(!legacyCaps.storage)
    }

    /// 验证 GeneratedWidgetDraft 端到端解码同样兼容 pluginSubscriptions 为 null、非空数组与历史缺失。
    @Test
    func generatedWidgetDraftDecodesNullNonEmptyAndLegacyMissingPluginSubscriptions() throws {
        let nullDraft = try GeneratedWidgetDraft.decodeAndValidate(
            from: LLMTestConstants.draftNullPluginSubscriptionsJSON
        )
        #expect(nullDraft.capabilities.pluginSubscriptions == nil)

        let nonEmptyDraft = try GeneratedWidgetDraft.decodeAndValidate(
            from: LLMTestConstants.draftNonEmptyPluginSubscriptionsJSON
        )
        #expect(nonEmptyDraft.capabilities.pluginSubscriptions == [LLMTestConstants.capsExpectedSinglePluginTopic])

        let legacyDraft = try GeneratedWidgetDraft.decodeAndValidate(
            from: LLMTestConstants.draftLegacyMissingPluginSubscriptionsJSON
        )
        #expect(legacyDraft.capabilities.pluginSubscriptions == nil)
    }

    /// 将原始 JSON Schema 字符串解析为顶层字典对象并确保语法有效。
    private func parseJSONObject(_ rawJSON: String, name: String) throws -> [String: Any] {
        let parsed = try JSONSerialization.jsonObject(with: Data(rawJSON.utf8))
        return try #require(parsed as? [String: Any], Comment(rawValue: "\(name) root must be a JSON object"))
    }

    /// 对根 Schema 对象执行深度优先遍历并返回已校验对象数与全部严格模式违例。
    private func validateStrictSchema(_ root: [String: Any], path: String) -> StrictSchemaValidationSummary {
        var checkedObjectCount = 0
        var violations: [String] = []
        inspectSchemaNode(root, path: path, checkedObjectCount: &checkedObjectCount, violations: &violations)
        return StrictSchemaValidationSummary(checkedObjectCount: checkedObjectCount, violations: violations)
    }

    /// 递归检查单个 Schema 节点及其嵌套子 Schema 中的对象严格性约束。
    private func inspectSchemaNode(
        _ node: Any,
        path: String,
        checkedObjectCount: inout Int,
        violations: inout [String]
    ) {
        guard let dict = node as? [String: Any] else {
            return
        }
        if isObjectSchemaWithProperties(dict) {
            checkedObjectCount += 1
            violations.append(contentsOf: validateStrictObjectNode(dict, path: path))
        }
        inspectMapSubschemas(in: dict, path: path, checkedObjectCount: &checkedObjectCount, violations: &violations)
        inspectArraySubschemas(in: dict, path: path, checkedObjectCount: &checkedObjectCount, violations: &violations)
        inspectDirectSubschemas(in: dict, path: path, checkedObjectCount: &checkedObjectCount, violations: &violations)
    }

    /// 遍历 properties、$defs 等字典映射容器内的全部子 Schema 节点。
    private func inspectMapSubschemas(
        in dict: [String: Any],
        path: String,
        checkedObjectCount: inout Int,
        violations: inout [String]
    ) {
        for containerKey in LLMTestConstants.jsonSchemaMapSubschemaKeys {
            guard let mapping = dict[containerKey] as? [String: Any] else {
                continue
            }
            for childKey in mapping.keys.sorted() {
                guard let child = mapping[childKey] else {
                    continue
                }
                inspectSchemaNode(
                    child,
                    path: "\(path).\(containerKey).\(childKey)",
                    checkedObjectCount: &checkedObjectCount,
                    violations: &violations
                )
            }
        }
    }

    /// 遍历 anyOf、oneOf、allOf、prefixItems 等数组分支容器内的全部子 Schema 节点。
    private func inspectArraySubschemas(
        in dict: [String: Any],
        path: String,
        checkedObjectCount: inout Int,
        violations: inout [String]
    ) {
        for arrayKey in LLMTestConstants.jsonSchemaArraySubschemaKeys {
            guard let branches = dict[arrayKey] as? [Any] else {
                continue
            }
            for (index, branch) in branches.enumerated() {
                inspectSchemaNode(
                    branch,
                    path: "\(path).\(arrayKey)[\(index)]",
                    checkedObjectCount: &checkedObjectCount,
                    violations: &violations
                )
            }
        }
    }

    /// 遍历 items、additionalProperties 与逻辑条件关键字直接挂载的子 Schema 节点。
    private func inspectDirectSubschemas(
        in dict: [String: Any],
        path: String,
        checkedObjectCount: inout Int,
        violations: inout [String]
    ) {
        if let itemsSchema = dict[LLMTestConstants.jsonSchemaKeyItems] as? [String: Any] {
            inspectSchemaNode(
                itemsSchema,
                path: "\(path).\(LLMTestConstants.jsonSchemaKeyItems)",
                checkedObjectCount: &checkedObjectCount,
                violations: &violations
            )
        } else if let itemsArray = dict[LLMTestConstants.jsonSchemaKeyItems] as? [Any] {
            for (index, item) in itemsArray.enumerated() {
                inspectSchemaNode(
                    item,
                    path: "\(path).\(LLMTestConstants.jsonSchemaKeyItems)[\(index)]",
                    checkedObjectCount: &checkedObjectCount,
                    violations: &violations
                )
            }
        }
        if let addPropsSchema = dict[LLMTestConstants.jsonSchemaKeyAdditionalProperties] as? [String: Any] {
            inspectSchemaNode(
                addPropsSchema,
                path: "\(path).\(LLMTestConstants.jsonSchemaKeyAdditionalProperties)",
                checkedObjectCount: &checkedObjectCount,
                violations: &violations
            )
        }
        for singleKey in LLMTestConstants.jsonSchemaSingleSubschemaKeys {
            if let subschema = dict[singleKey] as? [String: Any] {
                inspectSchemaNode(
                    subschema,
                    path: "\(path).\(singleKey)",
                    checkedObjectCount: &checkedObjectCount,
                    violations: &violations
                )
            }
        }
    }

    /// 判断节点是否为声明了 properties 的 object 类型 Schema 节点。
    private func isObjectSchemaWithProperties(_ dict: [String: Any]) -> Bool {
        dict[LLMTestConstants.jsonSchemaKeyProperties] != nil
            && hasObjectType(dict[LLMTestConstants.jsonSchemaKeyType])
    }

    /// 判断 type 字段为 object 字符串或包含 object 的联合类型数组。
    private func hasObjectType(_ rawType: Any?) -> Bool {
        if let typeString = rawType as? String {
            return typeString == LLMTestConstants.jsonSchemaTypeObject
        }
        if let typeList = rawType as? [String] {
            return typeList.contains(LLMTestConstants.jsonSchemaTypeObject)
        }
        return false
    }

    /// 校验单个对象节点满足 additionalProperties 为 false 且 required 与 properties 键集合完全一致。
    private func validateStrictObjectNode(_ dict: [String: Any], path: String) -> [String] {
        var issues: [String] = []
        guard let properties = dict[LLMTestConstants.jsonSchemaKeyProperties] as? [String: Any] else {
            return ["\(path): properties must be a JSON object"]
        }
        if !isJSONBooleanFalse(dict[LLMTestConstants.jsonSchemaKeyAdditionalProperties]) {
            issues.append("\(path): additionalProperties must be explicitly boolean false")
        }
        guard let required = dict[LLMTestConstants.jsonSchemaKeyRequired] as? [String] else {
            issues.append("\(path): missing required string array")
            return issues
        }
        let requiredSet = Set(required)
        let propertySet = Set(properties.keys)
        if required.count != requiredSet.count {
            issues.append("\(path): required array contains duplicate keys")
        }
        if propertySet != requiredSet {
            let missing = propertySet.subtracting(requiredSet).sorted()
            let extra = requiredSet.subtracting(propertySet).sorted()
            issues.append("\(path): required mismatch (missing=\(missing), extra=\(extra))")
        }
        return issues
    }

    /// 严格判断 JSON 反序列化值是否为布尔常量 false 而非整数零或缺失。
    private func isJSONBooleanFalse(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber else {
            return false
        }
        return CFGetTypeID(number) == CFBooleanGetTypeID() && !number.boolValue
    }
}
