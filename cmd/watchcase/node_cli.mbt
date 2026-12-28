///|
extern "js" fn cli_args() -> FixedArray[String] =
  #| () => process.argv.slice(2)

///|
extern "js" fn stdout_line(text : String) =
  #| text => process.stdout.write(text + "\n")

///|
extern "js" fn stderr_line(text : String) =
  #| text => process.stderr.write(text + "\n")

///|
extern "js" fn set_exit_code(code : Int32) =
  #| code => { process.exitCode = code; }

///|
extern "js" fn read_manifest_file(
  path : String,
  success : (String, String) -> Unit,
  error : (String) -> Unit,
) =
  #| (pathStr, success, error) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   try {
  #|     const resolved = path.resolve(pathStr);
  #|     const stat = fs.statSync(resolved);
  #|     if (!stat.isFile()) throw new Error("manifest must be a regular file");
  #|     if (stat.size > 1024 * 1024) throw new Error("manifest exceeds 1 MiB");
  #|     const source = fs.readFileSync(resolved, "utf8");
  #|     success(source, path.dirname(resolved));
  #|   } catch (e) {
  #|     error(e.message || String(e));
  #|   }
  #| }
