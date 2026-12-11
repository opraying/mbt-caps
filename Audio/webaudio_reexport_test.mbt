///|
test "caps/audio thin bridge re-exports W3C WebAudio and WebAudioPcm" {
  let ctx = @audio.OfflineAudioContext::new(
    number_of_channels=1,
    length=256,
    sample_rate=48000.0,
  )
  let osc = ctx.create_oscillator()
  osc.frequency().set_value(440.0)
  let gain = ctx.create_gain()
  gain.gain().set_value(0.5)
  osc.connect(gain)
  gain.connect(ctx.destination())
  osc.start()
  let buf = ctx.start_rendering_sync()
  assert_eq(buf.length(), 256)
  let ch0 = buf.get_channel_data(0)
  let mut peak = 0.0
  for i in 0..<256 {
    let a = ch0[i].to_double().abs()
    if a > peak {
      peak = a
    }
  }
  assert_true(peak > 0.45 && peak < 0.55)

  let host = @audio.AudioHost::new(@audio.NullAudioOutputDriver::new())
  assert_eq(host.backend_name(), "null")
  let cid = host.create_context(48000.0, 2, 0)
  assert_true(cid > 0)
  assert_eq(host.destroy_context(cid), 0)
  host.close_all()

  let wav = @audio.encode_audio_buffer_wav(buf)
  let pcm = @audio.decode_wav(wav[:])
  assert_eq(pcm.sample_rate, 48000)
  assert_eq(pcm.channels, 1)
  assert_eq(pcm.frames, 256)
}
