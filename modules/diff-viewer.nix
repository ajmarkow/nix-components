# The module itself lives in github:ajmarkow/nix-diff-viewer and is imported
# by home-modules.nix. This file keeps homeModules.diff-viewer stable for the
# host repos, which enable it just by importing it.
{ lib, ... }:
{
  services.diffViewer = {
    enable = lib.mkDefault true;
    # Outside nix-server's 18090-18093/18404 rootless-podman block: 18092
    # collided with the keeper container on nixos-host on 2026-09-02.
    port = lib.mkDefault 28092;
  };
}
