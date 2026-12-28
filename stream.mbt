///|
/// Split captured stdout into trimmed non-empty event lines.
pub fn non_empty_lines(output : String) -> Array[String] {
  let out : Array[String] = []
  for raw in output.split("\n") {
    let trimmed = raw.trim().to_owned()
    if !trimmed.is_empty() {
      out.push(trimmed)
    }
  }
  out
}

///|
/// Verify that expected substrings appear in monotonic non-decreasing line order.
pub fn check_ordered_substrings(
  lines : Array[String],
  expected_order : Array[String],
) -> Array[String] {
  let errors : Array[String] = []
  let mut cursor = 0
  for expected in expected_order {
    let mut found = false
    while cursor < lines.length() {
      let line = lines[cursor]
      cursor += 1
      if line.contains(expected) {
        found = true
        break
      }
    }
    if !found {
      errors.push("ordered event missing or out-of-order: '\{expected}'")
    }
  }
  errors
}

///|
/// Compute coalescing ratio (`raw_writes / observed_events`, or `0.0` when idle).
pub fn coalesce_ratio(raw_writes : Int32, observed_events : Int32) -> Double {
  if observed_events <= 0 {
    0.0
  } else {
    raw_writes.to_double() / observed_events.to_double()
  }
}
