# PoC 097 — account context defaults and child envelope

Status: Experimental; no product API or canonical file format is selected.

## Question

Can per-POSIX-account context defaults be stored beneath
`$m_ROOT/state/<effective-UID>` as data, and can a child process receive a
versioned context selection without shell evaluation or inheriting authority?

## Candidate mechanics

- The account directory is named from the effective UID reported by `id -u`;
  this is separate from the logical `user` dimension in the record.
- One versioned record carries a deliberately small set of identifier fields.
  The PoC validates syntax and UID binding, but does not resolve profile IDs or
  grant access to state, services, providers or CA administration.
- Writes use a same-directory temporary file and rename. The account directory
  and data file are restricted to the current UID (`0700` and `0600`). Existing
  symlink or incorrectly owned/mode paths fail closed.
- A child receives the record as an environment value and validates it again.
  It is untrusted continuity data, not proof of identity or privilege.

## Run

Run `sh tests/run.sh` with `TMPDIR` set to a disposable directory under the
authorized development workspace. The test exercises the real POSIX shell
functions in `context-state.sh`; it does not invoke the `m` product runtime.

## Limits and questions left open

- The chosen storage authority is a user decision; the filename, record schema,
  ancestor-directory provisioning and migration from existing selectors are
  not approved by this PoC.
- `$m_ROOT/state` may not be writable in a shared or read-only installation.
  This prototype fails closed in that case; it does not create or change the
  ownership of the shared state root.
- UID equality does not authenticate a context field or authorize a profile.
  A real resolver must validate each selected identity against managed state
  and the caller's filesystem access. Service registration and CA authorization
  remain separate trusted authorities.
- No profile-aware package `var/`, provider precedence, executable package
  `env`, library selection or global-selector migration is implemented here.
- The envelope is one fixed-size experiment. It does not settle the full public
  operand grammar, presets, default merge rules or behavior for absent defaults.

## Validation claims

On 2026-11-08 the test and both source files passed `sh -n` and `dash -n`;
`sh tests/run.sh` and `dash tests/run.sh` both passed on Linux
`aarch64` (kernel `7.0.0-42-generic`, effective UID 1000). The test covers
same-account read/write/clear, no directory creation on an empty read,
permissions, group/world-writable state-root rejection, atomic replacement,
two concurrent writer processes, ordinary child inheritance, UID mismatch,
malformed/injection-shaped data and symlink refusal.

This is one Linux account and one host. It does not prove cross-account
isolation on a multi-user host, host trust, macOS behavior, account-store
provisioning in an installed read-only root, or any `m` runtime behavior.
