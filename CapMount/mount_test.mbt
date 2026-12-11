///|
priv struct Res {
  mut open : Int32
  mut made : Int32
}

///|
fn res_mount(
  on_reload : @CapMount.ReloadPolicy,
  counter : Res,
) -> @CapMount.CapMount[Res] {
  @CapMount.CapMount::new(
    @CapTable.CapTable::new("res", [
      @CapTable.OpSpec::new("open", ret=Int, fn(r, _args) {
        r.open += 1
        Ok(Int(r.open))
      }),
    ]),
    make_host=fn() {
      counter.made += 1
      counter
    },
    pump=Some(fn(r) { r.open += 0 }),
    take_events=fn(r) {
      if r.open > 0 {
        [{ channel: "res", payload: Json::number(r.open.to_double()), }]
      } else {
        []
      }
    },
    has_pending=fn(r) { r.open > 0 },
    on_reload~,
    destroy=fn(r) { r.open = 0 },
  )
}

///|
test "host is created lazily, once" {
  let c : Res = { open: 0, made: 0, }
  let m = res_mount(Destroy, c).instance()
  assert_eq(m.pump().length(), 0)
  assert_false(m.has_pending())
  assert_eq(c.made, 0)
  assert_true(m.dispatch("open", []) is Ok(Int(1)))
  assert_true(m.dispatch("open", []) is Ok(Int(2)))
  assert_eq(c.made, 1)
  assert_true(m.has_pending())
  assert_eq(m.pump()[0].channel, "res")
}

///|
test "reload policy and close" {
  let kept : Res = { open: 0, made: 0, }
  let k = res_mount(Keep, kept).instance()
  ignore(k.dispatch("open", []))
  k.reload()
  assert_eq(kept.open, 1)
  let destroyed : Res = { open: 0, made: 0, }
  let d = res_mount(Destroy, destroyed).instance()
  ignore(d.dispatch("open", []))
  d.reload()
  assert_eq(destroyed.open, 0)
  assert_true(d.is_live())
  ignore(d.dispatch("open", []))
  d.close()
  assert_eq(destroyed.open, 0)
  assert_false(d.is_live())
}
