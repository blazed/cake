import { basename } from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

type Alert = "question" | "finished";

export function createNotifyExtension(write: (sequence: string) => void = (s) => process.stdout.write(s)) {
  let focused = true;
  let pending: Alert | undefined;
  let unsubscribe: (() => void) | undefined;

  function setAlert(ctx: ExtensionContext, alert?: Alert): void {
    if (pending === alert) return;
    pending = alert;
    const value = Buffer.from(alert ?? "").toString("base64");
    write(`\x1b]1337;SetUserVar=PI_ALERT=${value}\x07`);
    const label = alert === "question"
      ? ctx.ui.theme.fg("warning", "● Needs attention")
      : alert === "finished" ? ctx.ui.theme.fg("success", "● Finished") : undefined;
    ctx.ui.setStatus("notify", label);
  }

  function notify(ctx: ExtensionContext, alert: Alert): void {
    if (ctx.mode !== "tui") return;
    // Keep terminal controls and OSC field separators out of the title.
    const project = basename(ctx.cwd).replace(/[;\p{Cc}]/gu, "");
    const title = project ? `Pi — ${project}` : "Pi";
    if (!focused) setAlert(ctx, alert);
    const message = alert === "question" ? "Waiting for your input" : "Ready for input";
    write(`\x1b]777;notify;${title};${message}\x07`);
  }

  return function notifyExtension(pi: ExtensionAPI): void {
    pi.on("session_start", (_event, ctx) => {
      // Fullscreen Pi owns and consumes focus reports before extensions see them.
      if (ctx.mode !== "tui" || pi.getSettings().tuiMode === "fullscreen") return;
      // shortcut-debt: Focus reports are transitions. If Pi is launched in a
      // background pane, query initial focus before relying on the first alert.
      focused = true;
      unsubscribe = ctx.ui.onTerminalInput((data) => {
        if (data !== "\x1b[I" && data !== "\x1b[O") return;
        focused = data === "\x1b[I";
        if (focused) setAlert(ctx);
        return { consume: true };
      });
      write("\x1b[?1004h");
    });
    pi.on("session_shutdown", (_event, ctx) => {
      if (!unsubscribe) return;
      setAlert(ctx);
      write("\x1b[?1004l");
      unsubscribe();
      unsubscribe = undefined;
    });
    pi.on("agent_start", (_event, ctx) => setAlert(ctx));
    pi.on("ui_prompt_end", (_event, ctx) => {
      if (pending === "question") setAlert(ctx);
    });
    // ask_user_question opens a custom prompt, just like other blocking dialogs.
    pi.on("ui_prompt_start", (_event, ctx) => {
      if (!ctx.isIdle()) notify(ctx, "question");
    });
    pi.on("agent_settled", (event, ctx) => {
      if (!event.aborted) notify(ctx, "finished");
    });
  };
}

export default createNotifyExtension();
