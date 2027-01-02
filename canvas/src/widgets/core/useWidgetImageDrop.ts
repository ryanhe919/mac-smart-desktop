// 封装桌面小组件接收 Finder 拖入图片文件的悬停轮廓态、全局防卡死清理与 Base64 编码回调 Hook。
import {
  type DragEvent,
  type DragEventHandler,
  useCallback,
  useEffect,
  useRef,
  useState,
} from "react";
import { WIDGET_CORE_CONSTANTS } from "./constants";

/** Finder 图片拖放处理器返回值集合。 */
export interface WidgetImageDropHandle {
  readonly isDropActive: boolean;
  readonly handleDragEnter: DragEventHandler<HTMLElement>;
  readonly handleDragOver: DragEventHandler<HTMLElement>;
  readonly handleDragLeave: DragEventHandler<HTMLElement>;
  readonly handleDrop: DragEventHandler<HTMLElement>;
}

/** 校验给定 MIME 类型字符串是否属于受支持的图片背景格式。 */
function isSupportedImageMime(mime: string): boolean {
  const lower = mime.toLowerCase();
  return WIDGET_CORE_CONSTANTS.DROP_IMAGE_MIMES.some((allowed) => allowed === lower);
}

/** 判断拖拽载荷是否包含本地文件，且已知 MIME 类型时包含受支持图片格式。 */
function hasPotentialImageFiles(event: DragEvent<HTMLElement>): boolean {
  const types = event.dataTransfer?.types;
  if (
    types === undefined ||
    !Array.from(types).includes(WIDGET_CORE_CONSTANTS.DATA_TRANSFER_FILES_TYPE)
  ) {
    return false;
  }
  const items = event.dataTransfer?.items;
  if (items === undefined || items.length === 0) {
    return true;
  }
  const fileItems = Array.from(items).filter((item) => item.kind === "file");
  if (fileItems.length === 0) {
    return true;
  }
  return fileItems.some((item) => item.type === "" || isSupportedImageMime(item.type));
}

/** 校验拖入文件是否为受支持的 PNG、JPG、WebP 或 HEIC 图片。 */
export function isSupportedBackdropImageFile(file: File): boolean {
  if (file.type !== "") {
    return isSupportedImageMime(file.type);
  }
  const lowerName = file.name.toLowerCase();
  return WIDGET_CORE_CONSTANTS.DROP_IMAGE_EXTENSIONS.some((ext) => lowerName.endsWith(ext));
}

/** 将用户拖入的本地图片文件异步读取为纯 Base64 字符串以透传原生预烘焙。 */
export function readImageFileAsBase64(file: File): Promise<string | null> {
  return new Promise((resolve) => {
    const reader = new FileReader();
    reader.onload = () => {
      if (typeof reader.result !== "string") {
        resolve(null);
        return;
      }
      const marker = WIDGET_CORE_CONSTANTS.DATA_URL_BASE64_MARKER;
      const idx = reader.result.indexOf(marker);
      resolve(idx >= 0 ? reader.result.slice(idx + marker.length) : null);
    };
    reader.onerror = () => resolve(null);
    reader.readAsDataURL(file);
  });
}

/** 监听窗口级 dragend、drop 与 blur 事件防止拖入轮廓高亮卡死。 */
function useWindowDragReset(isDropActive: boolean, resetDropState: () => void): void {
  useEffect(() => {
    if (!isDropActive) {
      return;
    }
    window.addEventListener("dragend", resetDropState);
    window.addEventListener("drop", resetDropState);
    window.addEventListener("blur", resetDropState);
    return () => {
      window.removeEventListener("dragend", resetDropState);
      window.removeEventListener("drop", resetDropState);
      window.removeEventListener("blur", resetDropState);
    };
  }, [isDropActive, resetDropState]);
}

/** 构造松手释放图片文件后的格式校验与回调派发处理器 Hook。 */
function useImageDropHandler(
  widgetId: string,
  onDropImage: ((widgetId: string, file: File) => void) | undefined,
  onNotifyToast: (message: string) => void,
  resetDropState: () => void,
): DragEventHandler<HTMLElement> {
  return useCallback(
    (event) => {
      const types = event.dataTransfer?.types;
      if (
        types === undefined ||
        !Array.from(types).includes(WIDGET_CORE_CONSTANTS.DATA_TRANSFER_FILES_TYPE)
      ) {
        return;
      }
      event.preventDefault();
      event.stopPropagation();
      resetDropState();
      const file = event.dataTransfer?.files?.[0];
      if (file === undefined || !isSupportedBackdropImageFile(file)) {
        onNotifyToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_INVALID_TOAST);
        return;
      }
      onDropImage?.(widgetId, file);
    },
    [widgetId, onDropImage, onNotifyToast, resetDropState],
  );
}

/** 管理单个小组件卡片拖入图片悬停反馈、窗口异常兜底清理与松手校验触发的 Hook。 */
export function useWidgetImageDrop(
  widgetId: string,
  onDropImage: ((widgetId: string, file: File) => void) | undefined,
  onNotifyToast: (message: string) => void,
): WidgetImageDropHandle {
  const [isDropActive, setIsDropActive] = useState<boolean>(false);
  const depthRef = useRef<number>(0);
  const resetDropState = useCallback((): void => {
    depthRef.current = 0;
    setIsDropActive(false);
  }, []);
  useWindowDragReset(isDropActive, resetDropState);
  const handleDragEnter: DragEventHandler<HTMLElement> = useCallback((event) => {
    if (!hasPotentialImageFiles(event)) {
      return;
    }
    event.preventDefault();
    depthRef.current += 1;
    setIsDropActive(true);
  }, []);
  const handleDragOver: DragEventHandler<HTMLElement> = useCallback((event) => {
    if (!hasPotentialImageFiles(event)) {
      return;
    }
    event.preventDefault();
    if (event.dataTransfer !== null) {
      event.dataTransfer.dropEffect = "copy";
    }
    setIsDropActive(true);
  }, []);
  const handleDragLeave: DragEventHandler<HTMLElement> = useCallback((event) => {
    if (!hasPotentialImageFiles(event)) {
      return;
    }
    depthRef.current = Math.max(0, depthRef.current - 1);
    if (depthRef.current === 0) {
      setIsDropActive(false);
    }
  }, []);
  const handleDrop = useImageDropHandler(widgetId, onDropImage, onNotifyToast, resetDropState);
  return { isDropActive, handleDragEnter, handleDragOver, handleDragLeave, handleDrop };
}
