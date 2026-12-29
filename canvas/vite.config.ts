// 配置 SmartDesktop Web 画布的 Vite 构建、路径别名与开发服务。
import path from "node:path";
import { fileURLToPath } from "node:url";
import tailwindcss from "@tailwindcss/vite";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

const CANVAS_ROOT = path.dirname(fileURLToPath(import.meta.url)); // Web 画布工程根目录路径
const SHARED_ROOT = path.resolve(CANVAS_ROOT, "../shared"); // 跨端共享契约与测试夹具目录路径
const BUILD_OUT_DIR = "dist"; // 生产静态资源输出目录名
const BASE_PUBLIC_PATH = "./"; // 兼容 smartdesktop://app/ 的相对静态资源基准路径
const DEV_SERVER_HOST = "127.0.0.1"; // 本地开发服务监听地址
const DEV_SERVER_PORT = 5173; // 本地开发服务监听端口

/** 生成与 tsconfig 对齐的画布模块路径别名表。 */
function resolveCanvasAliases(): Record<string, string> {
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
  base: BASE_PUBLIC_PATH,
  plugins: [react(), tailwindcss()],
  resolve: {
    alias: resolveCanvasAliases(),
  },
  server: {
    host: DEV_SERVER_HOST,
    port: DEV_SERVER_PORT,
    fs: {
      allow: [CANVAS_ROOT, SHARED_ROOT],
    },
  },
  build: {
    outDir: BUILD_OUT_DIR,
    emptyOutDir: true,
  },
});
