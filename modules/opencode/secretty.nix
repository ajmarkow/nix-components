_: {
  # OpenCode loads global TypeScript plugins from this directory without an
  # opencode.json entry.
  #
  # This file is the secretty redaction plugin only. The shared Bash deny
  # class lives next door in ./deny.nix and the memory guard in
  # ./memory-guard.nix as sibling xdg.configFile entries — all three are
  # separate plugin files so each concern stays reviewable on its own,
  # with no shared wrapper to race (deny/guard plugins only throw, never
  # rewrite).
  #
  # Resolve secretty when the plugin starts instead of embedding its Nix store
  # path. This keeps the same degrade-gracefully contract as Claude Code: hosts
  # that import this agent module but omit the shared packages module still get
  # a working bash tool, only without the output-redaction backstop.
  #
  # opencode 2 plugin shape: a default export with an id and setup(ctx);
  # opencode 2 rejects opencode 1's named-export plugins outright. The shell
  # tool is "shell" (opencode 1: "bash"), and its execute.before event
  # carries a mutable event.input, so assigning event.input.command changes
  # what runs (verified live on opencode 2.3.0).
  xdg.configFile."opencode/plugins/secretty.ts".text = ''
    const shellQuote = (value: string): string =>
      "'" + value.replaceAll("'", "'\"'\"'") + "'"

    export default {
      id: "secretty",
      async setup(ctx: any) {
        const secretty = Bun.which("secretty")
        if (!secretty) return

        await ctx.tool.hook("execute.before", (event: any) => {
          if (event.tool !== "shell") return

          const command = event.input?.command
          if (typeof command !== "string" || command.length === 0) return

          // Idempotency guard: the agent sometimes copies the visible wrapped
          // command into its next call. Wrapping again compounds quoting until
          // bash fails to parse, so pass through commands already wrapped.
          if (/^\s*(['"]?)[^\s'"]*secretty\1\s/.test(command)) return

          event.input.command = [
            shellQuote(secretty),
            '--config "$HOME/.config/secretty/config.yaml"',
            "--no-init-hints --strict run -- bash -c",
            shellQuote(command),
          ].join(" ")
        })
      },
    }
  '';
}
