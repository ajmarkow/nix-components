{ lib, pkgs, ... }:
{
  # The wayland build makes the upstream module add the cap_dac_override
  # wrapper espanso needs to read input devices. An X11 host can override
  # with pkgs.espanso.
  services.espanso = {
    enable = true;
    package = lib.mkDefault pkgs.espanso-wayland;
  };
  home-manager.sharedModules = [ ./home.nix ];
}
