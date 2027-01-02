// 提供画布状态管理层共用的 Rust 工具链错误文案归一化、异常解析与待处理任务包装工具。
import { BridgeRpcError, type PlannerStatusPayload, canvasLogger } from "@bridge/index";
import type { Dispatch, SetStateAction } from "react";
import { STORE_CONSTANTS } from "./constants";

/** 包装单实体异步突变任务加载态与错误提示所需的配置参数。 */
export interface RunPendingTaskOptions {
  id: string;
  idLogKey: string;
  logScope: string;
  fallbackError: string;
  setPendingIds: Dispatch<SetStateAction<ReadonlySet<string>>>;
  setErrorMessage: Dispatch<SetStateAction<string | null>>;
}

/** 归一化本机缺失 Rust 工具链时的错误提示，未携带 rustup 命令时自动补全完整安装指引。 */
export function formatToolchainMissingMessage(rawMessage?: string | null): string {
  const text = rawMessage ?? "";
  return text.toLowerCase().includes(STORE_CONSTANTS.RUSTUP_KEYWORD)
    ? text
    : STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_GUIDE;
}

/** 将规划器错误态载荷格式化为用户可读提示文案，缺失 Rust 工具链时自动补全安装指引。 */
export function resolvePlannerStatusError(
  plannerStatus: PlannerStatusPayload,
  fallback: string,
): string | null {
  if (plannerStatus.state !== "error") {
    return null;
  }
  if (plannerStatus.errorCode === STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE) {
    return formatToolchainMissingMessage(plannerStatus.message);
  }
  return plannerStatus.message ?? fallback;
}

/** 提取未知异常对象的用户可读提示文案，并为缺失 Rust 工具链错误补全 rustup 安装指引。 */
export function resolveErrorMessage(error: unknown, fallback: string): string {
  if (
    error instanceof BridgeRpcError &&
    error.code === STORE_CONSTANTS.RUST_TOOLCHAIN_MISSING_CODE
  ) {
    return formatToolchainMissingMessage(error.message);
  }
  return error instanceof Error && error.message.length > 0 ? error.message : fallback;
}

/** 包装单个小组件或插件异步突变任务的加载中标记、错误清除与结构化异常日志上报。 */
export async function runPendingTask(
  options: RunPendingTaskOptions,
  task: () => Promise<void>,
): Promise<void> {
  const { id, idLogKey, logScope, fallbackError, setPendingIds, setErrorMessage } = options;
  setPendingIds((prev) => new Set([...prev, id]));
  try {
    await task();
    setErrorMessage(null);
  } catch (error: unknown) {
    const message = resolveErrorMessage(error, fallbackError);
    canvasLogger.error(logScope, message, { [idLogKey]: id });
    setErrorMessage(message);
  } finally {
    setPendingIds((prev) => {
      const next = new Set(prev);
      next.delete(id);
      return next;
    });
  }
}
