// 管理全部继承自 BaseWidgetTemplate 的小组件模板实例并按模板标识解析。
import type { SchemaSpec } from "@bridge/types";
import type { BaseWidgetTemplate } from "./BaseWidgetTemplate";

/** 维护 Schema 小组件模板标识到抽象基类子类实例映射的注册中心。 */
export class WidgetRegistry {
  private readonly templates = new Map<SchemaSpec["template"], BaseWidgetTemplate>();

  /** 向注册中心登记单个继承自 BaseWidgetTemplate 的小组件模板实例。 */
  register(template: BaseWidgetTemplate): this {
    this.templates.set(template.templateId, template);
    return this;
  }

  /** 按 Schema 模板标识解析对应的模板实现实例。 */
  resolve(templateId: SchemaSpec["template"]): BaseWidgetTemplate | undefined {
    return this.templates.get(templateId);
  }

  /** 返回当前已注册的全部小组件模板实例只读列表。 */
  list(): readonly BaseWidgetTemplate[] {
    return Array.from(this.templates.values());
  }
}
