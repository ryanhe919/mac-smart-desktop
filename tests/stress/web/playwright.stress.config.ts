// 配置 SmartDesktop Web 画布独立隔离的内存与稳定性压力测试 Playwright 运行环境。
import { defineConfig } from "@playwright/test";

const STRESS_WEB_ROOT = __dirname; // Web 隔离压力测试配置所在目录路径
const STRESS_TEST_DIR = "."; // 仅扫描隔离压测目录的测试根路径
const STRESS_TEST_MATCH = "**/*.stress.spec.ts"; // 隔离压力测试用例文件匹配模式
const STRESS_OUTPUT_DIR = "../../../test-results/stress"; // 隔离压力测试产物输出目录路径
const STRESS_SERVER_HOST = "127.0.0.1"; // 压测专用 Vite 服务监听主机地址
const STRESS_SERVER_PORT = 5176; // 独立于开发与常规 E2E 的压测 Vite 服务端口
const STRESS_BASE_URL = `http://${STRESS_SERVER_HOST}:${STRESS_SERVER_PORT}`; // Playwright 压测页面访问基准地址
const WEB_SERVER_COMMAND = `pnpm --dir ../../../canvas dev --host ${STRESS_SERVER_HOST} --port ${STRESS_SERVER_PORT} --strictPort`; // 启动独立压测画布服务的命令
const WEB_SERVER_TIMEOUT_MS = 60_000; // 等待压测画布开发服务就绪的最大毫秒数
const STRESS_TEST_TIMEOUT_MS = 300_000; // 单条高负载与长时内存压测用例的最大超时毫秒数
const STRESS_WORKER_COUNT = 1; // 串行执行压测避免并行噪声干扰内存净增测量的工作进程数
const STRESS_RETRY_COUNT = 0; // 压力测试不掩盖偶发退化的固定重试次数
const DEFAULT_BROWSER_NAME = "chromium" as const; // 压测使用的 Chromium 浏览器内核名称
const DEFAULT_VIEWPORT_WIDTH = 1440; // 压测默认 macOS 基准视口宽度像素值
const DEFAULT_VIEWPORT_HEIGHT = 900; // 压测默认 macOS 基准视口高度像素值
const DEVICE_SCALE_FACTOR = 2; // 压测模拟 Retina 屏幕的像素缩放倍率
const DEFAULT_REDUCED_MOTION = "reduce" as const; // 避免过渡动画拖慢高频压测循环的减弱动效模式
const DEFAULT_TRACE_MODE = "off" as const; // 关闭追踪采集避免额外缓冲干扰内存净增测量
const CHROMIUM_GC_FLAG = "--js-flags=--expose-gc"; // 允许压测脚本主动触发 GC 精准测量堆净增的启动参数
const STRESS_PROJECT_NAME = "stress"; // Web 隔离压力测试项目名称

/** 判断当前压测进程是否运行在 CI 环境中。 */
function isCiEnvironment(): boolean {
  return Boolean(process.env.CI);
}

export default defineConfig({
  testDir: STRESS_TEST_DIR,
  testMatch: [STRESS_TEST_MATCH],
  outputDir: STRESS_OUTPUT_DIR,
  timeout: STRESS_TEST_TIMEOUT_MS,
  fullyParallel: false,
  workers: STRESS_WORKER_COUNT,
  forbidOnly: isCiEnvironment(),
  retries: STRESS_RETRY_COUNT,
  reporter: [["list"]],
  use: {
    browserName: DEFAULT_BROWSER_NAME,
    baseURL: STRESS_BASE_URL,
    viewport: {
      width: DEFAULT_VIEWPORT_WIDTH,
      height: DEFAULT_VIEWPORT_HEIGHT,
    },
    deviceScaleFactor: DEVICE_SCALE_FACTOR,
    reducedMotion: DEFAULT_REDUCED_MOTION,
    trace: DEFAULT_TRACE_MODE,
    launchOptions: {
      args: [CHROMIUM_GC_FLAG],
    },
  },
  webServer: {
    command: WEB_SERVER_COMMAND,
    url: STRESS_BASE_URL,
    cwd: STRESS_WEB_ROOT,
    reuseExistingServer: !isCiEnvironment(),
    timeout: WEB_SERVER_TIMEOUT_MS,
  },
  projects: [
    {
      name: STRESS_PROJECT_NAME,
      testMatch: [STRESS_TEST_MATCH],
    },
  ],
});
