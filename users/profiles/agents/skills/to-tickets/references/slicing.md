# Decomposing work

- Start with the smallest independently verifiable result. A ticket should deliver
  one observable outcome across the layers it needs, including validation. Avoid
  separate tickets for schema, logic and tests when none works on its own.
- Size a ticket for a fresh agent session. Keep tightly coupled work together;
  split when outcomes can be verified independently. A ticket can need several
  focused JJ revisions. Skip speculative preparation or refactoring.
- Draw an edge only if the dependent outcome cannot be delivered without its
  prerequisite. Separate sequencing preferences from hard blockers. Check for
  cycles, missing prerequisites and uncovered acceptance criteria.
- For broad incompatible migrations, introduce a compatible form, migrate
  consumers in verifiable batches, then remove the old form after checking all
  callers. If batches cannot stand alone, identify the integration and validation
  point explicitly rather than promising each batch can land independently.
