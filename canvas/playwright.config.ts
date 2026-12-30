// 配置 SmartDesktop Web 画布的 Playwright 业务 E2E 与可视化回归测试运行环境。
import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "@playwright/test";

const CANVAS_ROOT = path.dirname(fileURLToPath(import.meta.url)); // Web 画布工程根目录路径
const TEST_ROOT_DIR = "../tests"; // 跨端业务 E2E 与视觉回归测试根目录路径
const TEST_OUTPUT_DIR = "../test-results"; // 测试运行产物与失败追踪文件输出目录
const HTML_REPORT_DIR = "../playwright-report"; // Playwright HTML 测试报告输出目录
const TEST_SERVER_HOST = "127.0.0.1"; // 测试专用 Vite 服务监听主机地址
const TEST_SERVER_PORT = 5175; // 避免与本地开发冲突的独立测试服务端口
const TEST_BASE_URL = `http://${TEST_SERVER_HOST}:${TEST_SERVER_PORT}`; // Playwright 页面访问基准地址
const WEB_SERVER_COMMAND = `pnpm --dir . dev --host ${TEST_SERVER_HOST} --port ${TEST_SERVER_PORT} --strictPort`; // 启动独立测试画布服务的命令
const WEB_SERVER_TIMEOUT_MS = 60_000; // 等待测试画布开发服务就绪的最大毫秒数
const DEFAULT_BROWSER_NAME = "chromium" as const; // 默认使用的 Playwright 浏览器内核名称
const DEFAULT_VIEWPORT_WIDTH = 1440; // 默认 macOS 基准视口宽度像素值
const DEFAULT_VIEWPORT_HEIGHT = 900; // 默认 macOS 基准视口高度像素值
const DEVICE_SCALE_FACTOR = 2; // 模拟 Retina 屏幕清晰度的像素缩放倍率
const DEFAULT_REDUCED_MOTION = "reduce" as const; // 稳定截图对比所用的默认减弱动效模式
const DEFAULT_TIMEZONE_ID = "Asia/Shanghai"; // 与权威夹具一致的确定性浏览器时区标识
const DEFAULT_LOCALE = "zh-CN"; // 与中文文案渲染一致的确定性浏览器区域设置（确保 CI 英文宿主统一使用 PingFang SC）
const DEFAULT_TRACE_MODE = "on-first-retry" as const; // 仅在首次重试时采集追踪的策略
const HTML_REPORT_OPEN_MODE = "never" as const; // 测试结束后不自动弹窗打开报告的模式
const CI_RETRY_COUNT = 1; // CI 环境允许的失败重试次数
const LOCAL_RETRY_COUNT = 0; // 本地开发运行时的失败重试次数
const E2E_PROJECT_NAME = "e2e"; // 业务全链路 E2E 测试项目名称
const E2E_TEST_MATCH = "e2e/**/*.e2e.spec.ts"; // 业务全链路 E2E 用例文件匹配模式
const VISUAL_PROJECT_NAME = "visual"; // Apple Liquid Glass 视觉回归测试项目名称
const VISUAL_TEST_MATCH = "visual/specs/**/*.visual.spec.ts"; // 视觉回归用例文件匹配模式
const VISUAL_SNAPSHOT_TEMPLATE = "{testDir}/visual/baselines/{arg}{ext}"; // 视觉截图基线统一输出路径模板

/** 判断当前测试进程是否运行在 CI 环境中。 */
function isCiEnvironment(): boolean {
  return Boolean(process.env.CI);
}

export default defineConfig({
  testDir: TEST_ROOT_DIR,
  outputDir: TEST_OUTPUT_DIR,
  fullyParallel: true,
  forbidOnly: isCiEnvironment(),
  retries: isCiEnvironment() ? CI_RETRY_COUNT : LOCAL_RETRY_COUNT,
  reporter: [["list"], ["html", { open: HTML_REPORT_OPEN_MODE, outputFolder: HTML_REPORT_DIR }]],
  use: {
    browserName: DEFAULT_BROWSER_NAME,
    baseURL: TEST_BASE_URL,
    viewport: {
      width: DEFAULT_VIEWPORT_WIDTH,
      height: DEFAULT_VIEWPORT_HEIGHT,
    },
    deviceScaleFactor: DEVICE_SCALE_FACTOR,
    reducedMotion: DEFAULT_REDUCED_MOTION,
    timezoneId: DEFAULT_TIMEZONE_ID,
    locale: DEFAULT_LOCALE,
    trace: DEFAULT_TRACE_MODE,
  },
  webServer: {
    command: WEB_SERVER_COMMAND,
    url: TEST_BASE_URL,
    cwd: CANVAS_ROOT,
    reuseExistingServer: !isCiEnvironment(),
    timeout: WEB_SERVER_TIMEOUT_MS,
  },
  projects: [
    {
      name: E2E_PROJECT_NAME,
      testMatch: [E2E_TEST_MATCH],
    },
    {
      name: VISUAL_PROJECT_NAME,
      testMatch: [VISUAL_TEST_MATCH],
      snapshotPathTemplate: VISUAL_SNAPSHOT_TEMPLATE,
    },
  ],
});
