// 提供不依赖裸 console 输出的画布生产安全结构化日志器。
import { BRIDGE_CONSTANTS } from "./constants";
import type { TimestampMs } from "./types";

/** 结构化日志级别联合类型。 */
export type CanvasLogLevel = "debug" | "info" | "warn" | "error";

/** 日志附加元信息允许的脱敏基础字段值类型。 */
export type CanvasLogDetail = Record<string, string | number | boolean>;

/** 单条画布结构化日志记录。 */
export interface CanvasLogEntry {
  level: CanvasLogLevel;
  scope: string;
  message: string;
  ts: TimestampMs;
  detail?: CanvasLogDetail;
}

/** 外部诊断或测试监听日志输出的回调函数类型。 */
export type CanvasLogSink = (entry: CanvasLogEntry) => void;

/** 管理有界环形日志缓冲并支持按需订阅输出的画布日志器。 */
export interface CanvasLogger {
  debug(scope: string, message: string, detail?: CanvasLogDetail): void;
  info(scope: string, message: string, detail?: CanvasLogDetail): void;
  warn(scope: string, message: string, detail?: CanvasLogDetail): void;
  error(scope: string, message: string, detail?: CanvasLogDetail): void;
  getEntries(): readonly CanvasLogEntry[];
  clear(): void;
  setSink(sink: CanvasLogSink | null): void;
}

/** 创建带环形容量上限与事件派发能力的生产安全日志器实例。 */
export function createCanvasLogger(): CanvasLogger {
  const entries: CanvasLogEntry[] = [];
  let activeSink: CanvasLogSink | null = null;

  const record = (
    level: CanvasLogLevel,
    scope: string,
    message: string,
    detail?: CanvasLogDetail,
  ): void => {
    const entry: CanvasLogEntry =
      detail === undefined
        ? { level, scope, message, ts: Date.now() }
        : { level, scope, message, ts: Date.now(), detail };
    entries.push(entry);
    if (entries.length > BRIDGE_CONSTANTS.LOGGER_MAX_ENTRIES) {
      entries.shift();
    }
    if (activeSink !== null) {
      activeSink(entry);
    }
    dispatchBrowserLogEvent(entry);
  };

  return {
    debug: (scope, message, detail) => record("debug", scope, message, detail),
    info: (scope, message, detail) => record("info", scope, message, detail),
    warn: (scope, message, detail) => record("warn", scope, message, detail),
    error: (scope, message, detail) => record("error", scope, message, detail),
    getEntries: () => [...entries],
    clear: () => {
      entries.length = 0;
    },
    setSink: (sink) => {
      activeSink = sink;
    },
  };
}

/** 在浏览器宿主环境下将日志记录派发为可观测自定义事件。 */
function dispatchBrowserLogEvent(entry: CanvasLogEntry): void {
  if (typeof window === "undefined" || typeof window.dispatchEvent !== "function") {
    return;
  }
  if (typeof CustomEvent !== "function") {
    return;
  }
  window.dispatchEvent(
    new CustomEvent<CanvasLogEntry>(BRIDGE_CONSTANTS.LOGGER_EVENT_NAME, { detail: entry }),
  );
}

/** 全画布共享的默认生产安全日志器单例。 */
export const canvasLogger: CanvasLogger = createCanvasLogger();
