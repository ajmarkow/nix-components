/**
 * Atuin plugin for opencode.
 *
 * Tracks bash commands executed by opencode in Atuin history with author
 * `opencode`.
 *
 * Install with:
 *   atuin setup --only --agent-history
 *
 * Then restart opencode.
 */

import { spawn } from "node:child_process";

const ATUIN_AUTHOR = "opencode";
// Replaced with atuin's absolute path at install: a harness started outside a shell doesn't have
// the shell's PATH.
const ATUIN = "@atuin@";
const ATUIN_TIMEOUT_MS = 10_000;

// opencode 2 names its shell tool `shell` (opencode 1 kept the id `bash`).
const SHELL_TOOL = "shell";

// A command that did not exit on its own reports a null exit code, so
// substitute the conventional code for each of the two ways that happens.
const EXIT_ABORTED = 130;
const EXIT_TIMED_OUT = 124;

// A denied command reaches neither the shell hook nor "execute.after", so its
// proposal is never claimed and would sit in the map for the life of the
// session. Bound the map to cap that. Evicting the oldest can in principle drop
// a command still waiting at its permission prompt, which just goes unrecorded,
// but only a handful of calls are ever genuinely in flight at once.
const MAX_PROPOSED = 128;

interface Proposal {
  command: string;
  intent?: string;
}

interface Entry {
  historyId: string;
  cwd: string;
}

interface AtuinResult {
  code: number | null;
  stdout: string;
}

// The tool "execute.after" event, as opencode 2.3.0 sends it.
interface AfterEvent {
  status?: string;
  result?: {
    output?: { output?: unknown; exitCode?: unknown };
    metadata?: { exit?: unknown };
  };
  error?: { message?: unknown };
}

/**
 * Run Atuin, resolving rather than rejecting on every failure.
 *
 * Spawned without a shell: a recorded command is arbitrary text that has to
 * reach Atuin as a single argv entry unmangled, which rules out the Bun shell
 * the plugin API hands us.
 */
function atuin(
  args: string[],
  cwd: string,
  input?: string,
): Promise<AtuinResult> {
  return new Promise((resolve) => {
    let child: ReturnType<typeof spawn>;
    try {
      const stdin = input === undefined ? "ignore" : "pipe";
      child = spawn(ATUIN, args, { cwd, stdio: [stdin, "pipe", "ignore"] });
    } catch {
      resolve({ code: null, stdout: "" });
      return;
    }
    child.stdin?.on("error", () => {});
    child.stdin?.end(input);

    let stdout = "";
    let settled = false;
    const timer = setTimeout(() => child.kill("SIGKILL"), ATUIN_TIMEOUT_MS);

    const settle = (result: AtuinResult) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolve(result);
    };

    child.stdout?.setEncoding("utf8");
    child.stdout?.on("data", (chunk: string) => {
      stdout += chunk;
    });
    child.on("error", () => settle({ code: null, stdout: "" }));
    child.on("close", (code) => settle({ code, stdout }));
  });
}

// Tells Atuin the session started in `cwd`, so who its thread will be shared
// with on Atuin Hub can be told before its first message.
async function sessionStarted(sessionId: string, cwd: string): Promise<void> {
  const event = { hook_event_name: "SessionStart", session_id: sessionId, cwd };
  await atuin(["hook", ATUIN_AUTHOR], cwd, JSON.stringify(event));
}

async function startHistory(
  cwd: string,
  proposal: Proposal,
): Promise<string | undefined> {
  const args = [
    "history",
    "start",
    "--author",
    ATUIN_AUTHOR,
    "--author-kind",
    "agent",
  ];
  if (proposal.intent) args.push("--intent", proposal.intent);
  args.push("--", proposal.command);

  const result = await atuin(args, cwd);
  if (result.code !== 0) return undefined;

  const historyId = result.stdout.trim();
  return historyId.length > 0 ? historyId : undefined;
}

// The tool records an abort or a timeout in its output text rather than as an
// exit code, so string matching is the only way to tell the two apart.
function exitCodeFrom(event: AfterEvent): number {
  const code = event.result?.output?.exitCode ?? event.result?.metadata?.exit;
  if (typeof code === "number") return code;

  const out = event.result?.output?.output;
  const text = [
    typeof out === "string" ? out : "",
    String(event.error?.message ?? ""),
  ].join("\n");
  if (/aborted/i.test(text)) return EXIT_ABORTED;
  if (/exceeding timeout \d+ ms|timed out/i.test(text)) return EXIT_TIMED_OUT;
  return 1;
}

// Matches the quoting secretty.ts uses when it wraps a command.
function shellQuoted(value: string): string {
  return "'" + value.replaceAll("'", "'\"'\"'") + "'";
}

// A rejected hook aborts opencode's tool call and discards the command's
// output. A missing history entry is always the better failure.
async function swallowFailures(
  work: () => void | Promise<void>,
): Promise<void> {
  try {
    await work();
  } catch {
    // Deliberately ignored.
  }
}

// opencode 2 plugin shape: a default export with an id and setup(ctx);
// opencode 2 rejects opencode 1's named-export plugins outright.
export default {
  id: "atuin",
  async setup(ctx: any) {
    // Commands opencode has proposed but not yet run, keyed by tool call ID.
    const proposed = new Map<string, Proposal & { sessionID?: string }>();
    // Atuin history IDs for commands that did start, keyed by tool call ID.
    const running = new Map<string, Entry>();
    // opencode 2 sends no session-created event to plugins in `opencode run`,
    // so a session is announced on its first command instead.
    const announced = new Set<string>();

    // Fires before the permission prompt, so only remember the command here.
    // Starting an entry would record commands the user went on to deny.
    await ctx.tool.hook("execute.before", (event: any) =>
      swallowFailures(() => {
        if (event.tool !== SHELL_TOOL || typeof event.id !== "string") return;
        const { command, description } = (event.input ?? {}) as {
          command?: unknown;
          description?: unknown;
        };
        if (typeof command !== "string" || command.length === 0) return;

        if (proposed.size >= MAX_PROPOSED) {
          const oldest = proposed.keys().next().value;
          if (oldest !== undefined) proposed.delete(oldest);
        }
        proposed.set(event.id, {
          command,
          intent:
            typeof description === "string" && description.length > 0
              ? description
              : undefined,
          sessionID:
            typeof event.sessionID === "string" ? event.sessionID : undefined,
        });
      }),
    );

    // Runs after the permission prompt, right before the command, and is the
    // only hook given the resolved working directory. It carries no call ID,
    // so it claims the oldest proposal for the same command. It also fires
    // for user-run shells, which match no proposal and are skipped.
    //
    // The proposal holds the command as this plugin saw it. Plugins run in
    // file-name order, so atuin.ts sees the command before secretty.ts wraps
    // it, while this hook sees the wrapped form; either one may match.
    await ctx.shell.hook("create.before", (event: any) =>
      swallowFailures(async () => {
        const command = event.command;
        if (typeof command !== "string") return;
        let claimed: string | undefined;
        for (const [id, p] of proposed) {
          if (
            p.command === command ||
            command.endsWith(shellQuoted(p.command))
          ) {
            claimed = id;
            break;
          }
        }
        if (claimed === undefined) return;
        const proposal = proposed.get(claimed)!;
        proposed.delete(claimed);

        const cwd =
          typeof event.cwd === "string" && event.cwd !== ""
            ? event.cwd
            : process.cwd();
        if (proposal.sessionID && !announced.has(proposal.sessionID)) {
          announced.add(proposal.sessionID);
          await sessionStarted(proposal.sessionID, cwd);
        }
        const historyId = await startHistory(cwd, proposal);
        if (historyId) running.set(claimed, { historyId, cwd });
      }),
    );

    await ctx.tool.hook("execute.after", (event: any) =>
      swallowFailures(async () => {
        if (event.tool !== SHELL_TOOL || typeof event.id !== "string") return;
        proposed.delete(event.id);

        const entry = running.get(event.id);
        if (!entry) return;
        running.delete(event.id);

        await atuin(
          [
            "history",
            "end",
            entry.historyId,
            "--exit",
            String(exitCodeFrom(event)),
          ],
          entry.cwd,
        );
      }),
    );
  },
};
