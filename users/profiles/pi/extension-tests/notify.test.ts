import assert from "node:assert/strict";
import test from "node:test";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { createNotifyExtension } from "../extensions/notify/index.ts";

test("OSC 777 alerts for blocking questions and settled interactive runs only", () => {
  const output: string[] = [];
  const ctx = { mode: "tui", cwd: "/work/ca;ke\x07\x1b", isIdle: () => false };
  type Handler = (event: object, context: typeof ctx) => void;
  const handlers = new Map<string, Handler>();
  createNotifyExtension((s) => output.push(s))({
    on: (name: string, handler: Handler) => handlers.set(name, handler),
  } as unknown as ExtensionAPI);

  const prompt = handlers.get("ui_prompt_start")!;
  const settled = handlers.get("agent_settled")!;
  prompt({ kind: "custom" }, ctx);
  settled({ aborted: false }, ctx);
  prompt({ kind: "custom" }, { ...ctx, isIdle: () => true });
  prompt({ kind: "select" }, { ...ctx, mode: "rpc" });
  settled({ aborted: true }, ctx);
  settled({ aborted: false }, { ...ctx, mode: "print" });
  assert.deepEqual(output, [
    "\x1b]777;notify;Pi — cake;Waiting for your input\x07",
    "\x1b]777;notify;Pi — cake;Ready for input\x07",
  ]);
});

test("unfocused panes mark questions and completion until acknowledged", () => {
  const output: string[] = [];
  const statuses: (string | undefined)[] = [];
  let input: ((data: string) => unknown) | undefined;
  const ctx = {
    mode: "tui", cwd: "/work/cake", isIdle: () => false,
    ui: {
      theme: { fg: (color: string, text: string) => `${color}:${text}` },
      setStatus: (_key: string, text?: string) => statuses.push(text),
      onTerminalInput(handler: typeof input) {
        input = handler;
        return () => { input = undefined; };
      },
    },
  };
  const handlers = new Map<string, (event: object, context: typeof ctx) => void>();
  createNotifyExtension((s) => output.push(s))({
    getSettings: () => ({ tuiMode: "regular" }),
    on: handlers.set.bind(handlers),
  } as unknown as ExtensionAPI);
  const emit = (name: string) => handlers.get(name)!({}, ctx);
  emit("session_start");
  assert.equal(output[0], "\x1b[?1004h");
  assert.equal(input!("x"), undefined);
  emit("agent_settled");
  assert.deepEqual(input!("\x1b[O"), { consume: true });
  emit("ui_prompt_start");
  assert.deepEqual(input!("\x1b[I"), { consume: true });
  emit("ui_prompt_end");
  input!("\x1b[O");
  emit("agent_settled");
  emit("session_shutdown");
  assert.equal(input, undefined);
  assert.equal(output.at(-1), "\x1b[?1004l");
  assert.deepEqual(statuses, ["warning:● Needs attention", undefined, "success:● Finished", undefined]);
  assert.deepEqual(output.filter((s) => s.includes("SetUserVar")), [
    "\x1b]1337;SetUserVar=PI_ALERT=cXVlc3Rpb24=\x07",
    "\x1b]1337;SetUserVar=PI_ALERT=\x07",
    "\x1b]1337;SetUserVar=PI_ALERT=ZmluaXNoZWQ=\x07",
    "\x1b]1337;SetUserVar=PI_ALERT=\x07",
  ]);
});
