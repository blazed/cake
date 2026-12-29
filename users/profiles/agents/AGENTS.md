# Global instructions

- Repositories use JJ with a Git backend. Prefer JJ over Git. Load `jj-core`
  before VCS work and `jj-todo` for multi-revision implementation work.
  Never use `jj git push --allow-private`.

- Before implementing any tracked issue or ticket, even in one revision, follow
  [ticket intake](skills/to-tickets/references/tracking.md#ticket-intake) in
  the shared skills directory for ownership, blockers and closure rules.

- The user's interactive shell is Nushell. User-facing commands must be
  Nushell-compatible and fenced `nu`. Use explicit `bash -c` only when Bash
  is actually required.
