// 定义基于 Template Method 模式的通用桌面小组件抽象基类与上下文契约。
import type { SafeAction, SchemaSpec, SignalsMap, SizeHint, WidgetInstance } from "@bridge/types";
import type { ReactNode } from "react";
import { SIZE_PRESET_GRID, SUPPORTED_SIZES_ALL } from "./constants";

/** 右键上下文菜单专属业务项图标标识联合类型。 */
export type WidgetMenuIconName =
  | "finder"
  | "editor"
  | "terminal"
  | "browser"
  | "globe"
  | "copy"
  | "eye"
  | "refresh";

/** 子类按需注入右键上下文菜单的专属业务动作描述。 */
export interface WidgetMenuItem {
  id: string;
  label: string;
  icon?: WidgetMenuIconName;
  onSelect: () => void;
}

/** 小组件触发原生安全动作与私有状态回写所需的共享交互上下文。 */
export interface WidgetActionContext {
  widget: WidgetInstance;
  signals: SignalsMap;
  targetItemId?: string;
  invokeAction: (action: SafeAction) => Promise<unknown>;
  updateState: (statePatch: Record<string, unknown>) => Promise<unknown>;
  refreshSignals: () => Promise<void>;
  onNotifyToast?: (message: string) => void;
}

/** 小组件模板渲染业务主体时接收的完整渲染上下文。 */
export interface WidgetRenderContext extends WidgetActionContext {
  isEditing: boolean;
  onToggleCollapse?: () => void;
}

/** 封装全部桌面小组件共享骨架、默认尺寸、微标与右键扩展钩子的抽象模板基类。 */
export abstract class BaseWidgetTemplate<TSpec extends SchemaSpec = SchemaSpec> {
  abstract readonly templateId: TSpec["template"];
  readonly defaultSizeHint: SizeHint = "M";
  readonly supportedSizes: readonly SizeHint[] = SUPPORTED_SIZES_ALL;

  /** 判断给定 Schema 规格是否匹配当前模板标识并收窄为具体规格类型。 */
  private isMatchingSpec(spec: SchemaSpec): spec is TSpec {
    return spec.template === this.templateId;
  }

  /** 校验并提取与当前模板匹配的强类型 Schema 规格，不匹配时返回 null。 */
  protected matchSpec(widget: WidgetInstance): TSpec | null {
    if (widget.renderMode !== "schema") {
      return null;
    }
    return this.isMatchingSpec(widget.spec) ? widget.spec : null;
  }

  /** 在基类统一守卫下按强类型 Schema 规格分发渲染或扩展菜单逻辑。 */
  protected dispatchWithSpec<TResult>(
    widget: WidgetInstance,
    fallback: TResult,
    handler: (spec: TSpec) => TResult,
  ): TResult {
    const spec = this.matchSpec(widget);
    return spec === null ? fallback : handler(spec);
  }

  /** 渲染贴合液态玻璃的紧凑业务主体内容，由具体小组件子类实现。 */
  abstract renderBody(context: WidgetRenderContext): ReactNode;

  /** 返回顶部 11px 极轻语义微标文案，内容自解释型子类可返回 null 直接省略。 */
  getEyebrowLabel(widget: WidgetInstance): string | null {
    return widget.title;
  }

  /** 返回当前模板是否采用全出血内边距布局以贴合外层玻璃卡圆角，默认返回 false。 */
  isFullBleed(): boolean {
    return false;
  }

  /** 返回语义微标左侧 12px 单色线性微图标，默认不渲染图标。 */
  renderEyebrowIcon(): ReactNode {
    return null;
  }

  /** 返回语义微标右侧状态或计数胶囊槽位的可选钩子方法。 */
  renderEyebrowTrailing?(_context: WidgetRenderContext): ReactNode;

  /** 返回上报至原生玻璃与微染渐变的模块六位十六进制主色，默认返回 null 保持中性玻璃。 */
  getGlassTintHex(): string | null {
    return null;
  }

  /** 返回供模块微标、细饰条与彩色图标芯片使用的六位十六进制强调色，默认返回 null。 */
  getAccentHex(): string | null {
    return null;
  }

  /** 返回子类按需注入右键上下文菜单的专属业务操作项列表。 */
  getExtraMenuItems(_context: WidgetActionContext): WidgetMenuItem[] {
    return [];
  }

  /** 响应小组件主区域双击动作的可选钩子方法，默认不执行操作。 */
  handlePrimaryDoubleClick?(_context: WidgetActionContext): void;
}

/** 根据小组件当前网格宽高解析匹配的标准尺寸档位。 */
export function resolveActiveSizeTier(widget: WidgetInstance): SizeHint {
  const { w, h } = widget.grid;
  if (w === SIZE_PRESET_GRID.S.w && h === SIZE_PRESET_GRID.S.h) {
    return "S";
  }
  if (w === SIZE_PRESET_GRID.M.w && h === SIZE_PRESET_GRID.M.h) {
    return "M";
  }
  if (w === SIZE_PRESET_GRID.L.w && h === SIZE_PRESET_GRID.L.h) {
    return "L";
  }
  if (w === SIZE_PRESET_GRID.XL.w && h === SIZE_PRESET_GRID.XL.h) {
    return "XL";
  }
  return widget.sizeHint;
}
