#!/usr/bin/env node
// Claude Code hook (PreToolUse, Bash) for this repository:
// - blocks tools/deploy.sh / `npm run deploy`: that script is from the Apps Script era and would
//   point public/config.js back at the frozen Google server;
// - runs `npm test` before any `git push` and blocks the push (exit 2) if it fails.
import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

let raw = "";
for await (const chunk of process.stdin) raw += chunk;

let cmd = "";
try {
  cmd = JSON.parse(raw).tool_input?.command || "";
} catch {
  process.exit(0);
}

if (/tools\/deploy\.sh|\bnpm\s+(run|run-script)\s+deploy\b/.test(cmd)) {
  process.stderr.write(
    "Blocked: tools/deploy.sh is the old Apps Script deploy and would point the app back at the " +
      "frozen Google server. Screens go live by pushing to the default branch (GitHub Actions); " +
      "the server by `npx wrangler deploy` from worker/. See CLAUDE.md, 'Going live'.\n",
  );
  process.exit(2);
}

if (!/\bgit\b[^;&|\n]*\bpush\b/.test(cmd)) process.exit(0);

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const run = spawnSync("npm", ["test"], {
  cwd: root,
  encoding: "utf8",
  shell: process.platform === "win32",
});
if (run.status === 0) process.exit(0);

// Show each failing test with the lines that explain it; fall back to the end of the output.
const out = `${run.stdout || ""}${run.stderr || ""}${run.error ? String(run.error) : ""}`;
const lines = out.split("\n");
const shown = [];
lines.forEach((line, i) => {
  if (/^\s*not ok\b/.test(line)) shown.push(...lines.slice(i, i + 12));
});
process.stderr.write(
  "Push stopped: npm test failed.\n" +
    (shown.length ? shown : lines).slice(-40).join("\n").trim() +
    "\nFix it and push again. Don't bypass this check (--no-verify or similar).\n",
);
process.exit(2);
