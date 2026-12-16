{
  pkgs,
  # Flake attribute of the host's VS Code extension list, used to print the
  # resolved versions after an update. Null skips the listing.
  extensionsAttr ? null,
}:
let
  inherit (pkgs) lib;

  package = pkgs.writeShellApplication {
    name = "update-vscode-extensions";
    # nix comes from the host on purpose: a store copy could differ from the
    # Nix that owns the daemon (Determinate on every host).
    runtimeInputs = [ pkgs.git ];
    text = ''
      repo="''${1:-$(git rev-parse --show-toplevel)}"
      # nix flake update only warns about an unknown input, which would
      # otherwise read as "already at the latest release".
      if ! grep -q '"nix-vscode-extensions"' "$repo/flake.lock"; then
        echo "error: $repo has no nix-vscode-extensions flake input." >&2
        exit 1
      fi
      nix flake update nix-vscode-extensions --flake "$repo"
      if git -C "$repo" diff --quiet -- flake.lock; then
        echo "VS Code extensions are already at the latest release."
        exit 0
      fi
      ${lib.optionalString (extensionsAttr != null) ''
        echo "Extension versions after update:"
        nix eval --raw "$repo#${extensionsAttr}" \
          --apply 'exts: builtins.concatStringsSep "\n" (map (e: "  " + e.name) exts) + "\n"'
      ''}
      echo "Commit flake.lock, then run 'nix run .#rebuild' to apply."
    '';
  };
in
{
  update-vscode-extensions = {
    type = "app";
    program = lib.getExe package;
    meta.description = "Move VS Code extensions to the latest marketplace release";
  };
}
