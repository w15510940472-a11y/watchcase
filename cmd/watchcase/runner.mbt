///|
fn encode_case_json(spec : @spec.CaseSpec) -> String {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(spec.name)
  obj["command"] = Json::string(spec.command)
  obj["args"] = Json::array(spec.args.map(a => Json::string(a)))
  let env_obj : Map[String, Json] = Map([])
  for k, v in spec.env {
    env_obj[k] = Json::string(v)
  }
  obj["env"] = Json::object(env_obj)
  let seed_obj : Map[String, Json] = Map([])
  for k, v in spec.seed_files {
    seed_obj[k] = Json::string(v)
  }
  obj["seed_files"] = Json::object(seed_obj)
  let ready_obj : Map[String, Json] = Map([])
  match spec.ready {
    DelayMs(ms) => {
      ready_obj["type"] = Json::string("delay_ms")
      ready_obj["delay_ms"] = Json::number(ms.to_double())
    }
    StdoutContains(text) => {
      ready_obj["type"] = Json::string("stdout_contains")
      ready_obj["text"] = Json::string(text)
    }
  }
  obj["ready"] = Json::object(ready_obj)
  obj["ready_timeout_ms"] = Json::number(spec.ready_timeout_ms.to_double())
  obj["actions"] = Json::array(
    spec.actions.map(act => {
      let m : Map[String, Json] = Map([])
      match act {
        SleepMs(ms) => {
          m["type"] = Json::string("sleep_ms")
          m["ms"] = Json::number(ms.to_double())
        }
        WriteInPlace(path~, content~) => {
          m["type"] = Json::string("write_in_place")
          m["path"] = Json::string(path)
          m["content"] = Json::string(content)
        }
        AtomicSwap(path~, content~, temp_prefix~) => {
          m["type"] = Json::string("atomic_swap")
          m["path"] = Json::string(path)
          m["content"] = Json::string(content)
          m["temp_prefix"] = Json::string(temp_prefix)
        }
        SlowWrite(path~, part1~, part2~, gap_ms~) => {
          m["type"] = Json::string("slow_write")
          m["path"] = Json::string(path)
          m["part1"] = Json::string(part1)
          m["part2"] = Json::string(part2)
          m["gap_ms"] = Json::number(gap_ms.to_double())
        }
        BurstWrite(path~, count~, interval_ms~, prefix~) => {
          m["type"] = Json::string("burst_writes")
          m["path"] = Json::string(path)
          m["count"] = Json::number(count.to_double())
          m["interval_ms"] = Json::number(interval_ms.to_double())
          m["prefix"] = Json::string(prefix)
        }
        RemoveFile(path~) => {
          m["type"] = Json::string("remove_file")
          m["path"] = Json::string(path)
        }
        RenameFile(from~, to~) => {
          m["type"] = Json::string("rename_file")
          m["from"] = Json::string(from)
          m["to"] = Json::string(to)
        }
        SwapNoise(path~, swap_name~, hold_ms~) => {
          m["type"] = Json::string("swap_noise")
          m["path"] = Json::string(path)
          m["swap_name"] = Json::string(swap_name)
          m["hold_ms"] = Json::number(hold_ms.to_double())
        }
      }
      Json::object(m)
    }),
  )
  obj["settle_ms"] = Json::number(spec.settle_ms.to_double())
  Json::object(obj).stringify()
}

///|
fn json_bool(obj : Map[String, Json], key : String) -> Bool {
  match obj.get(key) {
    Some(True) => true
    _ => false
  }
}

///|
fn json_int(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn json_string(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn decode_observation(raw_json : String) -> @spec.CaseObservation {
  let root = @json.parse(raw_json) catch { _ => Json::object(Map([])) }
  let obj = match root {
    Object(m) => m
    _ => Map([])
  }
  {
    ready_ok: json_bool(obj, "ready_ok"),
    ready_error: json_string(obj, "ready_error"),
    post_ready_stdout: json_string(obj, "post_ready_stdout").unwrap_or(""),
    stderr: json_string(obj, "stderr").unwrap_or(""),
    exit_code: json_int(obj, "exit_code"),
    timed_out_stop: json_bool(obj, "timed_out_stop"),
  }
}

///|
fn run_suite(
  suite : @spec.Suite,
  base_dir : String,
  filter : String?,
  format : String,
) -> Unit {
  let selected : Array[@spec.CaseSpec] = []
  for c in suite.cases {
    match filter {
      Some(name) if c.name != name => continue
      _ => selected.push(c)
    }
  }
  if selected.is_empty() {
    stderr_line("no matching case found")
    set_exit_code(2)
    return
  }
  let verdicts : Array[@spec.CaseVerdict] = []
  fn step(idx : Int32) -> Unit {
    if idx >= selected.length() {
      let report = match format {
        "json" => @spec.format_suite_json(verdicts)
        "junit" => @spec.format_suite_junit_xml(verdicts)
        _ => @spec.format_suite_text(verdicts)
      }
      stdout_line(report)
      let all_ok = verdicts.iter().all(v => v.passed)
      set_exit_code(if all_ok { 0 } else { 1 })
      return
    }
    let spec = selected[idx]
    execute_watch_case_js(encode_case_json(spec), base_dir, raw_obs => {
      let obs = decode_observation(raw_obs)
      verdicts.push(@spec.evaluate_case(spec, obs))
      step(idx + 1)
    })
  }
  step(0)
}
