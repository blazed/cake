---
name: writing-for-agents
description: "Write clear, actionable agent instructions. Use when creating or revising skills, AGENTS.md, CLAUDE.md, agent definitions or workflow references."
---

# Write instructions an agent can follow

1. Identify the reader, trigger and intended result. Check what the agent
   already receives from its environment and higher-priority instructions.
   Preserve local conventions, authority boundaries and explicit safety rules.
2. Put the common path first. Give each action an observable stopping condition:
   what to verify, when to ask and what to report if it fails. Distinguish
   planning, approval and execution. Keep exceptions beside the rule they change.
3. Link conditional detail where the branch occurs. Say **when** to read the
   target and **what** it provides. Keep mandatory safeguards on the main path.
   Give each rule one authoritative home; prefer live project settings and
   built-in help to copied inventories. Document non-obvious reasons and pitfalls.
4. For skills, choose automatic discovery for independently recognizable tasks;
   use `disable-model-invocation: true` for deliberate user commands. Write a
   short description naming the distinct triggers or manual outcome. Put logic
   shared by manual commands in linked references, not implicit skill calls.
5. Walk through a normal request and a boundary case. Check that the intended
   branch is reachable, links resolve from the installed location, and examples
   match the user's shell. Remove repetition and advice that changes no behaviour.

Inspired by Matt Pocock's [writing-for-agents](https://github.com/mattpocock/skills/tree/main/skills/productivity/writing-for-agents).
