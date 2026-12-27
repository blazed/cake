/**
 * Footer extension for Pi.
 *
 * Replaces the built-in footer with a custom layout:
 *   Left:  MODEL | think LEVEL | VCS_BRANCH +add -del
 *   Right: DIRECTORY | tok TOKENS | cache HIT% | $COST | PROVIDER quota availability
 *
 * Supports jj (Jujutsu) and git VCS backends (auto-detected).
 */

import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { AgentMessage } from "@earendil-works/pi-agent-core";
import type {
  ExtensionAPI,
  ExtensionContext,
  ReadonlyFooterDataProvider,
  Theme,
} from "@earendil-works/pi-coding-agent";
import { truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";
import { createCodexQuotaTracker, type QuotaTracker } from "./codex-usage.ts";
import { createCommandCodeQuotaTracker } from "./commandcode-usage.ts";
import { cacheHitPercent } from "./format.ts";
import {
  renderCache,
  renderCost,
  renderDirectory,
  renderModel,
  renderProviderContext,
  renderQuota,
  renderThinking,
  renderTokens,
  renderVcs,
  type VcsInfo,
} from "./segments.ts";

// ── Constants ───────────────────────────────────────────────

const JJ_TIMEOUT_MS = 1_500;
const GIT_TIMEOUT_MS = 2_000;
const VCS_CACHE_TTL_MS = 2_000;

const execFileAsync = promisify(execFile);

// ── Types ───────────────────────────────────────────────────

interface UsageTotals {
  input: number;
  output: number;
  cacheRead: number;
  cacheWrite: number;
  cost: number;
}

interface UsageLike {
  input?: number;
  output?: number;
  cacheRead?: number;
  cacheWrite?: number;
  cost?: { total?: number };
}

interface VcsCache {
  cwd: string;
  info: VcsInfo | null;
  lastRefresh: number;
  inFlight: boolean;
  generation: number;
  disposed: boolean;
}

function createVcsCache(cwd: string): VcsCache {
  return { cwd, info: null, lastRefresh: 0, inFlight: false, generation: 0, disposed: false };
}

function invalidateVcs(cache: VcsCache | undefined): void {
  if (!cache) return;
  cache.lastRefresh = 0;
  cache.generation++;
}

function addUsage(totals: UsageTotals, usage: UsageLike | undefined): void {
  if (!usage) return;
  totals.input += usage.input ?? 0;
  totals.output += usage.output ?? 0;
  totals.cacheRead += usage.cacheRead ?? 0;
  totals.cacheWrite += usage.cacheWrite ?? 0;
  totals.cost += usage.cost?.total ?? 0;
}

/** Collect billed usage from every persisted session entry, matching Pi's footer semantics. */
export function collectUsage(ctx: Pick<ExtensionContext, "sessionManager">): UsageTotals {
  const totals: UsageTotals = { input: 0, output: 0, cacheRead: 0, cacheWrite: 0, cost: 0 };
  try {
    for (const entry of ctx.sessionManager.getEntries()) {
      if (entry.type === "message") {
        const message = entry.message as AgentMessage & { usage?: UsageLike };
        if (message.role === "assistant" || message.role === "toolResult") addUsage(totals, message.usage);
      } else if ((entry.type === "branch_summary" || entry.type === "compaction") && entry.usage) {
        addUsage(totals, entry.usage);
      }
    }
  } catch {
    // Defensive: session iteration can fail while a session is being replaced.
  }
  return totals;
}

// ── VCS helpers ─────────────────────────────────────────────

interface DiffStat {
  files: number;
  insertions: number;
  deletions: number;
}

export function parseDiffStat(raw: string): DiffStat {
  const summary = raw.trim().split("\n").at(-1) ?? "";
  const files = Number(summary.match(/(\d+) files? changed/)?.[1] ?? 0);
  const insertions = Number(summary.match(/(\d+) insertions?\(\+\)/)?.[1] ?? 0);
  const deletions = Number(summary.match(/(\d+) deletions?\(-\)/)?.[1] ?? 0);
  return { files, insertions, deletions };
}

/** Run a VCS command asynchronously; returns stdout (empty string on any failure). */
async function runVcs(cmd: string, args: string[], cwd: string, timeout: number): Promise<string> {
  try {
    const { stdout } = await execFileAsync(cmd, args, {
      cwd,
      timeout,
      windowsHide: true,
      maxBuffer: 1024 * 1024,
    });
    return stdout ?? "";
  } catch {
    return "";
  }
}

/** Detect whether cwd is inside a jj repository. */
async function isJjRepo(cwd: string): Promise<boolean> {
  return (await runVcs("jj", ["--ignore-working-copy", "root"], cwd, JJ_TIMEOUT_MS)).trim().length > 0;
}

/** Read jj VCS info. Returns null when not in a jj repo. */
export async function readJjInfo(cwd: string): Promise<VcsInfo | null> {
  if (!(await isJjRepo(cwd))) return null;
  // Snapshot at most once per cache refresh so filesystem edits are current;
  // all formatting queries below remain read-only against that snapshot.
  await runVcs("jj", ["status"], cwd, JJ_TIMEOUT_MS);
  const runJj = (args: string[]) => runVcs("jj", ["--ignore-working-copy", ...args], cwd, JJ_TIMEOUT_MS);

  // Prefer the meaningful parent for a single-parent empty working copy. An
  // empty merge has multiple @- revisions, so keep @ to avoid mixing one
  // displayed parent identity with aggregate multi-parent diff statistics.
  const currentState = await runJj([
    "log", "-r", "@", "--no-graph", "-T", 'if(empty, "empty", "nonempty") ++ "\\t" ++ parents.len()',
  ]);
  const [emptyState = "", parentCountText = "0"] = currentState.trim().split("\t");
  const useParent = emptyState === "empty" && Number.parseInt(parentCountText, 10) === 1;
  const revset: "@" | "@-" = useParent ? "@-" : "@";

  // Get revision info
  const logOutput = await runJj([
    "log", "-r", revset, "--no-graph", "-T",
    'change_id.short() ++ "\\n" ++ commit_id.short() ++ "\\n" ++ description.first_line() ++ "\\n" ++ bookmarks.join(" ") ++ "\\n"',
  ]);
  if (!logOutput) return null;

  const [changeId = "?", _commitId = "?", _description = "", bookmarkLine = ""] = logOutput.split("\n");

  // Check for conflicts
  const conflictText = await runJj([
    "log", "-r", `conflicts() & ${revset}`, "--no-graph", "-T", "change_id.short()",
  ]);
  const hasConflict = conflictText.trim().length > 0;

  // Diff stats always describe the working copy. The displayed revision may be
  // @- when @ is empty, but diffing @- would show the parent's committed patch.
  const diff = parseDiffStat(await runJj(["diff", "-r", "@", "--stat"]));

  const bookmarks = bookmarkLine.trim().split(/\s+/).filter(Boolean);
  const branch = bookmarks.length > 0 ? bookmarks[0] : changeId.slice(0, 8);

  return {
    type: "jj",
    branch,
    changeId: changeId.trim() || "?",
    revset,
    added: diff.insertions,
    deleted: diff.deletions,
    hasConflict,
  };
}

export function parseNumstat(output: string): { added: number; deleted: number } {
  let added = 0;
  let deleted = 0;
  for (const line of output.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    const [a, d] = trimmed.split(/\s+/, 3);
    added += Number.parseInt(a ?? "0", 10) || 0;
    deleted += Number.parseInt(d ?? "0", 10) || 0;
  }
  return { added, deleted };
}

/** Read git VCS info via git branch + diff. */
async function readGitInfo(cwd: string, footerData: ReadonlyFooterDataProvider): Promise<VcsInfo | null> {
  const branch = footerData.getGitBranch();
  if (!branch) return null;
  const runGit = (args: string[]) => runVcs("git", args, cwd, GIT_TIMEOUT_MS);

  const numstat = await runGit(["diff", "--numstat", "--no-renames", "HEAD", "--"]);
  if (!numstat.trim()) {
    // Try staged + unstaged separately
    const s = parseNumstat(await runGit(["diff", "--cached", "--numstat", "--no-renames", "--"]));
    const u = parseNumstat(await runGit(["diff", "--numstat", "--no-renames", "--"]));
    return { type: "git", branch, added: s.added + u.added, deleted: s.deleted + u.deleted };
  }

  const { added, deleted } = parseNumstat(numstat);
  return { type: "git", branch, added, deleted };
}

/** Refresh a component-scoped VCS cache without blocking render(). */
function refreshVcs(
  cache: VcsCache,
  cwd: string,
  footerData: ReadonlyFooterDataProvider,
  requestRender: () => void,
): void {
  if (cache.disposed || Date.now() - cache.lastRefresh < VCS_CACHE_TTL_MS || cache.inFlight) return;
  if (cache.cwd !== cwd) {
    cache.cwd = cwd;
    cache.info = null;
    invalidateVcs(cache);
  }
  cache.inFlight = true;
  const generation = cache.generation;
  void (async () => {
    try {
      const info = (await readJjInfo(cwd)) ?? (await readGitInfo(cwd, footerData));
      if (!cache.disposed && cache.generation === generation && cache.cwd === cwd) cache.info = info;
    } finally {
      cache.lastRefresh = cache.generation === generation ? Date.now() : 0;
      cache.inFlight = false;
      if (!cache.disposed) requestRender();
    }
  })();
}

// ── Provider-label helper ───────────────────────────────────

const KNOWN_PROVIDER_LABELS: Record<string, string> = {
  anthropic: "Anthropic",
  openai: "OpenAI",
  "openai-codex": "OpenAI Codex",
  commandcode: "Command Code",
  google: "Google",
  deepseek: "DeepSeek",
  xai: "xAI",
  groq: "Groq",
  openrouter: "OpenRouter",
  mistralai: "MistralAI",
};

/** Resolve a provider name to a short display label. */
function providerLabel(provider: string | undefined): string | undefined {
  if (!provider) return undefined;
  return KNOWN_PROVIDER_LABELS[provider] ?? provider;
}

function getModelProvider(model: { id?: string; provider?: string } | undefined): string | undefined {
  return (
    model?.provider ??
    (model?.id?.includes("/") ? model.id.slice(0, model.id.indexOf("/")) : undefined)
  )?.toLowerCase();
}

/** Return true when the active model uses ChatGPT Codex subscription auth. */
function isOpenAICodexModel(model: { id?: string; provider?: string } | undefined): boolean {
  const provider = getModelProvider(model);
  return provider === "openai-codex" || /^openai-codex-\d+$/.test(provider ?? "");
}

/** Return true when the active model uses the Command Code provider. */
function isCommandCodeModel(model: { id?: string; provider?: string } | undefined): boolean {
  return getModelProvider(model) === "commandcode";
}

// ── Footer line builder ─────────────────────────────────────

/** One provider quota source, enabled only while its provider is the active model. */
interface QuotaTrackerSelection {
  tracker: QuotaTracker;
  isActive: (model: { id?: string; provider?: string } | undefined) => boolean;
}

function buildLine(
  theme: Theme,
  ctx: ExtensionContext,
  pi: ExtensionAPI,
  footerData: ReadonlyFooterDataProvider,
  vcsCache: VcsCache,
  quotaTrackers: readonly QuotaTrackerSelection[],
  width: number,
  requestRender: () => void,
): string {
  if (width <= 0) return "";

  // Kick a background VCS refresh if stale (non-blocking; render uses the cache).
  refreshVcs(vcsCache, ctx.cwd, footerData, requestRender);

  // Collect usage data
  const usage = collectUsage(ctx);
  const totalTokens = usage.input + usage.output + usage.cacheRead + usage.cacheWrite;
  const contextUsage = ctx.getContextUsage();
  const modelId = ctx.model?.id;
  const modelProvider = ctx.model?.provider;
  const thinkingLevel = footerData.getExtensionStatuses().has("persistent") ? undefined : pi.getThinkingLevel();
  const typedModel = ctx.model as { id?: string; provider?: string } | undefined;
  let activeQuotaTracker: QuotaTracker | null = null;
  for (const selection of quotaTrackers) {
    const active = selection.isActive(typedModel);
    selection.tracker.setEnabled(active);
    if (active) activeQuotaTracker = selection.tracker;
  }

  // ── Left segments ──
  const left: string[] = [];

  const modelSeg = renderModel(theme, modelId, modelProvider);
  if (modelSeg) left.push(modelSeg);

  const thinkSeg = renderThinking(theme, thinkingLevel);
  if (thinkSeg) left.push(thinkSeg);

  const vcsSeg = renderVcs(theme, vcsCache.info);
  if (vcsSeg) left.push(vcsSeg);

  // ── Right segments ──
  const right: string[] = [];

  const directorySeg = renderDirectory(theme, ctx.cwd);
  if (directorySeg) right.push(directorySeg);

  const tokensSeg = renderTokens(theme, totalTokens);
  if (tokensSeg) right.push(tokensSeg);

  const cacheSeg = renderCache(
    theme,
    cacheHitPercent(usage.cacheRead, usage.cacheWrite, usage.input),
  );
  if (cacheSeg) right.push(cacheSeg);

  const costSeg = renderCost(theme, usage.cost);
  if (costSeg) right.push(costSeg);

  let quotaSeg: string | null = null;
  const quota = activeQuotaTracker?.getSnapshot() ?? null;
  if (quota) {
    quotaSeg = renderQuota(theme, {
      limitId: quota.limitId,
      limitName: quota.limitName,
      primary: quota.primary,
      secondary: quota.secondary,
    });
  }

  const pLabel = providerLabel(modelProvider);
  const provCtxSeg = renderProviderContext(
    theme,
    pLabel,
    contextUsage?.tokens ?? null,
    contextUsage?.contextWindow ?? 0,
    quotaSeg,
  );
  if (provCtxSeg) right.push(provCtxSeg);

  // ── Assemble ──
  const sep = ` ${theme.fg("border", "|")} `;

  const leftFiltered = left.filter(Boolean);
  const rightFiltered = right.filter(Boolean);

  if (rightFiltered.length === 0) {
    return truncateToWidth(leftFiltered.join(sep), width);
  }

  const leftText = leftFiltered.join(sep);
  const rightText = rightFiltered.join(sep);
  const usedWidth = visibleWidth(leftText) + visibleWidth(sep) + visibleWidth(rightText);
  const paddingWidth = width - usedWidth;

  if (paddingWidth <= 0) {
    // Not enough room for extra padding – truncate combined.
    return truncateToWidth(leftText + sep + rightText, width);
  }

  const padding = " ".repeat(paddingWidth);
  return truncateToWidth(leftText + padding + sep + rightText, width);
}

export function renderExtensionStatuses(
  statuses: ReadonlyMap<string, string>,
  width: number,
  ellipsis: string,
): string | undefined {
  if (statuses.size === 0 || width <= 0) return undefined;
  const line = Array.from(statuses.entries())
    .sort(([left], [right]) => left.localeCompare(right))
    .map(([, text]) => text.replace(/[\r\n\t]/g, " ").replace(/ +/g, " ").trim())
    .filter(Boolean)
    .join(" ");
  return line ? truncateToWidth(line, width, ellipsis) : undefined;
}

// ── Extension factory ───────────────────────────────────────

export default function footerExtension(pi: ExtensionAPI): void {
  let activationCount = 0;
  let enabled = false;
  let activeVcsCache: VcsCache | undefined;

  /** Activate the footer for a TUI session context. */
  const activateFooter = (ctx: ExtensionContext): void => {
    if (ctx.mode !== "tui") return;

    enabled = true;
    const vcsCache = createVcsCache(ctx.cwd);
    activeVcsCache = vcsCache;

    ctx.ui.setFooter((tui, theme, footerData) => {
      const requestRender = () => tui.requestRender();
      const unsubscribeBranchChange = footerData.onBranchChange(() => {
        invalidateVcs(vcsCache);
        requestRender();
      });

      const quotaTrackers: QuotaTrackerSelection[] = [
        {
          tracker: createCodexQuotaTracker(ctx, requestRender),
          isActive: isOpenAICodexModel,
        },
        {
          tracker: createCommandCodeQuotaTracker(ctx, requestRender),
          isActive: isCommandCodeModel,
        },
      ];

      const component = {
        invalidate() {
          invalidateVcs(vcsCache);
        },
        render(width: number): string[] {
          const mainLine = buildLine(
            theme,
            ctx,
            pi,
            footerData,
            vcsCache,
            quotaTrackers,
            width,
            requestRender,
          );
          const statusLine = renderExtensionStatuses(
            footerData.getExtensionStatuses(),
            width,
            theme.fg("dim", "..."),
          );
          return statusLine ? [mainLine, statusLine] : [mainLine];
        },
        dispose() {
          vcsCache.disposed = true;
          invalidateVcs(vcsCache);
          if (activeVcsCache === vcsCache) activeVcsCache = undefined;
          unsubscribeBranchChange();
          for (const { tracker } of quotaTrackers) tracker.dispose();
        },
      };
      return component;
    });

    // Notify on first activation
    if (activationCount === 0) {
      ctx.ui.notify("footer active", "info");
    }
    activationCount++;
  };

  // ── Event handlers ──

  pi.on("session_start", (_event, ctx) => {
    activateFooter(ctx);
  });


  pi.on("tool_execution_end", (event, _ctx) => {
    if (["bash", "edit", "write"].includes(event.toolName)) invalidateVcs(activeVcsCache);
  });

  // ── Commands ──

  pi.registerCommand("footer", {
    description: "Toggle custom footer or show status. Usage: /footer [on|off|status]",
    handler: async (args: string, ctx) => {
      const sub = args.trim().toLowerCase() || "status";

      if (sub === "status") {
        ctx.ui.notify(enabled ? "Custom footer active" : "Custom footer disabled", "info");
      } else if (sub === "off") {
        enabled = false;
        ctx.ui.setFooter(undefined);
        ctx.ui.notify("Footer: default restored", "info");
      } else if (sub === "on") {
        if (ctx.mode !== "tui") {
          ctx.ui.notify("Footer: custom footer is available only in TUI mode", "warning");
          return;
        }
        activateFooter(ctx);
        ctx.ui.notify("Footer: custom activated", "info");
      } else {
        ctx.ui.notify(`Footer: unknown subcommand "${sub}". Use on|off|status.`, "warning");
      }
    },
  });
}
