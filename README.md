# BitVivid Native VMS Client

Cross-platform **Slint + Rust** client for **vms-admin 8.90.0**. One codebase for Windows (MSIX), macOS, Linux, Android, and iOS.

It signs into one or more Keycloak-backed sites (ROPC + refresh, Direct access grants), stores refresh tokens in the OS keyring, shows a unified Site → Location → Group → Camera tree, plays live video, PTZ, recording VOD, saved views, and alerts.

## Desktop (Windows / macOS / Linux)

```
cargo run -p vms-app --release
```

On Windows, if `link.exe` is Git coreutils instead of MSVC, use the GNU toolchain with MinGW **ahead of** Git on `PATH`:

```
cargo +stable-x86_64-pc-windows-gnu build -p vms-app
```

First launch opens the setup wizard. Enter the VMS API URL, probe `GET /api/config/` to fill Keycloak, then sign in.

Live tiles prefer camera `rtspurlmain` / `rtspurlsub1` (ffmpeg stills / libmpv when bundled). Restream uses go2rtc `{api}/go2rtc/{group}/api/stream.mp4`. Optional still-frame grab needs `ffmpeg` on PATH. Concurrent main streams are intended to cap at 9.

## Windows MSIX

```
cargo build -p vms-app --release
powershell -File packaging/windows/pack-msix.ps1
```

Sideload `dist/BitVividVMS.msix` (sign with your publisher cert). Bundle `mpv-2.dll` next to the exe when using libmpv.

## macOS / Linux

- macOS: copy `packaging/macos/Info.plist` into `BitVivid VMS.app/Contents/`.
- Linux: `packaging/linux/pack.sh` then wrap as AppImage or `.deb`.

## Mobile (limited)

- Android: `packaging/android/README.md` (`cargo-apk2`, min API 26)
- iOS: `packaging/ios/project.yml` + `Info.plist` (build on macOS with Xcode + Xcodegen)

Mobile: grids 1x1 / 1|1 / 2x2 only, HLS/fMP4 restream (not source RTSP), simple PTZ, one-camera playback, alerts, one focused site in the live tab.

## UI

Royal Purple chrome matching the BitVivid web console (`ui/theme.slint`). Desktop includes the full Layout & Aspect Ratio dialog (up to 10×10). Native client does not include FRS, analytics, or license admin.
