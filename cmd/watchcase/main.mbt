///|
fn show_usage(write : (String) -> Unit) -> Unit {
  write("Usage: watchcase check <suite.json>")
  write(
    "       watchcase run <suite.json> [--json | --junit] [--filter <case-name>]",
  )
}

///|
fn input_error(message : String) -> Unit {
  stderr_line(message)
  set_exit_code(2)
}

///|
fn load_suite(path : String, on_ready : (@spec.Suite, String) -> Unit) -> Unit {
  read_manifest_file(
    path,
    (source, base_dir) => {
      try @spec.parse_suite(source) catch {
        @spec.Invalid(..) as err => input_error(err.message())
      } noraise {
        suite => on_ready(suite, base_dir)
      }
    },
    err => input_error("cannot read manifest: \{err}"),
  )
}

///|
fn main {
  let args = cli_args()
  match args {
    ["--help"] | ["-h"] => show_usage(stdout_line)
    ["check", path] =>
      load_suite(path, (suite, _) => {
        stdout_line("Valid suite: \{suite.cases.length()} case(s)")
      })
    _ =>
      if args.length() >= 2 && args[0] == "run" {
        let path = args[1]
        let mut format = "text"
        let mut filter : String? = None
        let mut i = 2
        while i < args.length() {
          match args[i] {
            "--json" => {
              format = "json"
              i += 1
            }
            "--junit" => {
              format = "junit"
              i += 1
            }
            "--filter" =>
              if i + 1 < args.length() {
                filter = Some(args[i + 1])
                i += 2
              } else {
                input_error("--filter requires a case name")
                return
              }
            other => {
              input_error("unknown option: \{other}")
              return
            }
          }
        }
        load_suite(path, (suite, base_dir) => {
          run_suite(suite, base_dir, filter, format)
        })
      } else {
        show_usage(stderr_line)
        set_exit_code(2)
      }
  }
}
