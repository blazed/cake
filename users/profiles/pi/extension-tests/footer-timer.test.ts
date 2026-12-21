import { execFile } from "node:child_process";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import assert from "node:assert/strict";
import test from "node:test";
import { visibleWidth } from "@earendil-works/pi-tui";
import { collectUsage, readJjInfo, renderExtensionStatuses } from "../extensions/footer/index.ts";
import { cacheHitPercent } from "../extensions/footer/format.ts";
import { parseCommandCodeSnapshot } from "../extensions/footer/commandcode-usage.ts";
import { renderQuota } from "../extensions/footer/segments.ts";
import type { Theme } from "@earendil-works/pi-coding-agent";
import { createQuotaTracker } from "../extensions/footer/quota-tracker.ts";
import { createWorkingTimerExtension } from "../extensions/working-timer/index.ts";

const execFileAsync = promisify(execFile);

async function tick(): Promise<void> {
  await new Promise<void>((resolve) => setImmediate(resolve));
}

async function runJj(cwd: string, args: string[]): Promise<string> {
  const { stdout } = await execFileAsync("jj", args, { cwd, encoding: "utf8" });
  return stdout;
}

test("quota failures are negative-cached until the refresh interval", async () => {
  let now = 1_000;
  let calls = 0;
  let intervalCallback: (() => void) | undefined;
  const tracker = createQuotaTracker(
    async () => {
      calls++;
      return null;
    },
    () => {},
    {
      refreshIntervalMs: 60_000,
      now: () => now,
      setInterval: ((callback: () => void) => {
        intervalCallback = callback;
        return 1 as never;
      }) as unknown as typeof globalThis.setInterval,
      clearInterval: (() => {}) as typeof globalThis.clearInterval,
    },
  );

  tracker.setEnabled(true);
  await tick();
  tracker.setEnabled(true);
  tracker.setEnabled(true);
  await tick();
  assert.equal(calls, 1);

  now += 59_999;
  tracker.setEnabled(true);
  await tick();
  assert.equal(calls, 1);

  now += 1;
  intervalCallback?.();
  await tick();
  assert.equal(calls, 2);
  tracker.dispose();
});

test("disposing a quota tracker aborts its active request", async () => {
  let observedSignal: AbortSignal | undefined;
  const tracker = createQuotaTracker(
    (signal) => {
      observedSignal = signal;
      return new Promise(() => {});
    },
    () => {},
    {
      setInterval: (() => 1 as never) as typeof globalThis.setInterval,
      clearInterval: (() => {}) as typeof globalThis.clearInterval,
    },
  );
  tracker.setEnabled(true);
  await tick();
  assert.equal(observedSignal?.aborted, false);
  tracker.dispose();
  assert.equal(observedSignal?.aborted, true);
});

test("a cancelled quota request cannot wedge a re-enabled tracker", async () => {
  const signals: AbortSignal[] = [];
  const resolveReads: Array<() => void> = [];
  let calls = 0;
  const tracker = createQuotaTracker(
    (signal) => {
      calls++;
      signals.push(signal);
      return new Promise<null>((resolve) => resolveReads.push(() => resolve(null)));
    },
    () => {},
    {
      setInterval: (() => 1 as never) as typeof globalThis.setInterval,
      clearInterval: (() => {}) as typeof globalThis.clearInterval,
    },
  );

  tracker.setEnabled(true);
  await tick();
  tracker.setEnabled(false);
  tracker.setEnabled(true);
  await tick();
  assert.equal(calls, 2);
  assert.equal(signals[0]?.aborted, true);
  assert.equal(signals[1]?.aborted, false);

  resolveReads[0]?.();
  resolveReads[1]?.();
  await tick();
  tracker.dispose();
});

test("footer usage includes assistant, tool, compaction, and branch-summary entries", () => {
  const usage = (input: number, output: number, cacheRead: number, cacheWrite: number, cost: number) => ({
    input,
    output,
    cacheRead,
    cacheWrite,
    cost: { total: cost },
  });
  const entries = [
    { type: "message", message: { role: "assistant", usage: usage(1, 2, 3, 4, 0.1) } },
    { type: "message", message: { role: "toolResult", usage: usage(5, 6, 7, 8, 0.2) } },
    { type: "compaction", usage: usage(9, 10, 11, 12, 0.3) },
    { type: "branch_summary", usage: usage(13, 14, 15, 16, 0.4) },
    { type: "message", message: { role: "user" } },
  ];
  const totals = collectUsage({ sessionManager: { getEntries: () => entries } } as never);
  assert.deepEqual(totals, {
    input: 28,
    output: 32,
    cacheRead: 36,
    cacheWrite: 40,
    cost: 1.0,
  });
});

test("cache hit rate counts cached reads against the whole prompt", () => {
  assert.equal(cacheHitPercent(36, 40, 28), 35); // 36 / (36 + 40 + 28)
  assert.equal(cacheHitPercent(0, 40, 28), null);
  assert.equal(cacheHitPercent(10, 0, 0), 100);
  assert.equal(cacheHitPercent(10, 0, 90), 10);
});

test("Command Code credit windows map onto quota percent", () => {
  const snapshot = parseCommandCodeSnapshot({
    credits: { monthlyCredits: 10 },
    windowLimits: {
      fiveHour: { used: 2.5, cap: 10, resetAt: 1_700_000_000 },
      weekly: { used: 30, cap: 100, resetAt: 1_800_000_000 },
    },
  });

  assert.equal(snapshot?.limitName, "Command Code");
  assert.deepEqual(snapshot?.primary, {
    usedPercent: 25,
    windowDurationMins: 300,
    resetsAt: 1_700_000_000_000,
  });
  assert.equal(snapshot?.secondary?.usedPercent, 30);
  assert.equal(snapshot?.secondary?.windowDurationMins, 10_080);

  // Windows without a usable cap carry no percentage, so the segment is hidden.
  assert.equal(parseCommandCodeSnapshot({ windowLimits: { fiveHour: { used: 1, cap: 0 } } }), null);
  assert.equal(parseCommandCodeSnapshot({ windowLimits: {} }), null);
  assert.equal(parseCommandCodeSnapshot(null), null);
});

test("quota segment prefers the 5h window until it is used up", () => {
  const identity: Theme = new Proxy({} as Theme, {
    // Theme.fg(color, text) wraps text; strip it so assertions read the raw segment.
    get: () => (_color: string, text: string) => text,
  });
  const window = (usedPercent: number, windowDurationMins: number) => ({
    usedPercent,
    windowDurationMins,
    resetsAt: null,
  });
  const quota = (primary: ReturnType<typeof window>, secondary: ReturnType<typeof window>) => ({
    limitId: "commandcode",
    limitName: "Command Code",
    primary,
    secondary,
  });

  // 5h still has allowance even though weekly is closer to its cap.
  assert.equal(renderQuota(identity, quota(window(0.5, 300), window(6.6, 10_080))), "5h 99.5%");
  // Weekly takes over once the 5h window is exhausted.
  assert.equal(renderQuota(identity, quota(window(100, 300), window(6.6, 10_080))), "1w 93.4%");
  // Both exhausted: the longest window is shown.
  assert.equal(renderQuota(identity, quota(window(100, 300), window(100, 10_080))), "1w 0%");
  // A provider reporting only a weekly window still renders.
  assert.equal(renderQuota(identity, quota(window(0, 10_080), null as never)), "1w 100%");
  assert.equal(renderQuota(identity, null), null);
});

test("extension statuses are sorted, sanitized, and width-bounded", () => {
  const statuses = new Map([
    ["z", "last\nline"],
    ["a", "first\tstatus"],
  ]);
  const rendered = renderExtensionStatuses(statuses, 80, "...");
  assert.equal(rendered, "first status last line");
  assert.equal(visibleWidth(renderExtensionStatuses(statuses, 10, "...") ?? ""), 10);
});

test("JJ footer snapshots filesystem edits but reports only working-copy changes", async () => {
  const cwd = await mkdtemp(join(tmpdir(), "footer-jj-test-"));
  try {
    await runJj(cwd, ["git", "init"]);
    await writeFile(join(cwd, "tracked.txt"), "line\n");

    const current = await readJjInfo(cwd);
    assert.equal(current?.revset, "@");
    assert.equal(current?.added, 1);

    await runJj(cwd, ["describe", "@", "-m", "parent"]);
    await runJj(cwd, ["new", "-m", "child"]);
    const parent = await readJjInfo(cwd);
    assert.equal(parent?.revset, "@-");
    assert.equal(parent?.added, 0);
    assert.equal(parent?.deleted, 0);
  } finally {
    await rm(cwd, { recursive: true, force: true });
  }
});

test("JJ footer keeps an empty merge revision instead of mixing multiple parents", async () => {
  const cwd = await mkdtemp(join(tmpdir(), "footer-jj-merge-test-"));
  try {
    await runJj(cwd, ["git", "init"]);
    await runJj(cwd, ["new", "--no-edit", "@", "-m", "left"]);
    await runJj(cwd, ["new", "--no-edit", "@", "-m", "right"]);
    const children = (await runJj(cwd, [
      "log", "-r", "children(@)", "-G", "-T", 'change_id ++ "\\n"',
    ])).trim().split("\n");
    assert.equal(children.length, 2);
    await runJj(cwd, ["new", `change_id(${children[0]})`, `change_id(${children[1]})`, "-m", "merge"]);

    const merge = await readJjInfo(cwd);
    assert.equal(merge?.revset, "@");
  } finally {
    await rm(cwd, { recursive: true, force: true });
  }
});

test("working timer spans repeated agent starts and animates the title", () => {
  let now = 1_000;
  let intervalCallback: (() => void) | undefined;
  let titleWrites: string[] = [];
  let clears = 0;
  const handlers = new Map<string, (event: unknown, ctx: any) => void>();
  const messages: Array<string | undefined> = [];
  const widgets = new Map<string, unknown>();
  const pi = {
    on(name: string, handler: (event: unknown, ctx: any) => void) {
      handlers.set(name, handler);
    },
    getSessionName() {
      return "test";
    },
  };
  const ctx = {
    mode: "tui",
    ui: {
      setWorkingMessage(message?: string) {
        messages.push(message);
      },
      setWidget(key: string, widget: unknown) {
        widgets.set(key, widget);
      },
      setTitle(title: string) {
        titleWrites.push(title);
      },
    },
  };
  createWorkingTimerExtension({
    now: () => now,
    setInterval: ((callback: () => void) => {
      intervalCallback = callback;
      return 1 as never;
    }) as unknown as typeof globalThis.setInterval,
    clearInterval: (() => {
      clears++;
      intervalCallback = undefined;
    }) as typeof globalThis.clearInterval,
  })(pi as never);
  
  handlers.get("agent_start")?.({}, ctx);
  now = 5_000;
  handlers.get("agent_start")?.({}, ctx);
  intervalCallback?.();
  now = 7_000;
  handlers.get("agent_settled")?.({}, ctx);
  
  assert.equal(titleWrites[0]?.startsWith("⠋ π - test - "), true);
  assert.equal(titleWrites[1]?.startsWith("⠙ π - test - "), true);
  assert.equal(titleWrites[2]?.startsWith("π - test - "), true);
  assert.equal(messages.includes("Working... (4s)"), true);
  assert.equal(messages.at(-1), undefined);
  assert.equal(clears, 2);
  const widgetFactory = widgets.get("working-timer-summary") as (
    tui: unknown,
    theme: { fg: (_role: string, text: string) => string },
  ) => { render(width: number): string[] };
  const component = widgetFactory({}, { fg: (_role, text) => text });
  assert.deepEqual(component.render(80), ["Worked for 6s"]);
  
  now = 8_000;
  handlers.get("agent_start")?.({}, ctx);
  handlers.get("session_shutdown")?.({}, ctx);
  assert.equal(titleWrites[3]?.startsWith("⠋ π - test - "), true);
  assert.equal(titleWrites[4]?.startsWith("π - test - "), true);
  assert.equal(clears, 4);
  assert.equal(widgets.get("working-timer-summary"), undefined);
});

test("working timer ignores RPC mode", () => {
  let intervals = 0;
  let messages = 0;
  const handlers = new Map<string, (event: unknown, ctx: any) => void>();
  const pi = { on: (name: string, handler: (event: unknown, ctx: any) => void) => handlers.set(name, handler) };
  createWorkingTimerExtension({
    setInterval: (() => {
      intervals++;
      return 1 as never;
    }) as typeof globalThis.setInterval,
    clearInterval: (() => {}) as typeof globalThis.clearInterval,
  })(pi as never);
  handlers.get("agent_start")?.({}, {
    mode: "rpc",
    ui: { setWorkingMessage: () => messages++, setWidget: () => {} },
  });
  assert.equal(intervals, 0);
  assert.equal(messages, 0);
});

test("title tracks live subagents independently of coordinator timing", (t) => {
  t.mock.timers.enable({ apis: ["setInterval"] });
  const key = Symbol.for("pi-subagents/running-subagent-count");
  let count = 0;
  Reflect.set(globalThis, key, () => count);
  t.after(() => { Reflect.deleteProperty(globalThis, key); });

  const titles: string[] = [];
  const messages: Array<string | undefined> = [];
  const handlers = new Map<string, () => void>();
  const ctx = {
    mode: "tui",
    ui: {
      setTitle: (title: string) => titles.push(title),
      setWorkingMessage: (message?: string) => messages.push(message),
      setWidget() {},
    },
  };
  createWorkingTimerExtension()({
    on: (name: string, handler: (event: unknown, ctx: unknown) => void) =>
      handlers.set(name, () => handler({}, ctx)),
    getSessionName: () => "test",
  } as never);

  handlers.get("session_start")!();
  handlers.get("agent_start")!();
  count = 2;
  t.mock.timers.tick(80);
  assert.match(titles.at(-1)!, /\[2 agents\]$/);
  handlers.get("agent_settled")!();
  assert.equal(messages.at(-1), undefined);
  const before = titles.at(-1);
  t.mock.timers.tick(80);
  assert.notEqual(titles.at(-1), before);
  count = 1;
  t.mock.timers.tick(80);
  assert.match(titles.at(-1)!, /\[1 agent\]$/);

  handlers.get("agent_start")!();
  count = 0;
  t.mock.timers.tick(80);
  assert.match(titles.at(-1)!, /^\p{Script=Braille} π - test - /u);
  handlers.get("agent_settled")!();
  const idle = titles.at(-1);
  assert.match(idle!, /^π - test - /);

  count = 1; // Resume from the overlay while the coordinator is idle.
  t.mock.timers.tick(1000);
  assert.match(titles.at(-1)!, /\[1 agent\]$/);
  assert.equal(messages.at(-1), undefined);
  count = 0;
  t.mock.timers.tick(80);
  assert.equal(titles.at(-1), idle);
  count = 1;
  t.mock.timers.tick(1000);
  handlers.get("session_shutdown")!();
  assert.equal(titles.at(-1), idle);
  const writes = titles.length;
  t.mock.timers.tick(2000);
  assert.equal(titles.length, writes);
});
