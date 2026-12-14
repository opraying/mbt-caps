///|
let next_cap_slot_id : Ref[Int32] = Ref(1)

///|
/// Zero-FFI strongly-typed slot key for recovering a host `H` from an erased
/// `AnyMountedCap` without unsafe coercions (`native + js`).
pub struct CapSlot[H] {
  priv id : Int32
  ns : String
  priv cell : Ref[H?]
}

///|
/// Type-erased box produced by `CapSlot::pack`, recoverable only by the
/// originating `CapSlot[H]`.
pub struct CapDyn {
  priv slot_id : Int32
  priv write : () -> Unit
}

///|
pub fn[H] CapSlot::new(ns : String) -> CapSlot[H] {
  let id = next_cap_slot_id.val
  next_cap_slot_id.val = id + 1
  { id, ns, cell: Ref(None), }
}

///|
pub fn[H] CapSlot::id(self : CapSlot[H]) -> Int32 {
  self.id
}

///|
pub fn[H] CapSlot::ns(self : CapSlot[H]) -> String {
  self.ns
}

///|
pub fn[H] CapSlot::pack(self : CapSlot[H], value : H) -> CapDyn {
  let cell = self.cell
  { slot_id: self.id, write: fn() { cell.val = Some(value) }, }
}

///|
pub fn[H] CapSlot::unpack(self : CapSlot[H], box : CapDyn) -> H? {
  if box.slot_id != self.id {
    return None
  }
  self.cell.val = None
  (box.write)()
  let out = self.cell.val
  self.cell.val = None
  out
}

///|
/// Metadata of one declared capability op without holding `H`.
#derive(Eq, Debug)
pub(all) struct CapOpMeta {
  name : String
  args : Array[(String, @CapTable.TypeDesc)]
  variadic_tail : @CapTable.TypeDesc?
  ret : @CapTable.TypeDesc
  doc : String
  hidden : Bool
  output_arg : Int32
}

///|
/// Type-erased live capability view shared by `CapSession` and `CapsHermes`
/// so one `MountedCap[H]` instance serves typed native lookups and dynamic dispatch.
pub struct AnyMountedCap {
  ns : String
  version : String
  doc : String
  types : Array[@CapTable.NamedType]
  ops : Array[CapOpMeta]
  events : Array[@CapTable.EventSpec]
  eager : Bool
  slot_id : Int32?
  is_live : () -> Bool
  ensure_live : () -> Unit
  dispatch : (String, Array[@HostValue.HostArg]) -> Result[
    @HostValue.HostRet,
    @HostValue.HostError,
  ]
  dispatch_ordinal : (Int32, Array[@HostValue.HostArg]) -> Result[
    @HostValue.HostRet,
    @HostValue.HostError,
  ]
  dispatch_ordinal_with_output : (
    Int32,
    Array[@HostValue.HostArg],
    @CapTable.OutputBuffer?,
  ) -> Result[@HostValue.HostRet, @HostValue.HostError]
  pump : () -> Array[CapEvent]
  take_events : () -> Array[CapEvent]
  step_frame : () -> Bool
  has_pending : () -> Bool
  reload : () -> Unit
  close : () -> Unit
  priv host_dyn : (() -> CapDyn)?
}

///|
pub fn AnyMountedCap::op_names(self : AnyMountedCap) -> Array[String] {
  self.ops.map(fn(op) { op.name })
}

///|
/// Output-buffer argument index per op ordinal (`-1` when the op takes no output buffer).
pub fn AnyMountedCap::op_outputs(self : AnyMountedCap) -> Array[Int32] {
  self.ops.map(fn(op) { op.output_arg })
}

///|
pub fn AnyMountedCap::event(
  self : AnyMountedCap,
  channel : String,
) -> @CapTable.EventSpec? {
  for ev in self.events {
    if ev.channel == channel {
      return Some(ev)
    }
  }
  None
}

///|
/// Recover the typed host `H` if `self` was erased with `slot`, lazily
/// instantiating the host on first access.
pub fn[H] AnyMountedCap::host(self : AnyMountedCap, slot : CapSlot[H]) -> H? {
  match self.host_dyn {
    Some(get_dyn) => slot.unpack(get_dyn())
    None => None
  }
}

///|
fn[H] build_any_mounted(
  cap : MountedCap[H],
  slot_id : Int32?,
  host_dyn : (() -> CapDyn)?,
) -> AnyMountedCap {
  let t = cap.mount.table
  let ops = t.ops.map(fn(op) -> CapOpMeta {
    {
      name: op.name,
      args: op.args,
      variadic_tail: op.variadic_tail,
      ret: op.ret,
      doc: op.doc,
      hidden: op.hidden,
      output_arg: op.output_arg,
    }
  })
  {
    ns: t.ns,
    version: t.version,
    doc: t.doc,
    types: t.types,
    ops,
    events: t.events,
    eager: cap.mount.eager,
    slot_id,
    is_live: fn() { cap.is_live() },
    ensure_live: fn() { ignore(cap.host()) },
    dispatch: fn(op, args) { cap.dispatch(op, args) },
    dispatch_ordinal: fn(ord, args) { cap.dispatch_ordinal(ord, args) },
    dispatch_ordinal_with_output: fn(ord, args, output) {
      cap.dispatch_ordinal_with_output(ord, args, output)
    },
    pump: fn() { cap.pump() },
    take_events: fn() { cap.take_events() },
    step_frame: fn() { cap.step_frame() },
    has_pending: fn() { cap.has_pending() },
    reload: fn() { cap.reload() },
    close: fn() { cap.close() },
    host_dyn,
  }
}

///|
/// Erase `self` together with typed witness `slot`.
pub fn[H] MountedCap::erase(
  self : MountedCap[H],
  slot : CapSlot[H],
) -> AnyMountedCap {
  build_any_mounted(
    self,
    Some(slot.id()),
    Some(fn() { slot.pack(self.host()) }),
  )
}

///|
/// Erase `self` without a typed slot witness (dynamic dispatch / lifecycle only).
pub fn[H] MountedCap::erase_untyped(self : MountedCap[H]) -> AnyMountedCap {
  build_any_mounted(self, None, None)
}

///|
/// Instantiate a `MountedCap[H]` and erase it (with optional typed `slot`).
pub fn[H] CapMount::erase(
  self : CapMount[H],
  slot? : CapSlot[H],
) -> AnyMountedCap {
  let inst = self.instance()
  match slot {
    Some(s) => inst.erase(s)
    None => inst.erase_untyped()
  }
}

///|
/// Render the TypeScript `.d.ts` declaration block for this mounted capability.
pub fn AnyMountedCap::to_dts(self : AnyMountedCap) -> String {
  let op_meta = self.ops.map(fn(op) {
    (op.name, op.args, op.ret, op.doc, op.hidden)
  })
  let variadic_tails = self.ops.map(fn(op) { op.variadic_tail })
  @CapTable.render_namespace_dts(
    self.ns,
    self.doc,
    self.types,
    op_meta,
    self.events,
    variadic_tails~,
  )
}

///|
/// Render a MoonBit `--target js` guest facade for this mounted capability.
pub fn AnyMountedCap::to_mbt_js_facade(
  self : AnyMountedCap,
  zero_copy_input_bytes~ : Bool = false,
) -> String {
  let op_meta = self.ops.map(fn(op) {
    (op.name, op.args, op.ret, op.doc, op.hidden)
  })
  let variadic_tails = self.ops.map(fn(op) { op.variadic_tail })
  @CapTable.render_mbt_js_facade(
    self.ns,
    self.doc,
    self.types,
    op_meta,
    self.events,
    zero_copy_input_bytes~,
    variadic_tails~,
  )
}

///|
/// Render a complete `host-caps.d.ts` file (namespaces + `HostCaps` + `globalThis.__host`)
/// from any set of mounted capabilities.
pub fn render_host_caps_dts(
  mounts : ArrayView[AnyMountedCap],
  header? : String,
) -> String {
  let sb = StringBuilder()
  match header {
    Some(h) => sb.write_string(h)
    None =>
      sb.write_string(
        (
          #|// Generated from opraying/caps CapTables. Do not edit.
          #|
        ),
      )
  }
  for m in mounts {
    sb.write_string("\n")
    sb.write_string(m.to_dts())
  }
  sb.write_string(
    "\n/** The `__host` namespaces generated from CapTables; absent when the host does not serve one. */\n",
  )
  sb.write_string("export interface HostCaps {\n")
  for m in mounts {
    let key = @CapTable.ts_host_prop_key(m.ns)
    let ident = @CapTable.ts_namespace_ident(m.ns)
    sb.write_string("  \{key}?: typeof \{ident} | undefined;\n")
  }
  sb.write_string("}\n")
  sb.write_string(
    (
      #|
      #|/** `globalThis.__host`: the generated namespaces plus the other engine slots (untyped). */
      #|export type HostSlots = HostCaps & { readonly [ns: string]: unknown };
      #|
      #|declare global {
      #|  var __host: HostSlots | undefined;
      #|}
      #|
    ),
  )
  sb.to_string()
}
