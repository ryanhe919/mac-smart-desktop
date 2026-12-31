// 渲染 Rust 插件执行引擎（WASM 沙箱或原生进程）紧凑液态玻璃微标。
import type { PluginExecutionEngine } from "@bridge/types";
import { ShieldIcon } from "@design-system/Icons";
import { PLUGIN_INSPECTOR_CONSTANTS as C } from "./constants";

/** 插件执行引擎紧凑微标组件属性契约。 */
export interface PluginExecutionEngineBadgeProps {
  executionEngine?: PluginExecutionEngine | undefined;
}

/** 根据插件执行引擎渲染翡翠绿盾牌 WASM 沙箱微标或中性原生进程微标。 */
export function PluginExecutionEngineBadge({ executionEngine }: PluginExecutionEngineBadgeProps) {
  const isWasm = executionEngine === "wasm";
  return (
    <span
      data-plugin-engine={isWasm ? "wasm" : "native"}
      className={
        isWasm
          ? "sd-plugin-engine-badge sd-plugin-engine-badge--wasm"
          : "sd-plugin-engine-badge sd-plugin-engine-badge--native"
      }
    >
      {isWasm ? <ShieldIcon size={10} className="shrink-0" /> : null}
      <span>{isWasm ? C.ENGINE_WASM_LABEL : C.ENGINE_NATIVE_LABEL}</span>
    </span>
  );
}
