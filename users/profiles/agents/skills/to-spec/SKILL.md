---
name: to-spec
description: "Synthesize a discussion or decision map into a feature specification for review, local storage or GitHub."
disable-model-invocation: true
---

# Capture a specification

Use the discussion, linked decisions and current code. Check local terminology,
architecture records and existing tests. Synthesize rather than restarting the
interview. Mark assumptions and conflicting evidence; leave unsettled choices open.

Write a concise draft a fresh implementer can understand:

- **Problem:** who is affected and what currently fails or is missing.
- **Desired behaviour:** what changes for them, with examples where useful.
- **Requirements:** observable outcomes, including relevant failure cases.
- **Decisions and constraints:** agreed trade-offs, compatibility, safety and
  operational limits. Link stable symbols or records rather than copying code.
- **Acceptance criteria:** checkboxes covering each requirement.
- **Validation:** the existing checks or observable boundaries that demonstrate
  each outcome. Identify gaps and distinguish proposed tests from results.
- **Out of scope** and **Open questions:** separate exclusions from unresolved
  decisions; flag any that block implementation.

Omit empty sections. Check that every requirement is covered and no assumption
is presented as a decision. Return the draft in chat unless saving is requested
or configured. Follow [tracking](../to-tickets/references/tracking.md) to save
or publish; a GitHub spec can become the parent issue. Stop before decomposition.

Inspired by Matt Pocock's [to-spec](https://github.com/mattpocock/skills/tree/main/skills/engineering/to-spec).
