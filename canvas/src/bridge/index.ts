// 根据原生 WebKit 通道可用性自动返回 Native 或 Mock 客户端的唯一桥接入口。
import { createMockBridge } from "./mockBridge";
import { createNativeBridge, hasNativeWebKitBridge } from "./nativeBridge";
import type { BridgeClient } from "./types";

let sharedBridgeClient: BridgeClient | null = null;

/** 检测运行环境并创建对应的 Native 或 Mock Bridge 客户端实例。 */
export function createBridgeClient(): BridgeClient {
  return hasNativeWebKitBridge() ? createNativeBridge() : createMockBridge();
}

/** 获取全画布复用的唯一 Bridge 客户端单例。 */
export function getBridgeClient(): BridgeClient {
  if (sharedBridgeClient === null) {
    sharedBridgeClient = createBridgeClient();
  }
  return sharedBridgeClient;
}

/** 销毁并重置全局缓存的 Bridge 客户端单例。 */
export function resetBridgeClient(): void {
  if (sharedBridgeClient !== null) {
    sharedBridgeClient.dispose();
    sharedBridgeClient = null;
  }
}

export {
  BRIDGE_CONSTANTS,
  BRIDGE_ERROR_CODES,
  BRIDGE_ERROR_MESSAGES,
  BRIDGE_EVENT_TOPICS,
  BRIDGE_METHODS,
  CANVAS_COMMANDS,
  CANVAS_COMMAND_NAMES,
} from "./constants";
export {
  type CanvasLogReporter,
  installCanvasErrorReporting,
} from "./errorReporting";
export { canvasLogger, createCanvasLogger } from "./logger";
export { createMockBridge } from "./mockBridge";
export {
  BridgeRpcError,
  createNativeBridge,
  hasNativeWebKitBridge,
} from "./nativeBridge";
export type * from "./types";
export {
  type EnvelopeFailureDiagnosis,
  diagnoseBridgeEnvelopeFailure,
  diagnoseMethodResultFailure,
} from "./validationDiagnostics";
export {
  isActionType,
  isAssistantExecutionStep,
  isAssistantLockedConfirmation,
  isAssistantProgressPayload,
  isAssistantProgressPhase,
  isAssistantResetSessionResult,
  isAssistantSuggestedAction,
  isAssistantToolCallSummary,
  isAssistantToolName,
  isBridgeResponse,
  isCanvasCommandName,
  isCanvasCommandPayload,
  isHexColor,
  isHitRegion,
  isPluginCommandName,
  isPluginCommandSpec,
  isPluginFieldSpec,
  isPluginId,
  isPluginPermissions,
  isPluginSignalData,
  isPluginSignalTopic,
  isPluginSignalsMap,
  isPluginStateChangedPayload,
  isPresetExportWidgetsResult,
  isRustPluginSummary,
  isRustToolchainStatus,
  isSafeAction,
  isStateSnapshot,
  isThemeState,
  isWidgetAppearance,
  isWidgetBackdropConfig,
  isWidgetBackdropImageConfig,
  isWidgetBackdropMeshConfig,
  isWidgetCapabilities,
  isWidgetDecorationsConfig,
  isWidgetPickBackdropAssetParams,
  parseBridgeEvent,
  validateCanvasReportLogResult,
  validateMethodResult,
} from "./validators";
