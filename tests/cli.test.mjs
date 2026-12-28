import test from "node:test";
import assert from "node:assert/strict";
import cp from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");
const watchcaseBin = path.join(repoRoot, "_build", "js", "debug", "build", "cmd", "watchcase", "watchcase.js");
const demoWatcher = path.join(repoRoot, "examples", "watcher-demo.mjs");

function runCli(args) {
  return cp.spawnSync(process.execPath, [watchcaseBin, ...args], {
    encoding: "utf8",
    windowsHide: true,
    timeout: 25000,
  });
}

test("check validates manifest and rejects sandbox escape", () => {
  const ok = runCli(["check", path.join(repoRoot, "examples", "suite.json")]);
  assert.equal(ok.status, 0);
  assert.match(ok.stdout, /Valid suite: 1 case\(s\)/);

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "watchcase-bad-"));
  try {
    const badPath = path.join(tmpDir, "bad.json");
    fs.writeFileSync(badPath, JSON.stringify({
      version: 1,
      cases: [{
        name: "escape",
        command: "node",
        actions: [{ type: "atomic_swap", path: "../../bad.txt", content: "x" }],
        expect: {},
      }],
    }));
    const bad = runCli(["check", badPath]);
    assert.equal(bad.status, 2);
    assert.match(bad.stderr, /sandbox path cannot traverse/);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("run verifies debounced atomic saves and suppresses editor noise", () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "watchcase-pass-"));
  try {
    const suitePath = path.join(tmpDir, "suite.json");
    fs.writeFileSync(suitePath, JSON.stringify({
      version: 1,
      cases: [
        {
          name: "debounced-atomic-burst",
          command: process.execPath,
          args: [demoWatcher, "--mode", "debounced", "{watch_dir}"],
          seed_files: { "src/app.ts": "v=0\n" },
          ready: { type: "stdout_contains", text: "READY" },
          actions: [
            { type: "swap_noise", path: "src/app.ts", hold_ms: 30 },
            { type: "atomic_swap", path: "src/app.ts", content: "v=1\n" },
            { type: "sleep_ms", ms: 160 },
            { type: "burst_writes", path: "src/app.ts", count: 10, interval_ms: 5 },
          ],
          settle_ms: 280,
          expect: {
            must_match: ["modify:src/app.ts"],
            must_not_match: [".swp", ".tmp-", "remove:src/app.ts"],
            min_lines: 2,
            max_lines: 3,
            clean_exit: true,
          },
        },
      ],
    }));

    const res = runCli(["run", suitePath, "--json"]);
    assert.equal(res.status, 0, res.stderr + "\n" + res.stdout);
    const report = JSON.parse(res.stdout);
    assert.equal(report.passed, true);
    assert.equal(report.passed_count, 1);
    assert.ok(report.cases[0].observed_lines >= 2 && report.cases[0].observed_lines <= 3);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("run catches naive un-debounced watcher leaking swap noise, partial reads, and event storms", () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "watchcase-fail-"));
  try {
    const suitePath = path.join(tmpDir, "suite.json");
    fs.writeFileSync(suitePath, JSON.stringify({
      version: 1,
      cases: [
        {
          name: "naive-leak-and-burst",
          command: process.execPath,
          args: [demoWatcher, "--mode", "naive", "{watch_dir}"],
          seed_files: { "notes.txt": "init\n" },
          ready: { type: "stdout_contains", text: "READY" },
          actions: [
            { type: "swap_noise", path: "notes.txt", hold_ms: 25 },
            { type: "slow_write", path: "notes.txt", part1: "half-", part2: "done\n", gap_ms: 50 },
            { type: "burst_writes", path: "notes.txt", count: 8, interval_ms: 5 },
          ],
          settle_ms: 200,
          expect: {
            must_match: ["notes.txt"],
            must_not_match: [".swp", "partial:notes.txt"],
            max_lines: 3,
            clean_exit: true,
          },
        },
      ],
    }));

    const res = runCli(["run", suitePath, "--json"]);
    assert.equal(res.status, 1, res.stdout);
    const report = JSON.parse(res.stdout);
    assert.equal(report.passed, false);
    const joined = report.cases[0].failures.join(" | ");
    assert.match(joined, /unexpected noisy output matched '\.swp'/);
    assert.match(joined, /unexpected noisy output matched 'partial:notes\.txt'/);
    assert.match(joined, /debounce\/coalesce failure/);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
