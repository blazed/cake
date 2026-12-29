---
name: to-tickets
description: "Break a spec, issue or discussion into reviewable tickets for GitHub, local Markdown or JJ."
disable-model-invocation: true
---

# Plan deliverables

1. Read [tracking](references/tracking.md) for destination, permissions and storage.
   Read the supplied plan or issue and discussion, inspect the affected code and
   check existing work. Reuse a suitable spec as the parent; otherwise propose a
   short parent for a multi-ticket feature. A small change can stay one ticket.
2. Apply the [slicing rules](references/slicing.md). Show a numbered proposal
   with each title, outcome, direct blockers by name, and how to verify it.
   Identify work that can start now. Ask whether to split, merge or change edges.
3. Refine until approved. Each final ticket must stand alone without chat history:

   - **Outcome:** who benefits, what changes, and the boundaries of the work.
   - **Context:** parent link, relevant decisions, constraints and stable code pointers.
   - **Acceptance:** checkable behaviours and applicable failure cases.
   - **Validation:** how to demonstrate success using project checks.
   - **Dependencies:** actual blockers, plus any unresolved questions.

4. Prefer the project's vocabulary. Where available, use `needs-decision` for a
   human choice, `needs-research` for missing evidence, and `ready-for-agent`
   only for unblocked work a fresh agent can complete without guessing. Don't
   invent labels or duplicate native assignment and dependency state.
5. Use the chosen tracking procedure for the approved plan only. For JJ, translate
   into `jj-todo` specifications, not one revision per external issue by default.
   Report links or IDs, remaining blockers and next available work. Stop before
   implementation. Leave the parent open.

Inspired by Matt Pocock's [to-tickets](https://github.com/mattpocock/skills/tree/main/skills/engineering/to-tickets).
