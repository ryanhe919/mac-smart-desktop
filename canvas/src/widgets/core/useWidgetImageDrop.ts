// 封装桌面小组件接收 Finder 拖入图片文件的悬停轮廓态、类型安全校验与落盘回调 Hook。
import { type DragEvent, type DragEventHandler, useCallback, useRef, useState } from "react";
import { WIDGET_CORE_CONSTANTS } from "./constants";

/** Finder 图片拖放处理器返回值集合。 */
export interface WidgetImageDropHandle {
  readonly isDropActive: boolean;
  readonly handleDragEnter: DragEventHandler<HTMLElement>;
  readonly handleDragOver: DragEventHandler<HTMLElement>;
  readonly handleDragLeave: DragEventHandler<HTMLElement>;
  readonly handleDrop: DragEventHandler<HTMLElement>;
}

/** 判断拖拽载荷是否包含文件类型（Finder 本地文件拖入）。 */
function hasDraggedFiles(event: DragEvent<HTMLElement>): boolean {
  const types = event.dataTransfer?.types;
  if (types === undefined) {
    return false;
  }
  return Array.from(types).includes("Files");
}

/** 校验拖入文件是否为受支持的 PNG、JPG、WebP 或 HEIC 图片。 */
export function isSupportedBackdropImageFile(file: File): boolean {
  const mime = file.type.toLowerCase();
  if (mime.startsWith("image/")) {
    return (
      mime === "image/png" ||
      mime === "image/jpeg" ||
      mime === "image/webp" ||
      mime === "image/heic" ||
      mime === "image/heif"
    );
  }
  const lowerName = file.name.toLowerCase();
  return WIDGET_CORE_CONSTANTS.DROP_IMAGE_EXTENSIONS.some((ext) => lowerName.endsWith(ext));
}

/** 管理单个小组件卡片拖入图片悬停反馈与松手后图片校验触发的 Hook。 */
export function useWidgetImageDrop(
  widgetId: string,
  onDropImage: ((widgetId: string, file: File) => void) | undefined,
  onNotifyToast: (message: string) => void,
): WidgetImageDropHandle {
  const [isDropActive, setIsDropActive] = useState<boolean>(false);
  const depthRef = useRef<number>(0);

  const handleDragEnter: DragEventHandler<HTMLElement> = useCallback((event) => {
    if (!hasDraggedFiles(event)) {
      return;
    }
    event.preventDefault();
    depthRef.current += 1;
    setIsDropActive(true);
  }, []);

  const handleDragOver: DragEventHandler<HTMLElement> = useCallback((event) => {
    if (!hasDraggedFiles(event)) {
      return;
    }
    event.preventDefault();
    if (event.dataTransfer !== null) {
      event.dataTransfer.dropEffect = "copy";
    }
    setIsDropActive(true);
  }, []);

  const handleDragLeave: DragEventHandler<HTMLElement> = useCallback((event) => {
    if (!hasDraggedFiles(event)) {
      return;
    }
    depthRef.current = Math.max(0, depthRef.current - 1);
    if (depthRef.current === 0) {
      setIsDropActive(false);
    }
  }, []);

  const handleDrop: DragEventHandler<HTMLElement> = useCallback(
    (event) => {
      if (!hasDraggedFiles(event)) {
        return;
      }
      event.preventDefault();
      event.stopPropagation();
      depthRef.current = 0;
      setIsDropActive(false);
      const file = event.dataTransfer?.files?.[0];
      if (file === undefined || !isSupportedBackdropImageFile(file)) {
        onNotifyToast(WIDGET_CORE_CONSTANTS.DROP_IMAGE_INVALID_TOAST);
        return;
      }
      onDropImage?.(widgetId, file);
    },
    [widgetId, onDropImage, onNotifyToast],
  );

  return { isDropActive, handleDragEnter, handleDragOver, handleDragLeave, handleDrop };
}
