# History

Completed work log. Newest first. Each entry references the PR(s) that delivered the work.

## 2026-07

### Self-resolving CLI launcher — `link-cli` survives plugin updates — 2026-07-02
**PR:** [#7](https://github.com/AkaLab-Tech/neon-integration/pull/7) — branch `fix/self-resolving-cli-launcher`

`atelier-neon link-cli` symlinked `~/.local/bin/atelier-neon` to the script's
resolved path. Run from Claude Code's plugin cache that path is versioned
(`.../neon-integration/0.2.0/scripts/atelier-neon`), so every
`claude plugin update` left the symlink dangling.

**Delivered:**
- `cmd_link_cli` now writes a small executable launcher (regular file, not a
  symlink) that resolves the ACTIVE install on every invocation via Claude
  Code's `installed_plugins.json`
  (`.plugins["neon-integration@akalab-tech"][0].installPath`), falling back to
  the link-time path for git-clone / dev installs or a missing manifest.
- The launcher is emitted to a temp file and `mv`ed into place after `rm -f`
  of the old target — a bare `>` redirect onto the existing symlink would
  follow it and clobber the plugin-cache script (this exact incident motivated
  the guard).
- Docs aligned: `usage()` (`link-cli` / `configure`), `commands/setup.md`.
- Version 0.2.0 → 0.3.0 (`plugin.json` + CLI `VERSION`).

**Tests:** `bash -n` + `shellcheck -S warning` clean; hermetic scratch-HOME
suite: `link-cli` run from a fake plugin cache (9.9.9) installs a regular
executable file whose invocation runs the 9.9.9 copy; repointing the fake
manifest at a 10.0.0 copy makes the same launcher run 10.0.0 **without
re-linking**; a pre-existing symlink target is replaced without clobbering the
cached script (byte-identical before/after); clone/dev fallback works with no
manifest; `configure --non-interactive` end-to-end against a scratch
`settings.json`.

### Release 0.2.0 — 2026-07-02
**PR:** [#6](https://github.com/AkaLab-Tech/neon-integration/pull/6) — branch `chore/release-0.2.0`

Version bump for the PR #5 contract change: `branch-delete`, `project-create`
and `project-delete` now require `--yes` non-interactively. Also realigns the
CLI `VERSION` (was 0.1.0) with `plugin.json` (0.1.1), a pre-existing drift.

### Guard destructive ops with in-CLI confirmation — 2026-07-01
**PR:** [#5](https://github.com/AkaLab-Tech/neon-integration/pull/5) — branch `fix/guard-destructive-ops`

Audit hardening: `branch-delete`, `project-create` and `project-delete` were
correctly excluded from the agent allowlist but had no in-CLI confirmation,
and `connstr` emitted live credentials with only prose warnings.

**Delivered:**
- In-CLI confirmation for `branch-delete` and `project-create` (`_confirm_gated`): explicit `--yes` flag or interactive `y/N`; `project-create` is gated because a new project incurs cost.
- Stronger gate for `project-delete` (`_confirm_typed`): interactively the operator must type the project id back verbatim; `--yes` bypasses for scripted operator use.
- Non-TTY stdin without `--yes` dies before `neonctl` is ever invoked, for all three commands.
- `connstr` now prints "warning: output contains live credentials — never write it to a tracked file or logs" to stderr; stdout remains the bare connection string for piping.
- Docs aligned: `usage()`, `skills/neon/SKILL.md`, `README.md`, `CLAUDE.md`.

**Tests:** `bash -n` + shellcheck clean; `--help` runs; with a fake `NEON_API_KEY` all three gated commands die at the guard pre-network without `--yes` on non-TTY stdin; stream test confirms the `connstr` warning goes to stderr while stdout carries only the neonctl output.
