///|
/// Where a type appears; argument, result and field positions render
/// structured and optional types differently.
priv enum Pos {
  Arg
  Ret
  Data
}

///|
fn needs_parens(s : String) -> Bool {
  s.contains(" | ") || s.contains("=>")
}

///|
fn ts_type(ty : TypeDesc, pos : Pos, indent : String) -> String {
  match ty {
    Void => "void"
    Str => "string"
    Int | Num => "number"
    Bool => "boolean"
    Bytes =>
      match pos {
        Arg => "ArrayBufferView | ArrayBuffer"
        _ => "Uint8Array"
      }
    Opt(inner) => {
      let t = ts_type(inner, pos, indent)
      match pos {
        Ret => t + " | null"
        _ => t + " | undefined"
      }
    }
    Enum(cases) =>
      if cases.is_empty() {
        "never"
      } else {
        cases.map(fn(c) { Json::string(c).stringify() }).join(" | ")
      }
    Record(fields) =>
      match pos {
        Ret => "string"
        _ => inline_fields(fields, [], indent)
      }
    List(item) =>
      match pos {
        Ret => "string"
        _ => {
          let t = ts_type(item, Data, indent)
          let t = if needs_parens(t) { "(\{t})" } else { t }
          match pos {
            Arg => "readonly \{t}[]"
            _ => "\{t}[]"
          }
        }
      }
    Tagged(tag, variants) =>
      match pos {
        Ret => "string"
        _ =>
          variants
          .map(fn(v) {
            inline_fields(
              v.fields,
              [(tag, Json::string(v.tag).stringify())],
              indent,
            )
          })
          .join(" | ")
      }
    Ref(name) =>
      match pos {
        Ret => "string"
        _ => name
      }
    Json =>
      match pos {
        Data => "unknown"
        _ => "string"
      }
  }
}

///|
fn field_decl(f : Field, indent : String) -> String {
  match f.ty {
    Opt(inner) => "\{f.name}?: \{ts_type(inner, Data, indent)}"
    ty => "\{f.name}: \{ts_type(ty, Data, indent)}"
  }
}

///|
fn inline_fields(
  fields : Array[Field],
  leading : Array[(String, String)],
  indent : String,
) -> String {
  let parts : Array[String] = leading.map(fn(p) { "\{p.0}: \{p.1}" })
  for f in fields {
    parts.push(field_decl(f, indent))
  }
  if parts.is_empty() {
    "{}"
  } else {
    "{ " + parts.join("; ") + " }"
  }
}

///|
fn write_doc(sb : StringBuilder, indent : String, doc : String) -> Unit {
  if doc != "" {
    sb.write_string("\{indent}/** \{doc} */\n")
  }
}

///|
fn write_named(sb : StringBuilder, nt : NamedType, indent : String) -> Unit {
  write_doc(sb, indent, nt.doc)
  match nt.ty {
    Record(fields) => {
      sb.write_string("\{indent}interface \{nt.name} {\n")
      for f in fields {
        write_doc(sb, indent + "  ", f.doc)
        sb.write_string("\{indent}  \{field_decl(f, indent + "  ")};\n")
      }
      sb.write_string("\{indent}}\n")
    }
    Tagged(tag, variants) => {
      sb.write_string("\{indent}type \{nt.name} =\n")
      for i, v in variants {
        write_doc(sb, indent + "  ", v.doc)
        let body = inline_fields(
          v.fields,
          [(tag, Json::string(v.tag).stringify())],
          indent + "  ",
        )
        let end = if i == variants.length() - 1 { ";" } else { "" }
        sb.write_string("\{indent}  | \{body}\{end}\n")
      }
    }
    ty =>
      sb.write_string(
        "\{indent}type \{nt.name} = \{ts_type(ty, Data, indent)};\n",
      )
  }
}

///|
fn ts_params(params : Array[(String, TypeDesc)]) -> String {
  // An optional parameter renders as `name?` only when every later one is
  // optional too.
  let mut trailing_opt = params.length()
  while trailing_opt > 0 && params[trailing_opt - 1].1 is Opt(_) {
    trailing_opt -= 1
  }
  let parts : Array[String] = []
  for i, p in params {
    let (name, ty) = p
    match ty {
      Opt(inner) if i >= trailing_opt =>
        parts.push("\{name}?: \{ts_type(inner, Arg, "")}")
      _ => parts.push("\{name}: \{ts_type(ty, Arg, "")}")
    }
  }
  parts.join(", ")
}

///|
fn payload_type_name(ev : EventSpec) -> String {
  match ev.payload {
    Ref(name) => name
    ty => ts_type(ty, Data, "  ")
  }
}

///|
/// TypeScript declaration of the namespace: named types, one function per
/// op (hidden ops excluded) and one `on<Channel>Event(cb)` subscription
/// helper per event channel, returning its unsubscribe function.
pub fn[H] CapTable::to_dts(self : CapTable[H]) -> String {
  let sb = StringBuilder()
  sb.write_string(
    "// Generated from the `\{self.ns}` CapTable (opraying/caps). Do not edit.\n\n",
  )
  write_doc(sb, "", self.doc)
  sb.write_string("export declare namespace \{self.ns} {\n")
  for nt in self.types {
    write_named(sb, nt, "  ")
    sb.write_string("\n")
  }
  for op in self.ops {
    if op.hidden {
      continue
    }
    write_doc(sb, "  ", op.doc)
    sb.write_string(
      "  function \{op.name}(\{ts_params(op.args)}): \{ts_type(op.ret, Ret, "  ")};\n",
    )
  }
  for ev in self.events {
    let doc = if ev.doc == "" {
      "Subscribe to `\{ev.channel}` events; returns the unsubscribe function."
    } else {
      ev.doc + " Returns the unsubscribe function."
    }
    write_doc(sb, "  ", doc)
    let payload = payload_type_name(ev)
    sb.write_string(
      "  function \{ev.helper_name()}(cb: (event: \{payload}) => void): () => void;\n",
    )
  }
  sb.write_string("}\n")
  sb.to_string()
}
