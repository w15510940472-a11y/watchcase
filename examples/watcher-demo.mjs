import fs from "node:fs";
import path from "node:path";

const args = process.argv.slice(2);
const modeIdx = args.indexOf("--mode");
const mode = modeIdx >= 0 && modeIdx + 1 < args.length ? args[modeIdx + 1] : "debounced";
const dirArg = args.find(a => !a.startsWith("--") && a !== mode) || process.env.WATCH_DIR;

if (!dirArg) {
  process.stderr.write("missing watch directory\n");
  process.exit(2);
}

const watchDir = path.resolve(dirArg);
const timers = new Map();

function isEditorTemp(rel) {
  const base = path.posix.basename(rel);
  return base.startsWith(".tmp-") || base.endsWith(".swp") || base.endsWith(".swx") || base.endsWith("~");
}

const watcher = fs.watch(watchDir, { recursive: true }, (eventType, filename) => {
  if (!filename) return;
  const rel = String(filename).replace(/\\/g, "/");
  const full = path.join(watchDir, filename);

  if (mode === "naive") {
    process.stdout.write(`[raw] ${eventType}:${rel}\n`);
    try {
      const text = fs.readFileSync(full, "utf8");
      if (text.length > 0 && !text.endsWith("\n")) {
        process.stdout.write(`[raw] partial:${rel}\n`);
      }
    } catch {}
    return;
  }

  if (isEditorTemp(rel)) return;
  if (timers.has(rel)) clearTimeout(timers.get(rel));
  timers.set(
    rel,
    setTimeout(() => {
      timers.delete(rel);
      if (fs.existsSync(full)) {
        process.stdout.write(`[event] modify:${rel}\n`);
      } else {
        process.stdout.write(`[event] remove:${rel}\n`);
      }
    }, 100),
  );
});

process.stdin.resume();
process.stdin.on("end", () => {
  for (const t of timers.values()) clearTimeout(t);
  watcher.close();
  process.exit(0);
});

process.stdout.write("READY\n");
