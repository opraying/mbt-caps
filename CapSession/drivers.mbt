///|
/// Portable OS platform/host facts returned by host bundles and `MemoryCapSource`.
pub(all) struct AppSysInfo {
  platform : String
  arch : String
  hostname : String
  locale : String
  os_version : String
  cpu_count : Int32
}

///|
/// Fine-grained persistent key-value store driver (`origin` / `defaults`).
pub(open) trait KvStorageDriver {
  fn kv_get(Self, String) -> String?
  fn kv_set(Self, String, String) -> Unit
  fn kv_remove(Self, String) -> Unit
  fn kv_clear(Self) -> Unit
  fn kv_keys(Self) -> Array[String]
}

///|
/// Deterministic in-memory `KvStorageDriver` for headless hosts and tests.
pub struct MemoryKvStorageDriver {
  priv entries : Map[String, String]
}

///|
pub fn MemoryKvStorageDriver::new() -> MemoryKvStorageDriver {
  { entries: Map([]), }
}

///|
pub extend MemoryKvStorageDriver with KvStorageDriver::{
  kv_get,
  kv_set,
  kv_remove,
  kv_clear,
  kv_keys,
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_get(self, k) {
  self.entries.get(k)
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_set(self, k, v) {
  self.entries[k] = v
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_remove(self, k) {
  self.entries.remove(k)
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_clear(self) {
  self.entries.clear()
}

///|
pub impl KvStorageDriver for MemoryKvStorageDriver with fn kv_keys(self) {
  let out : Array[String] = []
  self.entries.each(fn(k, _) { out.push(k) })
  out.sort()
  out
}

///|
/// Fine-grained platform keychain / encrypted secret store driver (`secrets`).
pub(open) trait SecretStoreDriver {
  fn secret_get(Self, String) -> Result[String?, String]
  fn secret_set(Self, String, String) -> Result[Unit, String]
  fn secret_delete(Self, String) -> Result[Bool, String]
}

///|
/// Deterministic in-memory `SecretStoreDriver` for headless hosts and tests.
pub struct MemorySecretStoreDriver {
  priv entries : Map[String, String]
}

///|
pub fn MemorySecretStoreDriver::new() -> MemorySecretStoreDriver {
  { entries: Map([]), }
}

///|
pub extend MemorySecretStoreDriver with SecretStoreDriver::{
  secret_get,
  secret_set,
  secret_delete,
}

///|
pub impl SecretStoreDriver for MemorySecretStoreDriver with fn secret_get(
  self,
  k,
) {
  Ok(self.entries.get(k))
}

///|
pub impl SecretStoreDriver for MemorySecretStoreDriver with fn secret_set(
  self,
  k,
  v,
) {
  self.entries[k] = v
  Ok(())
}

///|
pub impl SecretStoreDriver for MemorySecretStoreDriver with fn secret_delete(
  self,
  k,
) {
  let had = self.entries.contains(k)
  self.entries.remove(k)
  Ok(had)
}

///|
/// Fine-grained HTTP & streaming socket/WebSocket transport driver (`net` / `io`).
pub(open) trait NetIoDriver {
  fn net_start(Self, String, Bytes) -> Int32
  fn net_poll(Self) -> String?
  fn net_take_buffer(Self, Int32) -> Bytes?
  fn net_cancel(Self, Int32) -> Unit = _
  fn net_last_error(Self) -> String
  fn has_pending_io(Self) -> Bool
  fn io_open(Self, String, String, String) -> Int32
  fn io_send_text(Self, Int32, String) -> Unit
  fn io_send_bytes(Self, Int32, Bytes) -> Unit
  fn io_close(Self, Int32, Int32, String) -> Unit
  fn io_poll(Self) -> String?
  fn io_consume(Self, Int32) -> Unit = _
  fn io_bytes(Self, Int32) -> Bytes?
}

///|
impl NetIoDriver with fn net_cancel(_self, _handle) {
  ()
}

///|
impl NetIoDriver with fn io_consume(_self, _count) {
  ()
}

///|
/// Fine-grained native open/save file panel & streamed slice driver (`files`).
pub(open) trait FilePanelDriver {
  fn file_panel_open(Self, String) -> String
  fn file_panel_save(Self, String) -> String
  fn file_panel_info(Self) -> String
  fn file_panel_read_bytes(Self, Int32, Int32, Int32) -> Bytes
  fn file_panel_write(Self, Int32, Int32, Bytes) -> Int32
  fn file_panel_poll_done(Self) -> String?
  fn file_panel_release(Self) -> Unit = _
  fn file_panel_has_pending(Self) -> Bool = _
}

///|
impl FilePanelDriver with fn file_panel_release(_self) {
  ()
}

///|
impl FilePanelDriver with fn file_panel_has_pending(_self) {
  false
}

///|
/// Legacy composite transport trait implemented by existing platform bridges.
/// Prefer implementing the split `KvStorageDriver`, `SecretStoreDriver`,
/// `NetIoDriver`, and `FilePanelDriver` traits for new hosts.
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
