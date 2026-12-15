{
  config,
  lib,
  pkgs,
  ...
}:

# Home-manager half of the espanso module, injected by darwin.nix/nixos.nix.
#
# Two-way sync of espanso's match/shared/ dir with the aj-espanso S3 bucket.
# Runs on every write to that dir and every 5 minutes, so an edit on one host
# reaches the others within one timer tick. match/base.yml stays per-host.
#
# On darwin it also supervises espanso itself. Not home-manager's
# services.espanso: its launchd agent only restarts the launcher (which exits
# after spawning the daemon), so a dead worker under a live daemon is never
# noticed, and its default configs would move espanso off
# ~/Library/Application Support/espanso. On NixOS the system module runs it.
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  espansoctl = pkgs.callPackage ./espansoctl.nix { };
  configDir =
    if isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/espanso"
    else
      "${config.xdg.configHome}/espanso";
  # Espanso loads *.yml from match/ subfolders too, so a dedicated dir keeps
  # bisync away from the per-host files.
  sharedDir = "${configDir}/match/shared";
  secretsFile =
    if isDarwin then
      "/etc/nix-darwin/secrets/espanso-sync.env"
    else
      "/etc/nixos/secrets/espanso-sync.env";

  espansoSync = pkgs.writeShellApplication {
    name = "espanso-sync";
    runtimeInputs = [
      pkgs.rclone
      pkgs.coreutils
    ];
    text = ''
      # Safe to import before the secret is provisioned on a host.
      if [ ! -r "${secretsFile}" ]; then
        echo "espanso-sync: ${secretsFile} missing, skipping" >&2
        exit 0
      fi
      # shellcheck source=/dev/null
      . "${secretsFile}"
      export AWS_ACCESS_KEY_ID="$ESPANSO_SYNC_ACCESS_KEY_ID"
      export AWS_SECRET_ACCESS_KEY="$ESPANSO_SYNC_SECRET_ACCESS_KEY"

      local_dir="${sharedDir}"
      remote=":s3,provider=AWS,env_auth=true,region=us-east-1:aj-espanso"
      state="''${XDG_STATE_HOME:-$HOME/.local/state}/espanso-sync"
      mkdir -p "$local_dir" "$state"

      # --force: with a single file, every edit is "all files changed",
      # which bisync otherwise aborts on. Conflict losers keep a
      # .yml.conflictN name, which espanso does not load.
      opts=(
        --force
        --resilient
        --recover
        --max-lock 2m
        --conflict-resolve newer
        --conflict-loser num
      )

      if [ ! -e "$state/initialized" ]; then
        # Pull first so a stub on a new host never outranks the real file.
        rclone copy "$remote" "$local_dir" --ignore-existing
        [ -e "$local_dir/shared.yml" ] || printf 'matches: []\n' >"$local_dir/shared.yml"
        rclone bisync "$local_dir" "$remote" --resync --resync-mode newer "''${opts[@]}"
        touch "$state/initialized"
        exit 0
      fi

      rc=0
      rclone bisync "$local_dir" "$remote" "''${opts[@]}" || rc=$?
      # Exit 7 means bisync needs a resync; the next run does one.
      [ "$rc" -eq 7 ] && rm -f "$state/initialized"
      exit "$rc"
    '';
  };
in
{
  # For other darwin modules that drive espanso, e.g. a sketchybar item whose
  # launchd PATH lacks the nix profile.
  options.nix-components.espanso.espansoctl = lib.mkOption {
    type = lib.types.package;
    default = espansoctl;
    readOnly = true;
    description = "The espansoctl package (darwin only).";
  };

  config = lib.mkMerge [
    {
      home.packages = [ espansoSync ];

      # The watchers need the dir to exist before the first sync creates it.
      home.activation.espansoSyncDir = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run mkdir -p "${sharedDir}"
      '';
    }
    (lib.mkIf isDarwin {
      home.packages = [ espansoctl ];

      # Starts espanso at login and every 30s if the worker is down, unless
      # paused (espansoctl pause).
      launchd.agents.espanso-watchdog = {
        enable = true;
        config = {
          ProgramArguments = [
            "${espansoctl}/bin/espansoctl"
            "ensure"
          ];
          EnvironmentVariables.PATH = "${pkgs.espanso}/bin:/usr/bin:/bin:/usr/sbin:/sbin";
          RunAtLoad = true;
          StartInterval = 30;
          # The espanso daemon outlives each watchdog run; without this launchd
          # kills it when the run exits.
          AbandonProcessGroup = true;
          StandardErrorPath = "/tmp/espanso-watchdog.err";
        };
      };

      # Legacy agent from a manual install. While its plist exists, `espanso
      # start` hands off to it and launches that old app instead.
      home.activation.espansoLegacyAgent = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        plist="$HOME/Library/LaunchAgents/com.federicoterzi.espanso.plist"
        if [ -e "$plist" ]; then
          run /bin/launchctl bootout "gui/$(id -u)/com.federicoterzi.espanso" 2>/dev/null || true
          run rm -f "$plist"
        fi
      '';

      launchd.agents.espanso-sync = {
        enable = true;
        config = {
          ProgramArguments = [ (lib.getExe espansoSync) ];
          WatchPaths = [ sharedDir ];
          StartInterval = 300;
          RunAtLoad = true;
          ThrottleInterval = 10;
          StandardErrorPath = "/tmp/espanso-sync.err";
        };
      };
    })
    (lib.mkIf (!isDarwin) {
      systemd.user = {
        services.espanso-sync = {
          Unit.Description = "Two-way sync of espanso shared matches with S3";
          Service = {
            Type = "oneshot";
            ExecStart = lib.getExe espansoSync;
          };
        };
        paths.espanso-sync = {
          Unit.Description = "Sync espanso shared matches on write";
          Path = {
            PathChanged = sharedDir;
            MakeDirectory = true;
          };
          Install.WantedBy = [ "default.target" ];
        };
        timers.espanso-sync = {
          Unit.Description = "Sync espanso shared matches every 5 minutes";
          Timer = {
            OnStartupSec = "30s";
            OnUnitActiveSec = "5min";
          };
          Install.WantedBy = [ "timers.target" ];
        };
      };
    })
  ];
}
