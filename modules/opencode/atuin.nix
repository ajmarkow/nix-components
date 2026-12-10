{
  config,
  lib,
  ...
}:
# Records opencode's bash tool calls in atuin history as agent commands
# (`--author opencode --author-kind agent`), so they stay out of interactive
# Ctrl-R search. atuin.ts is atuin 18.26.0's own template from
# `atuin setup --only --agent-history --agents opencode`, vendored because
# that command writes into this generated config dir. Only the binary path
# is templated: opencode starts outside a shell and has no PATH to find it.
# Needs atuin >= 18.20.0 for `--author-kind`.
{
  config = lib.mkIf config.programs.atuin.enable {
    xdg.configFile."opencode/plugins/atuin.ts".text =
      builtins.replaceStrings [ "@atuin@" ] [ (lib.getExe config.programs.atuin.package) ]
        (builtins.readFile ./atuin.ts);
  };
}
