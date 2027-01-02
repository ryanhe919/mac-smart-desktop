// 提供 Bridge 入站契约校验共用的基础类型守卫与对象键集合校验原语。
import { BRIDGE_CONSTANTS } from "./constants";

/** 校验任意值是否为非数组普通对象。 */
export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** 校验任意值是否为非空字符串。 */
export function isNonEmptyString(value: unknown): value is string {
  return typeof value === "string" && value.length > 0;
}

/** 校验任意值是否为不超过指定长度上限的非空字符串。 */
export function isBoundedString(value: unknown, maxLength: number): value is string {
  return typeof value === "string" && value.length > 0 && value.length <= maxLength;
}

/** 校验任意值是否为有限数字。 */
export function isFiniteNumber(value: unknown): value is number {
  return typeof value === "number" && Number.isFinite(value);
}

/** 校验任意值是否为指定闭区间内的有限数字。 */
export function isNumberInRange(value: unknown, min: number, max: number): value is number {
  return isFiniteNumber(value) && value >= min && value <= max;
}

/** 校验任意值是否为非负整数。 */
export function isNonNegativeInt(value: unknown): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= 0;
}

/** 校验任意值是否为指定闭区间内的整数。 */
export function isBoundedInt(value: unknown, min: number, max: number): value is number {
  return typeof value === "number" && Number.isInteger(value) && value >= min && value <= max;
}

/** 校验任意值是否属于给定字符串字面量枚举白名单。 */
export function isOneOf<T extends string>(value: unknown, allowed: readonly T[]): value is T {
  return typeof value === "string" && allowed.some((item) => item === value);
}

/** 校验任意值是否为合法的 6 位十六进制 sRGB 颜色字符串。 */
export function isHexColor(value: unknown): value is string {
  return typeof value === "string" && BRIDGE_CONSTANTS.HEX_COLOR_PATTERN.test(value);
}

/** 校验对象的所有自有键均位于允许白名单内且无多余未知属性。 */
export function hasOnlyAllowedKeys(
  record: Record<string, unknown>,
  allowedKeys: readonly string[],
): boolean {
  return Object.keys(record).every((key) => allowedKeys.includes(key));
}

/** 校验普通对象的自有属性键集合与白名单完全一致且不含缺省或多余字段。 */
export function hasExactKeys(
  record: Record<string, unknown>,
  allowedKeys: readonly string[],
): boolean {
  const keys = Object.keys(record);
  if (keys.length !== allowedKeys.length) {
    return false;
  }
  return allowedKeys.every((key) => Object.prototype.hasOwnProperty.call(record, key));
}
