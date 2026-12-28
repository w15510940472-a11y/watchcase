# Watchcase

Declarative cross-platform file-watcher and editor-save choreography contract runner.

OS file watchers (`inotify`, `kqueue`, `ReadDirectoryChangesW`) behave inconsistently under real-world editor saves, swap files, half-finished writes, and burst edits. **Watchcase** runs any watcher CLI in an isolated sandbox (`{watch_dir}`), replays deterministic filesystem choreography, and verifies that emitted events stay debounced, accurate, and noise-free:

- `swap_noise`: creates and removes `.swp` temp artifacts that watchers must ignore
- `atomic_swap`: writes a sibling temp file and `rename`s over the target (VS Code / Vim / JetBrains safe-write)
- `slow_write`: pauses mid-write to catch premature partial or empty file reads
- `burst_writes`: emits rapid consecutive writes to verify debounce coalescing within `[min_lines, max_lines]`
- `write_in_place`, `rename_file`, `remove_file`, `sleep_ms`
- Path-traversal guard (`validate_sandbox_path`), pure MoonBit editor-temp matcher (`is_editor_temp_path`, `glob_match`), JSON & `--junit` XML reporting

## Installation

Add the library to an existing MoonBit module:

```bash
moon add w15510940472-a11y/watchcase
```

Or build and run the CLI directly from source (requires MoonBit `moonc >= 1.0.0-rc3` and Node.js 20+):

```bash
git clone https://github.com/w15510940472-a11y/watchcase.git
cd watchcase
moon build --target js
node _build/js/debug/build/cmd/watchcase/watchcase.js --help
```

## Library Usage (MoonBit)

```moonbit
test "classify editor swap files and evaluate debounced watcher output" {
  assert_eq(@watchcase.is_editor_temp_path("src/.tmp-app.ts"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/app.ts"), false)

  let src =
    #|{
    #|  "version": 1,
    #|  "cases": [{
    #|    "name": "atomic-save",
    #|    "command": "node",
    #|    "args": ["watcher.mjs", "{watch_dir}"],
    #|    "actions": [{ "type": "atomic_swap", "path": "a.ts", "content": "v1\n" }],
    #|    "expect": { "must_match": ["modify:a.ts"], "must_not_match": [".tmp-"], "max_lines": 2 }
    #|  }]
    #|}
  let suite = @watchcase.parse_suite(src)
  let verdict = @watchcase.evaluate_case(suite.cases[0], {
    ready_ok: true,
    ready_error: None,
    post_ready_stdout: "[event] modify:a.ts\n",
    stderr: "",
    exit_code: Some(0),
    timed_out_stop: false,
  })
  assert_eq(verdict.passed, true)
}
```

## CLI Usage & Reproducible Example

```bash
moon check --target js --deny-warn
moon test --target js --deny-warn
moon build --target js

node _build/js/debug/build/cmd/watchcase/watchcase.js check examples/suite.json
node _build/js/debug/build/cmd/watchcase/watchcase.js run examples/suite.json
node _build/js/debug/build/cmd/watchcase/watchcase.js run examples/suite.json --json
node _build/js/debug/build/cmd/watchcase/watchcase.js run examples/suite.json --junit

node --test tests/cli.test.mjs
```

## Architecture

- Core MoonBit library (`model.mbt`, `manifest.mbt`, `matcher.mbt`, `stream.mbt`, `contract.mbt`, `report.mbt`)
- CLI executable & isolated sandbox runner (`cmd/watchcase/`)
- Executable examples (`examples/watcher-demo.mjs`, `examples/suite.json`) & e2e tests (`tests/cli.test.mjs`)

## License

MIT — see [LICENSE](./LICENSE).
