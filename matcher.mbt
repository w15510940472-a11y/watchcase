///|
/// Normalize watcher-reported relative paths across Windows and POSIX separators.
pub fn normalize_rel_path(raw : String) -> String {
  let mut path = raw.replace_all(old="\\", new="/")
  while path.contains("//") {
    path = path.replace_all(old="//", new="/")
  }
  while path.has_prefix("./") {
    path = path.clamped_view(start=2).to_owned()
  }
  path
}

///|
/// Pure MoonBit wildcard glob matcher supporting `*` and `?`.
pub fn glob_match(pattern : String, text : String) -> Bool {
  let p = pattern.to_array()
  let s = text.to_array()
  let mut pi = 0
  let mut si = 0
  let mut star_pi = -1
  let mut star_si = 0
  while si < s.length() {
    if pi < p.length() && (p[pi] == '?' || p[pi] == s[si]) {
      pi += 1
      si += 1
    } else if pi < p.length() && p[pi] == '*' {
      star_pi = pi
      star_si = si
      pi += 1
    } else if star_pi >= 0 {
      pi = star_pi + 1
      star_si += 1
      si = star_si
    } else {
      return false
    }
  }
  while pi < p.length() && p[pi] == '*' {
    pi += 1
  }
  pi == p.length()
}

///|
fn path_basename(normalized : String) -> String {
  let parts : Array[String] = []
  for seg in normalized.split("/") {
    parts.push(seg.to_owned())
  }
  if parts.is_empty() {
    normalized
  } else {
    parts[parts.length() - 1]
  }
}

///|
/// Classify known editor swap, lock, and atomic-write staging filenames.
pub fn is_editor_temp_path(raw_path : String) -> Bool {
  let base = path_basename(normalize_rel_path(raw_path))
  if base == "4913" || base == ".DS_Store" {
    return true
  }
  glob_match("*.swp", base) ||
  glob_match("*.swx", base) ||
  glob_match("*.tmp", base) ||
  glob_match(".tmp-*", base) ||
  glob_match("*~", base) ||
  glob_match(".#*", base) ||
  (base.has_prefix("#") && base.has_suffix("#") && base.length() >= 2) ||
  base.contains("___jb_tmp___") ||
  base.contains("___jb_old___")
}
