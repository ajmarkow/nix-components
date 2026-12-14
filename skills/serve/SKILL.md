---
name: serve
description: Use when the user wants to preview or share a local file or directory over the public web, or to stop such a share. Serves static files via a Python HTTP server and an ngrok tunnel. For an app that is already running on a port, use expose-localhost instead.
argument-hint: <file-or-directory> [--port PORT] | stop [PORT]
allowed-tools: [Read, Bash, Glob]
user-invocable: true
---

Serve a local file or directory over the public web with Python's HTTP server and an ngrok tunnel.

This skill covers only static files. Hand off the rest:

- An app already running on a port (Vite, Next, an API) → `expose-localhost`.
- Login, an email allowlist, a password, or IP rules → `expose-localhost` step 2 (sharing with named people) or `secure-endpoint`. Start the tunnel in step 5 below with the policy file it produces.
- Any `ERR_NGROK_*` code or a URL that does not work → `troubleshoot-ngrok`.

## 1. Parse arguments

`$ARGUMENTS` is everything after `/serve`.

- `stop [PORT]` → go to [Stop](#stop).
- Otherwise:
  - Target path: file or directory. Default: current working directory. Resolve to an absolute path.
  - A single file: serve its parent directory, and append the filename to the final URL.
  - `--port PORT`: default **8090**.

If the content is not obviously meant to be public (private notes, configs, a repo with secrets), ask once whether to require login before you start.

## 2. Pre-flight

1. Confirm the target exists. If not, report it and stop.
2. Confirm ngrok is ready: `which ngrok && ngrok config check`. ngrok is installed declaratively (nix-components `modules/packages.nix`). Do not use `nix-shell -p ngrok`.
3. Confirm a credential: `$NGROK_AUTHTOKEN` is set, or `ngrok config check` reports an authtoken. If neither, tell the user and stop. Never write a token to a file or a command line.

## 3. Reuse or clear this port

```bash
curl -s http://127.0.0.1:4040/api/tunnels
```

- A tunnel already forwards to `127.0.0.1:<port>` → reuse it. Report its URL and stop.
- Otherwise stop only this skill's processes for that port. Never `pkill -f ngrok` or `pkill ngrok`: that kills other agents' tunnels.

```bash
pkill -f "ngrok http .*127.0.0.1:<port>" || true
pkill -f "http.server <port> " || true
```

## 4. Start the HTTP server

```bash
python3 -m http.server <port> --directory <dir> --bind 127.0.0.1 &
```

Poll `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:<port>/` for up to 5 seconds. Not 200 → report a port conflict, suggest `--port`, stop.

## 5. Start the tunnel

```bash
ngrok http 127.0.0.1:<port> [--traffic-policy-file <policy.yml>] --log stdout > "${TMPDIR:-/tmp}/serve-ngrok-<port>.log" 2>&1 &
```

Poll `curl -s http://127.0.0.1:4040/api/tunnels` for up to 10 seconds until a tunnel for `127.0.0.1:<port>` appears, and take its `public_url`. If another agent on this host holds port 4040, this one uses 4041, 4042, and so on. Check those too.

If the tunnel does not appear, read the log and hand off to `troubleshoot-ngrok`.

## 6. Confirm and report

1. Confirm the endpoint is live with the ngrok MCP tool `gw_list_endpoints`. Match on the public URL. If the ngrok MCP tools are missing or failing, tell the user. Do not claim the check passed.
2. With a login policy, `curl -s -o /dev/null -w '%{http_code}' <url>` must return a redirect (302/303), not 200.
3. Report the URL (with `/<filename>` for a single file), the access mode, and `/serve stop <port>`.

## Stop

- `stop <port>`: run the two scoped `pkill` lines from step 3 for that port.
- `stop` alone: list tunnels from `127.0.0.1:4040/api/tunnels`. If exactly one forwards to a port with a `python3 -m http.server`, stop that one. If there are several, ask which.
- Confirm with `gw_list_endpoints` that the URL is gone. Report "Stopped tunnel and HTTP server on port <port>."

## Notes

- The free plan shows a browser interstitial on first visit. This is expected.
- The tunnel lives as long as the ngrok process.

## Examples

| Command                     | Effect                                             |
| --------------------------- | -------------------------------------------------- |
| `/serve`                    | Serve the current directory on port 8090           |
| `/serve report.html`        | Serve the parent directory; URL points to the file |
| `/serve ./dist --port 3000` | Serve `dist` on port 3000                          |
| `/serve stop 3000`          | Stop the tunnel and HTTP server on port 3000       |
