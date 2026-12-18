///|
/// MemoryVideoDriver replaces the platform driver: source lifecycle,
/// transport, looping/end behavior and deterministic frames.
test "memory video driver: transport, looping, frames" {
  let mem = @video.MemoryVideoDriver::new()
  let drv : &@video.VideoDriver = mem
  let src = drv.open_source(Bytes(Bytes::make(16, 0)))
  assert_true(src > 0)
  let info = drv.info(src).unwrap()
  assert_eq(info.width, 320)
  assert_eq(info.height, 240)
  assert_eq(info.duration, 4.0)

  assert_true(drv.play(src))
  assert_true(drv.is_playing(src))
  mem.advance(1.25)
  assert_eq(drv.current_time(src), 1.25)
  match drv.frame_rgba(src) {
    Some((w, h, rgba)) => {
      assert_eq(w, 320)
      assert_eq(h, 240)
      assert_eq(rgba.length(), 320 * 240 * 4)
    }
    None => assert_true(false)
  }

  assert_true(drv.pause(src))
  mem.advance(1.0)
  assert_eq(drv.current_time(src), 1.25)

  // Looping wraps past the end instead of ending.
  assert_true(drv.set_looping(src, true))
  assert_true(drv.seek_to(src, 3.9))
  assert_true(drv.play(src))
  mem.advance(0.5)
  assert_true((drv.current_time(src) - 0.4).abs() < 0.001)
  assert_true(!drv.is_ended(src))

  // Non-looping clamps at the end and reports ended.
  assert_true(drv.set_looping(src, false))
  assert_true(drv.seek_to(src, 6.0))
  assert_eq(drv.current_time(src), 4.0)
  assert_true(drv.is_ended(src))
  mem.advance(0.1)
  assert_true(!drv.is_playing(src))

  assert_true(drv.close_source(src))
  assert_true(drv.info(src) is None)
  assert_true(!drv.play(src))
}

///|
test "memory video driver: unsupported driver declines open" {
  let mem = @video.MemoryVideoDriver::new(supported=false)
  let drv : &@video.VideoDriver = mem
  assert_true(!drv.is_supported())
  assert_eq(drv.open_source(Url("https://example.invalid/v.mp4")), -1)
  assert_true(drv.last_error().length() > 0)
}
