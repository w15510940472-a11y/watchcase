///|
extern "js" fn execute_watch_case_js(
  case_json : String,
  base_dir : String,
  done : (String) -> Unit,
) =
  #| (caseJson, baseDir, done) => {
  #|   const cp = process.getBuiltinModule("node:child_process");
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const os = process.getBuiltinModule("node:os");
  #|   const path = process.getBuiltinModule("node:path");
  #|
  #|   const spec = JSON.parse(caseJson);
  #|   const sleep = ms => new Promise(r => setTimeout(r, ms));
  #|
  #|   function forceKillTree(pid) {
  #|     if (!pid || pid <= 0) return Promise.resolve();
  #|     if (process.platform === "win32") {
  #|       return new Promise(resolve => {
  #|         cp.execFile("taskkill.exe", ["/PID", String(pid), "/T", "/F"], { windowsHide: true }, () => resolve());
  #|       });
  #|     }
  #|     try { process.kill(-pid, "SIGKILL"); } catch {}
  #|     try { process.kill(pid, "SIGKILL"); } catch {}
  #|     return Promise.resolve();
  #|   }
  #|
  #|   (async () => {
  #|     const watchDir = fs.mkdtempSync(path.join(os.tmpdir(), "watchcase-"));
  #|     let child = null;
  #|     let stdoutBuf = "";
  #|     let stderrBuf = "";
  #|     let postReadyOffset = 0;
  #|     let exited = false;
  #|     let exitCode = null;
  #|     let spawnErr = null;
  #|     let timedOutStop = false;
  #|
  #|     try {
  #|       for (const [rel, content] of Object.entries(spec.seed_files || {})) {
  #|         const full = path.join(watchDir, rel);
  #|         fs.mkdirSync(path.dirname(full), { recursive: true });
  #|         fs.writeFileSync(full, content, "utf8");
  #|       }
  #|
  #|       const resolvedArgs = (spec.args || []).map(a => a.replaceAll("{watch_dir}", watchDir));
  #|       const mergedEnv = Object.assign({}, process.env, spec.env || {}, { WATCH_DIR: watchDir });
  #|
  #|       child = cp.spawn(spec.command, resolvedArgs, {
  #|         cwd: baseDir,
  #|         env: mergedEnv,
  #|         stdio: ["pipe", "pipe", "pipe"],
  #|         windowsHide: true,
  #|         detached: process.platform !== "win32",
  #|       });
  #|
  #|       let closeResolve;
  #|       const closePromise = new Promise(r => { closeResolve = r; });
  #|       child.stdout.on("data", d => { stdoutBuf += d.toString("utf8"); });
  #|       child.stderr.on("data", d => { stderrBuf += d.toString("utf8"); });
  #|       child.on("error", err => {
  #|         spawnErr = err.message || String(err);
  #|         exited = true;
  #|         closeResolve();
  #|       });
  #|       child.on("close", code => {
  #|         exited = true;
  #|         exitCode = code === null || code === undefined ? null : code;
  #|         closeResolve();
  #|       });
  #|
  #|       async function waitReady() {
  #|         const ready = spec.ready;
  #|         if (ready.type === "delay_ms") {
  #|           await sleep(ready.delay_ms);
  #|           if (spawnErr) return { ok: false, error: spawnErr };
  #|           if (exited) return { ok: false, error: "watcher exited before readiness delay elapsed" };
  #|           postReadyOffset = stdoutBuf.length;
  #|           return { ok: true, error: null };
  #|         }
  #|         const deadline = Date.now() + spec.ready_timeout_ms;
  #|         while (Date.now() <= deadline) {
  #|           if (spawnErr) return { ok: false, error: spawnErr };
  #|           if (exited) return { ok: false, error: "watcher exited before printing readiness marker" };
  #|           const idx = stdoutBuf.indexOf(ready.text);
  #|           if (idx >= 0) {
  #|             let end = idx + ready.text.length;
  #|             if (stdoutBuf[end] === "\r") end += 1;
  #|             if (stdoutBuf[end] === "\n") end += 1;
  #|             postReadyOffset = end;
  #|             await sleep(30);
  #|             return { ok: true, error: null };
  #|           }
  #|           await sleep(20);
  #|         }
  #|         return { ok: false, error: `timed out after ${spec.ready_timeout_ms}ms waiting for '${ready.text}'` };
  #|       }
  #|
  #|       const readyRes = await waitReady();
  #|       if (!readyRes.ok) {
  #|         if (child.pid && !exited) await forceKillTree(child.pid);
  #|         await Promise.race([closePromise, sleep(800)]);
  #|         done(JSON.stringify({
  #|           ready_ok: false,
  #|           ready_error: readyRes.error,
  #|           post_ready_stdout: "",
  #|           stderr: stderrBuf,
  #|           exit_code: exitCode,
  #|           timed_out_stop: false,
  #|         }));
  #|         return;
  #|       }
  #|
  #|       for (const act of spec.actions) {
  #|         if (act.type === "sleep_ms") {
  #|           await sleep(act.ms);
  #|         } else if (act.type === "write_in_place") {
  #|           const target = path.join(watchDir, act.path);
  #|           fs.mkdirSync(path.dirname(target), { recursive: true });
  #|           fs.writeFileSync(target, act.content, "utf8");
  #|         } else if (act.type === "atomic_swap") {
  #|           const target = path.join(watchDir, act.path);
  #|           const dir = path.dirname(target);
  #|           fs.mkdirSync(dir, { recursive: true });
  #|           const tmpFile = path.join(dir, `${act.temp_prefix}${path.basename(target)}`);
  #|           fs.writeFileSync(tmpFile, act.content, "utf8");
  #|           fs.renameSync(tmpFile, target);
  #|         } else if (act.type === "slow_write") {
  #|           const target = path.join(watchDir, act.path);
  #|           fs.mkdirSync(path.dirname(target), { recursive: true });
  #|           const fd = fs.openSync(target, "w");
  #|           try {
  #|             fs.writeSync(fd, act.part1, null, "utf8");
  #|             await sleep(act.gap_ms);
  #|             fs.writeSync(fd, act.part2, null, "utf8");
  #|           } finally {
  #|             fs.closeSync(fd);
  #|           }
  #|         } else if (act.type === "burst_writes") {
  #|           const target = path.join(watchDir, act.path);
  #|           fs.mkdirSync(path.dirname(target), { recursive: true });
  #|           for (let i = 0; i < act.count; i++) {
  #|             fs.writeFileSync(target, `${act.prefix}${i}\n`, "utf8");
  #|             if (act.interval_ms > 0 && i + 1 < act.count) await sleep(act.interval_ms);
  #|           }
  #|         } else if (act.type === "remove_file") {
  #|           const target = path.join(watchDir, act.path);
  #|           try { fs.unlinkSync(target); } catch {}
  #|         } else if (act.type === "rename_file") {
  #|           const src = path.join(watchDir, act.from);
  #|           const dst = path.join(watchDir, act.to);
  #|           fs.mkdirSync(path.dirname(dst), { recursive: true });
  #|           fs.renameSync(src, dst);
  #|         } else if (act.type === "swap_noise") {
  #|           const swapFull = path.join(watchDir, act.swap_name);
  #|           fs.mkdirSync(path.dirname(swapFull), { recursive: true });
  #|           fs.writeFileSync(swapFull, "vim-swap-temp", "utf8");
  #|           await sleep(act.hold_ms);
  #|           try { fs.unlinkSync(swapFull); } catch {}
  #|         }
  #|       }
  #|
  #|       await sleep(spec.settle_ms);
  #|
  #|       if (!exited) {
  #|         try { child.stdin.end(); } catch {}
  #|         const stopRes = await Promise.race([
  #|           closePromise.then(() => "stopped"),
  #|           sleep(1500).then(() => "timeout"),
  #|         ]);
  #|         if (stopRes === "timeout" && !exited) {
  #|           timedOutStop = true;
  #|           if (child.pid) await forceKillTree(child.pid);
  #|           await Promise.race([closePromise, sleep(1000)]);
  #|         }
  #|       }
  #|
  #|       done(JSON.stringify({
  #|         ready_ok: true,
  #|         ready_error: null,
  #|         post_ready_stdout: stdoutBuf.slice(postReadyOffset),
  #|         stderr: stderrBuf,
  #|         exit_code: exitCode,
  #|         timed_out_stop: timedOutStop,
  #|       }));
  #|     } finally {
  #|       if (child && child.pid && !exited) await forceKillTree(child.pid);
  #|       try { fs.rmSync(watchDir, { recursive: true, force: true }); } catch {}
  #|     }
  #|   })();
  #| }
