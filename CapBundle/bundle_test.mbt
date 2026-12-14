///|
test "NativeCapBundle mounts all 12 ecosystem capabilities across default and memory bundles" {
  let def = @bundle.NativeCapBundle::default()
  assert_false(def.location_host().is_supported())
  assert_false(def.auth_host().is_supported())
  assert_false(def.ble_host().is_powered_on())
  assert_false(def.nfc_host().is_available())
  assert_true(def.power_host().is_online())
  assert_false(def.background_host().is_supported())
  assert_false(def.speech_host().is_stt_available())
  assert_false(def.speech_host().is_tts_available())
  assert_false(def.now_playing_host().is_supported())
  assert_false(def.vision_host().is_supported())
  assert_false(def.gamepad_host().is_supported())
  assert_false(def.cloud_sync_host().is_cloud_available())

  let mem = @bundle.NativeCapBundle::memory(platform="test-eco")
  assert_true(mem.location_host().is_supported())
  assert_true(mem.auth_host().is_supported())
  assert_true(mem.ble_host().is_powered_on())
  assert_true(mem.nfc_host().is_available())
  assert_true(mem.power_host().set_keep_awake(@caps_power.Display, true))
  assert_true(mem.power_host().is_keep_awake(@caps_power.Display))
  assert_true(mem.background_host().is_supported())
  match mem.background_host().begin_short_task("sync") {
    Ok(tok) => assert_true(mem.background_host().end_short_task(tok))
    Err(e) => fail(e)
  }
  assert_true(mem.speech_host().is_stt_available())
  assert_true(mem.speech_host().is_tts_available())
  assert_true(mem.now_playing_host().is_supported())
  assert_true(
    mem
    .now_playing_host()
    .set_info(@caps_now_playing.NowPlayingInfo::new("Track")),
  )
  assert_true(mem.vision_host().is_supported())
  assert_true(mem.vision_host().analyze_image(b"\x89PNG") is Ok(_))
  assert_true(mem.gamepad_host().is_supported())
  assert_eq(mem.gamepad_host().poll_pads().length(), 0)
  assert_true(mem.cloud_sync_host().is_cloud_available())
  assert_true(mem.cloud_sync_host().kv_set("theme", "dark"))
  assert_eq(mem.cloud_sync_host().kv_get("theme"), Some("dark"))
}

///|
test "NativeCapBundle mounts Wave 3B capabilities (diagnostics, compliance, extensions, recorder, launcher)" {
  let def = @bundle.NativeCapBundle::default()
  assert_eq(def.diagnostics_host().last_exit_report(), None)
  assert_eq(def.diagnostics_host().recent_exit_reports().length(), 0)
  assert_eq(def.diagnostics_host().recent_hang_reports().length(), 0)
  assert_true(
    def
    .diagnostics_host()
    .dispatch_op("{\"op\":\"last_exit_report\"}")
    .contains("\"ok\":true"),
  )

  assert_true(def.compliance_host().attest_device("nonce-def") is Err(_))
  assert_eq(
    def.compliance_host().tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    def.compliance_host().request_tracking_auth(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_true(def.compliance_host().request_age_signal() is Err(_))
  assert_true(
    def
    .compliance_host()
    .dispatch_op("{\"op\":\"trackingStatus\"}")
    .contains("\"not_applicable\""),
  )

  assert_true(def.extensions_host().reload_widgets(None) is Err(_))
  assert_true(
    def.extensions_host().start_live_activity("timer", "{}", "{}") is Err(_),
  )
  assert_true(def.extensions_host().set_shortcuts([]) is Err(_))
  assert_eq(
    def.extensions_host().asset_pack_state("core-assets"),
    @caps_extensions.AssetPackState::NotInstalled,
  )

  assert_eq(
    def.recorder_host().audio_recording_state(),
    @caps_recorder.AudioRecordingState::Idle,
  )
  assert_true(
    def
    .recorder_host()
    .start_audio_recording(@caps_recorder.AudioRecordingSpec::new("/tmp/a.wav"))
    is Err(_),
  )
  assert_true(
    def
    .recorder_host()
    .begin_video_export({
      output_path: "/tmp/out.mp4",
      width: 640,
      height: 480,
      fps: 30,
      codec: @caps_recorder.VideoCodec::H264,
      bitrate_kbps: 2000,
      sample_rate: None,
      channels: None,
    })
    is Err(_),
  )

  assert_false(def.launcher_host().is_supported())
  assert_eq(def.launcher_host().list_installed_apps().length(), 0)
  assert_eq(def.launcher_host().frontmost_app(), None)
  assert_true(def.launcher_host().launch_app("com.example.app") is Err(_))

  let mem = @bundle.NativeCapBundle::memory(platform="test-w3b")

  // Diagnostics: default memory driver + custom seeded MemoryDiagnosticsDriver
  let diag_driver = @caps_diagnostics.MemoryDiagnosticsDriver::new()
  diag_driver.record_exit_report(
    @caps_diagnostics.ProcessExitReport::new(
      kind=@caps_diagnostics.ExitReasonKind::Watchdog,
      timestamp_ms=1700000001000L,
      process_name="app-app",
      description="main thread watchdog",
    ),
  )
  diag_driver.record_hang_report(
    @caps_diagnostics.HangReport::new(
      duration_ms=450L,
      thread_name="main",
      stack_summary="render_frame",
      timestamp_ms=1700000000500L,
    ),
  )
  let seeded : @bundle.NativeCapBundle = { ..mem, diagnostics: diag_driver, }
  let dh = seeded.diagnostics_host()
  assert_true(dh.last_exit_report() is Some(_))
  assert_eq(dh.recent_exit_reports(limit=5).length(), 1)
  assert_eq(dh.recent_hang_reports(limit=5).length(), 1)
  assert_true(
    dh
    .dispatch_op("{\"op\":\"recent_exit_reports\",\"limit\":5}")
    .contains("\"watchdog\""),
  )
  dh.clear_reports()
  assert_eq(dh.last_exit_report(), None)

  // Compliance: attestation, ATT transition, age signal, and JSON op dispatch
  let ch = mem.compliance_host()
  match ch.attest_device("nonce-42") {
    Ok(tok) => assert_eq(tok.nonce, "nonce-42")
    Err(e) => fail(e)
  }
  assert_eq(
    ch.tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotDetermined,
  )
  assert_eq(
    ch.request_tracking_auth(),
    @caps_compliance.TrackingAuthStatus::Authorized,
  )
  assert_true(ch.is_tracking_authorized())
  assert_eq(
    ch.request_age_signal(),
    Ok(@caps_compliance.AgeSignalBracket::Adult18Plus),
  )
  assert_true(
    ch
    .dispatch_op("{\"op\":\"attestDevice\",\"nonce\":\"rpc-nonce\"}")
    .contains("\"ok\":true"),
  )

  // Extensions: widgets, live activities, shortcuts, asset packs, and dispatch
  let eh = mem.extensions_host()
  assert_eq(
    eh.update_widget_timeline("weather", @caps_extensions.WidgetFamily::Small, [
      { timestamp_ms: 1000L, payload_json: "{\"temp\":22}", },
    ]),
    Ok(()),
  )
  assert_eq(eh.reload_widgets(Some("weather")), Ok(()))
  match eh.start_live_activity("delivery", "{}", "{\"step\":1}") {
    Ok(st) => {
      assert_eq(
        eh.update_live_activity(st.activity_id, "{\"step\":2}", None, None),
        Ok(()),
      )
      assert_eq(
        eh.end_live_activity(
          st.activity_id,
          None,
          @caps_extensions.LiveActivityDismissalPolicy::Immediate,
        ),
        Ok(()),
      )
    }
    Err(e) => fail(e)
  }
  assert_eq(
    eh.set_shortcuts([
      {
        id: "new-doc",
        title: "New Document",
        subtitle: None,
        icon_name: Some("doc"),
        user_info_json: "{}",
      },
    ]),
    Ok(()),
  )
  assert_eq(eh.dispatch_op("{\"op\":\"reloadWidgets\"}"), "{\"ok\":true}")

  // Recorder: WAV audio recording, video export, and JSON op dispatch
  let rh = mem.recorder_host()
  assert_eq(
    rh.start_audio_recording(
      @caps_recorder.AudioRecordingSpec::new("/tmp/r.wav"),
    ),
    Ok(()),
  )
  assert_true(rh.audio_recording_state() is @caps_recorder.Recording(..))
  match rh.stop_audio_recording() {
    Ok(sum) => assert_eq(sum.output_path, "/tmp/r.wav")
    Err(e) => fail(e)
  }
  match
    rh.begin_video_export({
      output_path: "/tmp/export.mp4",
      width: 2,
      height: 2,
      fps: 30,
      codec: @caps_recorder.VideoCodec::H264,
      bitrate_kbps: 1500,
      sample_rate: None,
      channels: None,
    }) {
    Ok(sid) => {
      let frame = Bytes::make(16, b'\xFF')
      assert_eq(rh.write_video_rgba_frame(sid, frame, 0L), Ok(()))
      match rh.finish_video_export(sid) {
        Ok(vsum) => {
          assert_eq(vsum.output_path, "/tmp/export.mp4")
          assert_eq(vsum.frame_count, 1)
        }
        Err(e) => fail(e)
      }
    }
    Err(e) => fail(e)
  }
  assert_true(
    rh.dispatch_op("{\"op\":\"audioRecordingState\"}").contains("\"ok\":true"),
  )

  // Launcher: memory driver defaults + custom app registration and launch
  assert_true(mem.launcher_host().is_supported())
  let launcher_driver = @caps_desktop_io.MemoryLauncherDriver::new(
    apps=[
      @caps_desktop_io.InstalledApp::new(
        "com.example.editor", "App Editor", "/Applications/CapsEditor.app",
      ),
    ],
    frontmost=Some(
      @caps_desktop_io.FrontmostApp::new(
        "com.example.editor",
        "App Editor",
        101,
        window_title="Untitled",
      ),
    ),
  )
  let with_launcher : @bundle.NativeCapBundle = {
    ..mem,
    launcher: launcher_driver,
  }
  let lh = with_launcher.launcher_host()
  assert_true(lh.is_supported())
  assert_eq(lh.find_apps("app").length(), 1)
  assert_eq(lh.launch_app("com.example.editor"), Ok(()))
  assert_true(lh.frontmost_app() is Some(_))
}

///|
test "NativeCapBundle::new defaults all Wave 3B optional drivers cleanly" {
  let b = @bundle.NativeCapBundle::default()
  assert_eq(b.diagnostics_host().last_exit_report(), None)
  assert_eq(
    b.compliance_host().tracking_status(),
    @caps_compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_true(b.extensions_host().reload_widgets(None) is Err(_))
  assert_eq(
    b.recorder_host().audio_recording_state(),
    @caps_recorder.AudioRecordingState::Idle,
  )
  assert_false(b.launcher_host().is_supported())
  assert_false(b.iap_host().is_available())
  assert_false(b.push_host().is_supported())
  assert_false(b.health_host().is_available())
  assert_false(b.gameservices_host().is_available())
  assert_false(b.webrtc_host().is_available())
  assert_false(b.maps_host().is_available())
  assert_true(b.print_pdf_host().is_available())
  assert_eq(
    b.photos_host().access_status(),
    @caps_photos.PhotoAccessStatus::Unsupported,
  )
  assert_false(b.imageedit_host().is_native_codec_available())
  assert_false(b.analytics_host().is_enabled())
  assert_false(b.recent_docs_host().is_supported())
  assert_false(b.companion_host().status().supported)
  assert_true(
    b.process_host().spawn(@caps_process.ProcessSpec::new("echo")) is Ok(_),
  )
}

///|
test "NativeCapBundle mounts Wave 6 companion host across default, memory, and new overrides" {
  let def = @bundle.NativeCapBundle::default()
  let def_status = def.companion_host().status()
  assert_false(def_status.supported)
  assert_false(def_status.paired)
  assert_false(def_status.companion_app_installed)
  assert_false(def_status.reachable)
  assert_true(def.companion_host().send_message("hello") is Err(_))
  assert_true(
    def.companion_host().set_application_context("{\"k\":1}") is Err(_),
  )

  let mem = @bundle.NativeCapBundle::memory(platform="test-w6")
  let mem_status = mem.companion_host().status()
  assert_true(mem_status.supported)
  assert_true(mem_status.paired)
  assert_true(mem_status.companion_app_installed)
  assert_true(mem_status.reachable)
  assert_true(mem.companion_host().send_message("ping") is Ok(_))
  assert_eq(
    mem.companion_host().set_application_context("{\"mode\":\"run\"}"),
    Ok(()),
  )

  let (phone_drv, watch_drv) = @caps_companion.MemoryCompanionDriver::new_paired()
  let phone_bundle : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::default(),
    companion: phone_drv,
  }
  let watch_host = @caps_companion.CompanionHost::new(watch_drv)
  assert_eq(
    phone_bundle.companion_host().set_application_context("{\"heart_rate\":68}"),
    Ok(()),
  )
  assert_eq(watch_host.get_application_context(), "{\"heart_rate\":68}")
  assert_true(phone_bundle.companion_host().send_message("sync") is Ok(_))
  let inbox = watch_host.drain_messages()
  assert_eq(inbox.length(), 1)
  assert_eq(inbox[0].text, "sync")
}

///|
test "NativeCapBundle::dispatch_service_op unlocks real ops for iap, location, bluetooth, nfc, and speech" {
  let iap_drv = @caps_iap.MemoryIapDriver::new(available=true)
  iap_drv.register_product({
    id: "pro.unlock",
    title: "Pro Unlock",
    description: "Lifetime pro",
    formatted_price: "$9.99",
    price_micros: 9990000L,
    currency_code: "USD",
    kind: @caps_iap.IapProductKind::NonConsumable,
  })
  let loc_drv = @caps_location.MemoryLocationDriver::new(
    supported=true,
    initial=Some(
      @caps_location.Coordinates::new(37.7749, -122.4194, timestamp_ms=1000L),
    ),
  )
  loc_drv.register_geocode(37.7749, -122.4194, {
    name: "City Hall",
    locality: "San Francisco",
    region: "CA",
    country: "US",
    postal_code: "94102",
  })
  let ble_drv = @caps_bluetooth.MemoryBleDriver::new(powered_on=true)
  ble_drv.add_peripheral(
    {
      id: "dev-1",
      name: "Sensor",
      rssi: -50,
      service_uuids: ["180d"],
      connectable: true,
    },
    [
      {
        uuid: "180d",
        characteristics: [
          {
            uuid: "2a37",
            properties: @caps_bluetooth.BLE_PROP_READ |
            @caps_bluetooth.BLE_PROP_WRITE,
            value: b"\x01\x02",
          },
        ],
      },
    ],
  )
  let nfc_drv = @caps_nfc.MemoryNfcDriver::new(available=true)
  nfc_drv.register_tag({
    uid_hex: "04AABBCC",
    techs: ["Ndef"],
    records: [],
    writable: true,
    max_bytes: 128,
  })
  let b : @bundle.NativeCapBundle = {
    ..@bundle.NativeCapBundle::memory(),
    iap: iap_drv,
    location: loc_drv,
    bluetooth: ble_drv,
    nfc: nfc_drv,
  }

  // iap
  assert_true(
    b
    .dispatch_service_op(
      "iap", "query_products", "{\"ids\":[\"pro.unlock\"],\"kind\":\"non_consumable\"}",
    )
    .contains("Pro Unlock"),
  )
  let purch = b.dispatch_service_op(
    "iap", "launch_purchase", "{\"productId\":\"pro.unlock\"}",
  )
  assert_true(purch.contains("mem_tok_1"))
  assert_eq(
    b.dispatch_service_op(
      "iap", "acknowledge_purchase", "{\"purchaseToken\":\"mem_tok_1\"}",
    ),
    "{\"ok\":true}",
  )
  assert_true(
    b
    .dispatch_service_op("iap", "restore_purchases", "{}")
    .contains("pro.unlock"),
  )
  assert_true(
    b
    .dispatch_service_op(
      "iap", "can_use_wallet_pay", "{\"networks\":[\"visa\"]}",
    )
    .contains("\"supported\":true"),
  )
  assert_true(
    b
    .dispatch_service_op(
      "iap", "present_wallet_pay", "{\"merchantId\":\"m.test\",\"countryCode\":\"US\",\"currencyCode\":\"USD\",\"lineItems\":[{\"label\":\"Pro\",\"amountMinor\":999}]}",
    )
    .contains("\"status\":\"authorized\""),
  )
  assert_eq(
    b.dispatch_service_op("iap", "bogus", "{}"),
    "{\"ok\":false,\"error\":\"unknown_op\"}",
  )

  // location
  assert_true(
    b.dispatch_service_op("location", "locate", "{}").contains("37.7749"),
  )
  assert_true(
    b
    .dispatch_service_op("location", "start_watch", "{}")
    .contains("\"watchId\":1"),
  )
  assert_eq(
    b.dispatch_service_op("location", "stop_watch", "{\"watchId\":1}"),
    "{\"ok\":true}",
  )
  assert_true(
    b
    .dispatch_service_op(
      "location", "add_geofence", "{\"id\":\"hq\",\"lat\":37.7749,\"lon\":-122.4194,\"radiusM\":100}",
    )
    .contains("\"added\":true"),
  )
  assert_true(
    b
    .dispatch_service_op("location", "remove_geofence", "{\"id\":\"hq\"}")
    .contains("\"removed\":true"),
  )
  assert_true(
    b
    .dispatch_service_op(
      "location", "reverse_geocode", "{\"lat\":37.7749,\"lon\":-122.4194}",
    )
    .contains("San Francisco"),
  )
  assert_eq(
    b.dispatch_service_op("location", "bogus", "{}"),
    "{\"ok\":false,\"error\":\"unknown_op\"}",
  )

  // bluetooth
  assert_true(
    b
    .dispatch_service_op(
      "bluetooth", "start_scan", "{\"serviceUuids\":[\"180d\"]}",
    )
    .contains("dev-1"),
  )
  assert_eq(
    b.dispatch_service_op(
      "bluetooth", "connect", "{\"peripheralId\":\"dev-1\"}",
    ),
    "{\"ok\":true}",
  )
  assert_true(
    b
    .dispatch_service_op(
      "bluetooth", "read_characteristic", "{\"peripheralId\":\"dev-1\",\"serviceUuid\":\"180d\",\"characteristicUuid\":\"2a37\"}",
    )
    .contains("[1,2]"),
  )
  assert_eq(
    b.dispatch_service_op(
      "bluetooth", "write_characteristic", "{\"peripheralId\":\"dev-1\",\"serviceUuid\":\"180d\",\"characteristicUuid\":\"2a37\",\"value\":[9,8]}",
    ),
    "{\"ok\":true}",
  )
  assert_eq(
    b.dispatch_service_op("bluetooth", "stop_scan", "{}"),
    "{\"ok\":true}",
  )
  assert_eq(
    b.dispatch_service_op(
      "bluetooth", "disconnect", "{\"peripheralId\":\"dev-1\"}",
    ),
    "{\"ok\":true}",
  )
  assert_eq(
    b.dispatch_service_op("bluetooth", "bogus", "{}"),
    "{\"ok\":false,\"error\":\"unknown_op\"}",
  )

  // nfc
  assert_true(
    b
    .dispatch_service_op("nfc", "start_session", "{\"alertMessage\":\"Tap\"}")
    .contains("\"started\":true"),
  )
  assert_eq(
    b.dispatch_service_op(
      "nfc", "write_ndef", "{\"uidHex\":\"04AABBCC\",\"records\":[{\"kind\":\"text\",\"lang\":\"en\",\"text\":\"hi\"}]}",
    ),
    "{\"ok\":true}",
  )
  assert_true(
    b
    .dispatch_service_op(
      "nfc", "transceive_apdu", "{\"uidHex\":\"04AABBCC\",\"apdu\":[0,164,4,0]}",
    )
    .contains("[144,0]"),
  )
  assert_eq(b.dispatch_service_op("nfc", "stop_session", "{}"), "{\"ok\":true}")
  assert_eq(
    b.dispatch_service_op("nfc", "bogus", "{}"),
    "{\"ok\":false,\"error\":\"unknown_op\"}",
  )

  // speech
  assert_true(
    b
    .dispatch_service_op("speech", "voices", "{\"locale\":\"ja\"}")
    .contains("mem-ja-jp"),
  )
  assert_eq(
    b.dispatch_service_op("speech", "start_stt", "{\"locale\":\"en-US\"}"),
    "{\"ok\":true}",
  )
  assert_eq(b.dispatch_service_op("speech", "stop_stt", "{}"), "{\"ok\":true}")
  assert_eq(
    b.dispatch_service_op(
      "speech", "speak", "{\"text\":\"Hello\",\"voiceId\":\"mem-en-us\"}",
    ),
    "{\"ok\":true}",
  )
  assert_eq(
    b.dispatch_service_op("speech", "stop_speaking", "{}"),
    "{\"ok\":true}",
  )
  assert_eq(
    b.dispatch_service_op("speech", "bogus", "{}"),
    "{\"ok\":false,\"error\":\"unknown_op\"}",
  )
}
