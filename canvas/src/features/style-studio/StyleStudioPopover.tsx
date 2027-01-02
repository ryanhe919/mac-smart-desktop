// 渲染防遮挡侧边锚定的「样式工坊 Popover」，支持 60fps 滑块预览、250ms 防抖落盘与全桌批量换装。
import type {
  ThemeState,
  WidgetAppearance,
  WidgetInstance,
  WidgetPickBackdropAssetParams,
  WidgetPickBackdropAssetResult,
  WidgetUpdateAppearanceParams,
  WidgetUpdateAppearanceResult,
} from "@bridge/types";
import { CloseIcon, PaletteIcon } from "@design-system/Icons";
import { resolveWidgetAppearance } from "@design-system/widgetAppearance";
import { LAYOUT_CONSTANTS } from "@layout/constants";
import { useAnimatedSnapshot } from "@layout/useAnimatedPresence";
import type { AppearancePreviewEntry } from "@store/appearanceMutations";
import { useEffect, useMemo, useRef, useState } from "react";
import { StyleBackdropTab } from "./StyleStudioBackdropTab";
import { StyleEffectsTab, StylePresetTab } from "./StyleStudioTabs";
import { STYLE_STUDIO_CONSTANTS as C, STYLE_STUDIO_TABS, type StyleStudioTab } from "./constants";
import { useStyleStudioPosition } from "./styleStudioPosition";
import { useStyleStudioController } from "./useStyleStudioController";

/** 打开样式工坊目标小组件与初始页签状态结构。 */
export interface OpenStyleStudioState {
  readonly widgetId: string;
  readonly initialTab: StyleStudioTab;
}

/** 样式工坊 Popover 顶层组件输入属性契约。 */
export interface StyleStudioPopoverProps {
  readonly studioState: OpenStyleStudioState | null;
  readonly widgets: readonly WidgetInstance[];
  readonly theme: ThemeState;
  readonly previewAppearances: Readonly<Record<string, AppearancePreviewEntry>>;
  readonly onSetPreview: (
    widgetId: string,
    appearance: WidgetAppearance | null,
    isBlurPreviewing?: boolean,
  ) => void;
  readonly onClearPreview: (widgetId: string) => void;
  readonly onUpdateAppearance: (
    params: WidgetUpdateAppearanceParams,
  ) => Promise<WidgetUpdateAppearanceResult | null>;
  readonly onPickBackdropAsset: (
    params: WidgetPickBackdropAssetParams,
  ) => Promise<WidgetPickBackdropAssetResult | null>;
  readonly onBatchApplied: (
    presetLabel: string,
    count: number,
    previousByWidgetId: Readonly<Record<string, WidgetAppearance | null>>,
  ) => void;
  readonly onNotifyToast: (message: string) => void;
  readonly onSyncHitRegions: () => void;
  readonly onClose: () => void;
}

/** 渲染样式工坊顶栏（标题、目标组件名微标、恢复默认与关闭按钮）。 */
function StudioHeader({
  widgetTitle,
  onReset,
  onClose,
}: {
  widgetTitle: string;
  onReset: () => void;
  onClose: () => void;
}) {
  return (
    <div className="sd-studio-header">
      <div className="sd-studio-header-title">
        <PaletteIcon size={13} className="sd-studio-header-icon shrink-0" />
        <span className="sd-studio-title">{C.HEADER_TITLE}</span>
        <span className="sd-studio-widget-chip sd-truncate" title={widgetTitle}>
          {widgetTitle}
        </span>
      </div>
      <div className="sd-studio-header-actions">
        <button type="button" className="sd-studio-ghost-btn sd-focus-ring" onClick={onReset}>
          {C.RESET_BUTTON_LABEL}
        </button>
        <button
          type="button"
          aria-label={C.CLOSE_ARIA_LABEL}
          className="sd-studio-close-btn sd-focus-ring"
          onClick={onClose}
        >
          <CloseIcon size={11} />
        </button>
      </div>
    </div>
  );
}

/** 渲染样式工坊顶部三段式页签切换栏。 */
function StudioTabBar({
  activeTab,
  onSelectTab,
}: {
  activeTab: StyleStudioTab;
  onSelectTab: (tab: StyleStudioTab) => void;
}) {
  return (
    <div role="tablist" aria-label={C.HEADER_TITLE} className="sd-studio-tabs">
      {STYLE_STUDIO_TABS.map((tab) => {
        const selected = tab.value === activeTab;
        return (
          <button
            key={tab.value}
            type="button"
            role="tab"
            aria-selected={selected}
            className={
              selected
                ? "sd-studio-tab-btn sd-studio-tab-btn--active sd-focus-ring"
                : "sd-studio-tab-btn sd-focus-ring"
            }
            onClick={() => onSelectTab(tab.value)}
          >
            {tab.label}
          </button>
        );
      })}
    </div>
  );
}

/** 渲染样式工坊底栏（应用到全部、设为默认与蓝宝石完成按钮）。 */
function StudioFooter({
  onApplyAll,
  onSetDefault,
  onDone,
}: {
  onApplyAll: () => void;
  onSetDefault: () => void;
  onDone: () => void;
}) {
  return (
    <div className="sd-studio-footer">
      <div className="sd-studio-footer-left">
        <button type="button" className="sd-studio-ghost-btn sd-focus-ring" onClick={onApplyAll}>
          {C.APPLY_ALL_LABEL}
        </button>
        <button type="button" className="sd-studio-ghost-btn sd-focus-ring" onClick={onSetDefault}>
          {C.SET_DEFAULT_LABEL}
        </button>
      </div>
      <button type="button" className="sd-studio-done-btn sd-focus-ring" onClick={onDone}>
        {C.DONE_BUTTON_LABEL}
      </button>
    </div>
  );
}

/** 渲染样式工坊展开态点击外部或右键外部关闭的透明捕获背板层。 */
function StyleStudioBackdropScrim({ onClose }: { onClose: () => void }) {
  return (
    <button
      type="button"
      aria-label={C.SCRIM_ARIA_LABEL}
      data-hit-region={LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
      data-hit-id={C.SCRIM_HIT_REGION_ID}
      data-corner-radius={String(C.SCRIM_CORNER_RADIUS_PX)}
      data-glass-style={C.SCRIM_GLASS_STYLE}
      className="fixed inset-0 z-[46] cursor-default border-0 bg-transparent p-0"
      onClick={onClose}
      onContextMenu={(event) => {
        event.preventDefault();
        onClose();
      }}
    />
  );
}

/** 渲染单个目标小组件的活跃样式工坊内容主体（支持对称退场动画与点击外部 closeWithFlush）。 */
function StyleStudioPanelContent({
  widget,
  initialTab,
  isExiting,
  props,
}: {
  widget: WidgetInstance;
  initialTab: StyleStudioTab;
  isExiting: boolean;
  props: StyleStudioPopoverProps;
}) {
  const [activeTab, setActiveTab] = useState<StyleStudioTab>(initialTab);
  const popoverRef = useRef<HTMLDivElement | null>(null);
  const position = useStyleStudioPosition(widget.id, popoverRef, isExiting, props.onSyncHitRegions);

  useEffect(() => {
    setActiveTab(initialTab);
  }, [initialTab]);

  const previewEntry = props.previewAppearances[widget.id];
  const currentAppearance: WidgetAppearance = (previewEntry !== undefined
    ? previewEntry.appearance
    : widget.appearance) ?? {
    preset: "liquid_glass",
  };
  const resolved = useMemo(
    () =>
      resolveWidgetAppearance({
        appearance: currentAppearance,
        theme: props.theme,
        templateDefaultTint: null,
        templateDefaultAccent: null,
        isDragging: false,
      }),
    [currentAppearance, props.theme],
  );
  const ctrl = useStyleStudioController(
    { ...props, widget, isExiting },
    currentAppearance,
    resolved.preset,
  );

  return (
    <>
      {!isExiting ? <StyleStudioBackdropScrim onClose={ctrl.handleDone} /> : null}
      <div
        ref={popoverRef}
        role={isExiting ? undefined : "dialog"}
        aria-label={isExiting ? undefined : C.PANEL_ARIA_LABEL}
        aria-hidden={isExiting ? true : undefined}
        inert={isExiting ? true : undefined}
        data-style-studio="true"
        data-hit-region={isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
        data-hit-untransformed={isExiting ? undefined : LAYOUT_CONSTANTS.HIT_REGION_ACTIVE_VALUE}
        data-hit-id={isExiting ? undefined : C.HIT_REGION_ID}
        data-corner-radius={isExiting ? undefined : String(C.CORNER_RADIUS_PX)}
        data-glass-style={isExiting ? undefined : C.GLASS_STYLE}
        className={
          isExiting
            ? "sd-glass-card sd-glass-regular sd-style-studio sd-style-studio--exiting pointer-events-none"
            : "sd-glass-card sd-glass-regular sd-style-studio pointer-events-auto"
        }
        style={{
          left: `${position.left}px`,
          top: `${position.top}px`,
          transformOrigin: position.transformOrigin,
        }}
      >
        <StudioHeader
          widgetTitle={widget.title}
          onReset={() => ctrl.handleCommitChange(null)}
          onClose={ctrl.handleDone}
        />
        <StudioTabBar activeTab={activeTab} onSelectTab={setActiveTab} />
        <div className="sd-studio-scroll sd-widget-scroll">
          {activeTab === "style" ? (
            <StylePresetTab
              appearance={currentAppearance}
              onCommitChange={ctrl.handleCommitChange}
            />
          ) : activeTab === "backdrop" ? (
            <StyleBackdropTab
              appearance={currentAppearance}
              scrimGuardrailActive={resolved.scrimGuardrailActive}
              isPickingFile={ctrl.isPickingFile}
              isGeneratingAi={ctrl.isGeneratingAi}
              onPreviewSlider={ctrl.handlePreviewSlider}
              onCommitChange={ctrl.handleCommitChange}
              onPickLocalFile={(blur) => void ctrl.handlePickLocalFile(blur)}
              onGenerateAiBackdrop={(p, blur) => void ctrl.handleGenerateAiBackdrop(p, blur)}
            />
          ) : (
            <StyleEffectsTab
              appearance={currentAppearance}
              onCommitChange={ctrl.handleCommitChange}
            />
          )}
        </div>
        <StudioFooter
          onApplyAll={ctrl.handleApplyAll}
          onSetDefault={ctrl.handleSetDefault}
          onDone={ctrl.handleDone}
        />
      </div>
    </>
  );
}

/** 渲染带对称退场动画的防遮挡样式工坊 Popover 浮层。 */
export function StyleStudioPopover(props: StyleStudioPopoverProps) {
  const { studioState, widgets, theme, onSyncHitRegions } = props;
  const liveWidget =
    studioState === null ? undefined : widgets.find((item) => item.id === studioState.widgetId);
  const liveEntry = useMemo(
    () =>
      studioState !== null && liveWidget !== undefined
        ? { widget: liveWidget, initialTab: studioState.initialTab }
        : null,
    [studioState, liveWidget],
  );
  const { snapshot: activeEntry, isExiting } = useAnimatedSnapshot(
    liveEntry,
    C.EXIT_DURATION_MS,
    theme.reducedMotion,
    onSyncHitRegions,
  );
  if (activeEntry === null) {
    return null;
  }
  return (
    <StyleStudioPanelContent
      key={activeEntry.widget.id}
      widget={activeEntry.widget}
      initialTab={activeEntry.initialTab}
      isExiting={isExiting}
      props={props}
    />
  );
}
