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

`per-system.nix` is one such module. It turns every top-level `pkgs/<name>.nix` into `packages.<system>.<name>`. Other flakes consume them as:

```nix
inputs.nix-components.packages.${system}.summarize
inputs.nix-components.packages.${system}.semble
```

To add a package, create `pkgs/<name>.nix`; it is picked up automatically. To add another kind of per-system output, extend `per-system.nix` or add a new file and import it in `flake.nix`. (`modules/packages.nix` is different: it is the `home.packages` home module.)

## CLAUDE.md / AGENTS.md are Nix-generated — never edit them directly

The global `~/.claude/CLAUDE.md` (Claude Code) and `~/.config/opencode/AGENTS.md` (opencode) share one source string in `modules/lib/claude-md-content.nix`, imported by `modules/claude-code-claude-md.nix` and `modules/opencode.nix` respectively. Do not edit the generated markdown files directly, and do not inline the text back into either consuming module — read `modules/lib/claude-md-content.nix`'s own header comment for why (it caused an infinite-recursion eval failure once). Any changes to the shared system instructions must go into `modules/lib/claude-md-content.nix`.

## New files must be git-tracked before `nix flake check`

Nix will refuse to evaluate files that are not tracked by Git, even if they exist on disk. After creating a new `.nix` file, run `git add <file>` before running `nix flake check` or any `nix build`.

## Refactoring file layout (modules/, os-modules/, pkgs/)

`home-modules.nix`, `overlays.nix`, and `per-system.nix`'s package glob all auto-discover top-level regular files only — moving a module into a subdirectory silently drops its public output, and `_module.args` injection in `home-modules.nix` is keyed by filename. Before splitting or moving any file under `modules/`, `os-modules/`, or `pkgs/`, run the drv-equivalence harness (`tests/equivalence/README.md`, `plans/drv-equivalence-harness.md`) to prove the change produces byte-identical derivations before and after.

## Companion repo

The companion server repo is named **`nix-server`** (at `/var/lib/paseo/projects/nix-server`). Do not use the old name `server-2-config`.

## Agent skills

Claude Code, Codex, and opencode get the same skill set. Skills come from:

- **Local skills** — directories under `skills/` in this repo, committed directly
- **Upstream skills** — read from locked `flake = false` inputs: `paseo-skills`, `superpowers-skills`, `obsidian-skills`, `aws-skills`, `ngrok-skills`, and `nix-diff-viewer`. (`codex-plugin-cc` is a Claude Code plugin wired in `modules/claude-code/settings.nix`, not a skill source.)

`modules/lib/skills.nix` discovers skills and applies `removedSkills`. `modules/claude-code/skills.nix` merges the sources (later wins; local `skills/` always wins); `modules/codex.nix` and `modules/opencode.nix` consume the same helpers. Do not commit upstream skills into `skills/`.

To update one upstream source: `nix flake update <input>` (the weekly workflow also bumps them). To add a local skill, create `skills/<name>/SKILL.md`; it is picked up automatically.

## Plans and backlog

- Write plans to `plans/` and design specs to `plans/specs/`, not `docs/superpowers/` (the superpowers skills' default path).
- `backlog/` is historical. The Backlog.md tooling was removed (8fbe311, 79349b6). Do not add tasks there; track work on the Todoist board.

## Linting and dead code

Two linters are available in the devShell (`nix develop`):

- **statix** — catches Nix antipatterns (e.g. `rec` where unnecessary, deprecated syntax). The repo still uses `with pkgs;` in package lists on purpose; do not churn it.
  - `statix check` — report warnings
  - `statix fix` — auto-fix safe issues

- **deadnix** — finds unused `let` bindings and function arguments
  - `deadnix` — report unused bindings
  - `deadnix --edit` — auto-remove them

Run both before committing any Nix changes. Fix `statix` warnings manually if `statix fix` doesn't cover them; `deadnix --edit` is safe to apply automatically.
