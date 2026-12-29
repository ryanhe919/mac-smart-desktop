// 配置 SmartDesktop Web 画布的 Vitest 单元与集成测试运行环境。
import path from "node:path";
import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vitest/config";

const CANVAS_ROOT = path.dirname(fileURLToPath(import.meta.url)); // Web 画布工程根目录路径
const TEST_ENVIRONMENT = "jsdom"; // 前端组件与 DOM 测试运行环境
const TEST_INCLUDE_PATTERNS = ["tests/**/*.test.{ts,tsx}"]; // 纳入 Vitest 执行的测试文件匹配模式

/** 生成与 Vite 和 TypeScript 配置一致的测试路径别名表。 */
function resolveTestAliases(): Record<string, string> {
  return {
    "@bridge": path.resolve(CANVAS_ROOT, "src/bridge"),
    "@store": path.resolve(CANVAS_ROOT, "src/store"),
    "@layout": path.resolve(CANVAS_ROOT, "src/layout"),
    "@widgets": path.resolve(CANVAS_ROOT, "src/widgets"),
    "@features": path.resolve(CANVAS_ROOT, "src/features"),
    "@design-system": path.resolve(CANVAS_ROOT, "src/design-system"),
  };
}

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: resolveTestAliases(),
  },
  test: {
    environment: TEST_ENVIRONMENT,
    include: TEST_INCLUDE_PATTERNS,
  },
});
