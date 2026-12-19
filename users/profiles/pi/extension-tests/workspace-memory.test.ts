import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import workspaceMemory from "../workspace-memory.ts";

test("worker memory is session-only, project-scoped and read-only", (t) => {
  const root = mkdtempSync(join(tmpdir(), "pi-worker-"));
  const previous = process.env.PI_CODING_AGENT_DIR;
  const cwd = process.cwd();
  mkdirSync(join(root, "worker"));
  process.chdir(join(root, "worker"));
  process.env.PI_CODING_AGENT_DIR = root;
  t.after(() => {
    process.chdir(cwd);
    if (previous === undefined) delete process.env.PI_CODING_AGENT_DIR;
    else process.env.PI_CODING_AGENT_DIR = previous;
    rmSync(root, { recursive: true, force: true });
  });
  const handlers: Record<string, (...args: any[]) => any> = {};
  const servers = new Map();
  workspaceMemory({
    registerFlag() {},
    getFlag: () => root,
    on(name: string, handler: typeof handlers[string]) { handlers[name] = handler; },
    registerMcpServer: (name: string, server: unknown) => servers.set(name, server),
    unregisterMcpServer: (name: string) => servers.delete(name),
  } as never);
  const start = (trusted = true) => handlers.session_start({}, {
    cwd: process.cwd(), isProjectTrusted: () => trusted, ui: { notify() {} },
  });
  const call = (toolName: string) => handlers.tool_call({ toolName });
  const url = "https://memory.example/mcp/one-project/";
  const source = {
    url, headers: { "X-Private": "fixture" }, exposure: "hidden",
    toolExposure: { recall: "codemode", reflect: "codemode", retain: "codemode" },
  };
  const config = (hindsight: object) => JSON.stringify({ mcpServers: { hindsight, other: { command: "unused" } } });
  mkdirSync(join(root, ".pi"));
  const file = join(root, ".pi/mcp.json");
  start();
  assert.equal(servers.size, 0);
  writeFileSync(file, config(source));
  start(false);
  assert.equal(servers.size, 0);
  start();
  assert.deepEqual([...servers.keys()], ["hindsight"]);
  const worker = servers.get("hindsight");
  assert.equal(worker.url, url);
  assert.equal(worker.headers, undefined);
  assert.equal(worker.exposure, "hidden");
  assert.deepEqual(worker.toolExposure, { recall: "codemode", reflect: "codemode" });
  assert.equal(call("mcp__hindsight__recall"), undefined);
  assert.equal(call("mcp__hindsight__reflect"), undefined);
  assert.equal(call("mcp__other__retain"), undefined);
  for (const tool of ["retain", "sync_retain", "delete_bank", "future_tool"]) {
    assert.equal(call(`mcp__hindsight__${tool}`).block, true);
  }
  const sections: Record<string, string> = {};
  handlers.before_agent_start({ systemPromptOptions: { sections } });
  assert.match(sections.workspace_memory, /Do not write to memory/);

  for (const invalid of [{ enabled: false }, { url: "https://user:pass@memory.example/mcp/bank/" }, { url: url + "?key=x" }]) {
    writeFileSync(file, config({ ...source, ...invalid }));
    start();
    assert.equal(servers.size, 0);
  }
  writeFileSync(file, config(source));
  mkdirSync(".pi");
  writeFileSync(".pi/mcp.json", config({ url: "https://other.example/mcp/another/" }));
  start();
  assert.equal(servers.size, 0);
  assert.equal(call("mcp__hindsight__recall").block, true);
  assert.equal(call("mcp__hindsight__retain").block, true);
});
