// 覆盖 useWidgetImageDrop 拖图校验与 useCardFlipAndTilt 翻转及倾斜状态机全分支测试。
import { POINTER_SPECULAR_CONSTANTS } from "@design-system/constants";
import { PLUGIN_INSPECTOR_CONSTANTS } from "@features/plugin-inspector/constants";
import { act, cleanup, renderHook } from "@testing-library/react";
import { WIDGET_CORE_CONSTANTS } from "@widgets/core/constants";
import { useCardFlipTransition, useInternalMicroTilt } from "@widgets/core/useCardFlipAndTilt";
import { isSupportedBackdropImageFile, useWidgetImageDrop } from "@widgets/core/useWidgetImageDrop";
import type { DragEvent } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";

const WIDGET_ID = "widget-drop-flip"; // 拖图与翻转测试目标小组件标识

/** 构造模拟的 React DragEvent 对象以覆盖文件拖拽与非文件拖拽路径。 */
function makeDragEvent(options: {
  types?: string[];
  files?: File[];
  nullTransfer?: boolean;
}): DragEvent<HTMLElement> {
  const transfer =
    options.nullTransfer === true
      ? null
      : {
          types: options.types ?? [],
          files: options.files ?? [],
          dropEffect: "none",
        };
  return {
    dataTransfer: transfer,
    preventDefault: vi.fn(),
    stopPropagation: vi.fn(),
  } as unknown as DragEvent<HTMLElement>;
}

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("useWidgetImageDrop 文件类型白名单与拖拽状态机全分支测试", () => {
  it("isSupportedBackdropImageFile 准确区分合法 MIME、合法后缀与非法文件格式", () => {
    expect(isSupportedBackdropImageFile(new File(["a"], "a.png", { type: "image/png" }))).toBe(
      true,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "a.jpg", { type: "image/jpeg" }))).toBe(
      true,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "a.webp", { type: "image/webp" }))).toBe(
      true,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "a.heic", { type: "image/heic" }))).toBe(
      true,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "a.heif", { type: "image/heif" }))).toBe(
      true,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "a.gif", { type: "image/gif" }))).toBe(
      false,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "a.svg", { type: "image/svg+xml" }))).toBe(
      false,
    );
    expect(isSupportedBackdropImageFile(new File(["a"], "PHOTO.HEIC", { type: "" }))).toBe(true);
    expect(isSupportedBackdropImageFile(new File(["a"], "cover.JPEG", { type: "" }))).toBe(true);
    expect(isSupportedBackdropImageFile(new File(["a"], "doc.pdf", { type: "" }))).toBe(false);
    expect(isSupportedBackdropImageFile(new File(["a"], "note.txt", { type: "text/plain" }))).toBe(
      false,
    );
  });

  it("非文件拖拽直接忽略，文件拖拽维护嵌套进出计数并在松手时校验合法图片与非法载荷", () => {
    const onDropImage = vi.fn();
    const onToast = vi.fn();
    const { result } = renderHook(() => useWidgetImageDrop(WIDGET_ID, onDropImage, onToast));

    const textEvent = makeDragEvent({ types: ["text/plain"] });
    const nullTransferEvent = makeDragEvent({ nullTransfer: true });
    act(() => {
      result.current.handleDragEnter(textEvent);
      result.current.handleDragOver(textEvent);
      result.current.handleDragLeave(textEvent);
      result.current.handleDrop(textEvent);
      result.current.handleDragEnter(nullTransferEvent);
    });
    expect(result.current.isDropActive).toBe(false);
    expect(onDropImage).not.toHaveBeenCalled();
    expect(onToast).not.toHaveBeenCalled();

    const enterEvent = makeDragEvent({ types: ["Files"] });
    const overEvent = makeDragEvent({ types: ["Files"] });
    act(() => {
      result.current.handleDragEnter(enterEvent);
      result.current.handleDragEnter(enterEvent);
      result.current.handleDragOver(overEvent);
    });
    expect(result.current.isDropActive).toBe(true);
    expect(overEvent.dataTransfer.dropEffect).toBe("copy");

    act(() => {
      result.current.handleDragLeave(makeDragEvent({ types: ["Files"] }));
    });
    expect(result.current.isDropActive).toBe(true);

    act(() => {
      result.current.handleDragLeave(makeDragEvent({ types: ["Files"] }));
    });
    expect(result.current.isDropActive).toBe(false);

    const emptyDrop = makeDragEvent({ types: ["Files"], files: [] });
    act(() => {
      result.current.handleDrop(emptyDrop);
    });
    expect(onToast).toHaveBeenCalledWith(WIDGET_CORE_CONSTANTS.DROP_IMAGE_INVALID_TOAST);
    expect(onDropImage).not.toHaveBeenCalled();

    const invalidFile = new File(["bad"], "script.sh", { type: "text/plain" });
    act(() => {
      result.current.handleDrop(makeDragEvent({ types: ["Files"], files: [invalidFile] }));
    });
    expect(onToast).toHaveBeenCalledTimes(2);

    const validFile = new File(["img"], "bg.png", { type: "image/png" });
    act(() => {
      result.current.handleDragEnter(makeDragEvent({ types: ["Files"] }));
      result.current.handleDrop(makeDragEvent({ types: ["Files"], files: [validFile] }));
    });
    expect(result.current.isDropActive).toBe(false);
    expect(onDropImage).toHaveBeenCalledWith(WIDGET_ID, validFile);
  });
});

describe("useCardFlipTransition 与 useInternalMicroTilt 状态机及资源清理测试", () => {
  it("useCardFlipTransition 覆盖常规 360ms 两段翻转、中途折返、reducedMotion 降级与卸载清理", () => {
    vi.useFakeTimers();
    const onSync = vi.fn();

    const { result, rerender, unmount } = renderHook(
      ({ wantBack, reduced }: { wantBack: boolean; reduced: boolean }) =>
        useCardFlipTransition(wantBack, reduced, onSync),
      { initialProps: { wantBack: false, reduced: false } },
    );

    expect(result.current.showBackFace).toBe(false);
    expect(result.current.flipStage).toBe("front");
    expect(result.current.isFlipping).toBe(false);

    rerender({ wantBack: true, reduced: false });
    expect(result.current.flipStage).toBe("out");
    expect(result.current.isFlipping).toBe(true);
    expect(onSync).toHaveBeenCalledTimes(1);

    act(() => {
      vi.advanceTimersByTime(PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_HALF_MS);
    });
    expect(result.current.showBackFace).toBe(true);
    expect(result.current.flipStage).toBe("in");

    act(() => {
      vi.advanceTimersByTime(
        PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_TOTAL_MS -
          PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_HALF_MS,
      );
    });
    expect(result.current.flipStage).toBe("back");
    expect(result.current.isFlipping).toBe(false);
    expect(onSync).toHaveBeenCalledTimes(2);

    rerender({ wantBack: false, reduced: true });
    expect(result.current.flipStage).toBe("out");
    act(() => {
      vi.advanceTimersByTime(Math.round(PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_REDUCED_MS / 2));
    });
    expect(result.current.showBackFace).toBe(false);
    expect(result.current.flipStage).toBe("in");

    rerender({ wantBack: true, reduced: true });
    expect(result.current.flipStage).toBe("out");
    unmount();
    act(() => {
      vi.advanceTimersByTime(PLUGIN_INSPECTOR_CONSTANTS.CARD_FLIP_TOTAL_MS * 2);
    });
    expect(onSync).toHaveBeenCalledTimes(4);
  });

  it("useInternalMicroTilt 覆盖激活倾斜计算、离场延迟释放、禁用立即清除、空 ref 容错与卸载清理", () => {
    vi.useFakeTimers();
    const div = document.createElement("div");
    const contentRef: { current: HTMLDivElement | null } = { current: div };

    const { result, rerender, unmount } = renderHook(
      ({ enabled }: { enabled: boolean }) => useInternalMicroTilt(contentRef, enabled),
      { initialProps: { enabled: true } },
    );

    act(() => {
      result.current.handlePointerTilt({ active: true, ratioX: 1, ratioY: 0 });
    });
    expect(result.current.isActiveLayer).toBe(true);
    expect(div.getAttribute("data-tilt-active")).toBe("true");
    expect(div.style.getPropertyValue("--sd-tilt-rx")).toBe(
      `${POINTER_SPECULAR_CONSTANTS.MAX_TILT_DEG.toFixed(2)}deg`,
    );
    expect(div.style.getPropertyValue("--sd-tilt-ry")).toBe(
      `${POINTER_SPECULAR_CONSTANTS.MAX_TILT_DEG.toFixed(2)}deg`,
    );

    act(() => {
      result.current.handlePointerTilt({
        active: false,
        ratioX: 0.5,
        ratioY: 0.5,
      });
    });
    expect(div.getAttribute("data-tilt-active")).toBeNull();
    expect(result.current.isActiveLayer).toBe(true);

    act(() => {
      result.current.handlePointerTilt({
        active: true,
        ratioX: 0.5,
        ratioY: 0.5,
      });
    });
    act(() => {
      vi.advanceTimersByTime(POINTER_SPECULAR_CONSTANTS.WILL_CHANGE_RELEASE_MS + 20);
    });
    expect(result.current.isActiveLayer).toBe(true);

    act(() => {
      result.current.handlePointerTilt({
        active: false,
        ratioX: 0.5,
        ratioY: 0.5,
      });
      result.current.handlePointerTilt({
        active: false,
        ratioX: 0.5,
        ratioY: 0.5,
      });
    });
    act(() => {
      vi.advanceTimersByTime(POINTER_SPECULAR_CONSTANTS.WILL_CHANGE_RELEASE_MS);
    });
    expect(result.current.isActiveLayer).toBe(false);

    rerender({ enabled: false });
    act(() => {
      result.current.handlePointerTilt({
        active: true,
        ratioX: 0.8,
        ratioY: 0.2,
      });
    });
    expect(div.getAttribute("data-tilt-active")).toBeNull();

    contentRef.current = null;
    act(() => {
      result.current.handlePointerTilt({
        active: true,
        ratioX: 0.2,
        ratioY: 0.8,
      });
    });
    unmount();
  });
});
