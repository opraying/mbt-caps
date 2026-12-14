///|
priv struct BundleMockTransport {
  kv : Map[String, String]
  secrets : Map[String, String]
  net_polled : Ref[Bool]
  io_polled : Ref[Bool]
  panel_done : Ref[String?]
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn kv_get(
  self,
  k,
) {
  self.kv.get(k)
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn kv_set(
  self,
  k,
  v,
) {
  self.kv[k] = v
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn kv_remove(
  self,
  k,
) {
  self.kv.remove(k)
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn kv_clear(
  self,
) {
  self.kv.clear()
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn kv_keys(self) {
  let out : Array[String] = []
  self.kv.each(fn(k, _) { out.push(k) })
  out
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn secret_get(
  self,
  k,
) {
  Ok(self.secrets.get(k))
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn secret_set(
  self,
  k,
  v,
) {
  self.secrets[k] = v
  Ok(())
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn secret_delete(
  self,
  k,
) {
  let had = self.secrets.contains(k)
  self.secrets.remove(k)
  Ok(had)
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn net_start(
  _self,
  _m,
  _b,
) {
  7
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn net_poll(
  self,
) {
  if self.net_polled.val {
    None
  } else {
    self.net_polled.val = true
    Some("[{\"id\":7,\"status\":200}]")
  }
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn net_take_buffer(
  _self,
  h,
) {
  if h == 7 {
    Some(b"NET-OK")
  } else {
    None
  }
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn net_cancel(
  _self,
  _h,
) {
  ()
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn net_last_error(
  _self,
) {
  ""
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn has_pending_io(
  _self,
) {
  true
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_open(
  _self,
  _k,
  _u,
  _m,
) {
  3
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_send_text(
  _self,
  _h,
  _t,
) {
  ()
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_send_bytes(
  _self,
  _h,
  _b,
) {
  ()
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_close(
  _self,
  _h,
  _c,
  _r,
) {
  ()
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_poll(
  self,
) {
  if self.io_polled.val {
    None
  } else {
    self.io_polled.val = true
    Some("[{\"h\":3,\"bytesId\":9}]")
  }
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_consume(
  _self,
  _r,
) {
  ()
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn io_bytes(
  _self,
  id,
) {
  if id == 9 {
    Some(b"IO-OK")
  } else {
    None
  }
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn file_panel_open(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn file_panel_save(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn file_panel_info(
  _self,
) {
  "ready"
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn file_panel_read_bytes(
  _self,
  _i,
  _o,
  _l,
) {
  b"FILE"
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn file_panel_write(
  _self,
  _i,
  _o,
  _s,
) {
  4
}

///|
impl @CapSession.CoreCapTransport for BundleMockTransport with fn file_panel_poll_done(
  self,
) {
  let out = self.panel_done.val
  self.panel_done.val = None
  out
}

///|
test "NativeCapBundle implements CapSessionSource across transport and fine-grained drivers" {
  let transport : BundleMockTransport = {
    kv: Map([]),
    secrets: Map([]),
    net_polled: { val: false, },
    io_polled: { val: false, },
    panel_done: { val: Some("ready"), },
  }
  let base = @bundle.NativeCapBundle::memory()
  let bundle : @bundle.NativeCapBundle = { ..base, transport: Some(transport), }
  let s = @CapSession.CapSession::new(bundle)
  assert_eq(s.mounts().length(), 23)
  let dts = s.to_host_caps_dts()
  for
    ns in [
      "origin", "defaults", "secrets", "net", "io", "files", "ecosystem",
    ] {
    assert_true(dts.contains("export declare namespace \{ns} {"))
  }

  s.set_runtime_app_id(Some("app.transport"))
  s.set_runtime_cpu_count(Some(fn() { 8 }))
  assert_eq(s.dispatch("origin", "set", [Str("k"), Str("v")]), Ok(Void))
  assert_eq(s.dispatch("origin", "get", [Str("k")]), Ok(Str("v")))
  assert_eq(
    s.dispatch("defaults", "set", [Str("theme"), Str("dark")]),
    Ok(Str("dark")),
  )
  assert_eq(s.dispatch("defaults", "get", [Str("theme")]), Ok(Str("dark")))
  match s.dispatch("origin", "info", []) {
    Ok(Str(j)) =>
      assert_true(j.contains("app.transport") && j.contains("\"cores\":8"))
    _ => fail("expected origin info json")
  }
  let big = "a".repeat(5 * 1024 * 1024 + 10)
  assert_true(
    s.dispatch("origin", "set", [Str("big"), Str(big)])
    is Err({ code: Internal, .. }),
  )

  assert_eq(
    s.dispatch("secrets", "set", [Str("tok"), Str("s3cr3t")]),
    Ok(Bool(true)),
  )
  assert_eq(s.dispatch("secrets", "get", [Str("tok")]), Ok(Str("s3cr3t")))
  assert_true(s.dispatch("net", "pollPacket", []) is Ok(ExternalBytes(_)))
  assert_true(s.dispatch("io", "pollPacket", []) is Ok(ExternalBytes(_)))
  let panel_events : Array[String] = []
  let unsub = s.subscribe("filePanel", fn(pl) {
    panel_events.push(pl.stringify())
  })
  ignore(s.pump_subscribers())
  assert_eq(panel_events, ["\"ready\""])
  unsub()
  match s.dispatch("ecosystem", "services", []) {
    Ok(Str(json)) =>
      assert_true(json.contains("\"diagnostics\"") && json.contains("\"auth\""))
    _ => fail("expected ecosystem.services list")
  }
  s.close()

  let kv = @bundle.MemoryKvStorageDriver::new()
  let sec = @bundle.MemorySecretStoreDriver::new()
  let fine = @CapSession.CapSession::new({
    ..@bundle.NativeCapBundle::memory(),
    kv_storage: Some(kv),
    secret_store: Some(sec),
  })
  assert_eq(fine.dispatch("origin", "set", [Str("k1"), Str("v1")]), Ok(Void))
  assert_eq(kv.kv_get("k1"), Some("v1"))
  assert_eq(
    fine.dispatch("secrets", "set", [Str("api"), Str("tok")]),
    Ok(Bool(true)),
  )
  assert_eq(sec.secret_get("api"), Ok(Some("tok")))
  fine.close()
}
