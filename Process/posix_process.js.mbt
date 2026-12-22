///|
/// Programs cannot be started from JavaScript.
pub struct PosixProcessDriver(Unit)

///|
pub fn PosixProcessDriver::new() -> PosixProcessDriver {
  PosixProcessDriver(())
}

///|
pub impl ProcessDriver for PosixProcessDriver with fn is_supported(_self) {
  false
}

///|
pub impl ProcessDriver for PosixProcessDriver with fn run(_self, _spec) {
  Err("programs cannot be started on this system")
}

///|
pub impl ProcessDriver for PosixProcessDriver with fn spawn(_self, _spec) {
  Err("programs cannot be started on this system")
}
