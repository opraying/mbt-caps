///|
priv struct FakeNet {
  mut batch : String?
  mut in_flight : Bool
}

///|
impl CoreCapTransport for FakeNet with fn kv_get(_, _) {
  None
}

///|
impl CoreCapTransport for FakeNet with fn kv_set(_, _, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn kv_remove(_, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn kv_clear(_) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn kv_keys(_) {
  []
}

///|
impl CoreCapTransport for FakeNet with fn secret_get(_, _) {
  Ok(None)
}

///|
impl CoreCapTransport for FakeNet with fn secret_set(_, _, _) {
  Ok(())
}

///|
impl CoreCapTransport for FakeNet with fn secret_delete(_, _) {
  Ok(false)
}

///|
impl CoreCapTransport for FakeNet with fn net_start(self, _, _) {
  self.in_flight = true
  1
}

///|
impl CoreCapTransport for FakeNet with fn net_poll(self) {
  let b = self.batch
  self.batch = None
  if b is Some(_) {
    self.in_flight = false
  }
  b
}

///|
impl CoreCapTransport for FakeNet with fn net_take_buffer(_, _) {
  Some(b"ok")
}

///|
impl CoreCapTransport for FakeNet with fn net_cancel(_, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn net_last_error(_) {
  ""
}

///|
impl CoreCapTransport for FakeNet with fn has_pending_io(self) {
  self.in_flight
}

///|
impl CoreCapTransport for FakeNet with fn io_open(_, _, _, _) {
  -1
}

///|
impl CoreCapTransport for FakeNet with fn io_send_text(_, _, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn io_send_bytes(_, _, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn io_close(_, _, _, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn io_poll(_) {
  None
}

///|
impl CoreCapTransport for FakeNet with fn io_consume(_, _) {
  ()
}

///|
impl CoreCapTransport for FakeNet with fn io_bytes(_, _) {
  None
}

///|
impl CoreCapTransport for FakeNet with fn file_panel_open(_, _) {
  ""
}

///|
impl CoreCapTransport for FakeNet with fn file_panel_save(_, _) {
  ""
}

///|
impl CoreCapTransport for FakeNet with fn file_panel_info(_) {
  ""
}

///|
impl CoreCapTransport for FakeNet with fn file_panel_read_bytes(_, _, _, _) {
  b""
}

///|
impl CoreCapTransport for FakeNet with fn file_panel_write(_, _, _, _) {
  0
}

///|
impl CoreCapTransport for FakeNet with fn file_panel_poll_done(_) {
  None
}

///|
test "has_pending clears one poll after a request settles" {
  let net = FakeNet::{ batch: None, in_flight: false, }
  let hooks = CoreCapHooks::from_transport(
    net,
    clipboard=@caps_clipboard.MemoryClipboardDriver::new(),
    sys_info=fn() {
      {
        platform: "test",
        arch: "test",
        hostname: "",
        locale: "",
        os_version: "",
        cpu_count: 1,
      }
    },
    enable_file_panel=false,
  )
  assert_false((hooks.has_pending)())
  let got : Ref[Int32] = Ref(0)
  (hooks.http_request)("https://example.test/", "GET", [], b"", fn(r) {
    if r is Ok((200, _)) {
      got.val += 1
    }
  })
  assert_true((hooks.has_pending)())
  (hooks.poll_tasks)()
  assert_true((hooks.has_pending)())
  net.batch = Some("[{\"h\":1,\"t\":\"done\",\"status\":200}]")
  (hooks.poll_tasks)()
  assert_eq(got.val, 1)
  // settled this poll: one more frame
  assert_true((hooks.has_pending)())
  (hooks.poll_tasks)()
  assert_false((hooks.has_pending)())
}
