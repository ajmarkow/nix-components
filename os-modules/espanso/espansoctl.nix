# espansoctl: status/pause/restart/ensure for espanso on darwin. Used by the
# watchdog agent in home.nix and by sketchybar via
# nix-components.espanso.espansoctl.
{ espanso, writeShellScriptBin }:
let
  # Run from the app bundle so macOS Accessibility permission applies.
  bin = "${espanso}/Applications/Espanso.app/Contents/MacOS/espanso";
in
writeShellScriptBin "espansoctl" ''
  PAUSED="''${XDG_STATE_HOME:-$HOME/.local/state}/espanso/paused"
  WATCHDOG="gui/$(/usr/bin/id -u)/org.nix-community.home.espanso-watchdog"

  # The worker does the expanding. A live daemon with a dead worker looks
  # half-alive and blocks `espanso start`, so check the worker itself.
  running() { /usr/bin/pgrep -qf 'MacOS/espanso worker'; }

  # Matches any install's daemon/worker, including stale ones.
  kill_all() {
    /usr/bin/pkill -f 'MacOS/espanso (daemon|worker)' || true
    sleep 1
  }

  case "$1" in
  status)
    if running; then
      echo on
    elif [ -e "$PAUSED" ]; then
      echo paused
    else
      echo off
    fi
    ;;
  pause)
    mkdir -p "$(dirname "$PAUSED")"
    touch "$PAUSED"
    kill_all
    ;;
  restart)
    # The watchdog does the actual start, so espanso runs under its launchd
    # job rather than as a child of whatever called this.
    rm -f "$PAUSED"
    kill_all
    /bin/launchctl kickstart "$WATCHDOG"
    ;;
  ensure)
    [ -e "$PAUSED" ] && exit 0
    running && exit 0
    kill_all
    exec ${bin} start --unmanaged
    ;;
  *)
    echo "usage: espansoctl status|pause|restart|ensure" >&2
    exit 2
    ;;
  esac
''
