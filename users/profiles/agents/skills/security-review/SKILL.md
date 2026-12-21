---
name: security-review
description: "Review pending changes for high-confidence security findings. Use when asked for a security review; only fix issues if explicitly requested."
---

# Security review

Review without editing by default. Use the requested scope and base. Delegated
reviewers work from the supplied diff and context; request missing evidence
instead of fetching, snapshotting, running untrusted code or modifying files.

For a local branch review, the coordinator follows `jj-core` and checks the
base before gathering changes. If trunk advanced, diff from the common ancestor
rather than attributing unrelated trunk changes to this branch:

```nu
jj log -r 'trunk()..@'
jj diff --from 'heads(::trunk() & ::@)' --to @
```

Only the workspace writer may snapshot. For read-only inspection add
`--ignore-working-copy` and disclose missing unsnapshotted changes.

## Assess evidence

Trace changed inputs across trust boundaries to an observable impact. Check
existing controls and callers. Report only concrete, high-confidence findings
introduced by the change, not speculative risks or style preferences.

- Check who controls environment variables and CLI flags in this deployment.
- Verify server-side authorization independently of client checks or opaque IDs.
- Check URLs, arguments and logs for sensitive data. Redact values in reports.
- Assess tests, documentation and configuration by their actual effect, not file type.

## Review areas

**Input Validation & Injection:**
- Command injection in system calls (Go `os/exec`, Rust `std::process::Command`)
- Path traversal in file operations
- SQL injection via unsanitized input (raw queries in sqlx/pgx)
- YAML/JSON deserialization of untrusted input

**Authentication & Authorization:**
- Authentication bypass logic
- Privilege escalation paths
- Token/session management flaws
- Authorization logic bypasses
- Kubernetes RBAC misconfigurations

**Crypto & Secrets:**
- Hardcoded API keys, passwords, or tokens
- Weak cryptographic algorithms
- Secrets leaking into Nix store, container images, or logs
- Certificate validation bypasses

**Infrastructure & Supply Chain:**
- Nix derivations fetching without hash pinning
- Container image references without digest pinning
- Kubernetes manifests with excessive privileges (privileged, hostNetwork, hostPID)
- Overly broad RBAC roles
- Overly permissive network policies

**Unsafe Code Patterns:**
- Rust `unsafe` blocks without adequate justification
- Go race conditions on security-critical shared state
- Deserialization of untrusted data
- Shell command construction from variable input

**Data Exposure:**
- Credentials or PII in logs
- API endpoints leaking internal data
- Debug endpoints exposing internals
- Secrets passed to child processes unintentionally

## Report and remediate

Use [template.md](template.md). State scope and validation limits even when no
findings are confirmed. If fixes were explicitly requested, the authorized writer
applies the smallest correction for each confirmed issue and runs focused checks.
Distinguish verified fixes from proposals and unresolved findings.
