///|
priv struct BundleMockTransport {
  kv : Map[String, String]
  secrets : Map[String, String]
  net_polled : Ref[Bool]
  io_polled : Ref[Bool]
  panel_done : Ref[String?]
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_get(self, k) {
  self.kv.get(k)
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_set(
  self,
  k,
  v,
) {
  self.kv[k] = v
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_remove(
  self,
  k,
) {
  self.kv.remove(k)
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_clear(self) {
  self.kv.clear()
}

///|
impl @CapSession.KvStorageDriver for BundleMockTransport with fn kv_keys(self) {
  let out : Array[String] = []
  self.kv.each(fn(k, _) { out.push(k) })
  out
}

///|
impl @CapSession.SecretStoreDriver for BundleMockTransport with fn secret_get(
  self,
  k,
) {
  Ok(self.secrets.get(k))
}

///|
impl @CapSession.SecretStoreDriver for BundleMockTransport with fn secret_set(
  self,
  k,
  v,
) {
  self.secrets[k] = v
  Ok(())
}

///|
impl @CapSession.SecretStoreDriver for BundleMockTransport with fn secret_delete(
  self,
  k,
) {
  let had = self.secrets.contains(k)
  self.secrets.remove(k)
  Ok(had)
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_start(
  _self,
  _m,
  _b,
) {
  7
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_poll(self) {
  if self.net_polled.val {
    None
  } else {
    self.net_polled.val = true
    Some("[{\"id\":7,\"status\":200}]")
  }
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_take_buffer(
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
impl @CapSession.NetIoDriver for BundleMockTransport with fn net_last_error(
  _self,
) {
  ""
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn has_pending_io(
  _self,
) {
  true
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_open(
  _self,
  _k,
  _u,
  _m,
) {
  3
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_send_text(
  _self,
  _h,
  _t,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_send_bytes(
  _self,
  _h,
  _b,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_close(
  _self,
  _h,
  _c,
  _r,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_poll(self) {
  if self.io_polled.val {
    None
  } else {
    self.io_polled.val = true
    Some("[{\"h\":3,\"bytesId\":9}]")
  }
}

///|
impl @CapSession.NetIoDriver for BundleMockTransport with fn io_bytes(_self, id) {
  if id == 9 {
    Some(b"IO-OK")
  } else {
    None
  }
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_open(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_save(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_info(
  _self,
) {
  "ready"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_read_bytes(
  _self,
  _i,
  _o,
  _l,
) {
  b"FILE"
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_write(
  _self,
  _i,
  _o,
  _s,
) {
  4
}

///|
impl @CapSession.FilePanelDriver for BundleMockTransport with fn file_panel_poll_done(
  self,
) {
  let out = self.panel_done.val
  self.panel_done.val = None
  out
}

///|
test "NativeCapBundle implements CapSessionSource with fine-grained drivers" {
  let transport : BundleMockTransport = {
    kv: Map([]),
    secrets: Map([]),
    net_polled: { val: false, },
    io_polled: { val: false, },
    panel_done: { val: Some("ready"), },
  }
  let base = @bundle.NativeCapBundle::memory()
  let bundle : @bundle.NativeCapBundle = {
    ..base,
    kv_storage: Some(transport),
    secret_store: Some(transport),
    net_io: Some(transport),
    file_panel: Some(transport),
  }
  let s = @CapSession.CapSession::new(bundle)
  assert_eq(s.mounts().length(), 23)
  let dts = s.to_host_caps_dts()
  for ns in ["origin", "defaults", "secrets", "net", "io", "files", "ecosystem"] {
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

///|
test "CoreCapHooks::from_drivers does not steal files completion from CapSession::pump_subscribers" {
  let kv = @bundle.MemoryKvStorageDriver::new()
  let sec = @bundle.MemorySecretStoreDriver::new()
  let dlg = @caps_desktop_io.MemoryDialogDriver::new()
  dlg.push_response(Paths(["/picked/shared.txt"]))
  let wakes = Ref(0)
  let panel = @CapSession.DialogBackedFilePanel::new(
    dlg,
    open_picked=fn(path, _save) {
      Ok(
        @caps_desktop_io.PickedFile::from_bytes(
          name="shared.txt",
          path~,
          b"shared-data",
        ),
      )
    },
    wake=fn() { wakes.val += 1 },
  )
  let core = @bundle.CoreCapHooks::from_drivers(
    kv~,
    secrets=sec,
    net_io=(
      BundleMockTransport::{
        kv: Map([]),
        secrets: Map([]),
        net_polled: Ref(true),
        io_polled: Ref(true),
        panel_done: Ref(None),
      } : &@CapSession.NetIoDriver),
    file_panel=panel,
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    sys_info=fn() {
      {
        platform: "macos",
        arch: "arm64",
        hostname: "test",
        locale: "en-US",
        os_version: "15.0",
        cpu_count: 4,
      }
    },
  )
  let bundle = {
    ..@bundle.NativeCapBundle::memory(),
    core,
    kv_storage: Some(kv),
    secret_store: Some(sec),
    dialog: dlg,
    file_panel: Some(panel),
  }
  let s = @CapSession.CapSession::new(bundle)
  let seen : Array[String] = []
  let unsub = s.subscribe("filePanel", fn(pl) { seen.push(pl.stringify()) })
  assert_eq(s.dispatch("files", "open", [Undef]), Ok(Str("{\"opened\":true}")))
  // Simulate CapsHermes frame begin order: poll_tasks() runs BEFORE pump_subscribers().
  s.poll_tasks()
  ignore(s.pump_subscribers())
  assert_eq(seen, ["\"ready\""])
  assert_eq(
    s.dispatch("files", "readBytes", [Number(0.0), Number(0.0), Number(11.0)]),
    Ok(ExternalBytes(b"shared-data")),
  )
  unsub()
  s.close()

  // NativeCapBundle::memory() falls back to DialogBackedFilePanel when file_panel is None.
  let mem_dlg = @caps_desktop_io.MemoryDialogDriver::new()
  mem_dlg.push_response(Cancelled)
  let mem_bundle = { ..@bundle.NativeCapBundle::memory(), dialog: mem_dlg, }
  let ms = @CapSession.CapSession::new(mem_bundle)
  assert_eq(ms.dispatch("files", "open", [Undef]), Ok(Str("{\"opened\":true}")))
  assert_eq(ms.dispatch("files", "info", []), Ok(Str("cancelled")))
  ms.close()
}

///|
test "NativeCapBundle::file_panel_factory isolates picked files and wakes per CapSession" {
  let dlg = @caps_desktop_io.MemoryDialogDriver::new()
  dlg.push_response(Paths(["/doc/alpha.txt"]))
  dlg.push_response(Paths(["/doc/beta.txt"]))
  let bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    dialog: dlg,
    file_panel_factory: Some(fn(wake) {
      @CapSession.DialogBackedFilePanel::new(
        dlg,
        open_picked=fn(path, _save) {
          Ok(
            @caps_desktop_io.PickedFile::from_bytes(
              name=path,
              path~,
              if path == "/doc/alpha.txt" {
                b"ALPHA"
              } else {
                b"BETA"
              },
            ),
          )
        },
        wake~,
      )
    }),
  }
  let wakes_a = Ref(0)
  let wakes_b = Ref(0)
  let sess_a = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(wake=fn() { wakes_a.val += 1 }),
  )
  let sess_b = @CapSession.CapSession::new(
    bundle,
    scope=@CapSession.SessionScope::new(wake=fn() { wakes_b.val += 1 }),
  )
  assert_eq(
    sess_a.dispatch("files", "open", [Undef]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 0))
  assert_eq(
    sess_b.dispatch("files", "open", [Undef]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq((wakes_a.val, wakes_b.val), (1, 1))
  assert_eq(
    sess_a.dispatch("files", "readBytes", [
      Number(0.0),
      Number(0.0),
      Number(5.0),
    ]),
    Ok(ExternalBytes(b"ALPHA")),
  )
  assert_eq(
    sess_b.dispatch("files", "readBytes", [
      Number(0.0),
      Number(0.0),
      Number(4.0),
    ]),
    Ok(ExternalBytes(b"BETA")),
  )
  // Closing Session B must NOT clear Session A's picked files.
  sess_b.close()
  assert_true(sess_b.dispatch("files", "info", []) is Err({ code: Closed, .. }))
  match sess_a.dispatch("files", "info", []) {
    Ok(Str(info)) => assert_true(info.contains("/doc/alpha.txt"))
    _ => fail("expected Session A picked file info to remain intact")
  }
  assert_eq(
    sess_a.dispatch("files", "readBytes", [
      Number(0.0),
      Number(0.0),
      Number(5.0),
    ]),
    Ok(ExternalBytes(b"ALPHA")),
  )
  sess_a.close()
}

///|
test "NativeCapBundle ecosystem mount filters services by SessionScope::allowed_caps" {
  let b = @bundle.NativeCapBundle::memory()
  let eco_only = @CapSession.CapSession::new(
    b,
    scope=@CapSession.SessionScope::new(allowed_caps=Some(["ecosystem"])),
  )
  assert_eq(eco_only.dispatch("ecosystem", "services", []), Ok(Str("[]")))
  assert_eq(
    eco_only.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("status"),
      Str("{}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )
  eco_only.close()

  let partial = @CapSession.CapSession::new(
    b,
    scope=@CapSession.SessionScope::new(
      allowed_caps=Some(["ecosystem", "location", "ecosystem.iap"]),
    ),
  )
  assert_eq(
    partial.dispatch("ecosystem", "services", []),
    Ok(Str("[\"iap\",\"location\"]")),
  )
  match
    partial.dispatch("ecosystem", "dispatch", [
      Str("iap"),
      Str("status"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"ok\":true"))
    _ => fail("expected iap allowed")
  }
  match
    partial.dispatch("ecosystem", "dispatch", [
      Str("location"),
      Str("status"),
      Str("{}"),
    ]) {
    Ok(Str(s)) => assert_true(s.contains("\"ok\":true"))
    _ => fail("expected location allowed")
  }
  assert_eq(
    partial.dispatch("ecosystem", "dispatch", [
      Str("bluetooth"),
      Str("status"),
      Str("{}"),
    ]),
    Ok(Str("{\"ok\":false,\"error\":\"permission_denied\"}")),
  )
  partial.close()
}

///|
test "two concurrent CapSessions sharing KvStorageDriver enforce shared 5 MiB quota without underflow" {
  let kv = @bundle.MemoryKvStorageDriver::new()
  let core = @bundle.CoreCapHooks::from_drivers(
    kv~,
    secrets=@bundle.MemorySecretStoreDriver::new(),
    net_io=(
      BundleMockTransport::{
        kv: Map([]),
        secrets: Map([]),
        net_polled: Ref(true),
        io_polled: Ref(true),
        panel_done: Ref(None),
      } : &@CapSession.NetIoDriver),
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    sys_info=fn() {
      {
        platform: "macos",
        arch: "arm64",
        hostname: "test",
        locale: "en-US",
        os_version: "15.0",
        cpu_count: 4,
      }
    },
  )
  let bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    core,
    kv_storage: Some(kv),
  }
  let s1 = @CapSession.CapSession::new(bundle)
  let s2 = @CapSession.CapSession::new(bundle)

  let three_mb = String::make(3 * 1024 * 1024, 'x')
  assert_eq(s1.dispatch("origin", "set", [Str("a"), Str(three_mb)]), Ok(Void))
  // Second concurrent session cannot bypass the shared 5 MiB quota.
  assert_true(
    s2.dispatch("origin", "set", [Str("b"), Str(three_mb)])
    is Err({ code: Internal, .. }),
  )

  // Removing via s1 updates shared quota so s2 can now store 3 MiB.
  assert_eq(s1.dispatch("origin", "remove", [Str("a")]), Ok(Void))
  assert_eq(s2.dispatch("origin", "set", [Str("b"), Str(three_mb)]), Ok(Void))

  // Direct core.kv_remove resets cached quota_bytes cleanly and never underflows.
  (bundle.core.kv_remove)("b")
  assert_eq(s1.dispatch("origin", "remove", [Str("b")]), Ok(Void))
  assert_eq(s1.dispatch("origin", "set", [Str("c"), Str(three_mb)]), Ok(Void))
  s1.close()
  s2.close()
}
