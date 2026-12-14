///|
/// Pluggable capability source powering `CapSession::from_source`, inverting the
/// `CapSession -> NativeCapBundle` dependency so lean/custom apps need not
/// materialize a full OS bundle.
pub(open) trait CapSessionSource {
  fn mount_into(Self, CapSession) -> Unit
  fn poll_tasks(Self) -> Unit
  fn has_pending(Self) -> Bool
}

///|
/// Empty `CapSessionSource` mounting zero built-in capabilities (`CapSession::empty`).
pub struct EmptyCapSource(Unit)

///|
pub fn EmptyCapSource::new() -> EmptyCapSource {
  EmptyCapSource(())
}

///|
pub impl CapSessionSource for EmptyCapSource with fn mount_into(
  _self,
  _session,
) {
  ()
}

///|
pub impl CapSessionSource for EmptyCapSource with fn poll_tasks(_self) {
  ()
}

///|
pub impl CapSessionSource for EmptyCapSource with fn has_pending(_self) {
  false
}

///|
pub impl CapSessionSource for @CapBundle.NativeCapBundle with fn mount_into(
  self,
  session,
) {
  let prefix = session.scope.prefix()
  let get_app_id = fn() {
    session.runtime_app_id.unwrap_or(session.scope.app_id)
  }
  session.mount(tray_slot, @Tray.tray_cap_mount(driver=Some(self.tray), prefix~))
  session.mount(
    hotkeys_slot,
    @Hotkeys.hotkeys_cap_mount(driver=Some(self.hotkeys), prefix~),
  )
  session.mount(
    app_links_slot,
    @AppLinks.app_links_cap_mount(self.app_links),
  )
  session.mount(
    clipboard_slot,
    @Clipboard.clipboard_cap_mount(driver=Some(self.clipboard)),
  )
  session.mount(intl_slot, @Intl.intl_cap_mount())
  session.mount(
    dialog_slot,
    @DesktopIo.dialog_cap_mount(driver=Some(self.dialog)),
  )
  session.mount(
    notifications_slot,
    @DesktopIo.notifications_cap_mount(
      driver=Some(self.notification),
      prefix~,
    ),
  )
  session.mount(dnd_slot, @DesktopIo.dnd_cap_mount(self.dnd_host))
  session.mount(crypto_slot, @Crypto.crypto_cap_mount(driver=Some(self.crypto)))
  session.mount(
    window_slot,
    @Window.window_cap_mount(
      driver=Some(self.window_manager),
      get_hooks=fn() {
        session.primary_window.map(fn(pw) -> @Window.WindowPrimaryHooks {
          {
            title: pw.title,
            chrome: pw.chrome,
            set_title: pw.set_title,
            resize: pw.resize,
            minimize: pw.minimize,
            toggle_maximize: pw.toggle_maximize,
            start_drag: pw.start_drag,
            close: pw.close,
            configure_chrome: pw.configure_chrome,
            dimensions: pw.dimensions,
          }
        })
      },
      fallback_dimensions=fn() {
        match session.fallback_dimensions {
          Some(f) => f()
          None => (0.0, 0.0, 1.0)
        }
      },
    ),
  )
  session.mount(
    db_slot,
    @Db.db_cap_mount(
      driver=Some(self.sqlite),
      data_dir=session.scope.data_dir,
      ensure_dir=session.scope.fs_disk.map(fn(ops) {
        fn(d) { ignore((ops.ensure_dir)(d)) }
      }),
    ),
  )
  session.mount(
    fs_slot,
    @Fs.fs_cap_mount(
      data_dir=session.scope.data_dir,
      fs_root=session.scope.fs_root,
      fs_disk=session.scope.fs_disk,
    ),
  )
  session.mount(
    sys_slot,
    sys_cap_mount(
      sys_info=self.core.sys_info,
      env_var=self.core.env_var,
      monotonic_nanos=session.scope.monotonic_nanos,
      get_app_id~,
    ),
  )
  session.mount(
    locale_slot,
    locale_cap_mount(sys_info=self.core.sys_info, get_app_id~),
  )
  session.mount(
    device_slot,
    device_cap_mount(sys_info=self.core.sys_info, get_app_id~),
  )
  session.mount(
    audio_slot,
    @Audio.audio_cap_mount(
      audio_driver=Some(self.audio),
      audio_codec=Some(self.audio_codec),
      audio_input=Some(self.audio_input),
      permission_driver=Some(self.permissions),
    ),
  )
  let origin_host = OriginCapHost::new(
    kv_driver=self.kv_driver(),
    core=self.core,
    get_app_id~,
    get_cpu_count=fn() {
      match session.runtime_cpu_count {
        Some(f) => f()
        None => (self.core.sys_info)().cpu_count.max(1)
      }
    },
  )
  session.mount(origin_slot, origin_cap_mount(host=origin_host))
  session.mount(defaults_slot, defaults_cap_mount(host=origin_host))
  session.mount(secrets_slot, secrets_cap_mount(driver=self.secret_driver()))
  session.mount(net_slot, net_cap_mount(driver=self.net_io_driver()))
  session.mount(io_slot, io_cap_mount(driver=self.net_io_driver()))
  session.mount(files_slot, files_cap_mount(driver=self.file_panel_driver()))
  session.mount(
    ecosystem_slot,
    ecosystem_cap_mount(
      fallback=Some(fn(srv, op, payload) {
        self.dispatch_service_op(srv, op, payload)
      }),
      fallback_names=@CapBundle.NativeCapBundle::service_names(),
    ),
  )
}

///|
pub impl CapSessionSource for @CapBundle.NativeCapBundle with fn poll_tasks(
  self,
) {
  (self.core.poll_tasks)()
}

///|
pub impl CapSessionSource for @CapBundle.NativeCapBundle with fn has_pending(
  self,
) {
  (self.core.has_pending)()
}
