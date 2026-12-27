/**
 * Working timer extension for Pi.
 *
 * Adds elapsed time to the TUI working message and shows a static marker in the
 * terminal title while the coordinator or its subagents are working.
 */

import { basename } from "node:path";
import type { ExtensionAPI, ExtensionContext, Theme } from "@earendil-works/pi-coding-agent";
import { truncateToWidth, type Component, type TUI } from "@earendil-works/pi-tui";

const SUMMARY_WIDGET_KEY = "working-timer-summary";

// Edxeth publishes this getter across extension module graphs (nested-lifecycle.ts).
const SUBAGENT_COUNT = Symbol.for("pi-subagents/running-subagent-count");

function runningSubagents(): number {
  const getCount = Reflect.get(globalThis, SUBAGENT_COUNT);
  const count = typeof getCount === "function" ? getCount() : 0;
  return Number.isSafeInteger(count) && count > 0 ? count : 0;
}

export interface WorkingTimerDependencies {
  now?: () => number;
  setInterval?: typeof globalThis.setInterval;
  clearInterval?: typeof globalThis.clearInterval;
}

export function formatElapsed(elapsedMs: number): string {
  const totalSeconds = Math.max(0, Math.floor(elapsedMs / 1000));
  const seconds = totalSeconds % 60;
  const totalMinutes = Math.floor(totalSeconds / 60);
  const minutes = totalMinutes % 60;
  const hours = Math.floor(totalMinutes / 60);

  if (hours > 0) return `${hours}h ${minutes}m ${seconds}s`;
  if (totalMinutes > 0) return `${totalMinutes}m ${seconds}s`;
  return `${seconds}s`;
}

function getBaseTitle(pi: Pick<ExtensionAPI, "getSessionName">): string {
  const cwd = basename(process.cwd());
  const session = pi.getSessionName();
  return session ? `π - ${session} - ${cwd}` : `π - ${cwd}`;
}

export function createWorkingTimerExtension(dependencies: WorkingTimerDependencies = {}) {
  const now = dependencies.now ?? Date.now;
  const startTimer = dependencies.setInterval ?? globalThis.setInterval;
  const stopTimer = dependencies.clearInterval ?? globalThis.clearInterval;
  let startedAt: number | null = null;
  let messageTimer: ReturnType<typeof setInterval> | null = null;
  let subagentTimer: ReturnType<typeof setInterval> | null = null;
  let lastCount = 0;

  const clearTimer = (): void => {
    if (messageTimer !== null) {
      stopTimer(messageTimer);
      messageTimer = null;
    }
  };

  const setMessage = (ctx: ExtensionContext): void => {
    if (ctx.mode !== "tui" || startedAt === null) return;
    // shortcut-debt: Avoid the "Working..." prefix until pi-tool-renderer fixes its alignment redraw loop.
    ctx.ui.setWorkingMessage(`Working (${formatElapsed(now() - startedAt)})`);
  };

  const updateTitle = (pi: ExtensionAPI, ctx: ExtensionContext, count = runningSubagents()): void => {
    lastCount = count;
    const marker = startedAt !== null || count > 0 ? "● " : "";
    const suffix = count ? ` [${count} agent${count === 1 ? "" : "s"}]` : "";
    ctx.ui.setTitle(`${marker}${getBaseTitle(pi)}${suffix}`);
  };

  const setWorkedSummary = (ctx: ExtensionContext, elapsedMs: number): void => {
    const label = `Worked for ${formatElapsed(elapsedMs)}`;
    ctx.ui.setWidget(SUMMARY_WIDGET_KEY, (_tui: TUI, theme: Theme): Component => ({
      render(width: number) {
        return [truncateToWidth(theme.fg("muted", label), width)];
      },
      invalidate() {},
    }));
  };

  const start = (pi: ExtensionAPI, ctx: ExtensionContext): void => {
    if (ctx.mode !== "tui") return;
    if (startedAt !== null) {
      setMessage(ctx);
      return;
    }

    ctx.ui.setWidget(SUMMARY_WIDGET_KEY, undefined);
    startedAt = now();
    setMessage(ctx);
    messageTimer = startTimer(() => setMessage(ctx), 1000);
    updateTitle(pi, ctx);
  };

  const stop = (pi: ExtensionAPI, ctx: ExtensionContext, shutdown: boolean): void => {
    const elapsedMs = startedAt === null ? null : now() - startedAt;
    clearTimer();
    startedAt = null;
    if (ctx.mode !== "tui") return;

    ctx.ui.setWorkingMessage();
    updateTitle(pi, ctx, shutdown ? 0 : runningSubagents());
    if (shutdown) ctx.ui.setWidget(SUMMARY_WIDGET_KEY, undefined);
    else if (elapsedMs !== null) setWorkedSummary(ctx, elapsedMs);
  };

  return function workingTimerExtension(pi: ExtensionAPI): void {
    // A resume from /subagents can start a child without a coordinator turn.
    pi.on("session_start", (_event, ctx) => {
      if (ctx.mode !== "tui" || typeof Reflect.get(globalThis, SUBAGENT_COUNT) !== "function") return;
      subagentTimer = startTimer(() => {
        const count = runningSubagents();
        if (count !== lastCount) updateTitle(pi, ctx, count);
      }, 1000);
      subagentTimer.unref();
    });
    pi.on("agent_start", (_event, ctx) => start(pi, ctx));
    pi.on("agent_settled", (_event, ctx) => stop(pi, ctx, false));
    pi.on("session_shutdown", (_event, ctx) => {
      if (subagentTimer !== null) stopTimer(subagentTimer);
      subagentTimer = null;
      stop(pi, ctx, true);
    });
  };
}

export default createWorkingTimerExtension();
