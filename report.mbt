///|
fn json_escape(text : String) -> String {
  Json::string(text).stringify()
}

///|
fn xml_escape(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&apos;")
}

///|
pub fn format_suite_json(verdicts : Array[CaseVerdict]) -> String {
  let mut passed_count = 0
  let mut failed_count = 0
  let case_strs : Array[String] = []
  for v in verdicts {
    if v.passed {
      passed_count += 1
    } else {
      failed_count += 1
    }
    let fail_items : Array[String] = []
    for f in v.failures {
      fail_items.push(json_escape(f))
    }
    let fails_json = fail_items.join(",")
    case_strs.push(
      "{\"name\":\{json_escape(v.name)},\"passed\":\{v.passed},\"observed_lines\":\{v.observed_lines},\"failures\":[\{fails_json}]}",
    )
  }
  let all_passed = failed_count == 0
  let cases_json = case_strs.join(",")
  "{\"passed\":\{all_passed},\"total\":\{verdicts.length()},\"passed_count\":\{passed_count},\"failed_count\":\{failed_count},\"cases\":[\{cases_json}]}"
}

///|
pub fn format_suite_text(verdicts : Array[CaseVerdict]) -> String {
  let lines : Array[String] = []
  let mut passed_count = 0
  for v in verdicts {
    let status = if v.passed {
      passed_count += 1
      "PASS"
    } else {
      "FAIL"
    }
    lines.push("[\{status}] \{v.name} (events=\{v.observed_lines})")
    for f in v.failures {
      lines.push("       - \{f}")
    }
  }
  let total = verdicts.length()
  let failed = total - passed_count
  lines.push("Summary: \{passed_count}/\{total} passed, \{failed} failed")
  lines.join("\n")
}

///|
pub fn format_suite_junit_xml(verdicts : Array[CaseVerdict]) -> String {
  let mut failures_count = 0
  let bodies : Array[String] = []
  for v in verdicts {
    let ename = xml_escape(v.name)
    if v.passed {
      bodies.push("  <testcase classname=\"watchcase\" name=\"\{ename}\"/>")
    } else {
      failures_count += 1
      let msg = xml_escape(v.failures.join("; "))
      bodies.push(
        "  <testcase classname=\"watchcase\" name=\"\{ename}\">\n    <failure message=\"watcher contract violation\">\{msg}</failure>\n  </testcase>",
      )
    }
  }
  let header = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuite name=\"watchcase\" tests=\"\{verdicts.length()}\" failures=\"\{failures_count}\">"
  let inner = bodies.join("\n")
  if inner.is_empty() {
    "\{header}\n</testsuite>"
  } else {
    "\{header}\n\{inner}\n</testsuite>"
  }
}
