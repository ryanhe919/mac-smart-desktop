// 提供 Bridge 契约校验失败路径复用的字段路径拼接、类型边界断言与摘要截断诊断原语。
import { BRIDGE_CONSTANTS, DIAGNOSTIC_LABELS } from "./constants";
import { isRecord } from "./validatorPrimitives";

/** 描述可短路执行的单条契约诊断检查函数签名。 */
export type DiagnosticCheck = () => string | null;

/** 描述字符串数组诊断检查的边界与格式选项。 */
export interface StringArrayCheckOptions {
  requireNonEmpty: boolean;
  requireUnique?: boolean;
  maxItems?: number;
  maxItemLength?: number;
  pattern?: RegExp;
  patternLabel?: string;
}

/** 按顺序短路执行检查列表并返回首个不合契约的诊断文本。 */
export function runChecks(checks: readonly DiagnosticCheck[]): string | null {
  for (const check of checks) {
    const issue = check();
    if (issue !== null) {
      return issue;
    }
  }
  return null;
}

/** 将前缀路径与子字段名拼接为点分字段路径。 */
export function formatFieldPath(prefix: string, field: string): string {
  return prefix.length === 0 ? field : `${prefix}.${field}`;
}

/** 构造带可选元素 id 标注的数组元素诊断路径。 */
export function formatIndexedPath(prefix: string, index: number, item: unknown): string {
  const base = `${prefix}[${index}]`;
  if (isRecord(item) && typeof item.id === "string" && item.id.length > 0) {
    return `${base}(${item.id})`;
  }
  return base;
}

/** 将字段路径与失败原因组合为统一可读诊断文案。 */
export function formatIssue(path: string, detail: string): string {
  return path.length === 0 ? detail : `${path}: ${detail}`;
}

/** 返回任意运行时值的简洁类型标签用于错误描述。 */
export function describeValueType(value: unknown): string {
  if (value === null) {
    return "null";
  }
  if (Array.isArray(value)) {
    return "array";
  }
  return typeof value;
}

/** 按最大诊断长度上限截断过长的契约诊断原因文本。 */
export function truncateDiagnostic(reason: string): string {
  if (reason.length <= BRIDGE_CONSTANTS.MAX_DIAGNOSTIC_REASON_LENGTH) {
    return reason;
  }
  const keepLength =
    BRIDGE_CONSTANTS.MAX_DIAGNOSTIC_REASON_LENGTH - BRIDGE_CONSTANTS.DIAGNOSTIC_ELLIPSIS.length;
  return `${reason.slice(0, keepLength)}${BRIDGE_CONSTANTS.DIAGNOSTIC_ELLIPSIS}`;
}

/** 将键名列表按诊断数量上限格式化为紧凑展示片段。 */
function formatKeyPreview(keys: readonly string[]): string {
  const maxShown = BRIDGE_CONSTANTS.MAX_DIAGNOSTIC_UNEXPECTED_KEYS;
  if (keys.length <= maxShown) {
    return keys.join(", ");
  }
  return `${keys.slice(0, maxShown).join(", ")}, ${BRIDGE_CONSTANTS.DIAGNOSTIC_ELLIPSIS}`;
}

/** 检查值是否为非数组普通对象并在失败时返回诊断文案。 */
export function checkRecord(value: unknown, path: string): string | null {
  if (isRecord(value)) {
    return null;
  }
  return formatIssue(path, `${DIAGNOSTIC_LABELS.EXPECTED_OBJECT}, got ${describeValueType(value)}`);
}

/** 检查普通对象是否包含允许白名单之外的多余未知字段。 */
export function checkUnexpectedKeys(
  record: Record<string, unknown>,
  allowedKeys: readonly string[],
  path: string,
): string | null {
  const unexpected = Object.keys(record).filter((key) => !allowedKeys.includes(key));
  if (unexpected.length === 0) {
    return null;
  }
  return formatIssue(
    path,
    `${DIAGNOSTIC_LABELS.UNEXPECTED_KEYS}: [${formatKeyPreview(unexpected)}]`,
  );
}

/** 检查普通对象键集合是否与严格白名单完全一致且无缺失或多余键。 */
export function checkExactKeys(
  record: Record<string, unknown>,
  allowedKeys: readonly string[],
  path: string,
): string | null {
  const unexpectedIssue = checkUnexpectedKeys(record, allowedKeys, path);
  if (unexpectedIssue !== null) {
    return unexpectedIssue;
  }
  const missing = allowedKeys.filter((key) => !Object.prototype.hasOwnProperty.call(record, key));
  if (missing.length === 0) {
    return null;
  }
  return formatIssue(path, `${DIAGNOSTIC_LABELS.MISSING_KEYS}: [${formatKeyPreview(missing)}]`);
}

/** 检查值是否为满足长度上限的字符串并在失败时输出具体长度超限明细。 */
export function checkBoundedString(
  value: unknown,
  maxLength: number,
  path: string,
  allowEmpty = false,
): string | null {
  if (typeof value !== "string") {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(value)}`,
    );
  }
  if (!allowEmpty && value.length === 0) {
    return formatIssue(path, DIAGNOSTIC_LABELS.EMPTY_STRING);
  }
  if (value.length > maxLength) {
    return formatIssue(path, `length ${value.length} > max ${maxLength}`);
  }
  return null;
}

/** 检查可空字符串字段是否为 null 或满足长度边界约束。 */
export function checkNullableBoundedString(
  value: unknown,
  maxLength: number,
  path: string,
  allowEmpty = false,
): string | null {
  if (value === null) {
    return null;
  }
  return checkBoundedString(value, maxLength, path, allowEmpty);
}

/** 检查可选字符串字段是否缺省、可空或满足长度边界约束。 */
export function checkOptionalBoundedString(
  value: unknown,
  maxLength: number,
  path: string,
  allowNull = false,
  allowEmpty = false,
): string | null {
  if (value === undefined || (allowNull && value === null)) {
    return null;
  }
  return checkBoundedString(value, maxLength, path, allowEmpty);
}

/** 检查值是否为无上限约束的非空字符串。 */
export function checkNonEmptyString(value: unknown, path: string): string | null {
  if (typeof value !== "string") {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(value)}`,
    );
  }
  if (value.length === 0) {
    return formatIssue(path, DIAGNOSTIC_LABELS.EMPTY_STRING);
  }
  return null;
}

/** 检查值是否为布尔类型。 */
export function checkBoolean(value: unknown, path: string): string | null {
  if (typeof value === "boolean") {
    return null;
  }
  return formatIssue(
    path,
    `${DIAGNOSTIC_LABELS.EXPECTED_BOOLEAN}, got ${describeValueType(value)}`,
  );
}

/** 检查值是否为有限数字。 */
export function checkFiniteNumber(value: unknown, path: string): string | null {
  if (typeof value === "number" && Number.isFinite(value)) {
    return null;
  }
  return formatIssue(
    path,
    `${DIAGNOSTIC_LABELS.EXPECTED_FINITE_NUMBER}, got ${describeValueType(value)}`,
  );
}

/** 检查值是否为处于闭区间内的有限数字。 */
export function checkNumberInRange(
  value: unknown,
  min: number,
  max: number,
  path: string,
): string | null {
  if (typeof value !== "number" || !Number.isFinite(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_FINITE_NUMBER}, got ${describeValueType(value)}`,
    );
  }
  if (value < min || value > max) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.OUT_OF_RANGE} (${value}, expected ${min}..${max})`,
    );
  }
  return null;
}

/** 检查值是否为非负整数。 */
export function checkNonNegativeInt(value: unknown, path: string): string | null {
  if (typeof value !== "number" || !Number.isInteger(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_INTEGER}, got ${describeValueType(value)}`,
    );
  }
  if (value < 0) {
    return formatIssue(path, `${DIAGNOSTIC_LABELS.OUT_OF_RANGE} (${value}, expected >= 0)`);
  }
  return null;
}

/** 检查值是否为不小于指定下限的整数。 */
export function checkMinInt(value: unknown, min: number, path: string): string | null {
  if (typeof value !== "number" || !Number.isInteger(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_INTEGER}, got ${describeValueType(value)}`,
    );
  }
  if (value < min) {
    return formatIssue(path, `${DIAGNOSTIC_LABELS.OUT_OF_RANGE} (${value}, expected >= ${min})`);
  }
  return null;
}

/** 检查值是否为处于指定闭区间内的整数。 */
export function checkBoundedInt(
  value: unknown,
  min: number,
  max: number,
  path: string,
): string | null {
  if (typeof value !== "number" || !Number.isInteger(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_INTEGER}, got ${describeValueType(value)}`,
    );
  }
  if (value < min || value > max) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.OUT_OF_RANGE} (${value}, expected ${min}..${max})`,
    );
  }
  return null;
}

/** 检查值是否属于字符串枚举白名单集合。 */
export function checkEnum(value: unknown, allowed: readonly string[], path: string): string | null {
  if (typeof value !== "string") {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(value)}`,
    );
  }
  if (!allowed.some((item) => item === value)) {
    return formatIssue(path, `${DIAGNOSTIC_LABELS.INVALID_VALUE} "${value}"`);
  }
  return null;
}

/** 检查字符串值是否符合指定正则表达式格式要求。 */
export function checkPattern(
  value: unknown,
  pattern: RegExp,
  label: string,
  path: string,
): string | null {
  if (typeof value !== "string") {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(value)}`,
    );
  }
  if (!pattern.test(value)) {
    return formatIssue(path, `invalid ${label}`);
  }
  return null;
}

/** 检查数组长度上限并逐项定位首个不合法元素。 */
export function checkArrayItems(
  value: unknown,
  path: string,
  maxItems: number | null,
  checkItem: (item: unknown, itemPath: string) => string | null,
  useIdLabel = false,
): string | null {
  if (!Array.isArray(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_ARRAY}, got ${describeValueType(value)}`,
    );
  }
  if (maxItems !== null && value.length > maxItems) {
    return formatIssue(path, `length ${value.length} > max ${maxItems}`);
  }
  for (let index = 0; index < value.length; index += 1) {
    const item = value[index];
    const itemPath = useIdLabel ? formatIndexedPath(path, index, item) : `${path}[${index}]`;
    const issue = checkItem(item, itemPath);
    if (issue !== null) {
      return issue;
    }
  }
  return null;
}

/** 检查字符串数组中的单个元素是否满足长度、正则与唯一性要求。 */
function checkStringArrayItem(
  item: unknown,
  itemPath: string,
  options: StringArrayCheckOptions,
  seen: Set<string> | null,
): string | null {
  if (typeof item !== "string") {
    return formatIssue(
      itemPath,
      `${DIAGNOSTIC_LABELS.EXPECTED_STRING}, got ${describeValueType(item)}`,
    );
  }
  if (item.length === 0) {
    return formatIssue(itemPath, DIAGNOSTIC_LABELS.EMPTY_STRING);
  }
  if (options.maxItemLength !== undefined && item.length > options.maxItemLength) {
    return formatIssue(itemPath, `length ${item.length} > max ${options.maxItemLength}`);
  }
  if (options.pattern !== undefined && !options.pattern.test(item)) {
    return formatIssue(
      itemPath,
      `invalid ${options.patternLabel ?? DIAGNOSTIC_LABELS.INVALID_VALUE}`,
    );
  }
  if (seen?.has(item)) {
    return formatIssue(itemPath, DIAGNOSTIC_LABELS.DUPLICATE_VALUE);
  }
  seen?.add(item);
  return null;
}

/** 检查字符串数组的非空、长度上限、正则格式与元素唯一性约束。 */
export function checkStringArray(
  value: unknown,
  path: string,
  options: StringArrayCheckOptions,
): string | null {
  if (!Array.isArray(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_ARRAY}, got ${describeValueType(value)}`,
    );
  }
  if (options.requireNonEmpty && value.length === 0) {
    return formatIssue(path, DIAGNOSTIC_LABELS.EMPTY_ARRAY);
  }
  if (options.maxItems !== undefined && value.length > options.maxItems) {
    return formatIssue(path, `length ${value.length} > max ${options.maxItems}`);
  }
  const seen = options.requireUnique === true ? new Set<string>() : null;
  for (let index = 0; index < value.length; index += 1) {
    const issue = checkStringArrayItem(value[index], `${path}[${index}]`, options, seen);
    if (issue !== null) {
      return issue;
    }
  }
  return null;
}

/** 检查字符串数组的元素全部属于枚举白名单且无重复项。 */
export function checkUniqueEnumArray(
  value: unknown,
  allowed: readonly string[],
  path: string,
): string | null {
  if (!Array.isArray(value)) {
    return formatIssue(
      path,
      `${DIAGNOSTIC_LABELS.EXPECTED_ARRAY}, got ${describeValueType(value)}`,
    );
  }
  const seen = new Set<string>();
  for (let index = 0; index < value.length; index += 1) {
    const item = value[index];
    const itemPath = `${path}[${index}]`;
    const enumIssue = checkEnum(item, allowed, itemPath);
    if (enumIssue !== null) {
      return enumIssue;
    }
    const strItem = String(item);
    if (seen.has(strItem)) {
      return formatIssue(itemPath, DIAGNOSTIC_LABELS.DUPLICATE_VALUE);
    }
    seen.add(strItem);
  }
  return null;
}
