# 校验对话助手契约（工具枚举、一键提案、流式思考与步进执行轨迹）正负例与 Schema 结构。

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


# 构造最小合法 AssistantProgressPayload 基础事件载荷。
def build_base_progress_payload(phase: str = constants.ASSISTANT_THINKING_DELTA_PHASE) -> dict[str, Any]:
    return {
        "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
        "turnId": constants.NEGATIVE_ASSISTANT_TURN_ID,
        "phase": phase,
        "stepIndex": 1,
        "tool": None,
        "callId": None,
        "message": constants.NEGATIVE_ASSISTANT_MESSAGE,
        "errorCode": None,
    }


# 构造单条完整合法的 AssistantExecutionStep 轨迹样本。
def build_valid_execution_step(step_index: int = 1) -> dict[str, Any]:
    return {
        "stepIndex": step_index,
        "title": constants.ASSISTANT_STEP_TITLE_SAMPLE,
        "thinking": constants.ASSISTANT_STEP_THINKING_SAMPLE,
        "status": "completed",
        "durationMs": constants.ASSISTANT_STEP_DURATION_SAMPLE_MS,
        "toolCalls": [
            {
                "callId": f"{constants.NEGATIVE_ASSISTANT_CALL_ID}-{step_index}",
                "tool": constants.ASSISTANT_MEMORY_TOOL_NAME,
                "status": "completed",
                "summary": constants.ASSISTANT_MEMORY_SAMPLE_SUMMARY,
                "affectedWidgetIds": [],
            }
        ],
        "logs": [constants.ASSISTANT_STEP_LOG_SAMPLE],
    }


# 构造三条合法的一键创意提案列表样本。
def build_three_valid_suggestions() -> list[dict[str, str]]:
    return [
        {"label": constants.SUGGESTION_SAMPLE_LABEL, "prompt": constants.SUGGESTION_SAMPLE_PROMPT},
        {"label": constants.SUGGESTION_SAMPLE_SECOND_LABEL, "prompt": constants.SUGGESTION_SAMPLE_SECOND_PROMPT},
        {"label": constants.SUGGESTION_SAMPLE_THIRD_LABEL, "prompt": constants.SUGGESTION_SAMPLE_THIRD_PROMPT},
    ]


# 校验对话助手契约（提案、记忆工具、thinking_delta 与 steps）全部正例通过 Schema。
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
    progress_schema = events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD]
    checks = build_assistant_positive_checks(fixture, result_schema, progress_schema, methods_path, events_path)
    for label, schema, base_path, payload in checks:
        errors.extend(validate_instance(registry, schema, base_path, payload, label))
    return errors


# 组装对话助手正例校验列表（覆盖 suggestions、thinking_delta、thinking 边界、edit_rust_plugin_widget 与 steps 多步轨迹）。
def build_assistant_positive_checks(
    fixture: dict[str, Any],
    result_schema: dict[str, Any],
    progress_schema: dict[str, Any],
    methods_path: Path,
    events_path: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    memory_tool = {
        "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
        "tool": constants.ASSISTANT_MEMORY_TOOL_NAME,
        "status": "completed",
        "summary": constants.ASSISTANT_MEMORY_SAMPLE_SUMMARY,
        "affectedWidgetIds": [],
    }
    checks = [
        ("AssistantSendMessageResult(省略 suggestions 与 steps)", result_schema, methods_path, build_base_assistant_result(fixture)),
        ("AssistantSendMessageResult(空 suggestions)", result_schema, methods_path, {**build_base_assistant_result(fixture), "suggestions": []}),
        ("AssistantSendMessageResult(1 条边界长度 suggestions)", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": [{"label": "A" * constants.SUGGESTION_LABEL_MAX_LEN, "prompt": "B" * constants.SUGGESTION_PROMPT_MAX_LEN}],
        }),
        ("AssistantSendMessageResult(3 条 suggestions)", result_schema, methods_path, {**build_base_assistant_result(fixture), "suggestions": build_three_valid_suggestions()}),
        ("AssistantSendMessageResult(save_user_preference)", result_schema, methods_path, {**build_base_assistant_result(fixture), "toolCalls": [memory_tool]}),
        ("AssistantSendMessageResult(空 steps)", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": []}),
        ("AssistantSendMessageResult(完整多步 steps)", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "steps": [build_valid_execution_step(1), build_valid_execution_step(2)],
        }),
        ("AssistantProgressPayload(save_user_preference)", progress_schema, events_path, {
            **build_base_progress_payload("tool_done"),
            "tool": constants.ASSISTANT_MEMORY_TOOL_NAME,
            "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
            "message": constants.ASSISTANT_MEMORY_SAMPLE_SUMMARY,
        }),
        ("AssistantProgressPayload(thinking_delta 省略 thinking)", progress_schema, events_path, build_base_progress_payload()),
        ("AssistantProgressPayload(thinking_delta 1 字符 thinking)", progress_schema, events_path, {
            **build_base_progress_payload(),
            "thinking": constants.ASSISTANT_THINKING_MIN_SAMPLE,
        }),
        ("AssistantProgressPayload(thinking_delta 4000 字符 thinking)", progress_schema, events_path, {
            **build_base_progress_payload(),
            "thinking": constants.ASSISTANT_THINKING_MAX_SAMPLE,
        }),
    ]
    checks.extend(build_edit_rust_plugin_positive_checks(fixture, result_schema, progress_schema, methods_path, events_path))
    return checks


# 构造第十七号工具 edit_rust_plugin_widget 在响应摘要、步骤轨迹与进度事件中的正例校验清单。
def build_edit_rust_plugin_positive_checks(
    fixture: dict[str, Any],
    result_schema: dict[str, Any],
    progress_schema: dict[str, Any],
    methods_path: Path,
    events_path: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    edit_tool = {
        "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
        "tool": constants.ASSISTANT_EDIT_RUST_PLUGIN_TOOL_NAME,
        "status": "completed",
        "summary": constants.ASSISTANT_EDIT_RUST_PLUGIN_SAMPLE_SUMMARY,
        "affectedWidgetIds": [constants.NEGATIVE_LOCKED_WIDGET_ID],
    }
    edit_step = {**build_valid_execution_step(1), "toolCalls": [edit_tool]}
    return [
        ("AssistantSendMessageResult(edit_rust_plugin_widget)", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "toolCalls": [edit_tool],
        }),
        ("AssistantExecutionStep(edit_rust_plugin_widget)", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "toolCalls": [edit_tool],
            "steps": [edit_step],
        }),
        ("AssistantProgressPayload(edit_rust_plugin_widget)", progress_schema, events_path, {
            **build_base_progress_payload("tool_running"),
            "tool": constants.ASSISTANT_EDIT_RUST_PLUGIN_TOOL_NAME,
            "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
            "message": constants.ASSISTANT_EDIT_RUST_PLUGIN_SAMPLE_SUMMARY,
        }),
    ]


# 构造对话助手契约的全部安全负例校验清单（基础校验、提案边界、thinking 边界与 steps 边界）。
def build_assistant_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    methods_defs = registry.load(methods_path)[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    cases = build_core_and_suggestion_negative_cases(fixture, methods_defs, events_defs, methods_path, events_path)
    cases.extend(build_thinking_and_steps_negative_cases(fixture, methods_defs, events_defs, methods_path, events_path))
    return cases


# 构造基础对话助手工具、评分、确认项与提案列表负例。
def build_core_and_suggestion_negative_cases(
    fixture: dict[str, Any],
    methods_defs: dict[str, Any],
    events_defs: dict[str, Any],
    methods_path: Path,
    events_path: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    result_schema = methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]
    over_limit_suggestions = [
        *build_three_valid_suggestions(),
        {"label": constants.SUGGESTION_OVER_LIMIT_LABEL, "prompt": constants.SUGGESTION_OVER_LIMIT_PROMPT},
    ]
    return [
        ("AssistantToolCallSummary 注入非法工具 run_shell", methods_defs[constants.DEF_ASSISTANT_TOOL_CALL_SUMMARY], methods_path, {
            "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
            "tool": constants.NEGATIVE_FORBIDDEN_TOOL_NAME,
            "status": "completed",
            "summary": "should fail",
            "affectedWidgetIds": [],
        }),
        ("AssistantSendMessageResult 携带越界 visualScore=101", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "visualScore": constants.NEGATIVE_OVER_MAX_VISUAL_SCORE,
        }),
        ("AssistantSendMessageParams 携带空 confirmLockedIds", methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_PARAMS], methods_path, {
            "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
            "message": constants.NEGATIVE_ASSISTANT_MESSAGE,
            "confirmLockedIds": [],
        }),
        ("AssistantSendMessageParams 携带重复 confirmLockedIds", methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_PARAMS], methods_path, {
            "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
            "message": constants.NEGATIVE_ASSISTANT_MESSAGE,
            "confirmLockedIds": [constants.NEGATIVE_LOCKED_WIDGET_ID, constants.NEGATIVE_LOCKED_WIDGET_ID],
        }),
        ("AssistantProgressPayload 携带越界 stepIndex=99", events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD], events_path, {
            **build_base_progress_payload("thinking"),
            "stepIndex": constants.NEGATIVE_OVER_MAX_STEP_INDEX,
        }),
        ("AssistantResetSessionResult 携带 cleared=false", methods_defs[constants.DEF_ASSISTANT_RESET_SESSION_RESULT], methods_path, {
            "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
            "cleared": False,
        }),
        ("AssistantSendMessageResult.suggestions 超过 3 条上限", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": over_limit_suggestions,
        }),
        ("AssistantSuggestedAction 携带未声明额外字段", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": [{
                "label": constants.SUGGESTION_SAMPLE_LABEL,
                "prompt": constants.SUGGESTION_SAMPLE_PROMPT,
                constants.NEGATIVE_EXTRA_FIELD_KEY: True,
            }],
        }),
        ("AssistantSuggestedAction.label 超过 40 字符上限", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": [{"label": constants.NEGATIVE_SUGGESTION_LONG_LABEL, "prompt": constants.SUGGESTION_SAMPLE_PROMPT}],
        }),
        ("AssistantSuggestedAction.prompt 超过 300 字符上限", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": [{"label": constants.SUGGESTION_SAMPLE_LABEL, "prompt": constants.NEGATIVE_SUGGESTION_LONG_PROMPT}],
        }),
        ("AssistantSuggestedAction.label 为空字符串", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": [{"label": "", "prompt": constants.SUGGESTION_SAMPLE_PROMPT}],
        }),
        ("AssistantSuggestedAction.prompt 为空字符串", result_schema, methods_path, {
            **build_base_assistant_result(fixture),
            "suggestions": [{"label": constants.SUGGESTION_SAMPLE_LABEL, "prompt": ""}],
        }),
    ]


# 构造流式 thinking_delta、thinking 边界与 AssistantExecutionStep 轨迹全量安全负例。
def build_thinking_and_steps_negative_cases(
    fixture: dict[str, Any],
    methods_defs: dict[str, Any],
    events_defs: dict[str, Any],
    methods_path: Path,
    events_path: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    result_schema = methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]
    progress_schema = events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD]
    too_many_steps = [build_valid_execution_step(idx % constants.ASSISTANT_STEP_MAX_INDEX) for idx in range(constants.NEGATIVE_STEP_OVER_MAX_ITEMS)]
    too_many_logs = [f"{constants.ASSISTANT_STEP_LOG_SAMPLE}-{idx}" for idx in range(constants.NEGATIVE_STEP_OVER_MAX_LOGS)]
    forbidden_tool_step = {
        **build_valid_execution_step(1),
        "toolCalls": [{
            "callId": constants.NEGATIVE_ASSISTANT_CALL_ID,
            "tool": constants.NEGATIVE_FORBIDDEN_TOOL_NAME,
            "status": "completed",
            "summary": "forbidden nested tool",
            "affectedWidgetIds": [],
        }],
    }
    return [
        ("AssistantProgressPayload.thinking 为空字符串", progress_schema, events_path, {**build_base_progress_payload(), "thinking": ""}),
        ("AssistantProgressPayload.thinking 超过 4000 字符上限", progress_schema, events_path, {**build_base_progress_payload(), "thinking": constants.NEGATIVE_THINKING_OVER_MAX}),
        ("AssistantProgressPayload 携带未知多余键", progress_schema, events_path, {**build_base_progress_payload(), constants.NEGATIVE_EXTRA_FIELD_KEY: "x"}),
        ("AssistantSendMessageResult.steps 超过 20 步上限", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": too_many_steps}),
        ("AssistantExecutionStep.logs 超过 20 条上限", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": [{**build_valid_execution_step(1), "logs": too_many_logs}]}),
        ("AssistantExecutionStep.durationMs 超过 600000 上限", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": [{**build_valid_execution_step(1), "durationMs": constants.NEGATIVE_STEP_OVER_MAX_DURATION_MS}]}),
        ("AssistantExecutionStep.thinking 超过 4000 字符上限", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": [{**build_valid_execution_step(1), "thinking": constants.NEGATIVE_THINKING_OVER_MAX}]}),
        ("AssistantExecutionStep.stepIndex 超过 20 上限", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": [{**build_valid_execution_step(1), "stepIndex": constants.NEGATIVE_STEP_OVER_MAX_INDEX}]}),
        ("AssistantExecutionStep 携带未声明额外字段", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": [{**build_valid_execution_step(1), constants.NEGATIVE_EXTRA_FIELD_KEY: True}]}),
        ("AssistantExecutionStep.toolCalls 嵌套非法工具 run_shell", result_schema, methods_path, {**build_base_assistant_result(fixture), "steps": [forbidden_tool_step]}),
    ]


# 校验 AssistantSuggestedAction、AssistantProgressPhase 与 AssistantExecutionStep 的 Schema 结构约束。
def check_assistant_suggestions_schema_structure(methods_defs: dict[str, Any], events_defs: dict[str, Any]) -> list[str]:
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
    errors.extend(check_assistant_trace_schema_structure(methods_defs, events_defs))
    return errors


# 校验 AssistantProgressPhase 八项枚举、可选 thinking 与 AssistantExecutionStep 跨文件闭环结构。
def check_assistant_trace_schema_structure(methods_defs: dict[str, Any], events_defs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    raw_phases = events_defs[constants.DEF_ASSISTANT_PROGRESS_PHASE]["enum"]
    if len(raw_phases) != len(set(raw_phases)) or set(raw_phases) != constants.EXPECTED_ASSISTANT_PROGRESS_PHASES:
        errors.append(f"AssistantProgressPhase 枚举与预期 8 项不一致: {set(raw_phases) ^ constants.EXPECTED_ASSISTANT_PROGRESS_PHASES}")
    progress_def = events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD]
    if "thinking" in progress_def.get("required", []):
        errors.append("AssistantProgressPayload.thinking 必须为可选字段以保证向后兼容")
    thinking_prop = progress_def["properties"].get("thinking", {})
    if thinking_prop.get("minLength") != 1 or thinking_prop.get("maxLength") != constants.ASSISTANT_THINKING_MAX_LEN:
        errors.append("AssistantProgressPayload.thinking 长度范围必须为 1..4000")
    result_def = methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]
    if "steps" in result_def.get("required", []):
        errors.append("AssistantSendMessageResult.steps 必须为可选字段以保证向后兼容")
    steps_prop = result_def["properties"].get("steps", {})
    if steps_prop.get("maxItems") != constants.ASSISTANT_STEPS_MAX_ITEMS:
        errors.append(f"AssistantSendMessageResult.steps.maxItems 必须为 {constants.ASSISTANT_STEPS_MAX_ITEMS}")
    if steps_prop.get("items", {}).get(constants.REF_KEY) != constants.LOCAL_ASSISTANT_EXECUTION_STEP_REF:
        errors.append("AssistantSendMessageResult.steps.items 未引用 #/$defs/AssistantExecutionStep")
    step_def = methods_defs.get(constants.DEF_ASSISTANT_EXECUTION_STEP, {})
    if step_def.get("additionalProperties") is not False:
        errors.append("AssistantExecutionStep 必须声明 additionalProperties: false")
    if step_def.get("properties", {}).get("toolCalls", {}).get("items", {}).get(constants.REF_KEY) != constants.LOCAL_ASSISTANT_TOOL_CALL_SUMMARY_REF:
        errors.append("AssistantExecutionStep.toolCalls.items 未引用 #/$defs/AssistantToolCallSummary")
    return errors
