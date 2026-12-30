# 校验跨端契约的端到端数据流闭环与关键安全负例拦截能力。

from __future__ import annotations

import copy
import json
from pathlib import Path
import re
from typing import Any

import constants
from plugin_checks import (
    build_plugin_negative_cases,
    check_plugin_contract_refs,
    validate_plugin_positive_cases,
)
from schema_validator import SchemaRegistry, validate_instance


# 校验 canvas.command 全部合法枚举命令的正向事件封包完全通过契约 Schema 验证。
def validate_canvas_command_positive_cases(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    events_path = repo_root / constants.EVENTS_SCHEMA
    events_doc = registry.load(events_path)
    command_event_schema = events_doc[constants.DEFS_KEY][constants.DEF_CANVAS_COMMAND_EVENT]
    for command_name in sorted(constants.EXPECTED_CANVAS_COMMANDS):
        envelope = {
            "kind": "event",
            "topic": constants.CANVAS_COMMAND_TOPIC,
            "payload": {"command": command_name},
            "ts": constants.CANVAS_COMMAND_SAMPLE_TS_MS,
        }
        errors.extend(
            validate_instance(
                registry,
                command_event_schema,
                events_path,
                envelope,
                f"CanvasCommandEvent({command_name})",
            )
        )
        errors.extend(
            validate_instance(
                registry,
                events_doc,
                events_path,
                envelope,
                f"BridgeEvents({command_name})",
            )
        )
    return errors


# 构造 canvas.command 契约的四组安全负例校验清单。
def build_canvas_command_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    events_path = repo_root / constants.EVENTS_SCHEMA
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
    event_schema = events_defs[constants.DEF_CANVAS_COMMAND_EVENT]
    valid_command = sorted(constants.EXPECTED_CANVAS_COMMANDS)[0]
    return [
        (
            "CanvasCommandEvent 携带非法命令枚举",
            event_schema,
            events_path,
            {
                "kind": "event",
                "topic": constants.CANVAS_COMMAND_TOPIC,
                "payload": {"command": constants.NEGATIVE_INVALID_CANVAS_COMMAND},
                "ts": constants.CANVAS_COMMAND_SAMPLE_TS_MS,
            },
        ),
        (
            "CanvasCommandEvent 缺失必填 command 字段",
            event_schema,
            events_path,
            {
                "kind": "event",
                "topic": constants.CANVAS_COMMAND_TOPIC,
                "payload": {},
                "ts": constants.CANVAS_COMMAND_SAMPLE_TS_MS,
            },
        ),
        (
            "CanvasCommandPayload 携带未声明额外字段",
            event_schema,
            events_path,
            {
                "kind": "event",
                "topic": constants.CANVAS_COMMAND_TOPIC,
                "payload": {
                    "command": valid_command,
                    constants.NEGATIVE_EXTRA_FIELD_KEY: True,
                },
                "ts": constants.CANVAS_COMMAND_SAMPLE_TS_MS,
            },
        ),
        (
            "CanvasCommandEvent 顶层携带未声明额外字段",
            event_schema,
            events_path,
            {
                "kind": "event",
                "topic": constants.CANVAS_COMMAND_TOPIC,
                "payload": {"command": valid_command},
                "ts": constants.CANVAS_COMMAND_SAMPLE_TS_MS,
                constants.NEGATIVE_EXTRA_FIELD_KEY: True,
            },
        ),
    ]


# 构造对话助手契约的六组安全负例校验清单。
def build_assistant_negative_cases(
    registry: SchemaRegistry,
    repo_root: Path,
    fixture: dict[str, Any],
) -> list[tuple[str, dict[str, Any], Path, dict[str, Any]]]:
    methods_path = repo_root / constants.METHODS_SCHEMA
    events_path = repo_root / constants.EVENTS_SCHEMA
    methods_defs = registry.load(methods_path)[constants.DEFS_KEY]
    events_defs = registry.load(events_path)[constants.DEFS_KEY]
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
            methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT],
            methods_path,
            {
                "sessionId": constants.NEGATIVE_ASSISTANT_SESSION_ID,
                "turnId": constants.NEGATIVE_ASSISTANT_TURN_ID,
                "reply": constants.NEGATIVE_ASSISTANT_REPLY,
                "toolCalls": [],
                "canUndo": False,
                "visualScore": constants.NEGATIVE_OVER_MAX_VISUAL_SCORE,
                "pendingConfirmation": None,
                "snapshot": fixture,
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
    ]


# 通过构造负例验证互斥规则、未声明字段拦截与危险动作拦截切实生效。
def validate_negative_contracts(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    fixture = json.loads((repo_root / constants.SNAPSHOT_FIXTURE).read_text(encoding="utf-8"))
    widget_path = repo_root / constants.WIDGET_SPEC_SCHEMA
    widget_schema = registry.load(widget_path)[constants.DEFS_KEY][constants.DEF_WIDGET_INSTANCE]
    caps_path = repo_root / constants.CAPABILITIES_SCHEMA
    action_schema = registry.load(caps_path)[constants.DEFS_KEY][constants.DEF_SAFE_ACTION]
    theme_path = repo_root / constants.THEME_TOKENS_SCHEMA
    theme_schema = registry.load(theme_path)[constants.DEFS_KEY][constants.DEF_THEME_STATE]

    both_modes = copy.deepcopy(fixture["widgets"][0])
    both_modes["sandbox"] = copy.deepcopy(fixture["archivedWidgets"][1]["sandbox"])
    extra_sandbox = copy.deepcopy(fixture["archivedWidgets"][1])
    extra_sandbox["unexpectedField"] = True
    bad_theme = copy.deepcopy(fixture["theme"])
    bad_theme["accentColor"] = "blue"

    cases = [
        ("同时携带 spec 与 sandbox", widget_schema, widget_path, both_modes),
        ("sandbox 携带未声明字段", widget_schema, widget_path, extra_sandbox),
        ("SafeAction 注入 run_shell", action_schema, caps_path, {"type": "run_shell", "command": "rm -rf /"}),
        ("open_in_chrome 使用 javascript 协议", action_schema, caps_path, {"type": "open_in_chrome", "url": "javascript:alert(1)"}),
        ("open_in_chrome 使用 file 协议", action_schema, caps_path, {"type": "open_in_chrome", "url": "file:///etc/passwd"}),
        ("ThemeState 使用非法强调色", theme_schema, theme_path, bad_theme),
    ]
    cases.extend(build_assistant_negative_cases(registry, repo_root, fixture))
    cases.extend(build_canvas_command_negative_cases(registry, repo_root))
    cases.extend(build_plugin_negative_cases(registry, repo_root, fixture))
    errors.extend(validate_plugin_positive_cases(registry, repo_root, fixture))
    for label, schema, base_path, payload in cases:
        if not validate_instance(registry, schema, base_path, payload, label):
            errors.append(f"负例校验失效（本应拒绝却通过）: {label}")
    return errors


# 校验跨文件端到端数据流契约完全闭环无断链或键名错配。
def validate_dataflow_closure(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    errors.extend(check_signal_topic_closure(registry, repo_root))
    errors.extend(check_theme_ref_closure(registry, repo_root))
    errors.extend(check_action_allowlist_closure(registry, repo_root))
    errors.extend(check_rpc_and_event_closure(registry, repo_root))
    errors.extend(check_canvas_command_e2e_closure(registry, repo_root))
    return errors


# 校验只读信号主题在 capabilities、SignalsMap 与 SignalUpdatedPayload 中完全一致。
def check_signal_topic_closure(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    caps_defs = registry.load(repo_root / constants.CAPABILITIES_SCHEMA)[constants.DEFS_KEY]
    events_defs = registry.load(repo_root / constants.EVENTS_SCHEMA)[constants.DEFS_KEY]
    cap_topics = set(caps_defs[constants.DEF_SIGNAL_TOPIC]["enum"])
    signals_map = events_defs[constants.DEF_SIGNALS_MAP]
    map_required = set(signals_map["required"])
    map_props = set(signals_map["properties"].keys())
    updated_topics = {branch["properties"]["signal"]["const"] for branch in events_defs[constants.DEF_SIGNAL_UPDATED_PAYLOAD]["oneOf"]}
    if not (cap_topics == map_required == map_props == updated_topics):
        errors.append(f"SignalTopic 跨文件不一致: caps={cap_topics}, required={map_required}, props={map_props}, updated={updated_topics}")
    return errors


# 校验 theme.updated 与 StateSnapshot.theme 共用同一 ThemeState 契约引用。
def check_theme_ref_closure(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    events_defs = registry.load(repo_root / constants.EVENTS_SCHEMA)[constants.DEFS_KEY]
    if events_defs[constants.DEF_THEME_STATE].get(constants.REF_KEY) != constants.EXPECTED_THEME_STATE_REF:
        errors.append("events.schema.json#/$defs/ThemeState 未指向 theme-tokens.schema.json#/$defs/ThemeState")
    snapshot_theme_ref = events_defs[constants.DEF_STATE_SNAPSHOT]["properties"]["theme"].get(constants.REF_KEY)
    event_theme_ref = events_defs[constants.DEF_THEME_UPDATED_EVENT]["properties"]["payload"].get(constants.REF_KEY)
    if snapshot_theme_ref != constants.LOCAL_THEME_STATE_REF or event_theme_ref != constants.LOCAL_THEME_STATE_REF:
        errors.append("StateSnapshot.theme 与 theme.updated.payload 必须共同引用 #/$defs/ThemeState")
    return errors


# 校验安全动作白名单闭环且绝不含任意 Shell 执行动作。
def check_action_allowlist_closure(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    caps_defs = registry.load(repo_root / constants.CAPABILITIES_SCHEMA)[constants.DEFS_KEY]
    widget_defs = registry.load(repo_root / constants.WIDGET_SPEC_SCHEMA)[constants.DEFS_KEY]
    action_enum = set(caps_defs[constants.DEF_ACTION_TYPE]["enum"])
    union_types = {
        caps_defs[branch[constants.REF_KEY].split("/")[-1]]["properties"]["type"]["const"]
        for branch in caps_defs[constants.DEF_SAFE_ACTION]["oneOf"]
    }
    if action_enum != union_types:
        errors.append(f"ActionType 与 SafeAction 分支不一致: {action_enum} != {union_types}")
    if action_enum & constants.FORBIDDEN_SHELL_ACTIONS:
        errors.append(f"ActionType 违规包含 Shell 动作: {action_enum & constants.FORBIDDEN_SHELL_ACTIONS}")
    for spec_name in constants.TEMPLATE_ACTION_SPEC_DEFS:
        tpl_actions = set(widget_defs[spec_name]["properties"]["config"]["properties"]["actions"]["items"]["enum"])
        if not tpl_actions.issubset(action_enum):
            errors.append(f"{spec_name} 包含未在 ActionType 白名单中的动作: {tpl_actions - action_enum}")
    return errors


# 校验全部 RPC 方法、事件主题与跨文件类型引用完整闭合。
def check_rpc_and_event_closure(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    errors: list[str] = []
    envelope_defs = registry.load(repo_root / constants.BRIDGE_ENVELOPE_SCHEMA)[constants.DEFS_KEY]
    methods_doc = registry.load(repo_root / constants.METHODS_SCHEMA)
    events_doc = registry.load(repo_root / constants.EVENTS_SCHEMA)
    method_pattern = envelope_defs[constants.DEF_BRIDGE_REQUEST]["properties"]["method"]["pattern"]
    topic_pattern = envelope_defs[constants.DEF_BRIDGE_EVENT]["properties"]["topic"]["pattern"]

    declared_methods = {
        methods_doc[constants.DEFS_KEY][item[constants.REF_KEY].split("/")[-1]]["properties"]["method"]["const"]
        for item in methods_doc["oneOf"]
    }
    declared_topics = {
        events_doc[constants.DEFS_KEY][item[constants.REF_KEY].split("/")[-1]]["properties"]["topic"]["const"]
        for item in events_doc["oneOf"]
    }
    if declared_methods != constants.EXPECTED_RPC_METHODS:
        errors.append(f"RPC 方法集合与预期不一致: {declared_methods ^ constants.EXPECTED_RPC_METHODS}")
    if declared_topics != constants.EXPECTED_EVENT_TOPICS:
        errors.append(f"事件主题集合与预期不一致: {declared_topics ^ constants.EXPECTED_EVENT_TOPICS}")
    if any(re.match(method_pattern, name) is None for name in declared_methods):
        errors.append("存在不满足 BridgeRequest.method 正则的 RPC 方法名")
    if any(re.match(topic_pattern, name) is None for name in declared_topics):
        errors.append("存在不满足 BridgeEvent.topic 正则的事件主题名")
    errors.extend(check_method_ref_links(methods_doc[constants.DEFS_KEY], events_doc[constants.DEFS_KEY]))
    errors.extend(
        check_plugin_contract_refs(
            envelope_defs,
            methods_doc[constants.DEFS_KEY],
            events_doc[constants.DEFS_KEY],
        )
    )
    return errors


# 校验对话助手工具单一真源枚举及跨文件 $ref 引用闭环无重复定义。
def check_assistant_contract_refs(methods_defs: dict[str, Any], events_defs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    if constants.DEF_ASSISTANT_TOOL_NAME in methods_defs:
        errors.append("methods.schema.json 违规重复定义了 AssistantToolName 枚举")
    raw_tools = events_defs[constants.DEF_ASSISTANT_TOOL_NAME]["enum"]
    tool_set = set(raw_tools)
    if len(raw_tools) != len(tool_set) or tool_set != constants.EXPECTED_ASSISTANT_TOOLS:
        errors.append(f"AssistantToolName 枚举集合与预期 14 工具不一致: {tool_set ^ constants.EXPECTED_ASSISTANT_TOOLS}")
    if tool_set & constants.FORBIDDEN_SHELL_ACTIONS:
        errors.append(f"AssistantToolName 违规包含 Shell 动作: {tool_set & constants.FORBIDDEN_SHELL_ACTIONS}")
    ref_checks = [
        (methods_defs[constants.DEF_ASSISTANT_TOOL_CALL_SUMMARY]["properties"]["tool"].get(constants.REF_KEY), constants.EXPECTED_ASSISTANT_TOOL_REF, "AssistantToolCallSummary.tool"),
        (events_defs[constants.DEF_ASSISTANT_PROGRESS_PAYLOAD]["properties"]["errorCode"]["oneOf"][0].get(constants.REF_KEY), constants.EXPECTED_ERROR_CODE_REF, "AssistantProgressPayload.errorCode"),
        (methods_defs[constants.DEF_ASSISTANT_SEND_MESSAGE_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "AssistantSendMessageResult.snapshot"),
        (methods_defs[constants.DEF_ASSISTANT_UNDO_TURN_RESULT]["properties"]["snapshot"].get(constants.REF_KEY), constants.EXPECTED_STATE_SNAPSHOT_REF, "AssistantUndoTurnResult.snapshot"),
    ]
    for actual, expected, label in ref_checks:
        if actual != expected:
            errors.append(f"{label} 引用断链: 期望 {expected}，实际 {actual}")
    return errors


# 校验 widget.updateState、signal.refresh、action.invoke 与对话助手的关键跨文件引用。
def check_method_ref_links(methods_defs: dict[str, Any], events_defs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    checks = [
        (methods_defs[constants.DEF_WIDGET_UPDATE_STATE_RESULT]["properties"]["updatedAt"].get(constants.REF_KEY), constants.EXPECTED_TIMESTAMP_REF, "widget.updateState.updatedAt"),
        (methods_defs[constants.DEF_SIGNAL_REFRESH_PARAMS]["properties"]["topics"]["items"].get(constants.REF_KEY), constants.EXPECTED_SIGNAL_TOPIC_REF, "signal.refresh.params.topics"),
        (methods_defs[constants.DEF_SIGNAL_REFRESH_RESULT]["properties"]["refreshedTopics"]["items"].get(constants.REF_KEY), constants.EXPECTED_SIGNAL_TOPIC_REF, "signal.refresh.result.refreshedTopics"),
        (methods_defs[constants.DEF_ACTION_INVOKE_PARAMS]["properties"]["action"].get(constants.REF_KEY), constants.EXPECTED_SAFE_ACTION_REF, "action.invoke.params.action"),
        (events_defs[constants.DEF_PLANNER_STATUS_PAYLOAD]["properties"]["errorCode"]["oneOf"][0].get(constants.REF_KEY), constants.EXPECTED_ERROR_CODE_REF, "plannerStatus.errorCode"),
    ]
    for actual, expected, label in checks:
        if actual != expected:
            errors.append(f"{label} 引用断链: 期望 {expected}，实际 {actual}")
    errors.extend(check_assistant_contract_refs(methods_defs, events_defs))
    return errors


# 校验 canvas.command 在 Schema、Swift 生产者与 Canvas 消费者之间零断链与零死枚举。
def check_canvas_command_e2e_closure(registry: SchemaRegistry, repo_root: Path) -> list[str]:
    events_defs = registry.load(repo_root / constants.EVENTS_SCHEMA)[constants.DEFS_KEY]
    errors = check_canvas_command_schema_structure(events_defs)
    errors.extend(check_swift_canvas_command_producer(repo_root))
    errors.extend(check_canvas_command_consumer(repo_root))
    return errors


# 校验 events.schema.json 中 CanvasCommandName、Payload 与 Event 契约闭合性。
def check_canvas_command_schema_structure(events_defs: dict[str, Any]) -> list[str]:
    errors: list[str] = []
    raw_enum = events_defs[constants.DEF_CANVAS_COMMAND_NAME]["enum"]
    enum_set = set(raw_enum)
    if len(raw_enum) != len(enum_set) or enum_set != constants.EXPECTED_CANVAS_COMMANDS:
        errors.append(f"CanvasCommandName 枚举与预期不一致: {enum_set ^ constants.EXPECTED_CANVAS_COMMANDS}")
    payload_def = events_defs[constants.DEF_CANVAS_COMMAND_PAYLOAD]
    event_def = events_defs[constants.DEF_CANVAS_COMMAND_EVENT]
    if payload_def["properties"]["command"].get(constants.REF_KEY) != constants.EXPECTED_CANVAS_COMMAND_NAME_REF:
        errors.append("CanvasCommandPayload.command 未引用 #/$defs/CanvasCommandName")
    if event_def["properties"]["payload"].get(constants.REF_KEY) != constants.EXPECTED_CANVAS_COMMAND_PAYLOAD_REF:
        errors.append("CanvasCommandEvent.payload 未引用 #/$defs/CanvasCommandPayload")
    if payload_def.get("additionalProperties") is not False or event_def.get("additionalProperties") is not False:
        errors.append("CanvasCommandEvent 与 CanvasCommandPayload 必须声明 additionalProperties: false")
    return errors


# 校验 Swift 原生侧 BridgeEventTopic、CanvasCommandName 与 BridgeRouter.pushCanvasCommand 生产闭环。
def check_swift_canvas_command_producer(repo_root: Path) -> list[str]:
    errors: list[str] = []
    models_src = (repo_root / constants.SWIFT_BRIDGE_RPC_MODELS_PATH).read_text(encoding="utf-8")
    router_src = (repo_root / constants.SWIFT_BRIDGE_ROUTER_PATH).read_text(encoding="utf-8")
    if re.search(constants.SWIFT_CANVAS_COMMAND_TOPIC_PATTERN, models_src) is None:
        errors.append("Swift BridgeEventTopic 缺失 canvasCommand = 'canvas.command'")
    enum_match = re.search(constants.SWIFT_CANVAS_COMMAND_ENUM_PATTERN, models_src, re.DOTALL)
    if enum_match is None:
        errors.append("Swift BridgeRPCModels 缺失 CanvasCommandName 枚举定义")
    else:
        swift_values = set(re.findall(constants.SWIFT_ENUM_CASE_VALUE_PATTERN, enum_match.group(1)))
        if swift_values != constants.EXPECTED_CANVAS_COMMANDS:
            errors.append(f"Swift CanvasCommandName 与契约不一致: {swift_values ^ constants.EXPECTED_CANVAS_COMMANDS}")
    if re.search(constants.SWIFT_PUSH_CANVAS_COMMAND_PATTERN, router_src, re.DOTALL) is None:
        errors.append("Swift BridgeRouter 缺失 pushCanvasCommand -> .canvasCommand 生产实现")
    return errors


# 校验 Canvas 前端常量、唯一入站校验边界与 useDesktopState.ts 全量消费分支闭合。
def check_canvas_command_consumer(repo_root: Path) -> list[str]:
    errors: list[str] = []
    const_src = (repo_root / constants.CANVAS_BRIDGE_CONSTANTS_PATH).read_text(encoding="utf-8")
    val_src = (repo_root / constants.CANVAS_VALIDATORS_PATH).read_text(encoding="utf-8")
    state_src = (repo_root / constants.CANVAS_DESKTOP_STATE_PATH).read_text(encoding="utf-8")
    sync_src = (repo_root / constants.CANVAS_BRIDGE_EVENT_SYNC_PATH).read_text(encoding="utf-8")
    if re.search(constants.TS_CANVAS_COMMAND_TOPIC_PATTERN, const_src) is None:
        errors.append("Canvas BRIDGE_EVENT_TOPICS 缺失 CANVAS_COMMAND: 'canvas.command'")
    block_match = re.search(constants.TS_CANVAS_COMMANDS_BLOCK_PATTERN, const_src, re.DOTALL)
    if block_match is None:
        errors.append("Canvas bridge/constants.ts 缺失 CANVAS_COMMANDS 定义")
    else:
        entries = re.findall(constants.TS_OBJECT_STRING_ENTRY_PATTERN, block_match.group(1))
        ts_values = {value for _, value in entries}
        if ts_values != constants.EXPECTED_CANVAS_COMMANDS:
            errors.append(f"Canvas CANVAS_COMMANDS 与契约不一致: {ts_values ^ constants.EXPECTED_CANVAS_COMMANDS}")
        for key_name, _ in entries:
            if f"{constants.TS_STATE_CASE_PREFIX}{key_name}:" not in state_src:
                errors.append(f"Canvas useDesktopState.ts 未消费 CANVAS_COMMANDS.{key_name}（存在死枚举）")
    if re.search(constants.TS_VALIDATOR_DISPATCH_PATTERN, val_src, re.DOTALL) is None:
        errors.append("Canvas validators.ts 未在 parseBridgeEventByTopic 校验分发 canvas.command")
    if re.search(constants.TS_STATE_SUBSCRIBE_PATTERN, state_src + "\n" + sync_src, re.DOTALL) is None:
        errors.append("Canvas store 层未订阅 BRIDGE_EVENT_TOPICS.CANVAS_COMMAND")
    return errors
