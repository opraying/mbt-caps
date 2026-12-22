///|
/// Programs on macOS and Linux (`posix_process.c`): one driver for both.

///|
extern "C" fn c_process_supported() -> Int32 = "caps_posix_process_supported"

///|
#borrow(argv, env, cwd, out_meta)
extern "C" fn c_process_spawn(
  argv : Bytes,
  argc : Int32,
  env : Bytes,
  envc : Int32,
  clear_env : Int32,
  cwd : Bytes,
  own_group : Int32,
  out_meta : FixedArray[Byte],
) -> Int32 = "caps_posix_process_spawn"

///|
#borrow(out_open)
extern "C" fn c_process_read(
  fd : Int32,
  max : Int32,
  out_open : FixedArray[Byte],
) -> Bytes = "caps_posix_process_read"

///|
#borrow(data)
extern "C" fn c_process_write(fd : Int32, data : Bytes) -> Int32 = "caps_posix_process_write"

///|
extern "C" fn c_process_poll(
  out_fd : Int32,
  err_fd : Int32,
  ms : Int32,
) -> Unit = "caps_posix_process_poll"

///|
extern "C" fn c_process_now_ms() -> Double = "caps_posix_process_now_ms"

///|
#borrow(out_code)
extern "C" fn c_process_try_wait(
  pid : Int32,
  out_code : FixedArray[Byte],
) -> Int32 = "caps_posix_process_try_wait"

///|
extern "C" fn c_process_kill(pid : Int32, group : Int32) -> Int32 = "caps_posix_process_kill"

///|
extern "C" fn c_process_close(fd : Int32) -> Unit = "caps_posix_process_close"

///|
fn process_strings(items : ArrayView[String]) -> Bytes {
  @utf8.encode(items.map(fn(s) { s + "\u{0}" }).join(""))
}

///|
/// What a stream has given so far, up to a limit.
priv struct Collected {
  parts : Array[Bytes]
  mut length : Int32
  mut cut : Bool
}

///|
fn Collected::add(self : Collected, got : Bytes, limit : Int32) -> Unit {
  let room = limit - self.length
  let got = if got.length() > room {
    self.cut = true
    got[:room].to_owned()
  } else {
    got
  }
  if got.length() > 0 {
    self.parts.push(got)
    self.length += got.length()
  }
}

///|
fn Collected::to_bytes(self : Collected) -> Bytes {
  let mut part = 0
  let mut start = 0
  Bytes::makei(self.length, fn(i) {
    if i - start == self.parts[part].length() {
      start = i
      part += 1
    }
    self.parts[part][i - start]
  })
}

///|
fn process_i32(b : FixedArray[Byte], at : Int32) -> Int32 {
  b[at].to_int() |
  (b[at + 1].to_int() << 8) |
  (b[at + 2].to_int() << 16) |
  (b[at + 3].to_int() << 24)
}

///|
pub struct PosixProcessHandle {
  priv proc_id : Int32
  priv iso : ProcessIsolation
  // Each is -1 once it is closed.
  priv mut stdin_fd : Int32
  priv mut stdout_fd : Int32
  priv mut stderr_fd : Int32
  priv mut exit_code : Int32?
}

///|
fn read_stream(fd : Int32, max : Int32) -> (Bytes, Bool) {
  if fd < 0 {
    return (b"", false)
  }
  let open = FixedArray::make(1, b'\x01')
  let got = c_process_read(fd, max, open)
  (got, open[0] != b'\x00')
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn pid(self) {
  self.proc_id
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn isolation(self) {
  self.iso
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn write_stdin(self, data) {
  let n = c_process_write(self.stdin_fd, data)
  if n < 0 {
    Err("the program no longer reads its input")
  } else {
    Ok(n)
  }
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn close_stdin(self) {
  c_process_close(self.stdin_fd)
  self.stdin_fd = -1
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn read_stdout(self, max) {
  let (got, open) = read_stream(self.stdout_fd, max)
  if !open {
    c_process_close(self.stdout_fd)
    self.stdout_fd = -1
  }
  got
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn read_stderr(self, max) {
  let (got, open) = read_stream(self.stderr_fd, max)
  if !open {
    c_process_close(self.stderr_fd)
    self.stderr_fd = -1
  }
  got
}

///|
pub impl ProcessHandle for PosixProcessHandle with fn try_wait(self) {
  if self.exit_code is None {
    let code = FixedArray::make(4, b'\x00')
    if c_process_try_wait(self.proc_id, code) != 0 {
      self.exit_code = Some(process_i32(code, 0))
      ProcessHandle::close_stdin(self)
    }
  }
  self.exit_code
}

///|
/// Ends the program and, unless it was started without isolation, everything
/// it has started.
pub impl ProcessHandle for PosixProcessHandle with fn kill_tree(self) {
  let own_group = if self.iso == None { 0 } else { 1 }
  // Once it has been waited for, its number may be another program's.
  if self.exit_code is Some(_) && own_group == 0 {
    return false
  }
  c_process_kill(self.proc_id, own_group) != 0
}

///|
fn PosixProcessHandle::close(self : PosixProcessHandle) -> Unit {
  ProcessHandle::close_stdin(self)
  c_process_close(self.stdout_fd)
  c_process_close(self.stderr_fd)
  self.stdout_fd = -1
  self.stderr_fd = -1
}

///|
pub struct PosixProcessDriver(Unit)

///|
pub fn PosixProcessDriver::new() -> PosixProcessDriver {
  PosixProcessDriver(())
}

///|
fn start_process(spec : ProcessSpec) -> Result[PosixProcessHandle, String] {
  if c_process_supported() == 0 {
    return Err("programs cannot be started on this system")
  }
  let argv = [spec.command, ..spec.args]
  let env : Array[String] = []
  for k, v in spec.env {
    env.push(k + "=" + v)
  }
  for s in [..argv, ..env, spec.cwd.unwrap_or("")] {
    if s.contains("\u{0}") {
      return Err("a zero character in what the program is given")
    }
  }
  let meta = FixedArray::make(16, b'\x00')
  let rc = c_process_spawn(
    process_strings(argv[:]),
    argv.length(),
    process_strings(env[:]),
    env.length(),
    if spec.clear_env {
      1
    } else {
      0
    },
    process_strings([spec.cwd.unwrap_or("")]),
    if spec.isolation == None {
      0
    } else {
      1
    },
    meta,
  )
  match rc {
    0 =>
      Ok({
        proc_id: process_i32(meta, 12),
        iso: spec.isolation,
        stdin_fd: process_i32(meta, 0),
        stdout_fd: process_i32(meta, 4),
        stderr_fd: process_i32(meta, 8),
        exit_code: None,
      })
    -2 => Err("\{spec.command}: not found")
    -13 => Err("\{spec.command}: not allowed to run")
    _ => Err("\{spec.command}: could not be started (error \{-rc})")
  }
}

///|
pub impl ProcessDriver for PosixProcessDriver with fn is_supported(_self) {
  c_process_supported() != 0
}

///|
/// Runs the program to its end, reading while it runs. Past `timeout_ms` it
/// is ended together with what it started.
pub impl ProcessDriver for PosixProcessDriver with fn run(_self, spec) {
  let h = match start_process(spec) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  ProcessHandle::close_stdin(h)
  let out : Collected = { parts: [], length: 0, cut: false, }
  let err : Collected = { parts: [], length: 0, cut: false, }
  // Everything that is there; whether there was something.
  let take = fn() -> Bool {
    let mut any = false
    for ;; {
      let a = ProcessHandle::read_stdout(h, 16384)
      let b = ProcessHandle::read_stderr(h, 16384)
      if a.length() == 0 && b.length() == 0 {
        break
      }
      any = true
      out.add(a, spec.max_output_bytes)
      err.add(b, spec.max_output_bytes)
    }
    any
  }
  let deadline = c_process_now_ms() + spec.timeout_ms.to_double()
  let mut wait_ms = 1
  for ;; {
    let any = take()
    if ProcessHandle::try_wait(h) is Some(code) {
      // What it wrote last. Something it left running may keep the streams
      // open: that is not waited for.
      ignore(take())
      h.close()
      return Ok({
        exit_code: code,
        stdout: out.to_bytes(),
        stderr: err.to_bytes(),
        truncated: out.cut || err.cut,
      })
    }
    if c_process_now_ms() >= deadline {
      ignore(ProcessHandle::kill_tree(h))
      for ; ProcessHandle::try_wait(h) is None; {
        c_process_poll(-1, -1, 1)
      }
      h.close()
      return Err("\{spec.command}: took longer than \{spec.timeout_ms} ms")
    }
    wait_ms = if any { 1 } else { (wait_ms * 2).min(20) }
    c_process_poll(h.stdout_fd, h.stderr_fd, wait_ms)
  }
}

///|
pub impl ProcessDriver for PosixProcessDriver with fn spawn(_self, spec) {
  match start_process(spec) {
    Ok(h) => Ok(h as &ProcessHandle)
    Err(e) => Err(e)
  }
}
