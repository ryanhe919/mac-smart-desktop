// 验证 canvas.command 事件在 parseBridgeEvent 与命令载荷守卫唯一信任边界的正负向拦截行为。
import {
  BRIDGE_EVENT_TOPICS,
  CANVAS_COMMANDS,
  CANVAS_COMMAND_NAMES,
  isCanvasCommandName,
  isCanvasCommandPayload,
  parseBridgeEvent,
} from "@bridge/index";
import { describe, expect, it } from "vitest";
import { CANVAS_COMMAND_VALIDATOR_TEST_CONSTANTS as C } from "./constants";

describe("canvas.command trust-boundary validator", () => {
  it("accepts open_drawer and enter_edit_mode commands while rejecting unknown values", () => {
    expect(CANVAS_COMMAND_NAMES).toEqual([
      CANVAS_COMMANDS.OPEN_DRAWER,
      CANVAS_COMMANDS.ENTER_EDIT_MODE,
    ]);
    for (const command of CANVAS_COMMAND_NAMES) {
      expect(isCanvasCommandName(command)).toBe(true);
      expect(isCanvasCommandPayload({ command })).toBe(true);
      expect(
        parseBridgeEvent({
          kind: C.EVENT_KIND,
          topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
          payload: { command },
          ts: C.VALID_TS_MS,
        }),
      ).toEqual({
        kind: C.EVENT_KIND,
        topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
        payload: { command },
        ts: C.VALID_TS_MS,
      });
    }
    expect(isCanvasCommandName(C.INVALID_COMMAND)).toBe(false);
    expect(isCanvasCommandName("")).toBe(false);
    expect(isCanvasCommandName(null)).toBe(false);
    expect(isCanvasCommandName(C.NUMERIC_INVALID_COMMAND)).toBe(false);
  });

  it("rejects missing command, invalid enum, and extra payload fields", () => {
    const invalidPayloads: unknown[] = [
      null,
      [],
      {},
      { command: C.INVALID_COMMAND },
      { command: "" },
      { command: CANVAS_COMMANDS.OPEN_DRAWER, extra: C.EXTRA_KEY_VALUE },
      { command: CANVAS_COMMANDS.ENTER_EDIT_MODE, target: C.EXTRA_TARGET_VALUE },
    ];
    for (const payload of invalidPayloads) {
      expect(isCanvasCommandPayload(payload)).toBe(false);
      expect(
        parseBridgeEvent({
          kind: C.EVENT_KIND,
          topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
          payload,
          ts: C.VALID_TS_MS,
        }),
      ).toBeNull();
    }
  });

  it("rejects extra envelope fields, wrong kind, missing payload, and invalid timestamps", () => {
    const invalidEnvelopes: unknown[] = [
      {
        kind: C.EVENT_KIND,
        topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
        payload: { command: CANVAS_COMMANDS.OPEN_DRAWER },
        ts: C.VALID_TS_MS,
        extra: C.EXTRA_KEY_VALUE,
      },
      {
        kind: C.WRONG_KIND,
        topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
        payload: { command: CANVAS_COMMANDS.OPEN_DRAWER },
        ts: C.VALID_TS_MS,
      },
      {
        kind: C.EVENT_KIND,
        topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
        payload: { command: CANVAS_COMMANDS.ENTER_EDIT_MODE },
        ts: C.NEGATIVE_TS_MS,
      },
      {
        kind: C.EVENT_KIND,
        topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
        payload: { command: CANVAS_COMMANDS.ENTER_EDIT_MODE },
        ts: C.FLOAT_TS_MS,
      },
      {
        kind: C.EVENT_KIND,
        topic: BRIDGE_EVENT_TOPICS.CANVAS_COMMAND,
        ts: C.VALID_TS_MS,
      },
    ];
    for (const envelope of invalidEnvelopes) {
      expect(parseBridgeEvent(envelope)).toBeNull();
    }
  });
});
