// 构造内置 Schema 小组件共享的本地代码项目安全打开动作载荷。
import type { ProjectSignalItem, SafeAction } from "@bridge/types";

/** 构造在默认或偏好代码编辑器中打开指定本地项目的安全动作载荷。 */
export function buildOpenEditorAction(project: ProjectSignalItem): SafeAction {
  return {
    type: "open_project_editor",
    projectPath: project.rootPath,
    ...(project.preferredIde === null ? {} : { editorId: project.preferredIde }),
  };
}
