// 根据插件声明的 configSchema 自动渲染刷新频率胶囊与参数控件，300ms 防抖热调用 plugin.updateConfig。
import type { PluginFieldSpec, PluginUpdateConfigParams, RustPluginSummary } from "@bridge/types";
import { useCallback, useEffect, useRef, useState } from "react";
import { PLUGIN_INSPECTOR_CONSTANTS as C, PLUGIN_INTERVAL_PRESETS } from "./constants";

/** 插件声明式配置表单属性契约。 */
export interface PluginConfigFormProps {
  plugin: RustPluginSummary;
  isExiting?: boolean;
  onUpdatePluginConfig: (params: PluginUpdateConfigParams) => Promise<boolean>;
}

/** 挂起尚未提交的插件参数防抖载荷结构。 */
interface PendingPluginConfigSave {
  readonly pluginId: string;
  readonly config: Record<string, unknown>;
  readonly intervalMs: number;
}

/** 生成用于稳定比对插件远端配置值是否发生变化的序列化指纹。 */
function buildPluginConfigSyncKey(plugin: RustPluginSummary): string {
  return `${plugin.id}|${plugin.intervalMs}|${JSON.stringify(plugin.config ?? {})}`;
}

/** 构造初始化本地编辑草稿的配置映射对象。 */
function buildInitialDraft(plugin: RustPluginSummary): Record<string, unknown> {
  const draft: Record<string, unknown> = { ...(plugin.config ?? {}) };
  for (const field of plugin.configSchema ?? []) {
    if (draft[field.key] === undefined && field.defaultValue !== undefined) {
      draft[field.key] = field.defaultValue;
    }
  }
  return draft;
}

/** 渲染四档标准采样刷新频率分段胶囊控件（1s · 5s · 30s · 5m）。 */
function IntervalSegmentedField({
  intervalMs,
  onSelect,
}: {
  intervalMs: number;
  onSelect: (ms: number) => void;
}) {
  return (
    <div className="sd-plugin-field">
      <div className="sd-plugin-field-head">
        <span className="sd-plugin-field-label">{C.INTERVAL_LABEL}</span>
        <span className="sd-plugin-field-value sd-mono-tabular">
          {intervalMs >= C.MS_PER_MINUTE
            ? `${Math.round(intervalMs / C.MS_PER_MINUTE)}${C.MINUTE_UNIT_SUFFIX}`
            : `${Math.round(intervalMs / C.MS_PER_SECOND)}${C.SECOND_UNIT_SUFFIX}`}
        </span>
      </div>
      <fieldset className="sd-plugin-segmented m-0 border-0" aria-label={C.INTERVAL_LABEL}>
        {PLUGIN_INTERVAL_PRESETS.map((preset) => (
          <button
            key={preset.ms}
            type="button"
            aria-pressed={intervalMs === preset.ms}
            className={
              intervalMs === preset.ms
                ? "sd-plugin-seg-btn sd-plugin-seg-btn--active sd-mono-tabular sd-focus-ring"
                : "sd-plugin-seg-btn sd-mono-tabular sd-focus-ring"
            }
            onClick={() => onSelect(preset.ms)}
          >
            {preset.label}
          </button>
        ))}
      </fieldset>
    </div>
  );
}

/** 渲染布尔类型插件配置项的紧凑开关控件。 */
function BooleanFieldControl({
  field,
  checked,
  onChange,
}: {
  field: PluginFieldSpec;
  checked: boolean;
  onChange: (nextVal: boolean) => void;
}) {
  return (
    <div className="sd-plugin-toggle-row">
      <span className="sd-plugin-field-label">{field.label}</span>
      <button
        type="button"
        role="switch"
        aria-checked={checked}
        aria-label={field.label}
        className={
          checked
            ? "sd-plugin-switch sd-plugin-switch--on sd-focus-ring"
            : "sd-plugin-switch sd-focus-ring"
        }
        onClick={() => onChange(!checked)}
      >
        <span className="sd-plugin-switch-thumb" />
      </button>
    </div>
  );
}

/** 渲染带实时等宽读数的整数或浮点范围滑块控件。 */
function RangeFieldControl({
  field,
  value,
  min,
  max,
  onChange,
}: {
  field: PluginFieldSpec;
  value: unknown;
  min: number;
  max: number;
  onChange: (nextVal: number) => void;
}) {
  const numVal = typeof value === "number" && Number.isFinite(value) ? value : min;
  const step = field.type === "integer" ? 1 : 0.5;
  return (
    <label className="sd-plugin-field">
      <div className="sd-plugin-field-head">
        <span className="sd-plugin-field-label">{field.label}</span>
        <span className="sd-plugin-field-value sd-mono-tabular">{numVal}</span>
      </div>
      <input
        type="range"
        aria-label={field.label}
        min={min}
        max={max}
        step={step}
        value={numVal}
        className="sd-plugin-range sd-focus-ring"
        onChange={(event) => {
          const parsed =
            field.type === "integer"
              ? Number.parseInt(event.target.value, 10)
              : Number.parseFloat(event.target.value);
          if (Number.isFinite(parsed)) {
            onChange(parsed);
          }
        }}
      />
    </label>
  );
}

/** 渲染允许清空与输入负号的数值插件配置输入框。 */
function NumericFieldControl({
  field,
  value,
  onChange,
}: {
  field: PluginFieldSpec;
  value: unknown;
  onChange: (nextVal: number) => void;
}) {
  const normalizedExternal =
    typeof value === "number" && Number.isFinite(value) ? String(value) : "";
  const [rawText, setRawText] = useState<string>(normalizedExternal);

  useEffect(() => {
    setRawText((prev) => {
      const parsedPrev = Number(prev.trim());
      if (
        prev.trim() !== "" &&
        Number.isFinite(parsedPrev) &&
        String(parsedPrev) === normalizedExternal
      ) {
        return prev;
      }
      return normalizedExternal;
    });
  }, [normalizedExternal]);

  return (
    <label className="sd-plugin-field">
      <span className="sd-plugin-field-label">{field.label}</span>
      <input
        type="text"
        inputMode={field.type === "integer" ? "numeric" : "decimal"}
        aria-label={field.label}
        value={rawText}
        className="sd-plugin-input sd-mono-tabular sd-focus-ring"
        onChange={(event) => {
          const nextRaw = event.target.value;
          setRawText(nextRaw);
          const trimmed = nextRaw.trim();
          if (trimmed === "" || trimmed === "-" || trimmed === "." || trimmed === "-.") {
            return;
          }
          const parsed = Number(trimmed);
          if (Number.isFinite(parsed)) {
            onChange(field.type === "integer" ? Math.trunc(parsed) : parsed);
          }
        }}
      />
    </label>
  );
}

/** 渲染枚举下拉或文本、路径、数值输入框插件配置控件。 */
function TextOrEnumFieldControl({
  field,
  value,
  onChange,
}: {
  field: PluginFieldSpec;
  value: unknown;
  onChange: (nextVal: unknown) => void;
}) {
  if (field.type === "enum" && field.options !== undefined && field.options.length > 0) {
    const strVal = typeof value === "string" ? value : (field.options[0] ?? "");
    return (
      <label className="sd-plugin-field">
        <span className="sd-plugin-field-label">{field.label}</span>
        <select
          aria-label={field.label}
          value={strVal}
          className="sd-plugin-select sd-focus-ring"
          onChange={(event) => onChange(event.target.value)}
        >
          {field.options.map((option) => (
            <option key={option} value={option}>
              {option}
            </option>
          ))}
        </select>
      </label>
    );
  }
  if (field.type === "integer" || field.type === "number") {
    return <NumericFieldControl field={field} value={value} onChange={onChange} />;
  }
  const textVal = value === undefined || value === null ? "" : String(value);
  return (
    <label className="sd-plugin-field">
      <span className="sd-plugin-field-label">{field.label}</span>
      <input
        type="text"
        aria-label={field.label}
        value={textVal}
        className={
          field.type === "path"
            ? "sd-plugin-input sd-mono-tabular sd-focus-ring"
            : "sd-plugin-input sd-focus-ring"
        }
        onChange={(event) => onChange(event.target.value)}
      />
    </label>
  );
}

/** 按声明式字段类型分派渲染对应的插件配置控件。 */
function ConfigFieldControl({
  field,
  value,
  onChange,
}: {
  field: PluginFieldSpec;
  value: unknown;
  onChange: (nextVal: unknown) => void;
}) {
  if (field.type === "boolean") {
    return <BooleanFieldControl field={field} checked={Boolean(value)} onChange={onChange} />;
  }
  if (
    (field.type === "integer" || field.type === "number") &&
    field.min !== undefined &&
    field.max !== undefined
  ) {
    return (
      <RangeFieldControl
        field={field}
        value={value}
        min={field.min}
        max={field.max}
        onChange={onChange}
      />
    );
  }
  return <TextOrEnumFieldControl field={field} value={value} onChange={onChange} />;
}

/** 管理插件配置挂起防抖提交在退场与卸载瞬间自动冲刷的辅助 Hook。 */
function usePendingPluginConfigFlush(
  isExiting: boolean,
  timerRef: { current: number | null },
  pendingRef: { current: PendingPluginConfigSave | null },
  onUpdateRef: { current: (params: PluginUpdateConfigParams) => Promise<boolean> },
): void {
  const flushPending = useCallback((): void => {
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    const pending = pendingRef.current;
    if (pending === null) {
      return;
    }
    pendingRef.current = null;
    void onUpdateRef.current(pending);
  }, [timerRef, pendingRef, onUpdateRef]);

  useEffect(() => {
    if (isExiting) {
      flushPending();
    }
  }, [isExiting, flushPending]);

  useEffect(() => flushPending, [flushPending]);
}

/** 管理插件参数草稿同步与 300ms 防抖热更新的 Hook。 */
function usePluginConfigDraft(
  plugin: RustPluginSummary,
  isExiting: boolean,
  onUpdatePluginConfig: (params: PluginUpdateConfigParams) => Promise<boolean>,
) {
  const [draft, setDraft] = useState<Record<string, unknown>>(() => buildInitialDraft(plugin));
  const [intervalMs, setIntervalMs] = useState<number>(plugin.intervalMs);
  const [syncBadge, setSyncBadge] = useState<string | null>(null);
  const timerRef = useRef<number | null>(null);
  const pendingRef = useRef<PendingPluginConfigSave | null>(null);
  const pluginRef = useRef<RustPluginSummary>(plugin);
  pluginRef.current = plugin;
  const onUpdateRef = useRef(onUpdatePluginConfig);
  onUpdateRef.current = onUpdatePluginConfig;
  const syncKey = buildPluginConfigSyncKey(plugin);
  const lastSyncKeyRef = useRef<string>(syncKey);

  usePendingPluginConfigFlush(isExiting, timerRef, pendingRef, onUpdateRef);

  useEffect(() => {
    if (lastSyncKeyRef.current === syncKey) {
      return;
    }
    lastSyncKeyRef.current = syncKey;
    if (pendingRef.current === null) {
      setDraft(buildInitialDraft(pluginRef.current));
      setIntervalMs(pluginRef.current.intervalMs);
    }
  }, [syncKey]);

  const scheduleUpdate = useCallback(
    (nextConfig: Record<string, unknown>, nextIntervalMs: number): void => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
      }
      const payload: PendingPluginConfigSave = {
        pluginId: plugin.id,
        config: nextConfig,
        intervalMs: nextIntervalMs,
      };
      pendingRef.current = payload;
      setSyncBadge(C.SAVING_STATUS_TEXT);
      timerRef.current = window.setTimeout(() => {
        timerRef.current = null;
        pendingRef.current = null;
        void onUpdateRef.current(payload).then((ok) => {
          setSyncBadge(ok ? C.SAVED_STATUS_TEXT : null);
        });
      }, C.CONFIG_DEBOUNCE_MS);
    },
    [plugin.id],
  );

  return { draft, setDraft, intervalMs, setIntervalMs, syncBadge, scheduleUpdate };
}

/** 渲染带 300ms 防抖热更新能力的声明式插件参数表单。 */
export function PluginConfigForm({
  plugin,
  isExiting = false,
  onUpdatePluginConfig,
}: PluginConfigFormProps) {
  const { draft, setDraft, intervalMs, setIntervalMs, syncBadge, scheduleUpdate } =
    usePluginConfigDraft(plugin, isExiting, onUpdatePluginConfig);
  const fields = plugin.configSchema ?? [];
  return (
    <div className="sd-plugin-config-form">
      <IntervalSegmentedField
        intervalMs={intervalMs}
        onSelect={(ms) => {
          setIntervalMs(ms);
          scheduleUpdate(draft, ms);
        }}
      />
      {fields.length === 0 ? (
        <p className="sd-plugin-gate-desc">{C.NO_CONFIG_FIELDS_TEXT}</p>
      ) : (
        fields.map((field) => (
          <ConfigFieldControl
            key={field.key}
            field={field}
            value={draft[field.key]}
            onChange={(nextVal) => {
              const nextConfig = { ...draft, [field.key]: nextVal };
              setDraft(nextConfig);
              scheduleUpdate(nextConfig, intervalMs);
            }}
          />
        ))
      )}
      {syncBadge !== null ? (
        <div className="sd-plugin-sync-hint sd-mono-tabular">{syncBadge}</div>
      ) : null}
    </div>
  );
}
