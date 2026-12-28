///|
#derive(Debug)
pub suberror ManifestError {
  Invalid(path~ : String, detail~ : String)
}

///|
pub fn ManifestError::message(self : ManifestError) -> String {
  let Invalid(path~, detail~) = self
  "\{path}: \{detail}"
}

///|
fn object_fields(
  value : Json,
  path : String,
) -> Map[String, Json] raise ManifestError {
  match value {
    Object(fields) => fields
    _ => raise Invalid(path~, detail="expected an object")
  }
}

///|
fn only_fields(
  fields : Map[String, Json],
  allowed : Array[String],
  path : String,
) -> Unit raise ManifestError {
  for key, _ in fields {
    guard allowed.contains(key) else {
      raise Invalid(path="\{path}.\{key}", detail="unknown field")
    }
  }
}

///|
fn required(
  fields : Map[String, Json],
  key : String,
  path : String,
) -> Json raise ManifestError {
  match fields.get(key) {
    Some(value) => value
    None => raise Invalid(path="\{path}.\{key}", detail="required field")
  }
}

///|
fn integer_value(
  value : Json,
  min : Int32,
  max : Int32,
  path : String,
) -> Int32 raise ManifestError {
  if value is Number(n, ..) && n >= min.to_double() && n <= max.to_double() {
    let result = n.to_int()
    if result.to_double() == n {
      return result
    }
  }
  raise Invalid(path~, detail="expected an integer from \{min} to \{max}")
}

///|
fn nonempty_text(value : Json, path : String) -> String raise ManifestError {
  match value {
    String(text) if !text.is_empty() => text
    _ => raise Invalid(path~, detail="expected a nonempty string")
  }
}

///|
fn any_text(value : Json, path : String) -> String raise ManifestError {
  match value {
    String(text) => text
    _ => raise Invalid(path~, detail="expected a string")
  }
}

///|
fn bool_value(value : Json, path : String) -> Bool raise ManifestError {
  match value {
    True => true
    False => false
    _ => raise Invalid(path~, detail="expected a boolean")
  }
}

///|
/// Ensure sandbox relative paths stay inside `{watch_dir}`.
pub fn validate_sandbox_path(
  rel : String,
  path : String,
) -> String raise ManifestError {
  guard !rel.is_empty() else {
    raise Invalid(path~, detail="path cannot be empty")
  }
  guard !rel.has_prefix("/") &&
    !rel.has_prefix("\\") &&
    !(rel.length() >= 2 && rel.contains(":")) else {
    raise Invalid(path~, detail="sandbox path must be relative")
  }
  let normalized = rel.replace_all(old="\\", new="/")
  for part in normalized.split("/") {
    let seg = part.to_owned()
    guard seg != ".." else {
      raise Invalid(path~, detail="sandbox path cannot traverse '..'")
    }
  }
  normalized
}

///|
fn parse_string_map(
  fields : Map[String, Json],
  key : String,
  validate_keys_as_paths : Bool,
  path : String,
) -> Map[String, String] raise ManifestError {
  let out : Map[String, String] = Map([])
  match fields.get(key) {
    None => out
    Some(Object(items)) => {
      for k, v in items {
        let entry_path = "\{path}.\{key}.\{k}"
        let clean_key = if validate_keys_as_paths {
          validate_sandbox_path(k, entry_path)
        } else {
          guard !k.is_empty() else {
            raise Invalid(path="\{path}.\{key}", detail="empty key is invalid")
          }
          k
        }
        out[clean_key] = any_text(v, entry_path)
      }
      out
    }
    Some(_) => raise Invalid(path="\{path}.\{key}", detail="expected an object")
  }
}

///|
fn string_array(
  fields : Map[String, Json],
  key : String,
  path : String,
) -> Array[String] raise ManifestError {
  match fields.get(key) {
    None => []
    Some(Array(items)) => {
      let out : Array[String] = []
      for i, item in items {
        out.push(nonempty_text(item, "\{path}.\{key}[\{i}]"))
      }
      out
    }
    Some(_) => raise Invalid(path="\{path}.\{key}", detail="expected an array")
  }
}

///|
fn parse_ready(value : Json, path : String) -> ReadySpec raise ManifestError {
  let fields = object_fields(value, path)
  let kind = nonempty_text(required(fields, "type", path), "\{path}.type")
  match kind {
    "delay_ms" => {
      only_fields(fields, ["type", "delay_ms"], path)
      DelayMs(
        integer_value(
          required(fields, "delay_ms", path),
          0,
          60000,
          "\{path}.delay_ms",
        ),
      )
    }
    "stdout_contains" => {
      only_fields(fields, ["type", "text"], path)
      StdoutContains(
        nonempty_text(required(fields, "text", path), "\{path}.text"),
      )
    }
    _ =>
      raise Invalid(
        path="\{path}.type",
        detail="expected delay_ms or stdout_contains",
      )
  }
}

///|
fn parse_action(value : Json, path : String) -> FsAction raise ManifestError {
  let fields = object_fields(value, path)
  let kind = nonempty_text(required(fields, "type", path), "\{path}.type")
  match kind {
    "sleep_ms" => {
      only_fields(fields, ["type", "ms"], path)
      SleepMs(
        integer_value(required(fields, "ms", path), 1, 30000, "\{path}.ms"),
      )
    }
    "write_in_place" => {
      only_fields(fields, ["type", "path", "content"], path)
      WriteInPlace(
        path=validate_sandbox_path(
          nonempty_text(required(fields, "path", path), "\{path}.path"),
          "\{path}.path",
        ),
        content=any_text(required(fields, "content", path), "\{path}.content"),
      )
    }
    "atomic_swap" => {
      only_fields(fields, ["type", "path", "content", "temp_prefix"], path)
      let temp_prefix = match fields.get("temp_prefix") {
        Some(v) =>
          validate_sandbox_path(
            nonempty_text(v, "\{path}.temp_prefix"),
            "\{path}.temp_prefix",
          )
        None => ".tmp-swap-"
      }
      AtomicSwap(
        path=validate_sandbox_path(
          nonempty_text(required(fields, "path", path), "\{path}.path"),
          "\{path}.path",
        ),
        content=any_text(required(fields, "content", path), "\{path}.content"),
        temp_prefix~,
      )
    }
    "slow_write" => {
      only_fields(fields, ["type", "path", "part1", "part2", "gap_ms"], path)
      let gap_ms = match fields.get("gap_ms") {
        Some(v) => integer_value(v, 5, 10000, "\{path}.gap_ms")
        None => 80
      }
      SlowWrite(
        path=validate_sandbox_path(
          nonempty_text(required(fields, "path", path), "\{path}.path"),
          "\{path}.path",
        ),
        part1=any_text(required(fields, "part1", path), "\{path}.part1"),
        part2=any_text(required(fields, "part2", path), "\{path}.part2"),
        gap_ms~,
      )
    }
    "burst_writes" => {
      only_fields(
        fields,
        ["type", "path", "count", "interval_ms", "prefix"],
        path,
      )
      let count = integer_value(
        required(fields, "count", path),
        2,
        200,
        "\{path}.count",
      )
      let interval_ms = match fields.get("interval_ms") {
        Some(v) => integer_value(v, 0, 1000, "\{path}.interval_ms")
        None => 5
      }
      let prefix = match fields.get("prefix") {
        Some(v) => any_text(v, "\{path}.prefix")
        None => "burst-"
      }
      BurstWrite(
        path=validate_sandbox_path(
          nonempty_text(required(fields, "path", path), "\{path}.path"),
          "\{path}.path",
        ),
        count~,
        interval_ms~,
        prefix~,
      )
    }
    "remove_file" => {
      only_fields(fields, ["type", "path"], path)
      RemoveFile(
        path=validate_sandbox_path(
          nonempty_text(required(fields, "path", path), "\{path}.path"),
          "\{path}.path",
        ),
      )
    }
    "rename_file" => {
      only_fields(fields, ["type", "from", "to"], path)
      RenameFile(
        from=validate_sandbox_path(
          nonempty_text(required(fields, "from", path), "\{path}.from"),
          "\{path}.from",
        ),
        to=validate_sandbox_path(
          nonempty_text(required(fields, "to", path), "\{path}.to"),
          "\{path}.to",
        ),
      )
    }
    "swap_noise" => {
      only_fields(fields, ["type", "path", "swap_name", "hold_ms"], path)
      let target = validate_sandbox_path(
        nonempty_text(required(fields, "path", path), "\{path}.path"),
        "\{path}.path",
      )
      let swap_name = match fields.get("swap_name") {
        Some(v) =>
          validate_sandbox_path(
            nonempty_text(v, "\{path}.swap_name"),
            "\{path}.swap_name",
          )
        None => "\{target}.swp"
      }
      let hold_ms = match fields.get("hold_ms") {
        Some(v) => integer_value(v, 5, 5000, "\{path}.hold_ms")
        None => 40
      }
      SwapNoise(path=target, swap_name~, hold_ms~)
    }
    _ => raise Invalid(path="\{path}.type", detail="unknown action '\{kind}'")
  }
}

///|
fn parse_expect(value : Json, path : String) -> ExpectSpec raise ManifestError {
  let fields = object_fields(value, path)
  only_fields(
    fields,
    ["must_match", "must_not_match", "min_lines", "max_lines", "clean_exit"],
    path,
  )
  let min_lines = match fields.get("min_lines") {
    Some(v) => Some(integer_value(v, 0, 10000, "\{path}.min_lines"))
    None => None
  }
  let max_lines = match fields.get("max_lines") {
    Some(v) => Some(integer_value(v, 0, 10000, "\{path}.max_lines"))
    None => None
  }
  match (min_lines, max_lines) {
    (Some(lo), Some(hi)) if lo > hi =>
      raise Invalid(
        path="\{path}.min_lines",
        detail="min_lines cannot exceed max_lines",
      )
    _ => ()
  }
  let clean_exit = match fields.get("clean_exit") {
    Some(v) => bool_value(v, "\{path}.clean_exit")
    None => true
  }
  {
    must_match: string_array(fields, "must_match", path),
    must_not_match: string_array(fields, "must_not_match", path),
    min_lines,
    max_lines,
    clean_exit,
  }
}

///|
fn parse_case(value : Json, path : String) -> CaseSpec raise ManifestError {
  let fields = object_fields(value, path)
  only_fields(
    fields,
    [
      "name", "command", "args", "env", "seed_files", "ready", "ready_timeout_ms",
      "actions", "settle_ms", "expect",
    ],
    path,
  )
  let name = nonempty_text(required(fields, "name", path), "\{path}.name")
  let command = nonempty_text(
    required(fields, "command", path),
    "\{path}.command",
  )
  let args : Array[String] = match fields.get("args") {
    None => []
    Some(Array(items)) => {
      let out : Array[String] = []
      for i, item in items {
        out.push(any_text(item, "\{path}.args[\{i}]"))
      }
      out
    }
    Some(_) => raise Invalid(path="\{path}.args", detail="expected an array")
  }
  let env = parse_string_map(fields, "env", false, path)
  let seed_files = parse_string_map(fields, "seed_files", true, path)
  let ready = match fields.get("ready") {
    Some(v) => parse_ready(v, "\{path}.ready")
    None => DelayMs(100)
  }
  let ready_timeout_ms = match fields.get("ready_timeout_ms") {
    Some(v) => integer_value(v, 50, 60000, "\{path}.ready_timeout_ms")
    None => 5000
  }
  let raw_actions = match required(fields, "actions", path) {
    Array(items) if !items.is_empty() && items.length() <= 64 => items
    _ =>
      raise Invalid(
        path="\{path}.actions",
        detail="expected an array of 1 to 64 actions",
      )
  }
  let actions : Array[FsAction] = []
  for i, item in raw_actions {
    actions.push(parse_action(item, "\{path}.actions[\{i}]"))
  }
  let settle_ms = match fields.get("settle_ms") {
    Some(v) => integer_value(v, 10, 30000, "\{path}.settle_ms")
    None => 300
  }
  let expect = parse_expect(required(fields, "expect", path), "\{path}.expect")
  {
    name,
    command,
    args,
    env,
    seed_files,
    ready,
    ready_timeout_ms,
    actions,
    settle_ms,
    expect,
  }
}

///|
pub fn parse_suite(source : String) -> Suite raise ManifestError {
  let root = @json.parse(source) catch {
    err => raise Invalid(path="$", detail="invalid JSON: \{err}")
  }
  let fields = object_fields(root, "$")
  only_fields(fields, ["version", "cases"], "$")
  let version = integer_value(
    required(fields, "version", "$"),
    1,
    1,
    "$.version",
  )
  ignore(version)
  let raw_cases = match required(fields, "cases", "$") {
    Array(items) if !items.is_empty() && items.length() <= 64 => items
    _ =>
      raise Invalid(path="$.cases", detail="expected an array of 1 to 64 cases")
  }
  let cases : Array[CaseSpec] = []
  let seen : Map[String, Bool] = Map([])
  for i, raw in raw_cases {
    let parsed = parse_case(raw, "$.cases[\{i}]")
    if seen.contains(parsed.name) {
      raise Invalid(
        path="$.cases[\{i}].name",
        detail="duplicate case name '\{parsed.name}'",
      )
    }
    seen[parsed.name] = true
    cases.push(parsed)
  }
  { cases, }
}
