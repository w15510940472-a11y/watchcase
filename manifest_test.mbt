///|
test "validates watchcase manifest and blocks sandbox path traversal" {
  let src =
    #|{
    #|  "version": 1,
    #|  "cases": [
    #|    {
    #|      "name": "atomic-and-burst",
    #|      "command": "node",
    #|      "args": ["watcher.mjs", "{watch_dir}"],
    #|      "seed_files": { "src/app.ts": "console.log(1)\n" },
    #|      "ready": { "type": "stdout_contains", "text": "READY" },
    #|      "actions": [
    #|        { "type": "swap_noise", "path": "src/app.ts", "hold_ms": 30 },
    #|        { "type": "atomic_swap", "path": "src/app.ts", "content": "console.log(2)\n" },
    #|        { "type": "burst_writes", "path": "src/app.ts", "count": 10, "interval_ms": 5 }
    #|      ],
    #|      "settle_ms": 250,
    #|      "expect": {
    #|        "must_match": ["modify:src/app.ts"],
    #|        "must_not_match": [".swp", "unlink"],
    #|        "min_lines": 1,
    #|        "max_lines": 3
    #|      }
    #|    }
    #|  ]
    #|}
  let suite = @watchcase.parse_suite(src)
  assert_eq(suite.cases.length(), 1)
  assert_eq(suite.cases[0].actions.length(), 3)

  let traversal =
    #|{"version":1,"cases":[{"name":"bad","command":"node","actions":[{"type":"write_in_place","path":"../escape.txt","content":"x"}],"expect":{}}]}
  let msg = try @watchcase.parse_suite(traversal) catch {
    Invalid(..) as err => err.message()
  } noraise {
    _ => "unexpected success"
  }
  inspect(
    msg,
    content="$.cases[0].actions[0].path: sandbox path cannot traverse '..'",
  )
}
