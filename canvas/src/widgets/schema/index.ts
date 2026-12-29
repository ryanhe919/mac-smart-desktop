// 组装并导出注册了全部内置 Schema 小组件子类的默认模板注册中心。
import { WidgetRegistry } from "@widgets/core/WidgetRegistry";
import { BlocksWidget } from "./BlocksWidget";
import { ContextBriefWidget } from "./ContextBriefWidget";
import { DevPortsWidget } from "./DevPortsWidget";
import { InboxDockWidget } from "./InboxDockWidget";
import { ProjectPodsWidget } from "./ProjectPodsWidget";
import { QuickNoteWidget } from "./QuickNoteWidget";

/** 创建并注册全部内置桌面小组件模板子类的默认注册表实例。 */
export function createDefaultWidgetRegistry(): WidgetRegistry {
  return new WidgetRegistry()
    .register(new ProjectPodsWidget())
    .register(new DevPortsWidget())
    .register(new ContextBriefWidget())
    .register(new InboxDockWidget())
    .register(new QuickNoteWidget())
    .register(new BlocksWidget());
}

/** 画布共享的默认小组件模板注册表单例。 */
export const defaultWidgetRegistry: WidgetRegistry = createDefaultWidgetRegistry();

export { BlocksWidget } from "./BlocksWidget";
export { ContextBriefWidget } from "./ContextBriefWidget";
export { DevPortsWidget } from "./DevPortsWidget";
export { InboxDockWidget } from "./InboxDockWidget";
export { ProjectPodsWidget } from "./ProjectPodsWidget";
export { QuickNoteWidget } from "./QuickNoteWidget";
