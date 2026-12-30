// 提供统一时长的瞬态操作微确认状态与定时复位能力，并在组件卸载时自动清理定时器。
import { useCallback, useEffect, useRef, useState } from "react";
import { SCHEMA_WIDGET_CONSTANTS } from "./constants";

/** 瞬态操作微确认 Hook 返回的状态与触发句柄。 */
export interface TransientFeedbackHandle {
  active: boolean;
  trigger: () => void;
}

/** 管理复制等即时操作后的限时翡翠绿对勾微确认状态。 */
export function useTransientFeedback(
  durationMs: number = SCHEMA_WIDGET_CONSTANTS.TRANSIENT_FEEDBACK_MS,
): TransientFeedbackHandle {
  const [active, setActive] = useState<boolean>(false);
  const timerRef = useRef<number | null>(null);

  useEffect(() => {
    return () => {
      if (timerRef.current !== null) {
        window.clearTimeout(timerRef.current);
      }
    };
  }, []);

  const trigger = useCallback((): void => {
    setActive(true);
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
    }
    timerRef.current = window.setTimeout(() => {
      timerRef.current = null;
      setActive(false);
    }, durationMs);
  }, [durationMs]);

  return { active, trigger };
}
