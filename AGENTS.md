# Agent Instructions

## Adding MCP servers

Do not create `mcp.json` files manually. This repo manages MCP configuration declaratively through Nix. See [adding-mcp.md](docs/adding-mcp.md) for where and how to add an MCP server entry.

MCP servers run inside the sandboxed `mcpm` systemd service. **A server may write only inside that unit's `ReadWritePaths`.** Redirect npx/uvx/npm caches and temp dirs into those paths (see the comments in `modules/lib/mcp.nix` and `modules/mcp.nix`), or the server fails with EROFS.

## Module conventions

- **Options live under `nix-components.<camelCase>.*`.** Give each module `_file` and a `key = "nix-components-<name>"` so a module imported twice is deduplicated.
- **Importing a module turns it on.** Add an `enable` option (default off) only when the module needs secrets or host infrastructure. Hardcode values that no host changes.
- **OS modules with platform differences use `os-modules/<name>/{default,shared,darwin,nixos}.nix`** (see `os-modules/tailscale/`). If a platform cannot support a feature, fail with an assertion. Never silently do nothing.
- **Build `pkgs/` against this flake's own nixpkgs**, so fixed-output hashes stay the same in every consumer. Package Python tools that nixpkgs lacks from a uv2nix workspace (`pkgs/*-workspace`), not from a broken upstream flake.

## Agent harness parity

Claude Code, Codex, and opencode share skills (`modules/lib/skills.nix`), the CLAUDE.md content, MCP config, memory-guard, secretty, and atuin. **When you change one harness, make the same change in the other two**, or say why not. To drop an unwanted upstream skill, add it to `removedSkills` in `modules/lib/skills.nix`. Do not fork the skill.

## New flake inputs

Add every new upstream input to the `inputs=(...)` list in `.github/workflows/update-flake-inputs.yml`, or it never gets the weekly bump. `nixpkgs` and `home-manager` stay out of that list on purpose (shared pin across four repos). `paseo` is pinned to a release tag and bumped with the `bump-paseo` skill.

## nixpkgs searches

Prefer the `nixos` MCP server (`nix` / `nix_versions` tools) to query nixpkgs — it hits live APIs and is more current than the CLI. Fall back to `nix search <package>` when the MCP server is unavailable. Do NOT spawn agents to search nixpkgs or clone the repo—it's massive. Always check for official packages before installing globally via npm.

## Flake structure (flake-parts)

This flake uses [flake-parts](https://flake.parts) to split outputs across files. System-independent outputs (e.g. `homeModules`) go inside the `flake = { ... }` block in `flake.nix`. Per-system outputs (e.g. `packages`) are defined in `perSystem` modules and imported via the top-level `imports` list.

`packages.nix` at the repo root is one such module. Other flakes consume its outputs as:

```nix
inputs.nix-components.packages.${system}.ripgrep
inputs.nix-components.packages.${system}.summarize
```

To add a new per-system output, either extend `packages.nix` or add a new file and import it in `flake.nix`.

## CLAUDE.md / AGENTS.md are Nix-generated — never edit them directly

The global `~/.claude/CLAUDE.md` (Claude Code) and `~/.config/opencode/AGENTS.md` (opencode) share one source string in `modules/lib/claude-md-content.nix`, imported by `modules/claude-code-claude-md.nix` and `modules/opencode.nix` respectively. Do not edit the generated markdown files directly, and do not inline the text back into either consuming module — read `modules/lib/claude-md-content.nix`'s own header comment for why (it caused an infinite-recursion eval failure once). Any changes to the shared system instructions must go into `modules/lib/claude-md-content.nix`.

## New files must be git-tracked before `nix flake check`

Nix will refuse to evaluate files that are not tracked by Git, even if they exist on disk. After creating a new `.nix` file, run `git add <file>` before running `nix flake check` or any `nix build`.

## Refactoring file layout (modules/, os-modules/, pkgs/)

`home-modules.nix`, `overlays.nix`, and `per-system.nix`'s package glob all auto-discover top-level regular files only — moving a module into a subdirectory silently drops its public output, and `_module.args` injection in `home-modules.nix` is keyed by filename. Before splitting or moving any file under `modules/`, `os-modules/`, or `pkgs/`, run the drv-equivalence harness (`tests/equivalence/README.md`, `plans/drv-equivalence-harness.md`) to prove the change produces byte-identical derivations before and after.

## Companion repo

The companion server repo is named **`nix-server`** (at `/var/lib/paseo/projects/nix-server`). Do not use the old name `server-2-config`.

## Claude Code skills

Skills registered with `programs.claude-code.commands` come from two sources:

- **Local skills** — directories under `skills/` in this repo, committed directly
- **Upstream paseo skills** — fetched at build time from `github:getpaseo/paseo` via the `paseo-skills` flake input

The merge happens in `modules/claude-code.nix`. Do not commit paseo skills into `skills/` — they are read directly from the locked flake input at evaluation time.

To update the upstream paseo skills to their latest version:

```bash
nix flake update paseo-skills
```

To add a new local skill, create `skills/<name>/SKILL.md`. It will be picked up automatically.

## Linting and dead code

Two linters are available in the devShell (`nix develop`):

- **statix** — catches Nix antipatterns (e.g. `with pkgs;`, `rec` where unnecessary, deprecated syntax)
  - `statix check` — report warnings
  - `statix fix` — auto-fix safe issues

- **deadnix** — finds unused `let` bindings and function arguments
  - `deadnix` — report unused bindings
  - `deadnix --edit` — auto-remove them

Run both before committing any Nix changes. Fix `statix` warnings manually if `statix fix` doesn't cover them; `deadnix --edit` is safe to apply automatically.
