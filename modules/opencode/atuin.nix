{
  config,
  lib,
  ...
}:
# Records opencode's shell tool calls in atuin history as agent commands
# (`--author opencode --author-kind agent`), so they stay out of interactive
# Ctrl-R search. atuin.ts started as atuin 18.26.0's template from
# `atuin setup --only --agent-history --agents opencode`, which targets the
# opencode 1 plugin API; it is ported to the opencode 2 API here, because
# opencode 2 rejects opencode 1 plugins. Only the binary path is templated:
# opencode starts outside a shell and has no PATH to find it. Needs atuin
# >= 18.20.0 for `--author-kind`.
{
  config = lib.mkIf config.programs.atuin.enable {
    xdg.configFile."opencode/plugins/atuin.ts".text =
      builtins.replaceStrings [ "@atuin@" ] [ (lib.getExe config.programs.atuin.package) ]
        (builtins.readFile ./atuin.ts);
  };
}
