{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.espanso ];
  home-manager.sharedModules = [ ./home.nix ];
}
