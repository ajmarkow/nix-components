{ pkgs, ... }:
# The host must own the nix-vscode-extensions input and apply its overlay, so
# `nix run .#update-vscode-extensions` (lib.mkVscodeExtensionsApp) can move
# that host's extensions to the latest release without a nix-components bump.
{
  assertions = [
    {
      assertion = pkgs ? nix-vscode-extensions;
      message = "homeModules.vscode needs inputs.nix-vscode-extensions.overlays.default in nixpkgs.overlays.";
    }
  ];

  programs.vscode = {
    enable = true;
    profiles.default = {
      # Attribute names are the lowercased publisher.name.
      extensions = with pkgs.nix-vscode-extensions.vscode-marketplace-release; [
        jnoortheen.nix-ide
        eamodio.gitlens
        redhat.vscode-yaml
        pkief.material-icon-theme
        dracula-theme.theme-dracula
        kilocode.kilo-code
        tinkertrain.theme-panda
        dline.cobaltnext
      ];
      # Merged into a writable settings.json on activation. Declared keys win;
      # keys changed only in VS Code are kept.
      mutableUserSettings = true;
      userSettings = ./vscode/settings.json;
    };
  };
}
