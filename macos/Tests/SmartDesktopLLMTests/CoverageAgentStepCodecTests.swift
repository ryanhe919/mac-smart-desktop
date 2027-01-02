// 深度验证 AgentStepCodec、AgentStepCodec+Style 与 AgentModels 全部边界及负向分支。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
import Testing

/// 覆盖单步 Agent JSON 编解码全工具映射、参数兜底、字段越界与异常拒绝路径的测试套件。
@Suite
struct CoverageAgentStepCodecTests {
    /// 验证 AgentToolArguments.toolName 对全部十七个原子工具枚举返回精准对应的规范名称。
    @Test
    func toolArgumentsToolNameMapsAllSeventeenToolsAccurately() {
        let cases: [(AgentToolArguments, AssistantToolName)] = [
            (.listWidgets(includeArchived: true), .listWidgets),
            (.getWidgetDetail(widgetId: "w1"), .getWidgetDetail),
            (.captureWidgetSnapshot(widgetId: "w1"), .captureWidgetSnapshot),
            (.captureDesktopSnapshot, .captureDesktopSnapshot),
            (.archiveWidgets(widgetIds: ["w1"]), .archiveWidgets),
            (.restoreWidgets(widgetIds: ["w1"], locked: false), .restoreWidgets),
            (.deleteWidgets(widgetIds: ["w1"]), .deleteWidgets),
            (.setWidgetLock(widgetIds: ["w1"], locked: true), .setWidgetLock),
            (.moveResizeWidgets(placements: []), .moveResizeWidgets),
            (.arrangeDesktopLayout(instruction: nil, includeLocked: false), .arrangeDesktopLayout),
            (.designWidget(prompt: "p", preferredGrid: nil), .designWidget),
            (.beautifyOrEditWidget(widgetId: "w1", prompt: "p", targetGrid: nil), .beautifyOrEditWidget),
            (.generateAndApplyWallpaper(prompt: "p", styleHint: nil, aspectRatio: nil), .generateAndApplyWallpaper),
            (.designRustPluginWidget(prompt: "p", preferredGrid: nil), .designRustPluginWidget),
            (.editRustPluginWidget(widgetId: "w1", prompt: "p", targetGrid: nil), .editRustPluginWidget),
            (.saveUserPreference(action: .clear, key: nil, value: nil), .saveUserPreference),
            (.styleWidget(AgentStyleWidgetArguments(widgetId: "w1")), .styleWidget),
        ]
        for (argument, expected) in cases {
            #expect(argument.toolName == expected)
        }
    }

    /// 验证畸形 JSON、空决策、未知工具名及非法内嵌参数字符串均抛出 llmInvalidOutput 错误。
    @Test
    func decodeDecisionRejectsMalformedEmptyUnknownToolAndBrokenEmbeddedArguments() {
        let codec = AgentStepCodec()
        let brokenPayloads = [
            "{not valid json",
            #"{"thoughtSummary":"idle","toolCalls":[],"finalReply":"   "}"#,
            #"{"toolCalls":[{"tool":"nonexistent_magic_tool","arguments":{}}]}"#,
            #"{"toolCalls":[{"tool":"list_widgets","arguments":"{broken-embedded}"}]}"#,
            #"{"toolCalls":[{"tool":"get_widget_detail","arguments":{}}]}"#,
            #"{"toolCalls":[{"tool":"archive_widgets","arguments":{"widgetIds":["  "]}}]}"#,
            #"{"toolCalls":[{"tool":"set_widget_lock","arguments":{"widgetIds":["w1"]}}]}"#,
            #"{"toolCalls":[{"tool":"move_resize_widgets","arguments":{}}]}"#,
            #"{"toolCalls":[{"tool":"move_resize_widgets","arguments":{"placements":[{"widgetId":" ","x":0,"y":0,"w":2,"h":2}]}}]}"#,
            #"{"toolCalls":[{"tool":"design_widget","arguments":{"prompt":"   "}}]}"#,
        ]
        for raw in brokenPayloads {
            #expect(throws: SmartDesktopError.self) {
                _ = try codec.decodeDecision(from: raw)
            }
        }
    }

    /// 验证内嵌 JSON 字符串参数、单元素兜底字段、调用标识截断与创意提案去重限条逻辑。
    @Test
    func decodeDecisionHandlesEmbeddedStringArgsFallbacksAndSuggestionSanitization() throws {
        let codec = AgentStepCodec()
        let longId = String(repeating: "x", count: LLMTestConstants.covLongCallIdRepeat)
        let raw = """
        {
          "thoughtSummary": "  plan  ",
          "toolCalls": [
            {"callId": "   ", "tool": "list_widgets", "arguments": "   "},
            {"callId": "\(longId)", "tool": "get_widget_detail", "arguments": "{\\"widgetIds\\":[\\"w-a\\"]}"},
            {"tool": "archive_widgets", "arguments": {"widgetId": "w-b"}},
            {"tool": "move_resize_widgets", "arguments": {"widgetId": "w-c", "preferredGrid": {"x": 1, "y": 2, "w": 3, "h": 2}}},
            {"tool": "design_widget", "arguments": {"instruction": "\(LLMTestConstants.covFallbackPromptText)"}},
            {"tool": "generate_and_apply_wallpaper", "arguments": {"prompt": "forest", "aspectRatio": "\(LLMTestConstants.covInvalidWallpaperRatio)"}},
            {"tool": "generate_and_apply_wallpaper", "arguments": {"prompt": "ocean", "aspectRatio": "\(LLMTestConstants.covValidWallpaperRatio)"}}
          ],
          "suggestions": [
            {"label": " ", "prompt": "skip-me"},
            {"label": "一", "prompt": "p1"},
            {"label": "重复", "prompt": "p1"},
            {"label": "二", "prompt": "p2"},
            {"label": "三", "prompt": "p3"},
            {"label": "四", "prompt": "p4"}
          ]
        }
        """
        let decision = try codec.decodeDecision(from: raw)
        #expect(decision.thoughtSummary == "plan")
        #expect(decision.toolCalls.count == 7)
        #expect(decision.toolCalls[0].callId == "\(LLMConstants.agentCallIdPrefix)1")
        #expect(decision.toolCalls[1].callId.count == CoreConstants.assistantMaxCallIdLength)
        #expect(decision.toolCalls[1].arguments == .getWidgetDetail(widgetId: "w-a"))
        #expect(decision.toolCalls[2].arguments == .archiveWidgets(widgetIds: ["w-b"]))
        #expect(decision.toolCalls[3].arguments == .moveResizeWidgets(placements: [
            AgentGridPlacement(widgetId: "w-c", rect: GridRect(x: 1, y: 2, w: 3, h: 2)),
        ]))
        #expect(decision.toolCalls[4].arguments == .designWidget(prompt: LLMTestConstants.covFallbackPromptText, preferredGrid: nil))
        #expect(decision.toolCalls[5].arguments == .generateAndApplyWallpaper(prompt: "forest", styleHint: nil, aspectRatio: nil))
        #expect(decision.toolCalls[6].arguments == .generateAndApplyWallpaper(
            prompt: "ocean",
            styleHint: nil,
            aspectRatio: LLMTestConstants.covValidWallpaperRatio
        ))
        #expect(decision.suggestions.count == CoreConstants.assistantMaxSuggestions)
    }

    /// 验证 save_user_preference 缺失动作默认 upsert、非法动作与缺少必填键值时准确报错。
    @Test
    func decodeSaveUserPreferenceValidatesActionAndRequiredFields() throws {
        let codec = AgentStepCodec()
        let upsertRaw = """
        {"toolCalls":[{"tool":"save_user_preference","arguments":{"preferenceKey":"\(LLMTestConstants.covPrefKey)","preferenceValue":"\(LLMTestConstants.covPrefValue)"}}]}
        """
        let parsed = try codec.decodeDecision(from: upsertRaw)
        #expect(parsed.toolCalls[0].arguments == .saveUserPreference(
            action: .upsert,
            key: LLMTestConstants.covPrefKey,
            value: LLMTestConstants.covPrefValue
        ))

        let invalidPayloads = [
            #"{"toolCalls":[{"tool":"save_user_preference","arguments":{"preferenceAction":"drop_table"}}]}"#,
            #"{"toolCalls":[{"tool":"save_user_preference","arguments":{"preferenceAction":"upsert","preferenceKey":"only_key"}}]}"#,
            #"{"toolCalls":[{"tool":"save_user_preference","arguments":{"preferenceAction":"delete"}}]}"#,
        ]
        for raw in invalidPayloads {
            #expect(throws: SmartDesktopError.self) {
                _ = try codec.decodeDecision(from: raw)
            }
        }
    }

    /// 验证 style_widget 全部七项枚举、强调色十六进制格式及数值区间边界校验与正常解码。
    @Test
    func decodeStyleWidgetValidatesAllEnumsHexColorAndNumericBounds() throws {
        let codec = AgentStepCodec()
        let validRaw = """
        {"toolCalls":[{"tool":"style_widget","arguments":{
          "widgetId":"w-style",
          "preset":"tinted_frost",
          "backdropKind":"image",
          "scrimStrength":"strong",
          "inkMode":"force_light",
          "accentOverride":"\(LLMTestConstants.covLowercaseAccentHex)",
          "borderStyle":"hairline",
          "cornerStyle":"sharp",
          "density":"compact",
          "blurRadiusPx":\(LLMTestConstants.covUpdatedBlurPx),
          "opacity":\(LLMTestConstants.covUpdatedOpacity),
          "scrimOpacityFloor":\(LLMTestConstants.covUpdatedScrimFloor),
          "decorations":{"showEyebrow":true,"topAccentBar":false,"grainOverlay":true,"cursorSpecular":false}
        }}]}
        """
        let valid = try codec.decodeDecision(from: validRaw)
        guard case let .styleWidget(args) = valid.toolCalls[0].arguments else {
            Issue.record("Expected styleWidget arguments")
            return
        }
        #expect(args.accentOverride == LLMTestConstants.covUppercaseAccentHex)
        #expect(args.preset == .tintedFrost)
        #expect(args.scrimStrength == .strong)
        #expect(args.decorations?.showEyebrow == true)

        let invalidPayloads = [
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","preset":"neon_bad"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","backdropKind":"video"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","scrimStrength":"extreme"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","inkMode":"rainbow"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","borderStyle":"dashed"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","cornerStyle":"sharp99"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","density":"giant"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","accentOverride":"\#(LLMTestConstants.covInvalidAccentHex)"}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","blurRadiusPx":\#(LLMTestConstants.covOutOfRangeBlurPx)}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","opacity":\#(LLMTestConstants.covOutOfRangeOpacity)}}]}"#,
            #"{"toolCalls":[{"tool":"style_widget","arguments":{"widgetId":"w","scrimOpacityFloor":\#(LLMTestConstants.covOutOfRangeScrimFloor)}}]}"#,
        ]
        for raw in invalidPayloads {
            #expect(throws: SmartDesktopError.self) {
                _ = try codec.decodeDecision(from: raw)
            }
        }
    }
}
