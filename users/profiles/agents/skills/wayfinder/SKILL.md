---
name: wayfinder
description: "Map and resume a large, uncertain project across sessions, resolving decisions before implementation."
disable-model-invocation: true
---

# Find the decisions that unlock the project

Use a map when discovery spans sessions. For a single design conversation,
prefer `grill-me`. This is planning: a decision answers a question, while a
future ticket delivers a change. Keep questions out of the JJ implementation graph.

## Start a map

Agree on the destination and what would make planning complete. Survey the
major unknowns before pursuing one in depth. Follow the [tracking rules](../to-tickets/references/tracking.md)
for local Markdown or GitHub, including approval before external changes.

Use a map file or parent issue containing:

- **Destination** and standing constraints.
- **Decisions:** a one-line result and named link per resolved question.
- **Not yet specified:** in-scope uncertainties too vague to phrase as questions.
- **Out of scope:** exclusions and why they were ruled out.

Create a linked decision record or child issue for each precise question, even
if blocked. Record what would settle it, its type, evidence and direct blockers.
Use a local index of open links or GitHub's child list. Keep details in the record.

## Resume and resolve

1. Read the map and current open records. Respect existing claims. Choose the
   requested unblocked question or propose the one that unlocks the most work.
   If none is available, distinguish pending ownership, missing evidence, cycles
   and questions that still need defining. Surface the next action.
2. **Research:** inspect code or primary sources, citing evidence and uncertainty.
   **Prototype:** agree on the behaviour to test and obtain permission before
   building anything. **Decision:** present alternatives and trade-offs; use
   `grill-me` for deeper discussion. The human makes the choice. Flag manual
   prerequisites such as access instead of silently provisioning resources.
3. Record the answer, rationale, evidence and implications. Update the map and
   dependencies, flag invalidated decisions, and turn newly precise uncertainties
   into questions. Recheck concurrent changes before saving. For GitHub, include
   any resolution comment, closure and map edit in the approval preview.
4. Leave a named next question and map location for the next session. Finish
   when the destination is met and no required decision or undefined area remains.
   Offer a spec or ticket breakdown; do not start implementation.

Inspired by Matt Pocock's [wayfinder](https://github.com/mattpocock/skills/tree/main/skills/engineering/wayfinder).
