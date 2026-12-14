///|
/// Unified host transport trait (`CoreCapTransport`) implemented by platform
/// `*CapBridge` structs (`MacosCapBridge`, `IosCapBridge`, `AndroidCapBridge`,
/// `LinuxCapBridge`, `Win32CapBridge`) so `NativeCapBundle` can project
/// KV / Secrets / Net / IO / FilePanel directly into `CapsExtensionsConfig`
/// without per-platform 26-closure boilerplate.
pub(open) trait CoreCapTransport {
  fn kv_get(Self, String) -> String?
  fn kv_set(Self, String, String) -> Unit
  fn kv_remove(Self, String) -> Unit
  fn kv_clear(Self) -> Unit
  fn kv_keys(Self) -> Array[String]
  fn secret_get(Self, String) -> Result[String?, String]
  fn secret_set(Self, String, String) -> Result[Unit, String]
  fn secret_delete(Self, String) -> Result[Bool, String]
  fn net_start(Self, String, Bytes) -> Int32
  fn net_poll(Self) -> String?
  fn net_take_buffer(Self, Int32) -> Bytes?
  fn net_cancel(Self, Int32) -> Unit
  fn net_last_error(Self) -> String
  fn has_pending_io(Self) -> Bool
  fn io_open(Self, String, String, String) -> Int32
  fn io_send_text(Self, Int32, String) -> Unit
  fn io_send_bytes(Self, Int32, Bytes) -> Unit
  fn io_close(Self, Int32, Int32, String) -> Unit
  fn io_poll(Self) -> String?
  fn io_consume(Self, Int32) -> Unit
  fn io_bytes(Self, Int32) -> Bytes?
  fn file_panel_open(Self, String) -> String
  fn file_panel_save(Self, String) -> String
  fn file_panel_info(Self) -> String
  fn file_panel_read_bytes(Self, Int32, Int32, Int32) -> Bytes
  fn file_panel_write(Self, Int32, Int32, Bytes) -> Int32
  fn file_panel_poll_done(Self) -> String?
}

///|
priv struct TransportKvAdapter {
  inner : &CoreCapTransport
}

///|
impl KvStorageDriver for TransportKvAdapter with fn kv_get(self, k) {
  self.inner.kv_get(k)
}

///|
impl KvStorageDriver for TransportKvAdapter with fn kv_set(self, k, v) {
  self.inner.kv_set(k, v)
}

///|
impl KvStorageDriver for TransportKvAdapter with fn kv_remove(self, k) {
  self.inner.kv_remove(k)
}

///|
impl KvStorageDriver for TransportKvAdapter with fn kv_clear(self) {
  self.inner.kv_clear()
}

///|
impl KvStorageDriver for TransportKvAdapter with fn kv_keys(self) {
  self.inner.kv_keys()
}

///|
priv struct TransportSecretAdapter {
  inner : &CoreCapTransport
}

///|
impl SecretStoreDriver for TransportSecretAdapter with fn secret_get(self, k) {
  self.inner.secret_get(k)
}

///|
impl SecretStoreDriver for TransportSecretAdapter with fn secret_set(
  self,
  k,
  v,
) {
  self.inner.secret_set(k, v)
}

///|
impl SecretStoreDriver for TransportSecretAdapter with fn secret_delete(
  self,
  k,
) {
  self.inner.secret_delete(k)
}

///|
priv struct TransportNetIoAdapter {
  inner : &CoreCapTransport
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn net_start(self, m, b) {
  self.inner.net_start(m, b)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn net_poll(self) {
  self.inner.net_poll()
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn net_take_buffer(self, h) {
  self.inner.net_take_buffer(h)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn net_cancel(self, h) {
  self.inner.net_cancel(h)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn net_last_error(self) {
  self.inner.net_last_error()
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn has_pending_io(self) {
  self.inner.has_pending_io()
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_open(
  self,
  kind,
  url,
  meta,
) {
  self.inner.io_open(kind, url, meta)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_send_text(self, h, text) {
  self.inner.io_send_text(h, text)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_send_bytes(self, h, b) {
  self.inner.io_send_bytes(h, b)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_close(self, h, c, r) {
  self.inner.io_close(h, c, r)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_poll(self) {
  self.inner.io_poll()
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_consume(self, n) {
  self.inner.io_consume(n)
}

///|
impl NetIoDriver for TransportNetIoAdapter with fn io_bytes(self, id) {
  self.inner.io_bytes(id)
}

///|
priv struct TransportFilePanelAdapter {
  inner : &CoreCapTransport
}

///|
impl FilePanelDriver for TransportFilePanelAdapter with fn file_panel_open(
  self,
  m,
) {
  self.inner.file_panel_open(m)
}

///|
impl FilePanelDriver for TransportFilePanelAdapter with fn file_panel_save(
  self,
  m,
) {
  self.inner.file_panel_save(m)
}

///|
impl FilePanelDriver for TransportFilePanelAdapter with fn file_panel_info(
  self,
) {
  self.inner.file_panel_info()
}

///|
impl FilePanelDriver for TransportFilePanelAdapter with fn file_panel_read_bytes(
  self,
  i,
  o,
  l,
) {
  self.inner.file_panel_read_bytes(i, o, l)
}

///|
impl FilePanelDriver for TransportFilePanelAdapter with fn file_panel_write(
  self,
  i,
  o,
  b,
) {
  self.inner.file_panel_write(i, o, b)
}

///|
impl FilePanelDriver for TransportFilePanelAdapter with fn file_panel_poll_done(
  self,
) {
  self.inner.file_panel_poll_done()
}

///|
/// Project a legacy `&CoreCapTransport` into a fine-grained `&KvStorageDriver`.
pub fn transport_as_kv(transport : &CoreCapTransport) -> &KvStorageDriver {
  ({ inner: transport } : TransportKvAdapter)
}

///|
/// Project a legacy `&CoreCapTransport` into a fine-grained `&SecretStoreDriver`.
pub fn transport_as_secrets(
  transport : &CoreCapTransport,
) -> &SecretStoreDriver {
  ({ inner: transport } : TransportSecretAdapter)
}

///|
/// Project a legacy `&CoreCapTransport` into a fine-grained `&NetIoDriver`.
pub fn transport_as_net_io(transport : &CoreCapTransport) -> &NetIoDriver {
  ({ inner: transport } : TransportNetIoAdapter)
}

///|
/// Project a legacy `&CoreCapTransport` into a fine-grained `&FilePanelDriver`.
pub fn transport_as_file_panel(
  transport : &CoreCapTransport,
) -> &FilePanelDriver {
  ({ inner: transport } : TransportFilePanelAdapter)
}

///|
/// Build a standard `CoreCapHooks` backed directly by a `CoreCapTransport` and
/// a real `ClipboardDriver`, eliminating ~80 lines of duplicated closure wiring
/// in every platform's `cap_bundle.mbt`.
///
/// `has_pending` stays true while requests are in flight and for one poll
/// after something settles (`dirty_ref`), so a frame loop that polls every
/// frame renders the settled state once and then goes idle.
pub fn CoreCapHooks::from_transport(
  transport : &CoreCapTransport,
  clipboard~ : &@caps_clipboard.ClipboardDriver,
  sys_info~ : () -> AppSysInfo,
  dirty_ref~ : Ref[Bool] = { val: false, },
  wake_fn~ : () -> Unit = fn() { () },
  enable_file_panel~ : Bool = true,
) -> CoreCapHooks {
  let pending_net : Map[Int32, (Result[(Int32, Bytes), String]) -> Unit] = Map([])
  let pending_file_cb : Ref[((String?) -> Unit)?] = { val: None, }
  {
    clipboard_read: fn() { clipboard.read_text() },
    clipboard_write: fn(s) { clipboard.write_text(s) },
    kv_get: fn(k) { transport.kv_get(k) },
    kv_set: fn(k, v) { transport.kv_set(k, v) },
    kv_remove: fn(k) { transport.kv_remove(k) },
    secret_get: fn(k) {
      match transport.secret_get(k) {
        Ok(v) => v
        Err(_) => None
      }
    },
    secret_set: fn(k, v) { transport.secret_set(k, v) is Ok(_) },
    secret_delete: fn(k) {
      match transport.secret_delete(k) {
        Ok(b) => b
        Err(_) => false
      }
    },
    sys_info,
    http_request: fn(url, meth, hdrs, body, cb) {
      let meta = encode_net_meta_json(url, meth, hdrs)
      let h = transport.net_start(meta, body)
      if h < 0 {
        cb(Err(transport.net_last_error()))
      } else {
        pending_net.set(h, cb)
        dirty_ref.val = true
        wake_fn()
      }
    },
    pick_open_file: if enable_file_panel {
      fn(cb) {
        pending_file_cb.val = Some(cb)
        ignore(transport.file_panel_open("{\"files\":true,\"multiple\":false}"))
      }
    } else {
      fn(cb) { cb(None) }
    },
    pick_save_file: if enable_file_panel {
      fn(def_name, cb) {
        pending_file_cb.val = Some(cb)
        let spec = Json::object({ "defaultName": Json::string(def_name) }).stringify()
        ignore(transport.file_panel_save(spec))
      }
    } else {
      fn(_d, cb) { cb(None) }
    },
    poll_tasks: fn() {
      // `dirty_ref` means "something settled since the last poll"; this poll
      // consumes it, and completions below set it again for one more frame.
      dirty_ref.val = false
      settle_cap_net_poll(
        transport.net_poll(),
        fn(h) { transport.net_take_buffer(h) },
        pending_net,
        fn() { dirty_ref.val = true },
      )
      if enable_file_panel {
        match transport.file_panel_poll_done() {
          Some(st) =>
            match pending_file_cb.val {
              Some(cb) => {
                pending_file_cb.val = None
                if st == "cancelled" {
                  cb(None)
                } else {
                  cb(parse_first_picked_file(transport.file_panel_info()))
                }
                dirty_ref.val = true
              }
              None => ()
            }
          None => ()
        }
      }
    },
    has_pending: fn() {
      transport.has_pending_io() || pending_net.length() > 0 || dirty_ref.val
    },
    env_var: fn(name) { @env.get_env_var(name) },
    sandbox_backend: fn(root_dir) {
      if root_dir == "" || root_dir == ":memory:" {
        @sandbox.mem_fs_backend()
      } else {
        @sandbox.native_jailed_fs_backend(root_dir)
      }
    },
  }
}

///|
/// Shared structured parser for `net.start(metaJson, body)` request metadata.
/// Replaces 5 duplicated per-platform `*_parse_net_meta` helpers.
pub fn parse_net_meta_json(
  meta_json : String,
) -> (String, String, Array[(String, String)], Int32) {
  let parsed : Result[Json, _] = Ok(@json.parse(meta_json)) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(m)) => {
      let url = match m.get("url") {
        Some(String(u)) => u
        _ => meta_json
      }
      let meth = match m.get("method") {
        Some(String(s)) if s != "" => s
        _ => "GET"
      }
      let timeout_ms = match m.get("timeoutMs") {
        Some(Number(n, ..)) => n.to_int().max(100)
        _ => 30000
      }
      let hdrs : Array[(String, String)] = []
      match m.get("headers") {
        Some(Object(hm)) =>
          hm.each(fn(k, v) {
            match v {
              String(sv) => hdrs.push((k, sv))
              _ => ()
            }
          })
        _ => ()
      }
      (url, meth, hdrs, timeout_ms)
    }
    _ => (meta_json, "GET", [], 30000)
  }
}

///|
/// Shared structured JSON string literal encoder (replaces per-platform
/// hand-rolled `*_json_str` string-builder helpers).
pub fn encode_json_string(s : String) -> String {
  Json::string(s).stringify()
}

///|
/// Shared structured JSON encoder for HTTP response headers (lowercased keys).
/// Replaces 5 duplicated per-platform `*_headers_to_json` / `*_json_str` helpers.
pub fn encode_headers_json(hdrs : Array[(String, String)]) -> String {
  let m : Map[String, Json] = Map([])
  for pair in hdrs {
    m.set(pair.0.to_lower(), Json::string(pair.1))
  }
  Json::object(m).stringify()
}
