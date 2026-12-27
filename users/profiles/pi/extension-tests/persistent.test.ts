import assert from "node:assert/strict";
import test from "node:test";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import persistent from "../extensions/persistent/index.ts";

const model = { provider: "openai-codex", id: "gpt-6.3-astra" };
const payload = {
  model: model.id,
  reasoning: { effort: "medium", summary: "auto" },
  input: [
    { role: "user", content: "test" },
    { type: "configuration_update", reasoning: { effort: "high" } },
    { type: "function_call_output", output: "ok" },
  ],
};

function fixture(clockAvailable = true) {
  const events = new Map<string, Function>();
  let command: Function;
  let clock: Function;
  let status: string | undefined;
  let active = ["read"];
  const ctx = {
    model: { ...model },
    isIdle: () => true,
    ui: { setStatus: (_: string, text?: string) => { status = text; }, notify() {} },
  };
  persistent({
    registerCommand(_name, spec) { command = spec.handler; },
    registerTool(tool) { clock = tool.execute; },
    getAllTools: () => clockAvailable ? [{ name: "clock_curr_time" }] : [],
    getActiveTools: () => active,
    setActiveTools(names) { active = names; },
    on(name, handler) { events.set(name, handler); return () => {}; },
  } as ExtensionAPI);
  const emit = (name: string, event = {}) => events.get(name)!(event, ctx);
  return {
    ctx, emit, status: () => status, clock: () => clock(),
    toggle: (args = "") => command(args, ctx),
    request: () => emit("before_provider_request", { payload }),
    start() {
      const systemPromptOptions = { selectedTools: [...active] };
      emit("before_agent_start", { systemPromptOptions });
      return systemPromptOptions.selectedTools;
    },
  };
}

test("Persistent keeps one Astra budget through tool calls and retries, then renews and resets", async t => {
  t.mock.timers.enable({ apis: ["Date"], now: Date.UTC(2026, 0, 1) });
  const f = fixture();
  t.after(() => f.emit("session_shutdown"));
  await f.toggle();
  assert.deepEqual(f.start(), ["read", "clock_curr_time"]);
  assert.match(f.status()!, /24h 0m/);
  const first = f.request();
  assert.deepEqual(first.reasoning, { effort: "disabled", summary: "auto" });
  assert.equal(first.input[0].role, "developer");
  assert.match(first.input[0].content, /2026-01-02 00:00:00 UTC/);
  assert.deepEqual(first.input.slice(1), [payload.input[0], payload.input[2]]);
  assert.equal(payload.reasoning.effort, "medium");
  assert.equal(payload.input.length, 3);
  t.mock.timers.tick(3_600_000);
  assert.match((await f.clock()).content[0].text, /01:00:00 UTC/);
  f.start();
  assert.deepEqual(f.request(), first);
  t.mock.timers.tick(11 * 3_600_000);
  assert.match(f.request().input[0].content, /2026-01-02 12:00:00 UTC/);
  f.emit("agent_settled");
  assert.equal(f.status(), "Persistent");
  assert.equal(f.request(), undefined);
  t.mock.timers.tick(60_000);
  f.start();
  assert.match(f.request().input[0].content, /2026-01-02 12:01:00 UTC/);
  f.emit("agent_settled");
  await f.toggle();
  assert.deepEqual(f.start(), ["read"]);
  assert.equal(f.status(), undefined);
  assert.equal(f.request(), undefined);
});

test("Persistent stays off for other providers, excluded clocks and restored sessions", async () => {
  const excluded = fixture(false);
  await excluded.toggle("on");
  assert.deepEqual(excluded.start(), ["read"]);
  const f = fixture();
  f.ctx.model.provider = "openai";
  await f.toggle();
  assert.deepEqual(f.start(), ["read"]);
  f.ctx.model = model;
  assert.equal(f.request(), undefined);
  await f.toggle("on");
  f.start();
  f.emit("model_select", { model: { ...model, id: "other" } });
  assert.equal(f.request(), undefined);
  assert.deepEqual(f.start(), ["read"]);
  await f.toggle("on");
  f.start();
  f.emit("session_start");
  assert.deepEqual(f.start(), ["read"]);
  assert.equal(f.status(), undefined);
});
