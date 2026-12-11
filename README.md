# opraying/caps

Portable OS capability contracts for MoonBit (`native` + `js`).

Each package covers one capability. It defines a driver trait, a host that
wraps a driver with the shared state and JSON op dispatch, and a memory driver
for tests and headless runs. Platform drivers (AppKit, UIKit, Android,
GTK/Linux, Win32, browser) live in `opraying/caps-native`.

`CapBundle` holds one driver per capability and exposes the active bundle to
app code. `CapPacket` is the binary result codec shared by engine bindings.

This module does not depend on any UI framework or JS engine. Views (canvas,
GPU surfaces, web views, video) belong to `opraying/ui-host` plugins; a
capability that also needs a view hands out an integer handle that the view
binds to.

## Packages

- `opraying/caps/Analytics`
- `opraying/caps/AppLinks`
- `opraying/caps/Audio`
- `opraying/caps/Auth`
- `opraying/caps/Background`
- `opraying/caps/Biometrics`
- `opraying/caps/Bluetooth`
- `opraying/caps/Camera`
- `opraying/caps/CapBundle`
- `opraying/caps/CapPacket`
- `opraying/caps/Clipboard`
- `opraying/caps/CloudSync`
- `opraying/caps/Companion`
- `opraying/caps/Compliance`
- `opraying/caps/Crypto`
- `opraying/caps/Db`
- `opraying/caps/DesktopIo`
- `opraying/caps/Device`
- `opraying/caps/Diagnostics`
- `opraying/caps/Discovery`
- `opraying/caps/Extensions`
- `opraying/caps/Fs`
- `opraying/caps/GameServices`
- `opraying/caps/Gamepad`
- `opraying/caps/Haptics`
- `opraying/caps/Health`
- `opraying/caps/Hotkeys`
- `opraying/caps/Iap`
- `opraying/caps/ImageEdit`
- `opraying/caps/Intl`
- `opraying/caps/Location`
- `opraying/caps/Maps`
- `opraying/caps/Menu`
- `opraying/caps/NetProxy`
- `opraying/caps/Nfc`
- `opraying/caps/NowPlaying`
- `opraying/caps/Permissions`
- `opraying/caps/Photos`
- `opraying/caps/Pim`
- `opraying/caps/Power`
- `opraying/caps/PrintPdf`
- `opraying/caps/Process`
- `opraying/caps/Push`
- `opraying/caps/Recorder`
- `opraying/caps/Sensors`
- `opraying/caps/Share`
- `opraying/caps/Speech`
- `opraying/caps/Terminal`
- `opraying/caps/Tray`
- `opraying/caps/Updater`
- `opraying/caps/Vision`
- `opraying/caps/WebRtc`
- `opraying/caps/Window`
- `opraying/caps/WindowChrome`
- `opraying/caps/WindowSafeArea`

## Development

```sh
source scripts/setup-env.sh
./scripts/ci.sh
```
