// 管理桌面权威状态快照同步、编辑模式、历史收纳抽屉、主题变量挂载与全部交互动作回写。
import {
  type BridgeClient,
  type BridgeMode,
  CANVAS_COMMANDS,
  type CanvasCommandName,
  type CanvasUpdateHitRegionsParams,
  type GridRect,
  type MockBridgeControls,
  type PluginSignalsMap,
  type RustPluginSummary,
  type RustToolchainStatus,
  type SafeAction,
  type SignalTopic,
  type StateSnapshot,
  type WindowMode,
  getBridgeClient,
} from "@bridge/index";
import { type Dispatch, type SetStateAction, useCallback, useMemo, useRef, useState } from "react";
import { type WidgetAppearanceActions, useWidgetAppearanceMutations } from "./appearanceMutations";
import { type AssistantSessionHandle, useAssistantSession } from "./assistantState";
import { type EnterHUDOptions, useCanvasRpcActions } from "./canvasRpcActions";
import { EMPTY_PLUGINS, EMPTY_PLUGIN_SIGNALS } from "./constants";
import {
  useBridgeSnapshotLifecycle,
  usePromptTweakControls,
  useThemeAndCircadianEffects,
  useWindowModeTransitions,
} from "./desktopLifecycleHooks";
import { type PluginLifecycleActions, usePluginLifecycleMutations } from "./pluginMutations";
import {
  usePresetExportAction,
  usePromptSubmissionAction,
  useWidgetInteractionActions,
  useWidgetLayoutMutations,
} from "./widgetMutations";

export type {
  AppearancePreviewEntry,
  WidgetAppearanceActions,
} from "./appearanceMutations";
export type {
  AssistantLiveExecutionStep,
  AssistantLiveToolStep,
  AssistantSessionHandle,
  AssistantThreadMessage,
  LockedConfirmationResolution,
  SendAssistantMessageOptions,
} from "./assistantState";
export type { EnterHUDOptions } from "./canvasRpcActions";

/** 画布核心状态与强类型操作动作返回契约。 */
export interface DesktopStateHandle
  extends AssistantSessionHandle,
    PluginLifecycleActions,
    WidgetAppearanceActions {
  snapshot: StateSnapshot | null;
  plugins: readonly RustPluginSummary[];
  pluginSignals: PluginSignalsMap;
  rustToolchain: RustToolchainStatus | null;
  bridgeMode: BridgeMode;
  mockControls?: MockBridgeControls;
  isLoading: boolean;
  errorMessage: string | null;
  pendingWidgetIds: ReadonlySet<string>;
  isRefreshingSignals: boolean;
  isEditMode: boolean;
  setEditMode(editing: boolean): void;
  isDrawerOpen: boolean;
  setDrawerOpen(open: boolean): void;
  canvasCommandSeq: number;
  modeTransitionSeq: number;
  tweakTargetWidgetId: string | null;
  isSubmittingPrompt: boolean;
  promptErrorMessage: string | null;
  openPromptForWidget(widgetId: string): void;
  closePromptTweak(): void;
  clearPromptError(): void;
  submitPrompt(prompt: string, targetWidgetId?: string): Promise<boolean>;
  toggleWidgetLock(widgetId: string): Promise<void>;
  updateWidgetPlacement(widgetId: string, grid: GridRect, locked: boolean): Promise<void>;
  updateWidgetState(widgetId: string, state: Record<string, unknown>): Promise<boolean>;
  archiveWidget(widgetId: string): Promise<void>;
  restoreWidget(widgetId: string, locked: boolean): Promise<void>;
  deleteWidget(widgetId: string): Promise<void>;
  exportWidgetPreset(widgetId: string, onOpened?: () => void): Promise<void>;
  invokeAction(widgetId: string, action: SafeAction): Promise<boolean>;
  enterHUD(options?: EnterHUDOptions): Promise<void>;
  dismissHUD(): Promise<void>;
  refreshSignals(topics?: SignalTopic[]): Promise<void>;
  reportHitRegions(payload: CanvasUpdateHitRegionsParams): void;
}

/** 聚合画布基础核心状态与只读快照引用，供生命周期与突变动作共享。 */
function useDesktopCoreState(client: BridgeClient) {
  const [snapshot, setSnapshot] = useState<StateSnapshot | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [pendingWidgetIds, setPendingWidgetIds] = useState<ReadonlySet<string>>(new Set());
  const [isRefreshingSignals, setIsRefreshingSignals] = useState<boolean>(false);
  const [isEditMode, setIsEditMode] = useState<boolean>(false);
  const [isDrawerOpen, setIsDrawerOpen] = useState<boolean>(false);
  const [canvasCommandSeq, setCanvasCommandSeq] = useState<number>(0);
  const [modeTransitionSeq, setModeTransitionSeq] = useState<number>(0);
  const [tweakTargetWidgetId, setTweakTargetWidgetId] = useState<string | null>(null);
  const [isSubmittingPrompt, setIsSubmittingPrompt] = useState<boolean>(false);
  const [promptErrorMessage, setPromptErrorMessage] = useState<string | null>(null);
  const preserveAssistantExpandRef = useRef<boolean>(false);
  const assistant = useAssistantSession(client, setSnapshot);
  const collapseAssistant = useCallback((): void => {
    assistant.setAssistantExpanded(false);
    assistant.clearAssistantError();
  }, [assistant.setAssistantExpanded, assistant.clearAssistantError]);
  return {
    snapshot,
    setSnapshot,
    isLoading,
    setIsLoading,
    errorMessage,
    setErrorMessage,
    pendingWidgetIds,
    setPendingWidgetIds,
    isRefreshingSignals,
    setIsRefreshingSignals,
    isEditMode,
    setIsEditMode,
    isDrawerOpen,
    setIsDrawerOpen,
    canvasCommandSeq,
    setCanvasCommandSeq,
    modeTransitionSeq,
    setModeTransitionSeq,
    tweakTargetWidgetId,
    setTweakTargetWidgetId,
    isSubmittingPrompt,
    setIsSubmittingPrompt,
    promptErrorMessage,
    setPromptErrorMessage,
    preserveAssistantExpandRef,
    assistant,
    collapseAssistant,
  };
}

/** 维护编辑态、窗口模式与待清理报错标记的最新同步引用。 */
function useDesktopSyncRefs(core: ReturnType<typeof useDesktopCoreState>) {
  const isEditModeRef = useRef<boolean>(core.isEditMode);
  isEditModeRef.current = core.isEditMode;
  const windowModeRef = useRef<WindowMode | undefined>(core.snapshot?.windowMode);
  windowModeRef.current = core.snapshot?.windowMode;
  const hasPendingErrorRef = useRef<boolean>(false);
  hasPendingErrorRef.current =
    core.snapshot?.plannerStatus.state === "error" ||
    core.promptErrorMessage !== null ||
    core.assistant.assistantErrorMessage !== null;
  return { isEditModeRef, windowModeRef, hasPendingErrorRef };
}

/** 聚合全部小组件、插件、外观、需求提交、导出与画布级 RPC 突变动作。 */
function useDesktopMutations(
  client: BridgeClient,
  core: ReturnType<typeof useDesktopCoreState>,
  hasPendingErrorRef: { readonly current: boolean },
) {
  const layoutMutations = useWidgetLayoutMutations({
    client,
    snapshot: core.snapshot,
    setSnapshot: core.setSnapshot,
    setPendingWidgetIds: core.setPendingWidgetIds,
    setErrorMessage: core.setErrorMessage,
  });
  const pluginActions = usePluginLifecycleMutations(client, core.setSnapshot, core.setErrorMessage);
  const appearanceActions = useWidgetAppearanceMutations(
    client,
    core.setSnapshot,
    core.setErrorMessage,
  );
  const interactionActions = useWidgetInteractionActions(client, core.setSnapshot);
  const submitPrompt = usePromptSubmissionAction(
    client,
    core.setSnapshot,
    core.setTweakTargetWidgetId,
    core.setIsSubmittingPrompt,
    core.setPromptErrorMessage,
  );
  const exportWidgetPreset = usePresetExportAction(
    client,
    core.setErrorMessage,
    core.setPromptErrorMessage,
  );
  const rpcActions = useCanvasRpcActions({
    client,
    setSnapshot: core.setSnapshot,
    setIsRefreshingSignals: core.setIsRefreshingSignals,
    setIsDrawerOpen: core.setIsDrawerOpen,
    setTweakTargetWidgetId: core.setTweakTargetWidgetId,
    setPromptErrorMessage: core.setPromptErrorMessage,
    setAssistantExpanded: core.assistant.setAssistantExpanded,
    collapseAssistant: core.collapseAssistant,
    preserveAssistantExpandRef: core.preserveAssistantExpandRef,
    hasPendingErrorRef,
  });
  return {
    ...pluginActions,
    ...appearanceActions,
    ...layoutMutations,
    ...interactionActions,
    submitPrompt,
    exportWidgetPreset,
    ...rpcActions,
  };
}

/** 将核心状态、命令分发、微调控制与全部 RPC 动作拼装为统一桌面状态句柄。 */
function assembleDesktopStateHandle(
  client: BridgeClient,
  core: ReturnType<typeof useDesktopCoreState>,
  commands: ReturnType<typeof useCanvasCommandHandlers>,
  promptControls: ReturnType<typeof usePromptTweakControls>,
  mutations: ReturnType<typeof useDesktopMutations>,
): DesktopStateHandle {
  const baseHandle: DesktopStateHandle = {
    snapshot: core.snapshot,
    plugins: core.snapshot?.plugins ?? EMPTY_PLUGINS,
    pluginSignals: core.snapshot?.pluginSignals ?? EMPTY_PLUGIN_SIGNALS,
    rustToolchain: core.snapshot?.rustToolchain ?? null,
    bridgeMode: client.mode,
    isLoading: core.isLoading,
    errorMessage: core.errorMessage,
    pendingWidgetIds: core.pendingWidgetIds,
    isRefreshingSignals: core.isRefreshingSignals,
    isEditMode: core.isEditMode,
    setEditMode: commands.setEditMode,
    isDrawerOpen: core.isDrawerOpen,
    setDrawerOpen: commands.setDrawerOpen,
    canvasCommandSeq: core.canvasCommandSeq,
    modeTransitionSeq: core.modeTransitionSeq,
    tweakTargetWidgetId: core.tweakTargetWidgetId,
    isSubmittingPrompt: core.isSubmittingPrompt,
    promptErrorMessage: core.promptErrorMessage,
    ...promptControls,
    ...core.assistant,
    ...mutations,
  };
  return client.mockControls === undefined
    ? baseHandle
    : { ...baseHandle, mockControls: client.mockControls };
}

/** 构造编辑模式切换、历史抽屉显隐及原生菜单栏画布命令处理回调。 */
function useCanvasCommandHandlers(
  isEditModeRef: { readonly current: boolean },
  setIsEditMode: Dispatch<SetStateAction<boolean>>,
  setIsDrawerOpen: Dispatch<SetStateAction<boolean>>,
  setTweakTargetWidgetId: Dispatch<SetStateAction<string | null>>,
  setErrorMessage: Dispatch<SetStateAction<string | null>>,
  setCanvasCommandSeq: Dispatch<SetStateAction<number>>,
) {
  const setEditMode = useCallback(
    (editing: boolean): void => {
      if (isEditModeRef.current !== editing) {
        setIsDrawerOpen(false);
        if (editing) {
          setTweakTargetWidgetId(null);
        }
      }
      setIsEditMode(editing);
    },
    [isEditModeRef, setIsDrawerOpen, setTweakTargetWidgetId, setIsEditMode],
  );
  const setDrawerOpen = useCallback(
    (open: boolean): void => {
      setIsDrawerOpen(open);
      if (!open) {
        setErrorMessage(null);
      }
    },
    [setIsDrawerOpen, setErrorMessage],
  );
  const onCanvasCommand = useCallback(
    (command: CanvasCommandName): void => {
      switch (command) {
        case CANVAS_COMMANDS.OPEN_DRAWER:
          setDrawerOpen(true);
          break;
        case CANVAS_COMMANDS.ENTER_EDIT_MODE:
          setDrawerOpen(false);
          setTweakTargetWidgetId(null);
          setEditMode(true);
          break;
      }
      setCanvasCommandSeq((seq) => seq + 1);
    },
    [setDrawerOpen, setTweakTargetWidgetId, setEditMode, setCanvasCommandSeq],
  );
  return { setEditMode, setDrawerOpen, onCanvasCommand };
}

/** 挂载时拉取权威快照并持续响应全部原生 Bridge 增量事件的桌面状态 Hook。 */
export function useDesktopState(injectedClient?: BridgeClient): DesktopStateHandle {
  const client = useMemo(() => injectedClient ?? getBridgeClient(), [injectedClient]);
  const core = useDesktopCoreState(client);
  const refs = useDesktopSyncRefs(core);
  const commands = useCanvasCommandHandlers(
    refs.isEditModeRef,
    core.setIsEditMode,
    core.setIsDrawerOpen,
    core.setTweakTargetWidgetId,
    core.setErrorMessage,
    core.setCanvasCommandSeq,
  );
  useBridgeSnapshotLifecycle(
    client,
    core.setSnapshot,
    core.setErrorMessage,
    core.setIsLoading,
    commands.onCanvasCommand,
  );
  useThemeAndCircadianEffects(
    core.snapshot?.theme,
    core.snapshot?.signals["system.time"].now,
    client.mode,
  );
  useWindowModeTransitions(
    core.snapshot?.windowMode,
    commands.setEditMode,
    core.setIsDrawerOpen,
    core.setTweakTargetWidgetId,
    core.setPromptErrorMessage,
    core.setModeTransitionSeq,
    core.collapseAssistant,
    core.preserveAssistantExpandRef,
  );
  const promptControls = usePromptTweakControls(
    client,
    core.setSnapshot,
    commands.setEditMode,
    core.setIsDrawerOpen,
    core.setTweakTargetWidgetId,
    core.setPromptErrorMessage,
    refs.windowModeRef,
    refs.hasPendingErrorRef,
    core.assistant,
  );
  const mutations = useDesktopMutations(client, core, refs.hasPendingErrorRef);
  return assembleDesktopStateHandle(client, core, commands, promptControls, mutations);
}
