///|
test "normalizes relative paths and detects editor temp files across editors" {
  assert_eq(@watchcase.normalize_rel_path(".\\src\\\\app.ts"), "src/app.ts")
  assert_eq(@watchcase.is_editor_temp_path("src/app.ts.swp"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/.tmp-app.ts"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/app.ts~"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/.#app.ts"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/#app.ts#"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/4913"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/app.ts___jb_tmp___"), true)
  assert_eq(@watchcase.is_editor_temp_path("src/app.ts"), false)
}

///|
test "glob_match and stream ordering handle wildcards and monotonic sequence checks" {
  assert_eq(@watchcase.glob_match("*.mbt", "contract.mbt"), true)
  assert_eq(@watchcase.glob_match("src/?pp.*", "src/app.ts"), true)
  assert_eq(@watchcase.glob_match("src/*.rs", "src/app.ts"), false)

  let lines = [
    "[event] modify:src/a.ts", "[event] modify:src/b.ts", "[event] remove:src/a.ts",
  ]
  assert_eq(
    @watchcase.check_ordered_substrings(lines, [
      "modify:src/a.ts", "remove:src/a.ts",
    ]),
    [],
  )
  assert_eq(
    @watchcase.check_ordered_substrings(lines, [
      "remove:src/a.ts", "modify:src/a.ts",
    ]).length(),
    1,
  )
  assert_eq(@watchcase.coalesce_ratio(10, 2), 5.0)
}
