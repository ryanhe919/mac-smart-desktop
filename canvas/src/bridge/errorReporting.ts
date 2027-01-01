// 安装画布全局未捕获异常监听并将警告与错误结构化日志桥接上报至原生日志文件。
import { BRIDGE_CONSTANTS, BRIDGE_METHODS } from "./constants";
import { type CanvasLogDetail, type CanvasLogEntry, canvasLogger } from "./logger";
import type { BridgeClient, CanvasReportLogParams, CanvasReportLogResult } from "./types";

/** 支持上报画布诊断日志的最小桥接客户端能力切片。 */
export type CanvasLogReporter =
  | { reportLog(params: CanvasReportLogParams): Promise<CanvasReportLogResult> }
  | Pick<BridgeClient, "request" | "reportLog">;

/** 将字符串规整为非空且不超过协议上限的截断文本。 */
function normalizeBoundedText(value: string, maxLength: number, fallback: string): string {
  const trimmed = value.trim();
  return (trimmed.length > 0 ? trimmed : fallback).slice(0, maxLength);
}

/** 将结构化日志附加字段序列化并截断至协议允许上限。 */
function serializeLogDetail(detail?: CanvasLogDetail): string | undefined {
  if (detail === undefined) {
    return undefined;
  }
  try {
    const raw = JSON.stringify(detail);
    return raw.length > 0 ? raw.slice(0, BRIDGE_CONSTANTS.CANVAS_LOG_MAX_DETAIL_LENGTH) : undefined;
  } catch {
    return undefined;
  }
}

/** 将单条前端日志记录规整为满足跨端契约上限的上报参数。 */
function buildReportLogParams(entry: CanvasLogEntry): CanvasReportLogParams {
  const scope = normalizeBoundedText(
    entry.scope,
    BRIDGE_CONSTANTS.CANVAS_LOG_MAX_SCOPE_LENGTH,
    BRIDGE_CONSTANTS.FALLBACK_LOG_SCOPE,
  );
  const message = normalizeBoundedText(
    entry.message,
    BRIDGE_CONSTANTS.CANVAS_LOG_MAX_MESSAGE_LENGTH,
    BRIDGE_CONSTANTS.FALLBACK_LOG_MESSAGE,
  );
  const detail = serializeLogDetail(entry.detail);
  return detail === undefined
    ? { level: entry.level, scope, message }
    : { level: entry.level, scope, message, detail };
}

/** 通过桥接快捷方法或通用 RPC 通道投递单条画布诊断日志。 */
function dispatchReportLog(
  bridge: CanvasLogReporter,
  params: CanvasReportLogParams,
): Promise<CanvasReportLogResult> {
  if (typeof bridge.reportLog === "function") {
    return bridge.reportLog(params);
  }
  return "request" in bridge && typeof bridge.request === "function"
    ? bridge.request(BRIDGE_METHODS.CANVAS_REPORT_LOG, params)
    : Promise.resolve({ recorded: false });
}

/** 从浏览器同步脚本错误事件中提取可读文案与定位详情。 */
function extractWindowErrorRecord(event: ErrorEvent): {
  message: string;
  detail?: CanvasLogDetail;
} {
  const err = event.error instanceof Error ? event.error : null;
  const rawMsg = typeof event.message === "string" ? event.message.trim() : "";
  const message = rawMsg || err?.message || BRIDGE_CONSTANTS.FALLBACK_LOG_MESSAGE;
  const detail: CanvasLogDetail = {
    ...(event.filename ? { filename: event.filename } : {}),
    ...(event.lineno > 0 ? { lineno: event.lineno } : {}),
    ...(event.colno > 0 ? { colno: event.colno } : {}),
    ...(err?.stack ? { stack: err.stack } : {}),
  };
  return Object.keys(detail).length > 0 ? { message, detail } : { message };
}

/** 从未处理的 Promise 拒绝原因中提取可读异常文案与可选堆栈。 */
function extractRejectionRecord(reason: unknown): { message: string; detail?: CanvasLogDetail } {
  const fallback = BRIDGE_CONSTANTS.FALLBACK_LOG_MESSAGE;
  if (reason instanceof Error) {
    const detail: CanvasLogDetail = reason.stack
      ? { name: reason.name, stack: reason.stack }
      : { name: reason.name };
    return { message: reason.message || reason.name || fallback, detail };
  }
  if (typeof reason === "string") {
    return { message: reason || fallback };
  }
  try {
    return { message: JSON.stringify(reason) || String(reason) || fallback };
  } catch {
    return { message: String(reason) || fallback };
  }
}

/** 注册日志转发接收器与全局异常监听并返回用于卸载时清理的注销函数。 */
export function installCanvasErrorReporting(bridge: CanvasLogReporter): () => void {
  let isForwarding = false;
  canvasLogger.setSink((entry) => {
    if (isForwarding || (entry.level !== "warn" && entry.level !== "error")) {
      return;
    }
    if (entry.detail?.method === BRIDGE_METHODS.CANVAS_REPORT_LOG) {
      return;
    }
    isForwarding = true;
    try {
      void Promise.resolve(dispatchReportLog(bridge, buildReportLogParams(entry))).catch(
        () => undefined,
      );
    } catch {
      return;
    } finally {
      isForwarding = false;
    }
  });
  const onError = (event: ErrorEvent): void => {
    const { message, detail } = extractWindowErrorRecord(event);
    canvasLogger.error(BRIDGE_CONSTANTS.LOGGER_SCOPE_WINDOW, message, detail);
  };
  const onRejection = (event: PromiseRejectionEvent): void => {
    const { message, detail } = extractRejectionRecord(event.reason);
    canvasLogger.error(BRIDGE_CONSTANTS.LOGGER_SCOPE_WINDOW, message, detail);
  };
  const hasWindow = typeof window !== "undefined" && typeof window.addEventListener === "function";
  if (hasWindow) {
    window.addEventListener(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, onError);
    window.addEventListener(BRIDGE_CONSTANTS.WINDOW_UNHANDLED_REJECTION_EVENT, onRejection);
  }
  return () => {
    if (hasWindow) {
      window.removeEventListener(BRIDGE_CONSTANTS.WINDOW_ERROR_EVENT, onError);
      window.removeEventListener(BRIDGE_CONSTANTS.WINDOW_UNHANDLED_REJECTION_EVENT, onRejection);
    }
    canvasLogger.setSink(null);
  };
}
