///|
/// Unified JSON service dispatcher for `NativeCapBundle`.
///
/// `dispatch_service_op(service, op, payload_json)` is the single entry point
/// the Hermes `__hostEcosystemDispatch` extension plugs into. Hosts that already
/// expose `dispatch_op` are routed directly; the remaining mounted hosts get thin
/// JSON adapters (`status` / `is_available` plus core queries) below.
/// Unknown services answer `{"ok":false,"error":"unknown_service"}` and unknown
/// ops on adapter-backed services answer `{"ok":false,"error":"unknown_op"}`.

///|
fn service_err_json(code : String) -> String {
  Json::object({ "ok": Json::boolean(false), "error": Json::string(code) }).stringify()
}

///|
fn service_ok_json(fields : Array[(String, Json)]) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(true))
  for f in fields {
    m.set(f.0, f.1)
  }
  Json::object(m).stringify()
}

///|
fn service_status_json(available : Bool) -> String {
  service_ok_json([
    ("available", Json::boolean(available)),
    ("supported", Json::boolean(available)),
  ])
}

///|
fn service_payload_object(payload_json : String) -> Map[String, Json]? {
  if payload_json == "" {
    return Some(Map([]))
  }
  match (@json.parse(payload_json) catch { _ => return None }) {
    Object(m) => Some(m)
    Null => Some(Map([]))
    _ => None
  }
}

///|
fn service_str_field(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
/// Merges `op` into the JSON-object payload for hosts whose `dispatch_op`
/// takes a single `{"op": ..., ...}` request document.
fn service_single_request(op : String, payload_json : String) -> String? {
  match service_payload_object(payload_json) {
    Some(m) => {
      m.set("op", Json::string(op))
      Some(Json::object(m).stringify())
    }
    None => None
  }
}

///|
fn service_is_status_op(op : String) -> Bool {
  op == "status" ||
  op == "is_available" ||
  op == "isAvailable" ||
  op == "is_supported" ||
  op == "isSupported"
}

///|
/// Adapter for hosts with a boolean availability query and no extra ops.
fn service_simple_status(op : String, available : Bool) -> String {
  if service_is_status_op(op) {
    service_status_json(available)
  } else {
    service_err_json("unknown_op")
  }
}

///|
fn NativeCapBundle::dispatch_single(
  op : String,
  payload_json : String,
  f : (String) -> String,
) -> String {
  match service_single_request(op, payload_json) {
    Some(req) => f(req)
    None => service_err_json("invalid_json")
  }
}

///|
/// Names of every service routable through `dispatch_service_op`
/// (all 33 `ECOSYSTEM_SERVICES` from `guest/core/ecosystem.mbt` plus `"biometrics"`).
pub fn NativeCapBundle::service_names() -> Array[String] {
  [
    "diagnostics", "compliance", "extensions", "recorder", "pim", "health", "device",
    "print_pdf", "gameservices", "webrtc", "maps", "biometrics", "iap", "push", "location",
    "auth", "bluetooth", "nfc", "power", "background", "speech", "now_playing", "vision",
    "gamepad", "cloud_sync", "launcher", "photos", "imageedit", "analytics", "recent_docs",
    "share", "companion",
  ]
}

///|
/// Routes `(service, op, payload_json)` to the mounted capability host and
/// returns its JSON response.
pub fn NativeCapBundle::dispatch_service_op(
  self : NativeCapBundle,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  service_normalize_unknown_op(
    self.dispatch_service_op_raw(service, op, payload_json),
  )
}

///|
/// Rewrites host-specific "unknown <svc> op: x" failures into the uniform
/// `{"ok":false,"error":"unknown_op"}` envelope.
fn service_normalize_unknown_op(resp : String) -> String {
  if !resp.contains("unknown") && !resp.contains("Unknown") {
    return resp
  }
  match (@json.parse(resp) catch { _ => return resp }) {
    Object(m) =>
      match m.get("ok") {
        Some(False) => {
          let text = StringBuilder()
          for key in ["error", "code", "message"] {
            match m.get(key) {
              Some(String(s)) => text.write_string(s + " ")
              _ => ()
            }
          }
          let t = text.to_string()
          if t.contains("UnknownOp") ||
            t.contains("unknown_op") ||
            (t.contains("unknown ") && t.contains(" op")) ||
            (t.contains("Unknown ") && t.contains(" op")) {
            service_err_json("unknown_op")
          } else {
            resp
          }
        }
        _ => resp
      }
    _ => resp
  }
}

///|
fn NativeCapBundle::dispatch_service_op_raw(
  self : NativeCapBundle,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  match service {
    // --- hosts with `dispatch_op(op, payload)` ---
    "pim" => self.pim_host().dispatch_op(op, payload_json)
    "health" => self.health_host().dispatch_op(op, payload_json)
    "device" => self.device_host().dispatch_op(op, payload_json)
    "biometrics" => self.biometrics_host().dispatch_op(op, payload_json)
    "companion" => self.companion_host().dispatch_op(op, payload_json)
    "photos" => {
      let h = self.photos_host()
      if service_is_status_op(op) {
        let st = h.access_status()
        let avail = st != @caps_photos.PhotoAccessStatus::Unsupported
        service_ok_json([
          ("available", Json::boolean(avail)),
          ("supported", Json::boolean(avail)),
          ("status", Json::string(st.wire_name())),
        ])
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "imageedit" => {
      let h = self.imageedit_host()
      if service_is_status_op(op) {
        service_status_json(h.is_native_codec_available())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "analytics" => {
      let h = self.analytics_host()
      if service_is_status_op(op) {
        let enabled = h.is_enabled()
        service_ok_json([
          ("available", Json::boolean(enabled)),
          ("supported", Json::boolean(enabled)),
          ("enabled", Json::boolean(enabled)),
        ])
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "recent_docs" | "recentDocs" => {
      let h = self.recent_docs_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "share" => {
      let h = self.share_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "auth" => {
      let h = self.auth_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    // --- hosts with single-request `dispatch_op(req_json)` ---
    "diagnostics" => {
      let h = self.diagnostics_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "compliance" => {
      let h = self.compliance_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "extensions" => {
      let h = self.extensions_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "recorder" => {
      let h = self.recorder_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "print_pdf" => {
      let h = self.print_pdf_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "gameservices" => {
      let h = self.gameservices_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "webrtc" => {
      let h = self.webrtc_host()
      let eff = if op == "status" || op == "is_available" {
        "isAvailable"
      } else {
        op
      }
      // WebRTC validates `peerId` before the op name, so reject unknown ops here.
      match eff {
        "isAvailable"
        | "createPeer"
        | "createOffer"
        | "createAnswer"
        | "setRemoteDescription"
        | "addIceCandidate"
        | "openDataChannel"
        | "sendData"
        | "setMediaEnabled"
        | "peerState"
        | "dataChannelState"
        | "closePeer" =>
          NativeCapBundle::dispatch_single(eff, payload_json, fn(r) {
            h.dispatch_op(r)
          })
        _ => service_err_json("unknown_op")
      }
    }
    "maps" => {
      let h = self.maps_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    // --- thin adapters for hosts without `dispatch_op` ---
    "iap" => service_simple_status(op, self.iap_host().is_available())
    "location" => service_simple_status(op, self.location_host().is_supported())
    "nfc" => service_simple_status(op, self.nfc_host().is_available())
    "now_playing" =>
      service_simple_status(op, self.now_playing_host().is_supported())
    "vision" => service_simple_status(op, self.vision_host().is_supported())
    "bluetooth" =>
      if service_is_status_op(op) || op == "is_powered_on" {
        let on = self.ble_host().is_powered_on()
        service_ok_json([
          ("available", Json::boolean(on)),
          ("supported", Json::boolean(on)),
          ("poweredOn", Json::boolean(on)),
        ])
      } else {
        service_err_json("unknown_op")
      }
    "push" => {
      let h = self.push_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "list_pending" {
        service_ok_json([
          (
            "count",
            Json::number(h.list_pending_scheduled().length().to_double()),
          ),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    "power" => {
      let h = self.power_host()
      if service_is_status_op(op) {
        service_ok_json([
          ("available", Json::boolean(true)),
          ("online", Json::boolean(h.is_online())),
          ("lowPower", Json::boolean(h.is_low_power())),
        ])
      } else if op == "is_online" {
        service_ok_json([("online", Json::boolean(h.is_online()))])
      } else if op == "is_low_power" {
        service_ok_json([("lowPower", Json::boolean(h.is_low_power()))])
      } else if op == "idle_seconds" {
        service_ok_json([("idleSeconds", Json::number(h.idle_seconds()))])
      } else {
        service_err_json("unknown_op")
      }
    }
    "background" => {
      let h = self.background_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "list_transfers" {
        service_ok_json([
          ("count", Json::number(h.list_transfers().length().to_double())),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    "speech" => {
      let h = self.speech_host()
      if service_is_status_op(op) {
        let stt = h.is_stt_available()
        let tts = h.is_tts_available()
        service_ok_json([
          ("available", Json::boolean(stt || tts)),
          ("stt", Json::boolean(stt)),
          ("tts", Json::boolean(tts)),
        ])
      } else if op == "voices" {
        service_ok_json([
          ("count", Json::number(h.voices().length().to_double())),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    "gamepad" => {
      let h = self.gamepad_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "poll_pads" || op == "connected_pads" {
        let n = if op == "poll_pads" {
          h.poll_pads().length()
        } else {
          h.connected_pads().length()
        }
        service_ok_json([("count", Json::number(n.to_double()))])
      } else {
        service_err_json("unknown_op")
      }
    }
    "cloud_sync" => {
      let h = self.cloud_sync_host()
      if service_is_status_op(op) {
        service_status_json(h.is_cloud_available())
      } else if op == "kv_keys" {
        let keys : Array[Json] = []
        for k in h.kv_keys() {
          keys.push(Json::string(k))
        }
        service_ok_json([("keys", Json::array(keys))])
      } else if op == "kv_get" || op == "kv_set" {
        match service_payload_object(payload_json) {
          None => service_err_json("invalid_json")
          Some(m) =>
            match service_str_field(m, "key") {
              None => service_err_json("missing_key")
              Some(k) =>
                if op == "kv_get" {
                  match h.kv_get(k) {
                    Some(v) =>
                      service_ok_json([
                        ("found", Json::boolean(true)),
                        ("value", Json::string(v)),
                      ])
                    None => service_ok_json([("found", Json::boolean(false))])
                  }
                } else {
                  match service_str_field(m, "value") {
                    None => service_err_json("missing_value")
                    Some(v) =>
                      service_ok_json([
                        ("stored", Json::boolean(h.kv_set(k, v))),
                      ])
                  }
                }
            }
        }
      } else {
        service_err_json("unknown_op")
      }
    }
    "launcher" => {
      let h = self.launcher_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "list_installed_apps" {
        service_ok_json([
          ("count", Json::number(h.list_installed_apps().length().to_double())),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    _ => service_err_json("unknown_service")
  }
}
