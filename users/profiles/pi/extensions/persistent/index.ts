import { Type } from "typebox";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const MODEL = "gpt-6.3-astra";
const CLOCK = "clock_curr_time";
const HOUR = 3_600_000;

// Codex 0.180 Astra persistent_turn_budget, with Pi's flat function name.
const instructions = `Be extremely persistent. Use your 24-hour time budget fully to produce the best answer you can. Keep improving and verifying your work before submitting your final answer.

Before ending your turn, ask yourself what you would do next if the user simply replied “keep going.” If that would meaningfully improve, complete, or verify the requested result and is within scope, do it now and reassess.

You will be given a deadline to complete your task. Make sure to be as thorough as possible within that time budget. You can use ${CLOCK} to check current time after long periods of thinking.`;

function supported(model: ExtensionContext["model"]): boolean {
  return model?.provider === "openai-codex" && model.id === MODEL;
}

function utc(ms: number): string {
  return new Date(ms).toISOString().slice(0, 19).replace("T", " ") + " UTC";
}

interface InputItem {
  role?: string;
  type?: string;
  reasoning?: { effort?: string };
}

export default function persistent(pi: ExtensionAPI) {
  let enabled = false;
  let deadline: number | undefined;
  let timer: ReturnType<typeof setInterval> | undefined;

  function status(ctx: ExtensionContext) {
    const minutes = deadline === undefined ? 0 : Math.max(0, Math.ceil((deadline - Date.now()) / 60_000));
    const remaining = deadline === undefined ? "" : ` · ${Math.floor(minutes / 60)}h ${minutes % 60}m left`;
    ctx.ui.setStatus("persistent", enabled ? `Persistent${remaining}` : undefined);
  }

  function reset(ctx: ExtensionContext) {
    clearInterval(timer);
    timer = undefined;
    deadline = undefined;
    status(ctx);
  }

  function disable(ctx: ExtensionContext) {
    enabled = false;
    reset(ctx);
  }

  pi.registerTool({
    name: CLOCK,
    label: "Current time",
    defaultActive: false,
    description: "Read the current UTC time to check the task deadline.",
    parameters: Type.Object({}),
    async execute() {
      return { content: [{ type: "text", text: `It is ${utc(Date.now())}.` }], details: {} };
    },
  });

  pi.registerCommand("persistent", {
    description: "Toggle Codex Astra Persistent mode for this session. Usage: /persistent [on|off]",
    async handler(args, ctx) {
      const action = args.trim().toLowerCase() || (enabled ? "off" : "on");
      if (action !== "on" && action !== "off") return ctx.ui.notify("Usage: /persistent [on|off]", "warning");
      if (!ctx.isIdle()) return ctx.ui.notify("Wait for the current task to finish first.", "warning");
      if (action === "off") return disable(ctx);
      if (!supported(ctx.model)) return ctx.ui.notify(`Persistent requires openai-codex/${MODEL}.`, "warning");
      if (!pi.getAllTools().some(tool => tool.name === CLOCK && tool.exposure !== "hidden")) {
        return ctx.ui.notify(`Persistent requires the ${CLOCK} tool.`, "warning");
      }
      enabled = true;
      status(ctx);
    },
  });

  pi.on("session_start", (_, ctx) => disable(ctx));
  pi.on("session_shutdown", (_, ctx) => disable(ctx));
  pi.on("model_select", (event, ctx) => {
    if (enabled && !supported(event.model)) disable(ctx);
  });
  pi.on("before_agent_start", (event, ctx) => {
    const tools = event.systemPromptOptions.selectedTools;
    if (!enabled || !supported(ctx.model)) {
      // Resume and /tree can restore this tool. Removing it via setActiveTools
      // would also discard unrelated restored tools still connecting.
      if (tools.includes(CLOCK)) event.systemPromptOptions.selectedTools = tools.filter(name => name !== CLOCK);
      return;
    }
    const active = pi.getActiveTools();
    if (!active.includes(CLOCK)) pi.setActiveTools([...active, CLOCK]);
    if (!tools.includes(CLOCK)) tools.push(CLOCK);
    if (deadline !== undefined) return;
    deadline = Date.now() + 24 * HOUR;
    status(ctx);
    timer = setInterval(() => status(ctx), 60_000);
    timer.unref();
  });
  pi.on("agent_settled", (_, ctx) => {
    if (enabled) reset(ctx);
  });

  pi.on("before_provider_request", (event, ctx) => {
    if (deadline === undefined || !supported(ctx.model)) return;
    const body = event.payload as { model: string; input: InputItem[]; reasoning?: object };
    if (body.model !== MODEL || !Array.isArray(body.input)) return;
    const now = Date.now();
    if (deadline - now <= 12 * HOUR) {
      deadline = now + 24 * HOUR;
      status(ctx);
    }
    // Pi replays thinking-level switches in addition to the top-level effort.
    const input = body.input.filter(item => item.type !== "configuration_update" || !item.reasoning?.effort);
    let index = input.length;
    while (index > 0 && input[index - 1].role !== "user") index--;
    // Keep the prefix stable over tool continuations and out of the saved transcript.
    const guidance = { role: "developer", content: `${instructions}\n\nThe task deadline is ${utc(deadline)}.` };
    input.splice(index ? index - 1 : input.length, 0, guidance);
    return { ...body, input, reasoning: { ...body.reasoning, effort: "disabled" } };
  });
}
