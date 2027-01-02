// 在沙箱唯一信任边界执行双向 Rust 插件命令能力白名单校验与 M1 指针坐标协同分发。
import { canvasLogger } from "@bridge/logger";
import { BridgeRpcError } from "@bridge/nativeBridge";
import type { PluginInvokeCommandParams } from "@bridge/types";
import { isPluginCommandName, isRecord } from "@bridge/validators";
import { SANDBOX_CONSTANTS, SANDBOX_MESSAGE_TYPES } from "./constants";
import { type SandboxBoundaryContext, postToSandboxWindow } from "./sandboxBoundaryHandlers";

/** 向沙箱子窗口回传双向插件命令结构化错误结果封包。 */
function replyPluginCommandError(
  frameWindow: Window,
  channelToken: string,
  callId: string,
  code: string,
  message: string,
): void {
  postToSandboxWindow(frameWindow, channelToken, {
    type: SANDBOX_MESSAGE_TYPES.PLUGIN_RESULT,
    callId,
    ok: false,
    error: { code, message },
  });
}

/** 校验目标沙箱子窗口是否仍为当前已挂载的活跃 iframe 窗口。 */
function isCurrentSandboxWindow(ctx: SandboxBoundaryContext, frameWindow: Window): boolean {
  return ctx.iframeRef?.current?.contentWindow === frameWindow;
}

/** 将插件命令异步异常归一化为结构化错误码与错误消息。 */
function formatPluginCommandError(error: unknown): { code: string; message: string } {
  const code =
    error instanceof BridgeRpcError
      ? error.code
      : SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_FAILED;
  const message = error instanceof Error ? error.message : String(error);
  return { code, message };
}

/** 将请求中的超时毫秒参数裁剪至协议允许的安全闭区间。 */
function clampPluginInvokeTimeout(rawTimeout: unknown): number | undefined {
  if (typeof rawTimeout !== "number" || !Number.isFinite(rawTimeout)) {
    return undefined;
  }
  return Math.min(
    SANDBOX_CONSTANTS.PLUGIN_INVOKE_MAX_TIMEOUT_MS,
    Math.max(SANDBOX_CONSTANTS.PLUGIN_INVOKE_MIN_TIMEOUT_MS, Math.round(rawTimeout)),
  );
}

/** 调用宿主注册的双向插件命令执行回调并将结果或领域错误回传至沙箱子窗口。 */
function executeAllowedPluginInvoke(
  frameWindow: Window,
  channelToken: string,
  callId: string,
  command: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (ctx.onInvokePluginCommand === undefined) {
    replyPluginCommandError(
      frameWindow,
      channelToken,
      callId,
      SANDBOX_CONSTANTS.ERROR_CODE_PLUGIN_COMMAND_FAILED,
      SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_UNAVAILABLE,
    );
    return;
  }
  const timeoutMs = clampPluginInvokeTimeout(data.timeoutMs);
  const invokeParams: PluginInvokeCommandParams = {
    widgetId: ctx.widget.id,
    command,
    ...(isRecord(data.params) ? { params: data.params } : {}),
    ...(timeoutMs === undefined ? {} : { timeoutMs }),
  };
  void ctx
    .onInvokePluginCommand(invokeParams)
    .then((result) => {
      if (!isCurrentSandboxWindow(ctx, frameWindow)) {
        return;
      }
      postToSandboxWindow(frameWindow, channelToken, {
        type: SANDBOX_MESSAGE_TYPES.PLUGIN_RESULT,
        callId,
        ok: true,
        data: result.data,
        durationMs: result.durationMs,
      });
    })
    .catch((error: unknown) => {
      if (!isCurrentSandboxWindow(ctx, frameWindow)) {
        return;
      }
      const formatted = formatPluginCommandError(error);
      replyPluginCommandError(frameWindow, channelToken, callId, formatted.code, formatted.message);
    });
}

/** 在唯一信任边界校验并执行来自沙箱的受控双向 Rust 插件命令请求。 */
export function handleSandboxPluginInvoke(
  frameWindow: Window,
  channelToken: string,
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (typeof data.callId !== "string" || data.callId.length === 0) {
    return;
  }
  const callId = data.callId;
  if (!isPluginCommandName(data.command)) {
    replyPluginCommandError(
      frameWindow,
      channelToken,
      callId,
      SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
      SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_INVALID,
    );
    return;
  }
  const allowedCommands = ctx.widget.capabilities.pluginCommands ?? [];
  if (!allowedCommands.includes(data.command)) {
    canvasLogger.warn(
      SANDBOX_CONSTANTS.LOG_SCOPE,
      SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_DENIED,
      { widgetId: ctx.widget.id, command: data.command },
    );
    replyPluginCommandError(
      frameWindow,
      channelToken,
      callId,
      SANDBOX_CONSTANTS.ERROR_CODE_CAPABILITY_DENIED,
      SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_DENIED,
    );
    return;
  }
  if (data.params !== undefined && !isRecord(data.params)) {
    replyPluginCommandError(
      frameWindow,
      channelToken,
      callId,
      SANDBOX_CONSTANTS.ERROR_CODE_INVALID_PARAMS,
      SANDBOX_CONSTANTS.ERROR_MSG_PLUGIN_COMMAND_INVALID,
    );
    return;
  }
  executeAllowedPluginInvoke(frameWindow, channelToken, callId, data.command, data, ctx);
}

/** 校验并转发沙箱以 30fps 节流上报的 M1/M2 相对指针坐标事件，阻断态仍放行离焦清零。 */
export function handleSandboxPointer(
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (ctx.onSandboxPointer === undefined) {
    return;
  }
  if (data.active === false) {
    ctx.onSandboxPointer({ active: false });
    return;
  }
  if (ctx.isPointerRelayBlocked) {
    return;
  }
  if (
    data.active === true &&
    typeof data.rx === "number" &&
    Number.isFinite(data.rx) &&
    typeof data.ry === "number" &&
    Number.isFinite(data.ry) &&
    typeof data.ratioX === "number" &&
    Number.isFinite(data.ratioX) &&
    typeof data.ratioY === "number" &&
    Number.isFinite(data.ratioY)
  ) {
    ctx.onSandboxPointer({
      active: true,
      rx: data.rx,
      ry: data.ry,
      ratioX: data.ratioX,
      ratioY: data.ratioY,
    });
  }
}

/** 将键盘焦点从跨源沙箱 iframe 立即回收至宿主窗口。 */
function reclaimHostFocusFromSandbox(iframe: HTMLIFrameElement | null | undefined): void {
  iframe?.blur();
  window.focus();
}

/** 校验并转发沙箱拦截右键菜单后上报的 iframe 局部指针坐标事件。 */
export function handleSandboxContextMenu(
  data: Record<string, unknown>,
  ctx: SandboxBoundaryContext,
): void {
  if (ctx.onSandboxContextMenu === undefined) {
    return;
  }
  if (
    typeof data.clientX === "number" &&
    Number.isFinite(data.clientX) &&
    typeof data.clientY === "number" &&
    Number.isFinite(data.clientY)
  ) {
    reclaimHostFocusFromSandbox(ctx.iframeRef?.current);
    ctx.onSandboxContextMenu({ clientX: data.clientX, clientY: data.clientY });
  }
}

/** 响应沙箱聚焦态透传的 Escape 按键请求，回收焦点并在宿主窗口派发标准可取消 Escape 事件。 */
export function handleSandboxEscape(ctx: SandboxBoundaryContext): void {
  reclaimHostFocusFromSandbox(ctx.iframeRef?.current);
  window.dispatchEvent(
    new KeyboardEvent(SANDBOX_CONSTANTS.KEYDOWN_EVENT_TYPE, {
      key: SANDBOX_CONSTANTS.ESCAPE_KEY,
      bubbles: true,
      cancelable: true,
    }),
  );
}
