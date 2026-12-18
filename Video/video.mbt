///|
/// Portable video playback contract: open a source (file, URL, or
/// in-memory bytes), transport-control it, and pull decoded frames
/// as RGBA8 bytes. Platform drivers live in `opraying/caps-native`
/// (AVFoundation on Apple); `MemoryVideoDriver` is the deterministic
/// headless stub for tests. Frame delivery is CPU readback by design
/// (the zero-copy texture path is a driver-level upgrade that keeps
/// this contract).

///|
/// Where a video comes from.
#derive(Eq, Debug)
pub(all) enum VideoSource {
  /// Local filesystem path.
  File(String)
  /// Remote/streaming URL.
  Url(String)
  /// Already-loaded media bytes (mp4/mov/webm/...).
  Bytes(Bytes)
}

///|
/// Static media facts; `duration` is in seconds (0 when unknown).
#derive(Eq, Debug)
pub(all) struct VideoInfo {
  width : Int32
  height : Int32
  duration : Double
}

///|
/// Platform video driver contract. Handles are driver-local positive
/// ids; `open_source` returns -1 on failure (see `last_error`).
/// Transport methods return false for unknown handles.
pub(open) trait VideoDriver {
  fn is_supported(Self) -> Bool
  fn backend_name(Self) -> String
  fn last_error(Self) -> String
  fn open_source(Self, VideoSource) -> Int32
  fn close_source(Self, Int32) -> Bool
  fn info(Self, Int32) -> VideoInfo?
  fn play(Self, Int32) -> Bool
  fn pause(Self, Int32) -> Bool
  fn seek_to(Self, Int32, Double) -> Bool
  fn set_looping(Self, Int32, Bool) -> Bool
  fn set_muted(Self, Int32, Bool) -> Bool
  fn set_volume(Self, Int32, Double) -> Bool
  fn current_time(Self, Int32) -> Double
  fn is_playing(Self, Int32) -> Bool
  fn is_ended(Self, Int32) -> Bool
  /// Current frame as RGBA8 bytes (non-premultiplied, sRGB), or
  /// `None` when unavailable. Looping sources wrap to 0 at the end
  /// instead of reporting `is_ended`.
  fn frame_rgba(Self, Int32) -> (Int32, Int32, Bytes)?
}

///|
priv struct MemVideo {
  width : Int32
  height : Int32
  duration : Double
  t : Double
  playing : Bool
  looping : Bool
  muted : Bool
  volume : Double
}

///|
/// Deterministic in-memory `VideoDriver` stub: every source reports
/// the same synthetic 320x240 / 4-second clip; `advance(dt)` moves
/// the play clock the way a real player would. Frame pixels are a
/// solid color derived from the playhead position.
pub struct MemoryVideoDriver {
  priv supported : Bool
  priv mut next_id : Int32
  priv sources : Map[Int32, MemVideo]
  priv mut error : String
}

///|
pub fn MemoryVideoDriver::new(supported~ : Bool = true) -> MemoryVideoDriver {
  { supported, next_id: 1, sources: Map([]), error: "", }
}

///|
/// Advance every playing source by `dt` seconds (looping sources
/// wrap; others clamp at the end). Test/host heartbeat hook.
pub fn MemoryVideoDriver::advance(
  self : MemoryVideoDriver,
  dt : Double,
) -> Unit {
  if dt <= 0.0 {
    return
  }
  for id in self.sources.keys().collect() {
    match self.sources.get(id) {
      Some(v) =>
        if v.playing {
          let mut t = v.t + dt
          let mut playing = true
          if t >= v.duration {
            if v.looping && v.duration > 0.0 {
              t = t - v.duration * (t / v.duration).floor()
            } else {
              t = v.duration
              playing = false
            }
          }
          self.sources[id] = { ..v, t, playing, }
        }
      None => ()
    }
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn backend_name(_) {
  "memory"
}

///|
/// The muted flag of `id`, or `None` for an unknown source.
pub fn MemoryVideoDriver::is_muted(
  self : MemoryVideoDriver,
  id : Int32,
) -> Bool? {
  self.sources.get(id).map(fn(v) { v.muted })
}

///|
/// The volume (0.0–1.0) of `id`, or `None` for an unknown source.
pub fn MemoryVideoDriver::volume(
  self : MemoryVideoDriver,
  id : Int32,
) -> Double? {
  self.sources.get(id).map(fn(v) { v.volume })
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn last_error(self) {
  self.error
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn open_source(self, src) {
  if !self.supported {
    self.error = "memory video driver unsupported"
    return -1
  }
  ignore(src)
  let id = self.next_id
  self.next_id += 1
  self.sources[id] = {
    width: 320,
    height: 240,
    duration: 4.0,
    t: 0.0,
    playing: false,
    looping: false,
    muted: false,
    volume: 1.0,
  }
  id
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn close_source(self, id) {
  if self.sources.get(id) is Some(_) {
    self.sources.remove(id)
    true
  } else {
    false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn info(self, id) {
  match self.sources.get(id) {
    Some(v) => Some({ width: v.width, height: v.height, duration: v.duration, })
    None => None
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn play(self, id) {
  match self.sources.get(id) {
    Some(v) => {
      let t = if v.t >= v.duration { 0.0 } else { v.t }
      self.sources[id] = { ..v, t, playing: true, }
      true
    }
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn pause(self, id) {
  match self.sources.get(id) {
    Some(v) => {
      self.sources[id] = { ..v, playing: false, }
      true
    }
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn seek_to(self, id, t) {
  match self.sources.get(id) {
    Some(v) => {
      let nt = if t.is_nan() || t < 0.0 {
        0.0
      } else if t > v.duration {
        v.duration
      } else {
        t
      }
      self.sources[id] = { ..v, t: nt, }
      true
    }
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn set_looping(self, id, on) {
  match self.sources.get(id) {
    Some(v) => {
      self.sources[id] = { ..v, looping: on, }
      true
    }
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn set_muted(self, id, on) {
  match self.sources.get(id) {
    Some(v) => {
      self.sources[id] = { ..v, muted: on, }
      true
    }
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn set_volume(self, id, v) {
  match self.sources.get(id) {
    Some(src) => {
      let volume = if v.is_nan() || v < 0.0 {
        0.0
      } else if v > 1.0 {
        1.0
      } else {
        v
      }
      self.sources[id] = { ..src, volume, }
      true
    }
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn current_time(self, id) {
  match self.sources.get(id) {
    Some(v) => v.t
    None => 0.0
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn is_playing(self, id) {
  match self.sources.get(id) {
    Some(v) => v.playing
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn is_ended(self, id) {
  match self.sources.get(id) {
    Some(v) => !v.looping && v.duration > 0.0 && v.t >= v.duration
    None => false
  }
}

///|
pub impl VideoDriver for MemoryVideoDriver with fn frame_rgba(self, id) {
  match self.sources.get(id) {
    Some(v) => {
      let r = ((v.t * 60.0).floor() % 256.0).to_int().to_byte()
      let g100 : Int32 = 100
      let b200 : Int32 = 200
      let a255 : Int32 = 255
      let bytes : Array[Byte] = []
      for _i in 0..<(v.width * v.height) {
        bytes.push(r)
        bytes.push(g100.to_byte())
        bytes.push(b200.to_byte())
        bytes.push(a255.to_byte())
      }
      Some((v.width, v.height, Bytes::from_array(bytes)))
    }
    None => None
  }
}
