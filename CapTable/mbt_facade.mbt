///|
/// Generic MoonBit `--target js` guest facade codegen from `CapTable` / `AnyMountedCap`.

///|
fn mbt_snake_case(s : String) -> String {
  let sb = StringBuilder()
  let mut prev_sep = true
  let mut prev_lower_or_digit = false
  for c in s {
    if c == '.' || c == '-' || c == '_' || c == ' ' {
      if !prev_sep {
        sb.write_char('_')
        prev_sep = true
      }
      prev_lower_or_digit = false
    } else if c >= 'A' && c <= 'Z' {
      if !prev_sep && prev_lower_or_digit {
        sb.write_char('_')
      }
      sb.write_char(Int32::unsafe_to_char(c.to_int() + 32))
      prev_sep = false
      prev_lower_or_digit = false
    } else {
      sb.write_char(c)
      prev_sep = false
      prev_lower_or_digit = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
    }
  }
  let out = sb.to_string()
  if out.has_suffix("_") {
    out.unsafe_substring(start=0, end=out.length() - 1)
  } else {
    out
  }
}

///|
let mbt_reserved_idents : Array[String] = [
  "as", "async", "break", "catch", "const", "continue", "derive", "else", "enum",
  "extern", "fn", "for", "if", "impl", "import", "in", "is", "let", "loop", "match",
  "mut", "priv", "pub", "raise", "ref", "return", "self", "Self", "struct", "test",
  "throw", "trait", "try", "type", "while",
]

///|
fn mbt_safe_ident(raw : String) -> String {
  let snake = mbt_snake_case(raw)
  let base = if snake.is_empty() { "arg" } else { snake }
  let prefixed = if base[0] >= '0' && base[0] <= '9' {
    "p_" + base
  } else {
    base
  }
  if mbt_reserved_idents.contains(prefixed) {
    prefixed + "_"
  } else {
    prefixed
  }
}

///|
fn mbt_scalar_type(ty : TypeDesc) -> String {
  match ty {
    Void => "Unit"
    Bool => "Bool"
    Int => "Int32"
    Num => "Double"
    Bytes => "Bytes"
    Opt(inner) => mbt_scalar_type(inner) + "?"
    Str | Enum(_) | Record(_) | List(_) | Tagged(_, _) | Ref(_) | Json =>
      "String"
  }
}

///|
fn mbt_inner_type(ty : TypeDesc) -> String {
  match ty {
    Opt(inner) => mbt_scalar_type(inner)
    _ => mbt_scalar_type(ty)
  }
}

///|
fn mbt_default_expr(ty : TypeDesc) -> String {
  match ty {
    Void => "()"
    Bool => "false"
    Int => "0"
    Num => "0.0"
    Bytes => "b\"\""
    Opt(_) => "None"
    Str | Enum(_) | Record(_) | List(_) | Tagged(_, _) | Ref(_) | Json => "\"\""
  }
}

///|
fn has_opt_type(args : Array[(String, TypeDesc)], ret : TypeDesc) -> Bool {
  if ret is Opt(_) {
    return true
  }
  for a in args {
    if a.1 is Opt(_) {
      return true
    }
  }
  false
}

///|
/// Render a thin MoonBit `--target js` guest facade (for Mode 1 `.hbc` & Mode 2
/// `shermes -emit-c` guests) bound to `globalThis.__host[ns]`.
pub fn render_mbt_js_facade(
  ns : String,
  doc : String,
  ops : Array[(String, Array[(String, TypeDesc)], TypeDesc, String, Bool)],
  events : Array[EventSpec],
) -> String {
  let prefix = mbt_snake_case(ts_namespace_ident(ns))
  let ns_json = Json::string(ns).stringify()
  let sb = StringBuilder()
  sb.write_string(
    "// Generated from the `\{ns}` CapTable (opraying/caps). Do not edit.\n",
  )
  if !doc.is_empty() {
    sb.write_string("///| \{doc}\n")
  }
  for op in ops {
    let (op_name, args, ret, op_doc, hidden) = op
    if hidden {
      continue
    }
    let fn_name = "\{prefix}_\{mbt_snake_case(op_name)}"
    let op_json = Json::string(op_name).stringify()
    let err_lit = Json::string("capability not mounted: \{ns}.\{op_name}").stringify()
    sb.write_string("\n///|\n")
    if !op_doc.is_empty() {
      sb.write_string("/// \{op_doc}\n")
    }
    if !has_opt_type(args, ret) {
      let sig_params : Array[String] = []
      let js_params : Array[String] = []
      let call_args : Array[String] = []
      for i, a in args {
        let pname = mbt_safe_ident(a.0)
        sig_params.push("\{pname} : \{mbt_scalar_type(a.1)}")
        let jp = "p\{i}"
        js_params.push(jp)
        if a.1 is Bytes {
          call_args.push(
            "\{jp} instanceof Uint8Array ? \{jp} : new Uint8Array(\{jp} || 0)",
          )
        } else {
          call_args.push(jp)
        }
      }
      let ret_ty = mbt_scalar_type(ret)
      sb.write_string(
        "pub extern \"js\" fn \{fn_name}(\{sig_params.join(", ")}) -> \{ret_ty} =\n",
      )
      sb.write_string("  #| (\{js_params.join(", ")}) => {\n")
      sb.write_string(
        "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
      )
      sb.write_string(
        "  #|   if (!h || typeof h[\{op_json}] !== \"function\") {\n",
      )
      sb.write_string("  #|     throw new Error(\{err_lit});\n")
      sb.write_string("  #|   }\n")
      let call_expr = "h[\{op_json}](\{call_args.join(", ")})"
      if ret is Void {
        sb.write_string("  #|   \{call_expr};\n")
      } else if ret is Bytes {
        sb.write_string("  #|   const r = \{call_expr};\n")
        sb.write_string(
          "  #|   return r instanceof Uint8Array ? r : new Uint8Array(r || 0);\n",
        )
      } else {
        sb.write_string("  #|   return \{call_expr};\n")
      }
      sb.write_string("  #| }\n")
    } else {
      let ffi_name = "js_\{fn_name}"
      let ffi_params : Array[String] = []
      let js_params : Array[String] = []
      let call_args : Array[String] = []
      let pub_params : Array[String] = []
      let wrapper_args : Array[String] = []
      for i, a in args {
        let pname = mbt_safe_ident(a.0)
        match a.1 {
          Opt(inner) => {
            let inner_ty = mbt_scalar_type(inner)
            let def_expr = mbt_default_expr(inner)
            pub_params.push("\{pname} : \{inner_ty}?")
            ffi_params.push("has_\{pname} : Bool")
            ffi_params.push("\{pname} : \{inner_ty}")
            let jp_ok = "p\{i}_ok"
            let jp_v = "p\{i}_v"
            js_params.push(jp_ok)
            js_params.push(jp_v)
            if inner is Bytes {
              call_args.push(
                "\{jp_ok} ? (\{jp_v} instanceof Uint8Array ? \{jp_v} : new Uint8Array(\{jp_v} || 0)) : undefined",
              )
            } else {
              call_args.push("\{jp_ok} ? \{jp_v} : undefined")
            }
            wrapper_args.push("\{pname} is Some(_)")
            wrapper_args.push("\{pname}.unwrap_or(\{def_expr})")
          }
          ty => {
            let mty = mbt_scalar_type(ty)
            pub_params.push("\{pname} : \{mty}")
            ffi_params.push("\{pname} : \{mty}")
            let jp = "p\{i}"
            js_params.push(jp)
            if ty is Bytes {
              call_args.push(
                "\{jp} instanceof Uint8Array ? \{jp} : new Uint8Array(\{jp} || 0)",
              )
            } else {
              call_args.push(jp)
            }
            wrapper_args.push(pname)
          }
        }
      }
      let pub_ret = mbt_scalar_type(ret)
      if ret is Opt(inner) {
        let inner_ty = mbt_inner_type(ret)
        ffi_params.push("mk_some : (\{inner_ty}) -> \{pub_ret}")
        ffi_params.push("mk_none : () -> \{pub_ret}")
        js_params.push("mk_some")
        js_params.push("mk_none")
        wrapper_args.push("fn(v) { Some(v) }")
        wrapper_args.push("fn() { None }")
        ignore(inner)
      }
      sb.write_string(
        "priv extern \"js\" fn \{ffi_name}(\{ffi_params.join(", ")}) -> \{pub_ret} =\n",
      )
      sb.write_string("  #| (\{js_params.join(", ")}) => {\n")
      sb.write_string(
        "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
      )
      sb.write_string(
        "  #|   if (!h || typeof h[\{op_json}] !== \"function\") {\n",
      )
      sb.write_string("  #|     throw new Error(\{err_lit});\n")
      sb.write_string("  #|   }\n")
      let call_expr = "h[\{op_json}](\{call_args.join(", ")})"
      if ret is Opt(inner) {
        sb.write_string("  #|   const r = \{call_expr};\n")
        if inner is Bytes {
          sb.write_string(
            "  #|   return (r === null || r === undefined) ? mk_none() : mk_some(r instanceof Uint8Array ? r : new Uint8Array(r || 0));\n",
          )
        } else {
          sb.write_string(
            "  #|   return (r === null || r === undefined) ? mk_none() : mk_some(r);\n",
          )
        }
      } else if ret is Void {
        sb.write_string("  #|   \{call_expr};\n")
      } else if ret is Bytes {
        sb.write_string("  #|   const r = \{call_expr};\n")
        sb.write_string(
          "  #|   return r instanceof Uint8Array ? r : new Uint8Array(r || 0);\n",
        )
      } else {
        sb.write_string("  #|   return \{call_expr};\n")
      }
      sb.write_string("  #| }\n\n")
      sb.write_string("///|\n")
      sb.write_string(
        "pub fn \{fn_name}(\{pub_params.join(", ")}) -> \{pub_ret} {\n",
      )
      sb.write_string("  \{ffi_name}(\{wrapper_args.join(", ")})\n")
      sb.write_string("}\n")
    }
  }
  for ev in events {
    let helper = ev.helper_name()
    let fn_name = "\{prefix}_on_\{mbt_snake_case(ev.channel)}_event"
    let helper_json = Json::string(helper).stringify()
    let err_lit = Json::string("capability not mounted: \{ns}.\{helper}").stringify()
    sb.write_string("\n///|\n")
    let ev_doc = if ev.doc == "" {
      "Subscribe to `\{ev.channel}` JSON event payloads; returns the unsubscribe function."
    } else {
      ev.doc + " Receives JSON-encoded event payload strings."
    }
    sb.write_string("/// \{ev_doc}\n")
    sb.write_string(
      "pub extern \"js\" fn \{fn_name}(cb : (String) -> Unit) -> () -> Unit =\n",
    )
    sb.write_string("  #| (cb) => {\n")
    sb.write_string(
      "  #|   const h = globalThis.__host && globalThis.__host[\{ns_json}];\n",
    )
    sb.write_string(
      "  #|   if (!h || typeof h[\{helper_json}] !== \"function\") {\n",
    )
    sb.write_string("  #|     throw new Error(\{err_lit});\n")
    sb.write_string("  #|   }\n")
    sb.write_string(
      "  #|   return h[\{helper_json}]((ev) => cb(typeof ev === \"string\" ? ev : JSON.stringify(ev)));\n",
    )
    sb.write_string("  #| }\n")
  }
  sb.to_string()
}

///|
/// Generate a MoonBit `--target js` guest facade for this capability table.
pub fn[H] CapTable::to_mbt_js_facade(self : CapTable[H]) -> String {
  let op_meta = self.ops.map(fn(op) {
    (op.name, op.args, op.ret, op.doc, op.hidden)
  })
  render_mbt_js_facade(self.ns, self.doc, op_meta, self.events)
}
