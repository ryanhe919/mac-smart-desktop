# 提供仅依赖标准库的 JSON Schema Draft 2020-12 跨文件引用解析与数据校验引擎。

from __future__ import annotations

import json
from pathlib import Path
import re
from typing import Any

import constants


# 管理共享 Schema 文档缓存并提供本地与跨文件引用解析能力。
class SchemaRegistry:
    # 初始化已加载 Schema 缓存表。
    def __init__(self) -> None:
        self._cache: dict[Path, dict[str, Any]] = {}

    # 读取并缓存指定路径的 JSON Schema 文档。
    def load(self, path: Path) -> dict[str, Any]:
        resolved = path.resolve()
        if resolved not in self._cache:
            raw = json.loads(resolved.read_text(encoding="utf-8"))
            if not isinstance(raw, dict):
                raise ValueError(f"Schema 根节点必须为 JSON 对象: {resolved}")
            self._cache[resolved] = raw
        return self._cache[resolved]

    # 按相对路径与 JSON Pointer 解析目标 Schema 定义节点。
    def resolve_ref(self, base_path: Path, ref: str) -> tuple[Path, dict[str, Any]]:
        file_part, _, pointer = ref.partition("#")
        target_path = (base_path.parent / file_part).resolve() if file_part else base_path.resolve()
        document = self.load(target_path)
        if not pointer:
            return target_path, document
        target = resolve_json_pointer(document, pointer, ref)
        if not isinstance(target, dict):
            raise ValueError(f"$ref 目标不是对象 Schema: {ref}")
        return target_path, target

    # 校验单个 Schema 文件内全部本地与跨文件引用均可解析。
    def validate_all_refs(self, path: Path) -> list[str]:
        document = self.load(path)
        errors: list[str] = []
        for ref in collect_refs(document):
            try:
                self.resolve_ref(path, ref)
            except (OSError, ValueError, KeyError, json.JSONDecodeError) as exc:
                errors.append(f"{path.name} 无效 $ref '{ref}': {exc}")
        return errors


# 沿 JSON Pointer 路径在文档中定位目标节点。
def resolve_json_pointer(document: Any, pointer: str, ref: str) -> Any:
    if not pointer.startswith("/"):
        raise ValueError(f"非法 JSON Pointer '{pointer}' ({ref})")
    current = document
    for raw_token in pointer.lstrip("/").split("/"):
        token = raw_token.replace("~1", "/").replace("~0", "~")
        if isinstance(current, dict) and token in current:
            current = current[token]
        else:
            raise KeyError(f"找不到路径段 '{token}' ({ref})")
    return current


# 递归收集 Schema 树中出现的所有 $ref 引用字符串。
def collect_refs(node: Any) -> list[str]:
    refs: list[str] = []
    if isinstance(node, dict):
        if constants.REF_KEY in node and isinstance(node[constants.REF_KEY], str):
            refs.append(node[constants.REF_KEY])
        for value in node.values():
            refs.extend(collect_refs(value))
    elif isinstance(node, list):
        for item in node:
            refs.extend(collect_refs(item))
    return refs


# 按给定 Schema 与基准路径校验实例并返回全部违规消息。
def validate_instance(registry: SchemaRegistry, schema: dict[str, Any], base_path: Path, instance: Any, pointer: str = "$") -> list[str]:
    errors, _ = evaluate_schema(registry, schema, base_path, instance, pointer)
    return errors


# 评估单个 Schema 节点并返回错误列表与已评估对象键集合。
def evaluate_schema(registry: SchemaRegistry, schema: dict[str, Any], base_path: Path, instance: Any, pointer: str) -> tuple[list[str], set[str]]:
    errors: list[str] = []
    evaluated: set[str] = set()
    if constants.REF_KEY in schema:
        target_path, target_schema = registry.resolve_ref(base_path, schema[constants.REF_KEY])
        ref_errors, ref_keys = evaluate_schema(registry, target_schema, target_path, instance, pointer)
        errors.extend(ref_errors)
        evaluated.update(ref_keys)
    comb_errors, comb_keys = check_combinators(registry, schema, base_path, instance, pointer)
    errors.extend(comb_errors)
    evaluated.update(comb_keys)
    errors.extend(check_primitives(schema, instance, pointer))
    if isinstance(instance, list):
        errors.extend(check_array(registry, schema, base_path, instance, pointer))
    if isinstance(instance, dict):
        obj_errors, obj_keys = check_object(registry, schema, base_path, instance, pointer, evaluated)
        errors.extend(obj_errors)
        evaluated.update(obj_keys)
    return errors, evaluated


# 校验 allOf、oneOf 与 not 组合子约束。
def check_combinators(registry: SchemaRegistry, schema: dict[str, Any], base_path: Path, instance: Any, pointer: str) -> tuple[list[str], set[str]]:
    errors: list[str] = []
    evaluated: set[str] = set()
    for sub in schema.get("allOf", ()):
        sub_errors, sub_keys = evaluate_schema(registry, sub, base_path, instance, pointer)
        errors.extend(sub_errors)
        evaluated.update(sub_keys)
    if "oneOf" in schema:
        one_errors, one_keys = check_one_of(registry, schema["oneOf"], base_path, instance, pointer)
        errors.extend(one_errors)
        evaluated.update(one_keys)
    if "not" in schema:
        not_errors, _ = evaluate_schema(registry, schema["not"], base_path, instance, pointer)
        if not not_errors:
            errors.append(f"{pointer}: 违反 not 互斥约束")
    return errors, evaluated


# 校验实例严格匹配 oneOf 中的唯一一个候选分支。
def check_one_of(registry: SchemaRegistry, branches: list[dict[str, Any]], base_path: Path, instance: Any, pointer: str) -> tuple[list[str], set[str]]:
    matched_keys: list[set[str]] = []
    branch_errors: list[list[str]] = []
    for branch in branches:
        sub_errors, sub_keys = evaluate_schema(registry, branch, base_path, instance, pointer)
        if not sub_errors:
            matched_keys.append(sub_keys)
        else:
            branch_errors.append(sub_errors)
    if len(matched_keys) == 1:
        return [], matched_keys[0]
    if len(matched_keys) > 1:
        return [f"{pointer}: 同时匹配 {len(matched_keys)} 个 oneOf 分支"], set()
    sample = branch_errors[0][0] if branch_errors else "无匹配分支"
    return [f"{pointer}: 未匹配任何 oneOf 分支（示例错误: {sample}）"], set()


# 校验类型、常量、枚举、字符串与数值边界约束。
def check_primitives(schema: dict[str, Any], instance: Any, pointer: str) -> list[str]:
    errors: list[str] = []
    if "type" in schema and not matches_type(schema["type"], instance):
        return [f"{pointer}: 类型不匹配，期望 {schema['type']}，实际 {type(instance).__name__}"]
    if "const" in schema and not strict_equal(instance, schema["const"]):
        errors.append(f"{pointer}: 常量值不匹配，期望 {schema['const']!r}，实际 {instance!r}")
    if "enum" in schema and not any(strict_equal(instance, item) for item in schema["enum"]):
        errors.append(f"{pointer}: 值 {instance!r} 不在允许枚举 {schema['enum']!r} 中")
    if isinstance(instance, str):
        errors.extend(check_string(schema, instance, pointer))
    if is_json_number(instance):
        errors.extend(check_number(schema, instance, pointer))
    return errors


# 校验字符串长度与正则表达式约束。
def check_string(schema: dict[str, Any], value: str, pointer: str) -> list[str]:
    errors: list[str] = []
    if "minLength" in schema and len(value) < schema["minLength"]:
        errors.append(f"{pointer}: 字符串长度 {len(value)} 小于 minLength {schema['minLength']}")
    if "maxLength" in schema and len(value) > schema["maxLength"]:
        errors.append(f"{pointer}: 字符串长度 {len(value)} 超过 maxLength {schema['maxLength']}")
    if "pattern" in schema and re.search(schema["pattern"], value) is None:
        errors.append(f"{pointer}: 字符串 {value!r} 不匹配正则 {schema['pattern']!r}")
    return errors


# 校验数值的上下界约束。
def check_number(schema: dict[str, Any], value: int | float, pointer: str) -> list[str]:
    errors: list[str] = []
    if "minimum" in schema and value < schema["minimum"]:
        errors.append(f"{pointer}: 数值 {value} 小于 minimum {schema['minimum']}")
    if "maximum" in schema and value > schema["maximum"]:
        errors.append(f"{pointer}: 数值 {value} 大于 maximum {schema['maximum']}")
    if "exclusiveMinimum" in schema and value <= schema["exclusiveMinimum"]:
        errors.append(f"{pointer}: 数值 {value} 必须严格大于 {schema['exclusiveMinimum']}")
    if "exclusiveMaximum" in schema and value >= schema["exclusiveMaximum"]:
        errors.append(f"{pointer}: 数值 {value} 必须严格小于 {schema['exclusiveMaximum']}")
    return errors


# 校验数组长度、元素唯一性与元素 Schema 约束。
def check_array(registry: SchemaRegistry, schema: dict[str, Any], base_path: Path, value: list[Any], pointer: str) -> list[str]:
    errors: list[str] = []
    if "minItems" in schema and len(value) < schema["minItems"]:
        errors.append(f"{pointer}: 数组长度 {len(value)} 小于 minItems {schema['minItems']}")
    if "maxItems" in schema and len(value) > schema["maxItems"]:
        errors.append(f"{pointer}: 数组长度 {len(value)} 超过 maxItems {schema['maxItems']}")
    if schema.get("uniqueItems") and has_duplicate_items(value):
        errors.append(f"{pointer}: 数组包含重复元素，违反 uniqueItems")
    if "items" in schema and isinstance(schema["items"], dict):
        for idx, item in enumerate(value):
            sub_errors, _ = evaluate_schema(registry, schema["items"], base_path, item, f"{pointer}[{idx}]")
            errors.extend(sub_errors)
    return errors


# 校验对象必填字段、属性子 Schema 与未声明额外键约束。
def check_object(registry: SchemaRegistry, schema: dict[str, Any], base_path: Path, value: dict[str, Any], pointer: str, prior_evaluated: set[str]) -> tuple[list[str], set[str]]:
    errors: list[str] = []
    local_evaluated: set[str] = set()
    for req_key in schema.get("required", ()):
        if req_key not in value:
            errors.append(f"{pointer}: 缺少必填字段 '{req_key}'")
    props = schema.get("properties", {})
    for key, prop_schema in props.items():
        if key in value:
            local_evaluated.add(key)
            sub_errors, _ = evaluate_schema(registry, prop_schema, base_path, value[key], f"{pointer}.{key}")
            errors.extend(sub_errors)
    errors.extend(check_extra_object_keys(registry, schema, base_path, value, pointer, props, prior_evaluated, local_evaluated))
    return errors, local_evaluated


# 校验对象中的 additionalProperties 与 unevaluatedProperties 规则。
def check_extra_object_keys(registry: SchemaRegistry, schema: dict[str, Any], base_path: Path, value: dict[str, Any], pointer: str, props: dict[str, Any], prior_evaluated: set[str], local_evaluated: set[str]) -> list[str]:
    errors: list[str] = []
    add_props = schema.get("additionalProperties", True)
    for key in value:
        if key in props:
            continue
        if add_props is False:
            errors.append(f"{pointer}: 禁止未声明额外字段 '{key}'")
        elif isinstance(add_props, dict):
            local_evaluated.add(key)
            sub_errors, _ = evaluate_schema(registry, add_props, base_path, value[key], f"{pointer}.{key}")
            errors.extend(sub_errors)
        elif add_props is True and "additionalProperties" in schema:
            local_evaluated.add(key)
    if schema.get("unevaluatedProperties") is False:
        all_evaluated = prior_evaluated | local_evaluated
        for key in value:
            if key not in all_evaluated:
                errors.append(f"{pointer}: 存在未评估字段 '{key}'，违反 unevaluatedProperties")
    return errors


# 判断实例是否满足 JSON Schema 类型声明。
def matches_type(expected: str | list[str], instance: Any) -> bool:
    allowed = expected if isinstance(expected, list) else [expected]
    return any(matches_single_type(kind, instance) for kind in allowed)


# 判断实例是否符合单个 JSON Schema 基础类型。
def matches_single_type(kind: str, instance: Any) -> bool:
    checks = {
        "null": instance is None,
        "boolean": isinstance(instance, bool),
        "integer": isinstance(instance, int) and not isinstance(instance, bool),
        "number": is_json_number(instance),
        "string": isinstance(instance, str),
        "array": isinstance(instance, list),
        "object": isinstance(instance, dict),
    }
    return checks.get(kind, False)


# 判断值是否为排除布尔类型的 JSON 数值。
def is_json_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


# 按 JSON 语义比较两个值是否严格相等并区分布尔与整数。
def strict_equal(left: Any, right: Any) -> bool:
    return isinstance(left, bool) == isinstance(right, bool) and left == right


# 检测数组中是否存在按 JSON 语义重复的元素。
def has_duplicate_items(items: list[Any]) -> bool:
    seen = {json.dumps(item, sort_keys=True, ensure_ascii=False) for item in items}
    return len(seen) != len(items)
