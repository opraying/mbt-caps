///|
fn sh(script : String, timeout_ms~ : Int32 = 5000) -> @process.ProcessSpec {
  @process.ProcessSpec::new("/bin/sh", args=["-c", script], timeout_ms~)
}

///|
test "a program's output, errors and exit code" {
  let host = @process.ProcessHost::new(@process.PosixProcessDriver::new())
  let r = host.run(sh("printf out; printf err >&2; exit 3")).unwrap()
  assert_eq(r, {
    exit_code: 3,
    stdout: b"out",
    stderr: b"err",
    truncated: false,
  })
  assert_true(
    host.run(@process.ProcessSpec::new("no-such-program-here")) is Err(_),
  )
}

///|
test "more output than a pipe holds does not stall, and is cut at the limit" {
  let host = @process.ProcessHost::new(@process.PosixProcessDriver::new())
  let many = sh(
    "i=0; while [ $i -lt 4000 ]; do echo 0123456789012345678901234567890123456789012345678; i=$((i+1)); done",
  )
  assert_eq(host.run(many).unwrap().stdout.length(), 200000)
  let cut = host.run({ ..many, max_output_bytes: 1000, }).unwrap()
  assert_eq(cut.stdout.length(), 1000)
  assert_true(cut.truncated)
}

///|
test "a program that takes too long is ended with what it started" {
  let host = @process.ProcessHost::new(@process.PosixProcessDriver::new())
  assert_true(host.run(sh("sleep 30 & sleep 30", timeout_ms=100)) is Err(_))
}

///|
test "its surroundings: variables and folder" {
  let host = @process.ProcessHost::new(@process.PosixProcessDriver::new())
  let r = host
    .run({
      ..sh("printf %s:%s:%s \"$PLACE\" \"$HOME\" \"$PWD\""),
      env: Map([("PLACE", "garden")]),
      cwd: Some("/"),
    })
    .unwrap()
  assert_eq(r.stdout, b"garden::/")
  let r = host
    .run({
      ..sh("[ -n \"$PATH\" ] && printf %s \"$PLACE\""),
      env: Map([("PLACE", "shed")]),
      clear_env: false,
    })
    .unwrap()
  assert_eq(r.stdout, b"shed")
}

///|
test "a program that is talked to while it runs" {
  let host = @process.ProcessHost::new(@process.PosixProcessDriver::new())
  let cat = host.spawn(@process.ProcessSpec::new("cat")).unwrap()
  assert_eq(cat.try_wait(), None)
  assert_eq(cat.write_stdin(b"hello"), Ok(5))
  let mut got = b""
  while got.length() == 0 {
    got = cat.read_stdout(64)
  }
  assert_eq(got, b"hello")
  cat.close_stdin()
  while cat.try_wait() is None {

  }
  assert_eq(cat.try_wait(), Some(0))
  let sleeper = host.spawn(sh("sleep 30")).unwrap()
  assert_true(sleeper.kill_tree())
  while sleeper.try_wait() is None {

  }
  assert_eq(sleeper.try_wait(), Some(-9))
}
