// Memory guard for the edit/write tool layer (same deny class as
// Claude Code's memory-guard.sh). Deny-only: throws to abort the call,
// never rewrites, so no race with the secretty wrap in secretty.ts or
// the Bash deny plugin in deny.ts.
//
// Documented gap: the tool execute.before event carries no user prompt, so
// the `remember` exception the Claude Code/Codex hooks enforce via the
// session transcript is NOT enforceable here. Global paths are denied
// unconditionally (fail closed).
//
// Scope is global paths only: the global AGENTS.md
// (~/.config/opencode/AGENTS.md) and any auto-memory path. Repo-level
// AGENTS.md/CLAUDE.md stay writable: agents edit those as normal task
// output.
const isGuardedPath = (filePath: unknown): boolean => {
  if (typeof filePath !== "string" || filePath.length === 0) return false;
  if (/(^|\/)\.config\/opencode\/AGENTS\.md$/.test(filePath)) return true;
  return /(^|\/)memory\//.test(filePath);
};

// apply_patch names its targets in "*** Add/Update/Delete File: <path>" and
// "*** Move to: <path>" header lines.
const patchPaths = (patch: unknown): string[] => {
  if (typeof patch !== "string") return [];
  const paths: string[] = [];
  for (const m of patch.matchAll(
    /^\*\*\* (?:(?:Add|Update|Delete) File|Move to): (.+)$/gm,
  ))
    paths.push(m[1].trim());
  return paths;
};

// opencode 2 plugin shape: a default export with an id and setup(ctx).
// opencode 2 names the target `path` (opencode 1 used `filePath`); both are
// checked.
export default {
  id: "memory-guard",
  async setup(ctx: any) {
    await ctx.tool.hook("execute.before", (event: any) => {
      const input = event.input ?? {};
      let targets: unknown[];
      if (["edit", "write", "multiedit"].includes(event.tool))
        targets = [input.path, input.filePath];
      else if (["apply_patch", "patch"].includes(event.tool))
        targets = patchPaths(input.patch ?? input.patchText ?? input.input);
      else return;

      if (targets.some(isGuardedPath)) {
        throw new Error(
          "Blocked: no writes to global AGENTS.md or auto-memory via " +
            event.tool +
            " (no `remember` exception: this hook carries no user prompt).",
        );
      }
    });
  },
};
