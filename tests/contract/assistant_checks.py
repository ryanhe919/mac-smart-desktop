# 校验 ADR-0008 对话助手第十五号偏好记忆工具与一键创意提案契约正负例。

from __future__ import annotations

from pathlib import Path
from typing import Any

import constants
from schema_validator import SchemaRegistry, validate_instance


# 构造最小合法 AssistantSendMessageResult 基础响应载荷。
def build_base_assistant_result(fixture: dict[str, Any]) -> dict[str, Any]:
    return {
        "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
        "turnId": constants.NEGATIVE_ASSISTANT_TURN_ID,
        "reply": constants.NEGATIVE_ASSISTANT_REPLY,
        "toolCalls": [],
        "canUndo": False,
        "visualScore": None,
        "pendingConfirmation": None,
        "snapshot": fixture,
    }


# 构造三条合法的一键创意提案列表样本。
def build_three_valid_suggestions() -> list[dict[str, str]]:
    return [
        {"label": constants.SUGGESTION_SAMPLE_LABEL, "prompt": constants.SUGGESTION_SAMPLE_PROMPT},
        {"label": constants.SUGGESTION_SAMPLE_SECOND_LABEL, "prompt": constants.SUGGESTION_SAMPLE_SECOND_PROMPT},
        {"label": constants.SUGGESTION_SAMPLE_THIRD_LABEL, "prompt": constants.SUGGESTION_SAMPLE_THIRD_PROMPT},
    ]


# 校验 save_user_preference 与 AssistantSendMessageResult.suggestions 全部正例通过 Schema。
def validate_assistant_positive_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[str]:
    errors: list[str] = []
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    methods_defs = registry.load(methods_path)[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    result_schema = methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]

    omitted_result = build_base_assistant_result(fixture)
    empty_result = {**build_base_assistant_result(fixture), "suggestions": []}
    one_result = {
        **build_base_assistant_result(fixture),
        "suggestions": [
            {
                "label": "A" * constants.SUGGESTION_LABEL_MAX_LEN,
                "prompt": "B" * constants.SUGGESTION_PROMPT_MAX_LEN,
            }
        ],
    }
    three_result = {
        **build_base_assistant_result(fixture),
        "suggestions": build_three_valid_suggestions(),
    }
    memory_tool_summary = {
        "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
        "tool": constants.ASSISTANT_MEMORY_TOOL_NAME,
        "status": "completed",
        "summary": constants.ASSISTANT_MEMORY_SAMPLE_SUMMARY,
        "affectedWidgetIds": [],
    }
    memory_result = {
        **build_base_assistant_result(fixture),
        "toolCalls": [memory_tool_summary],
    }
    memory_progress = {
        "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
        "turnId": constants.NEGATIVE_ASSISTANT_TURN_ID,
        "phase": "tool_done",
        "stepIndex": 1,
        "tool": constants.ASSISTANT_MEMORY_TOOL_NAME,
        "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
        "message": constants.ASSISTANT_MEMORY_SAMPLE_SUMMARY,
        "errorCode": None,
    }

    positive_checks = [
        ("AssistantSendMessageResult(省略 suggestions)", result_schema, methods_path, omitted_result),
        ("AssistantSendMessageResult(空 suggestions)", result_schema, methods_path, empty_result),
        ("AssistantSendMessageResult(1 条边界长度 suggestions)", result_schema, methods_path, one_result),
        ("AssistantSendMessageResult(3 条 suggestions)", result_schema, methods_path, three_result),
        ("AssistantSendMessageResult(save_user_preference)", result_schema, methods_path, memory_result),
        (
            "AssistantProgressPayload(save_user_preference)",
            events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD],
            events_path,
            memory_progress,
        ),
    ]
    for label, schema, base_path, payload in positive_checks:
        errors.extend(validate_instance(registry, schema, base_path, payload, label))
    return errors


# 构造对话助手契约的全部十二组安全负例校验清单（含禁止工具与建议上限/字段边界）。
def build_assistant_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    methods_defs = registry.load(methods_path)[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    result_schema = methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]
    over_limit_suggestions = [
        *build_three_valid_suggestions(),
        {"label": constants.SUGGESTION_OVER_LIMIT_LABEL, "prompt": constants.SUGGESTION_OVER_LIMIT_PROMPT},
    ]
    return [
        (
            "AssistantToolCallSummary 注入非法工具 run_shell",
            methods_defs[constants.DEF_ASSISTANT_TOOL_CALL_SUMMARY],
            methods_path,
            {
                "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
                "tool": constants.NEGATIVE_FORBIDDEN_TOOL_NAME,
                "status": "completed",
                "summary": "should fail",
                "affectedWidgetIds": [],
            },
        ),
        (
            "AssistantSendMessageResult 携带越界 visualScore=101",
            result_schema,
            methods_path,
            {
                **build_base_assistant_result(fixture),
                "visualScore": constants.NEGATIVE_OVER_MAX_VISUAL_SCORE,
            },
        ),
        (
            "AssistantSendMessageParams 携带空 confirmLockedIds",
            methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_PARAMS],
            methods_path,
            {
                "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
                "message": constants.NEGATIVE_ASSISTANT_MESSAGE,
                "confirmLockedIds": [],
            },
        ),
        (
            "AssistantSendMessageParams 携带重复 confirmLockedIds",
            methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_PARAMS],
            methods_path,
            {
                "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
                "message": constants.NEGATIVE_ASSISTANT_MESSAGE,
                "confirmLockedIds": [
                    constants.NEGATIVE_LOCKED_WIDGET_ID,
                    constants.NEGATIVE_LOCKED_WIDGET_ID,
                ],
            },
        ),
        (
            "AssistantProgressPayload 携带越界 stepIndex=99",
            events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD],
            events_path,
            {
                "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
                "turnId": constants.NEGATIVE_ASSISTANT_TURN_ID,
                "phase": "thinking",
                "stepIndex": constants.NEGATIVE_OVER_MAX_STEP_INDEX,
                "tool": None,
                "callId": None,
                "message": constants.NEGATIVE_ASSISTANT_MESSAGE,
                "errorCode": None,
            },
        ),
        (
            "AssistantResetSessionResult 携带 cleared=false",
            methods_defs[constants.DEF_ASSISTANT_RESET_SESSION_RESULT],
            methods_path,
            {
                "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
                "cleared": False,
            },
        ),
        (
            "AssistantSendMessageResult.suggestions 超过 3 条上限",
            result_schema,
            methods_path,
            {**build_base_assistant_result(fixture), "suggestions": over_limit_suggestions},
        ),
        (
            "AssistantSuggestedAction 携带未声明额外字段",
            result_schema,
            methods_path,
            {
                **build_base_assistant_result(fixture),
                "suggestions": [
                    {
                        "label": constants.SUGGESTION_SAMPLE_LABEL,
                        "prompt": constants.SUGGESTION_SAMPLE_PROMPT,
                        constants.NEGATIVE_EXTRA_FIELD_KEY: True,
                    }
                ],
            },
        ),
        (
            "AssistantSuggestedAction.label 超过 40 字符上限",
            result_schema,
            methods_path,
            {
                **build_base_assistant_result(fixture),
                "suggestions": [
                    {"label": constants.NEGATIVE_SUGGESTION_LONG_LABEL, "prompt": constants.SUGGESTION_SAMPLE_PROMPT}
                ],
            },
        ),
        (
            "AssistantSuggestedAction.prompt 超过 300 字符上限",
            result_schema,
            methods_path,
            {
                **build_base_assistant_result(fixture),
                "suggestions": [
                    {"label": constants.SUGGESTION_SAMPLE_LABEL, "prompt": constants.NEGATIVE_SUGGESTION_LONG_PROMPT}
                ],
            },
        ),
        (
            "AssistantSuggestedAction.label 为空字符串",
            result_schema,
            methods_path,
            {
                **build_base_assistant_result(fixture),
                "suggestions": [{"label": "", "prompt": constants.SUGGESTION_SAMPLE_PROMPT}],
            },
        ),
        (
            "AssistantSuggestedAction.prompt 为空字符串",
            result_schema,
            methods_path,
            {
                **build_base_assistant_result(fixture),
                "suggestions": [{"label": constants.SUGGESTION_SAMPLE_LABEL, "prompt": ""}],
            },
        ),
    ]


# 校验 AssistantSuggestedAction 与可选 suggestions 字段的 Schema 结构约束。
def check_assistant_suggestions_schema_structure(methods_defs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    result_def = methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]
    if "suggestions" in result_def.get("required", []):
        errors.append("AssistantSendMessageResult.suggestions 必须为可选字段以保证向后兼容")
    suggestions_prop = result_def["properties"].get("suggestions", {})
    if suggestions_prop.get("maxItems") != constants.SUGGESTION_MAX_ITEMS:
        errors.append(f"AssistantSendMessageResult.suggestions.maxItems 必须为 {constants.SUGGESTION_MAX_ITEMS}")
    if suggestions_prop.get("items", {}).get(constants.REF_KEY) != constants.LOCAL_ASSISTANT_SUGGESTED_ACTION_REF:
        errors.append("AssistantSendMessageResult.suggestions.items 未引用 #/$defs/AssistantSuggestedAction")
    action_def = methods_defs.get(constants.DEF_ASSISTANT_SUGGESTED_ACTION, {})
    if action_def.get("additionalProperties") is not False:
        errors.append("AssistantSuggestedAction 必须声明 additionalProperties: false")
    return errors
