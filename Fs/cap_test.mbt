///|
test "fs_cap_mount serves VFS read/write, descriptors, numeric recursive flag, and async poll" {
  let mount = @sandbox.fs_cap_mount()
  let inst = mount.instance()
  assert_eq(inst.dispatch("mkdir", [Str("notes")]), Ok(Int(0)))
  assert_eq(
    inst.dispatch("write", [Str("notes/a.txt"), Str("hello-fs"), Number(0.0)]),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch(
      "write",
      [Str("notes/b.bin"), Bytes(b"\x01\x02\x03"), Number(0.0)],
    ),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch("write", [Str("notes/bad.txt"), Undef, Number(0.0)]),
    Ok(Int(1)),
  )
  assert_eq(inst.dispatch("lastError", []), Ok(Str("malformed payload")))
  assert_eq(
    inst.dispatch("readBytes", [Str("notes/a.txt"), Number(0.0), Number(64.0)]),
    Ok(ExternalBytes(b"hello-fs")),
  )
  match
    inst.dispatch("read", [Str("notes/a.txt"), Number(0.0), Number(5.0)]) {
    Ok(Str(json)) =>
      assert_true(json.contains("\"size\":8") && json.contains("\"eof\":false"))
    _ => fail("expected read json")
  }
  let fd = match inst.dispatch("open", [Str("notes/a.txt"), Str("r")]) {
    Ok(Int(id)) => {
      assert_true(id > 0)
      id
    }
    _ => fail("expected fd")
  }
  assert_eq(inst.dispatch("close", [Number(fd.to_double())]), Ok(Int(0)))
  assert_eq(
    inst.dispatch("rename", [Str("notes/b.bin"), Str("notes/c.bin")]),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch("remove", [Str("notes/c.bin"), Number(0.0)]),
    Ok(Int(0)),
  )
  assert_true(
    inst.dispatch("statAsync", [Str("notes/a.txt")]) is Ok(Int(1)),
  )
  assert_true(
    inst.dispatch("readAsync", [Str("notes/a.txt"), Number(0.0), Number(64.0)])
    is Ok(Int(2)),
  )
  assert_true(inst.has_pending())
  assert_true(inst.dispatch("poll", []) is Ok(ExternalBytes(_)))
  assert_true(inst.dispatch("poll", []) is Ok(ExternalBytes(_)))
  assert_false(inst.has_pending())
  assert_eq(inst.dispatch("poll", []), Ok(Undef))
  inst.close()
}
