///|
test "evaluate_case accepts debounced atomic output and flags burst or noise violations" {
  let spec : @watchcase.CaseSpec = {
    name: "debounce-check",
    command: "node",
    args: [],
    env: Map([]),
    seed_files: Map([]),
    ready: StdoutContains("READY"),
    ready_timeout_ms: 2000,
    actions: [BurstWrite(path="a.txt", count=10, interval_ms=5, prefix="v")],
    settle_ms: 200,
    expect: {
      must_match: ["modify:a.txt"],
      must_not_match: [".swp", "empty-read"],
      min_lines: Some(1),
      max_lines: Some(2),
      clean_exit: true,
    },
  }

  let ok = @watchcase.evaluate_case(spec, {
    ready_ok: true,
    ready_error: None,
    post_ready_stdout: "\n  [event] modify:a.txt \r\n",
    stderr: "",
    exit_code: Some(0),
    timed_out_stop: false,
  })
  assert_eq(ok.passed, true)
  assert_eq(ok.observed_lines, 1)

  let noisy = @watchcase.evaluate_case(spec, {
    ready_ok: true,
    ready_error: None,
    post_ready_stdout: "[event] a.txt.swp\n[event] empty-read\n[event] modify:a.txt\n[event] modify:a.txt\n",
    stderr: "",
    exit_code: Some(1),
    timed_out_stop: false,
  })
  assert_eq(noisy.passed, false)
  assert_eq(noisy.failures.length(), 4)
}
