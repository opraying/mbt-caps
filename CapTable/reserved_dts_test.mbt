///|
test "dts: reserved-word ops use a typed const instead of namespace functions" {
  let dts = @CapTable.render_namespace_dts(
    "secrets",
    "Credential storage.",
    [],
    [
      ("get", [("key", Str)], Str, "", false),
      ("delete", [("key", Str)], Bool, "Remove a key.", false),
      ("internal", [], Void, "", true),
    ],
    [],
  )
  assert_true(
    dts.contains("export declare namespace secrets {\n  interface Api$ {\n"),
  )
  assert_true(dts.contains("    get(key: string): string;\n"))
  assert_true(dts.contains("    delete(key: string): boolean;\n"))
  assert_false(dts.contains("function "))
  assert_false(dts.contains("internal"))
  assert_true(dts.contains("export declare const secrets: secrets.Api$;\n"))
  // Without reserved words the namespace form is unchanged.
  let plain = @CapTable.render_namespace_dts(
    "kv",
    "",
    [],
    [("get", [("key", Str)], Str, "", false)],
    [],
  )
  assert_true(
    plain.contains(
      "export declare namespace kv {\n  function get(key: string): string;\n}\n",
    ),
  )
  assert_false(plain.contains("Api$"))
  assert_true(@CapTable.is_ts_reserved_word("delete"))
  assert_false(@CapTable.is_ts_reserved_word("remove"))
}
