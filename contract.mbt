///|
/// Raw runtime observations produced by running a Watchcase choreography.
pub(all) struct CaseObservation {
  ready_ok : Bool
  ready_error : String?
  post_ready_stdout : String
  stderr : String
  exit_code : Int32?
  timed_out_stop : Bool
}

///|
/// Evaluated contract verdict for a single Watchcase scenario.
pub(all) struct CaseVerdict {
  name : String
  passed : Bool
  observed_lines : Int32
  failures : Array[String]
}

///|
/// Evaluate post-ready watcher output, noise suppression, event counts, and exit status.
pub fn evaluate_case(spec : CaseSpec, obs : CaseObservation) -> CaseVerdict {
  let failures : Array[String] = []
  if !obs.ready_ok {
    let reason = match obs.ready_error {
      Some(msg) => msg
      None => "watcher did not become ready"
    }
    failures.push("readiness failed: \{reason}")
    return { name: spec.name, passed: false, observed_lines: 0, failures, }
  }
  let lines = non_empty_lines(obs.post_ready_stdout)
  let count : Int32 = lines.length()
  let joined = lines.join("\n")

  for req in spec.expect.must_match {
    if !joined.contains(req) {
      failures.push("missing expected output '\{req}'")
    }
  }
  for forbid in spec.expect.must_not_match {
    if joined.contains(forbid) {
      failures.push("unexpected noisy output matched '\{forbid}'")
    }
  }
  match spec.expect.min_lines {
    Some(min) =>
      if count < min {
        failures.push(
          "observed \{count} event line(s), expected at least \{min}",
        )
      }
    None => ()
  }
  match spec.expect.max_lines {
    Some(max) =>
      if count > max {
        failures.push(
          "observed \{count} event line(s), expected at most \{max} (debounce/coalesce failure)",
        )
      }
    None => ()
  }
  if spec.expect.clean_exit {
    if obs.timed_out_stop {
      failures.push("watcher timed out shutting down after settle window")
    } else {
      match obs.exit_code {
        Some(0) => ()
        Some(code) =>
          failures.push("watcher exited with code \{code}, expected 0")
        None => failures.push("watcher exited abnormally without exit code 0")
      }
    }
  }
  {
    name: spec.name,
    passed: failures.is_empty(),
    observed_lines: count,
    failures,
  }
}
