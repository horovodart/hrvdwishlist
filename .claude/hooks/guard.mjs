#!/usr/bin/env node
// Claude Code hook (PreToolUse, Bash) for this repository: runs `npm test` before any `git push`
// and blocks the push (exit 2) if it fails. tools/deploy.sh runs the same tests itself first.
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
