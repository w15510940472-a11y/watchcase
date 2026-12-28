///|
/// Validated Watchcase test suite.
pub(all) struct Suite {
  cases : Array[CaseSpec]
}

///|
/// Readiness condition checked before starting filesystem actions.
pub(all) enum ReadySpec {
  DelayMs(Int32)
  StdoutContains(String)
}

///|
/// Simulated editor or tool filesystem action inside `{watch_dir}`.
pub(all) enum FsAction {
  SleepMs(Int32)
  WriteInPlace(path~ : String, content~ : String)
  AtomicSwap(path~ : String, content~ : String, temp_prefix~ : String)
  SlowWrite(path~ : String, part1~ : String, part2~ : String, gap_ms~ : Int32)
  BurstWrite(
    path~ : String,
    count~ : Int32,
    interval_ms~ : Int32,
    prefix~ : String,
  )
  RemoveFile(path~ : String)
  RenameFile(from~ : String, to~ : String)
  SwapNoise(path~ : String, swap_name~ : String, hold_ms~ : Int32)
}

///|
/// Watcher output & noise invariants evaluated over post-ready captured lines.
pub(all) struct ExpectSpec {
  must_match : Array[String]
  must_not_match : Array[String]
  min_lines : Int32?
  max_lines : Int32?
  clean_exit : Bool
}

///|
/// Single file-watcher contract test case.
pub(all) struct CaseSpec {
  name : String
  command : String
  args : Array[String]
  env : Map[String, String]
  seed_files : Map[String, String]
  ready : ReadySpec
  ready_timeout_ms : Int32
  actions : Array[FsAction]
  settle_ms : Int32
  expect : ExpectSpec
}
