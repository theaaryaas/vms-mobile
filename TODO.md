# BitVivid Flutter VMS — TODO

Track **done work**, **remaining work**, and **what we change**. Update this file whenever behavior, UI, APIs, or run steps change. Keep `startup.local.md` in sync if the Flutter command or path changes.

**Client:** Flutter Monitor Live Wall (`apps/bitvivid_vms`) targeting vms-admin **8.90.0**.  
**Also in this repo:** older Slint + Rust desktop (`cargo run -p vms-app`). Active UI work is the Flutter app.

---

## Progress snapshot (2026-12-11)

Roughly **a full monitor client is in place** (login, live wall, playback, PTZ, sites, GIS, alerts). Gaps vs the web / Rust product: reports, FRS/analytics/license admin, OS keyring (tokens live in SharedPreferences), TLS verification (currently skipped), and some pages that are still read-only or approximate.

| Area | Status |
| --- | --- |
| Project + Windows desktop run | Done |
| Splash, login, site profiles | Done |
| Live wall (layout, tiles, drag/drop, shortcuts) | Done |
| Live video (media_kit, RTSP / HLS go2rtc) | Done |
| PTZ | Done |
| Recording VOD / instant playback / bookmarks | Done |
| Alerts poll + OS toast | Done (summary + new-only + Settings toggle) |
| GIS map, devices list, settings, lite window | Done |
| Reports page | Not wired (`pageReports` exists, no UI) |
| FRS / analytics / license admin | Out of scope (same as native README) |
| Secure token storage / TLS verify | Not done |
| Chrome / macOS / Linux / mobile Flutter | Not the current target |

---

## Done

### Shell and chrome

- Custom title bar (`window_manager`, hidden native buttons), maximize / fullscreen, BitVivid branding. Drag the bar (not search or caption buttons) to move the window. Dark DWM frame (`#0C1516`) so the Windows border is not white.
- Splash boot steps, then login or restored session.
- Nav rail: Monitor, Playback, Alerts, GIS, Devices, Sites, Client stats, Settings.
- Dark / light mode and accent themes (Royal, Ocean, Forest, Ember, Graphite). Light uses deeper hues and white on filled buttons; dark keeps pastels. Selected nav uses a soft `primaryContainer` tint.

### Auth and sites

- Probe `GET /api/config/` for Keycloak, then ROPC (`vmsfe`, `scope=openid`).
- Refresh tokens; restore last site on boot.
- **Site name** on login / Add site (defaults to API host if blank). Title bar shows display names, not URLs. Site cards have **Edit** (name-only save, or re-login if URL/user/password change).
- Multi-site profiles in `SiteStore` (SharedPreferences), including saved password/tokens.
- Background health probe (~15s) of connected sessions. Saved sites with no session stay **Offline** until Add to wall / sign-in succeeds. Connected = authenticated and included on the wall. Failed add still saves the profile and shows an in-app toast with the reason.
- Multiple live `VmsClient` sessions at once. Title-bar checks add/remove a site on the shared wall (does not wipe other sessions). Sign-out still clears all.
- Sign-out and remove site.

### Monitor live wall

- Grids up to 10×10, wall pages, fill / clear, aspect cycle (`A`).
- Camera tree: one folder per site, then Location → Group → cameras. Filter, drag cameras from any connected site onto the same grid. Tiles/PTZ/VOD use that site’s client. Camera identity is `siteId|cameraId`.
- Main / sub stream (`M` / `U`), tile fullscreen (`F`), snapshot (`S`).
- Timeline dock, lite window (`L`, `--lite` second process).
- Keyboard: arrows, instant playback (`I`), bookmark (`B`), server recording (`R`).

### Video and PTZ

- `media_kit` players; RTSP first, then go2rtc **fMP4** (`stream.mp4`) when the camera is not reachable. MPEG-TS HLS is not used if `stream.mp4` exists (Chrome remuxes TS; mpv does not). HEVC NAL log noise does not mark the tile failed.
- Recording HLS VOD (`/api/group/.../vod/.../index-v1.m3u8`), day probe, wall recording.
- PTZ POST `/api/camera/{id}/ptz/c/` with speed.

### Other pages

- **Alerts:** poll `/api/notifications/` + unread count (~25s). Desktop toasts: Settings toggle (default on); first backlog is **one summary**; then only **new** alerts (1–3 toasts, or another summary if more). Seen keys persist so restart does not replay 50 toasts. Seed sample alerts still present until API data arrives.
- **GIS:** flutter_map, OSM / satellite, online-offline filter. Cameras without GPS get a **hashed Delhi-area fallback** position.
- **Devices:** read-only camera table (no credentials).
- **Playback:** three-panel workspace (camera explorer, 16:9 HLS player + 24h ruler from `recordings/summary` + motion heatmap, segments/bookmarks). Recording Day calendar marks days with footage. Player loads an 840s HLS window around the playhead. Clip export writes an `.m3u8` playlist because the VMS API has no MP4 download.
- **Client stats:** RSS, live player count (not full CPU/GPU).
- **Updates:** Settings → Updates tracks GitHub Releases (`bitvividsolutions/vms-native-client-desktop` by default). Stable / Beta chips, auto-check every 6 hours (notify + changelog toast, user clicks Update). PAT is compile-time only (`github_defines.json` via `--dart-define-from-file`). MSIX install in release builds, 15-day rollback. Splash shows `PackageInfo` version.
- **Settings:** tabbed Appearance / Client / Updates. Theme, desktop notifications, notify sound, instant-playback seconds, RTSP-to-HLS fallback. GitHub Releases updater (Stable/Beta, 15-day rollback).

### API coverage in `VmsClient`

`/api/config/`, cameras, groups, cameraview, bookmarks, notifications, unread-count, PTZ, go2rtc HLS/JPEG, VOD HLS, `recordings/summary`, `review/activity/motion`, `review`, `mqttLogs` (`vlm_detection`). TLS verification is **off** (`badCertificateCallback`).

---

## Remaining

- [ ] **Reports** — `AppState.pageReports` is unused; no Reports screen.
- [ ] **Alerts** — drop hardcoded sample notifications once live poll is trusted; mark-as-read / acknowledge if the API supports it. (OS toast storm is fixed.)
- [ ] **GIS** — real camera lat/lng only; no fake coordinates; map click → open on wall.
- [ ] **Saved views** — `/api/cameraview/` is listed; apply a view onto the wall (layout + cameras).
- [ ] **Credentials** — OS keyring instead of SharedPreferences; stop persisting passwords in plaintext.
- [ ] **TLS** — make certificate verification configurable (dev skip vs production verify).
- [ ] **Playback** — multi-cam sync is partial; SD-card plugin-proxy timeline is unused unless that plugin is installed.
- [ ] **PTZ** — presets list is empty; wire preset get/set if the API has it.
- [x] **Packaging** — Flutter Windows MSIX via `dart run msix:create` (`com.bitvivid.vms`, signed with Bitvivid code-signing PFX). GitHub Releases upload **only** `BitVividVMS.msix`. In-app updater installs that MSIX.
- [ ] **Other platforms** — Chrome is a fallback (`flutter run -d chrome`); macOS/Linux/mobile Flutter not the current focus.
- [ ] **Parity (explicitly not in native client)** — FRS, analytics, license admin. Revisit only if product asks.

---

## Change log

Add a row whenever we change the app. Newest first.

| Date | Change | Notes |
| --- | --- | --- |
| 2026-12-12 | Playback overlay, HLS export, timeline filters | Overlay transport + zoom/pan on video. Seek hover clock. Camera search is token/space-stripped with online first. Export downloads HLS segments and merges to MP4 (Downloads page + Settings folder/parallelism). Playback timeline layer filters; segments sidebar removed. |
| 2026-12-12 | Wall per-cam timelines + 16x speed | Monitor dock shows one ruler per VOD camera (max 5). Sync uses a shared seek bar across those rows. Speed menu is 1x–16x on Monitor and Playback. |
| 2026-12-12 | Recording Day calendar | Playback and Monitor drop date chips for a month calendar. Days with `recordings/summary` footage get a red dot. Same 60-day range as before. |
| 2026-12-12 | Timeline from recordings/summary + 840s HLS | Playback and Monitor paint the 24h ruler from `recordings/summary` + `review/activity/motion` (same JSON as the web HAR). The player requests an 840s VOD window around the playhead instead of a 24h `index-v1.m3u8`. Day chips come from summary days. Export is still an HLS playlist. |
| 2026-12-12 | Playback three-panel workspace | Playback is explorer / player+timeline / segments. Same HLS `LivePlayer` and bookmark APIs. Timeline uses real EXTINF blocks; export saves an HLS playlist (this VMS API has no MP4 clip). |
| 2026-12-12 | Date/time fetches a 1h HLS slice | Changing a day chip, the date picker, or releasing the timeline slider requests `/vod/.../start/end/` for one hour at that clock time (not a 24h playlist, not an in-file seek). Last 14 days are always listed. |
| 2026-12-12 | Wall recording plays immediately | Tiles open HLS VOD without waiting on a 24h playlist probe. Probe 503 no longer blocks the player; 401/404 still show the status card. VOD uses a 30s network timeout and retries a 1h window if the full day fails. Timeline dock no longer uses a fixed 140px height (that caused the 1px yellow overflow). |
| 2026-12-12 | Advanced layout & aspect dialog | Layout chip opens presets (split, one-large, multi-large, centre, grids) plus custom rows/cols. Apply sets wall cells and aspect on all tiles and new drops. Same `_Pane` players. |
| 2026-12-11 | Context menu submenus prefer right | Cascade child panels open to the right of the parent row; flip left (or the roomier side) if they would clip. Same menu and actions. |
| 2026-12-11 | Context menu submenus open left | Tile cascade submenus sit beside the parent (prefer left, flip right if clipped) instead of overlapping. Same actions and checkmarks. |
| 2026-12-11 | Hierarchical tile context menu | Right-click on a live pane opens a compact cascade (Grid & Streams, Playback, Capture, Aspect, Feed). Hover/click opens submenus; same actions as before. |
| 2026-12-11 | LIVE-style res/protocol pills | Grid cards show [LIVE] [1080p] [HLS] as colored pills (indigo / teal). Same chips on lite, playback, and fullscreen. Stream logic unchanged. |
| 2026-12-11 | Live wall stream labels + Auto Main/Sub | PTZ pill top-right; 1080p/720p/480p + RTSP/HLS bottom-left. Grid ≤4 uses main, denser uses sub; per-tile lock; header Auto/Main/Sub cycles all live tiles; right-click Follow grid / Main / Sub. |
| 2026-12-11 | UI separators | Site dropdown rows divided; line above Settings in the nav rail; vertical rule to the right of the title-bar username. |
| 2026-12-11 | Site dropdown chrome | Overlay only: pill search, status pills, custom checkbox, muted Manage sites footer. Title-bar trigger unchanged. |
| 2026-12-11 | Title-bar site picker | Fixed 300px overlay (not trigger-width). Search, max 4 rows then scroll, aligned Offline/Connected. Toggle stays open; Manage sites still opens Sites. |
| 2026-12-11 | RTSP fallback max 15s | Settings → Client slider is 0.5–15s (0.5s steps). Default still 1.5s; set 10s or 15s for slow RTSP. |
| 2026-12-11 | Enter client when a site cannot connect | Failed add/restore still opens the client and Alerts (site Offline / unreachable). Other saved sites with credentials connect in the background. Sign-out still returns to login. |
| 2026-12-11 | Liquid nav highlight | Sidebar and Settings chip groups share a sliding droplet highlight (250–450 ms, stretch mid-travel, no bounce). Icons, badges, and routing stay put; reduced-motion snaps. |
| 2026-12-11 | Delete site; connectivity on Alerts | Sites cards have confirm-to-delete. Alerts lists site connectivity (offline / bad password / unreachable) above camera detections, with a distinct icon. Unread and Mark all read include both. |
| 2026-12-11 | Add N sites; Offline + toast on auth fail | Sites always save (no 2-site cap). Failed sign-in stays Offline and off the wall; in-app toast explains bad password vs unreachable API. Stay on Sites after Add. Health probe does not mark never-signed-in sites Online. |
| 2026-12-11 | PAT is compile-time only | No GitHub token field in Settings. `github_defines.json` (gitignored) is passed with `--dart-define-from-file` from launch.json and `pack-msix.ps1`. |
| 2026-12-11 | GitHub PAT in MSIX / local file | Private-repo 404 was an empty token. `pack-msix.ps1` bakes PAT via dart-define; debug can use `%LOCALAPPDATA%\BitVivid\VMS\github_pat.txt`. |
| 2026-12-11 | Version 1.0.0.2 | Bumped MSIX/app to 1.0.0.2 (`1.0.0+2`) so a new GitHub tag can ship after v1.0.0.1 / v1.0.0.1-beta.1. |
| 2026-12-11 | GitHub Release is MSIX only | Publish `BitVividVMS.msix` with `gh release create` (no zip). Updater downloads that asset and runs `Add-AppxPackage`. |
| 2026-12-11 | Flutter Windows MSIX | `msix` package + `msix_config` in pubspec. Signed `BitVividVMS.msix` 1.0.0.1 (`com.bitvivid.vms`). App version 1.0.0+1. |
| 2026-12-11 | Updates PAT is build-time only | Removed GitHub repo/PAT fields from Settings. Private-repo access uses `--dart-define=GITHUB_RELEASES_PAT` at `flutter build`. |
| 2026-12-11 | Reconnecting overlay, HLS/RTSP badges | Tiles keep a spinner until a real frame (no white wait). Copy: Reconnecting / Falling back to HLS. Badge is RTSP or HLS, not VMS. Nav and Settings tabs fade-slide 280 ms; Settings chips animate. |
| 2026-12-11 | Route fade-slide | Nav-rail pages and Settings tabs fade and slide (~220 ms) instead of an instant cut. |
| 2026-12-11 | Stay on go2rtc fMP4 for live | Unreachable cameras stay on `stream.mp4` (retry, 8s). Do not drop to MPEG-TS HLS. Ignore HEVC NAL mpv errors while playing. |
| 2026-12-11 | GitHub Releases updater + Settings tabs | Settings is Appearance / Client / Updates. Client tracks GitHub Releases (Stable = latest non-prerelease, Beta = latest including prerelease), optional PAT for the private repo, 6-hour notify-only checks with changelog toast, user-confirmed Windows zip install, 15-day local rollback. |
| 2026-12-11 | go2rtc fMP4 fallback (HEVC HLS) | MPEG-TS HLS (`segment.ts`) logged `Invalid NAL unit 4` and never painted HEVC. Live fallback is now go2rtc `stream.mp4` (same as Rust client), HLS last. Player props no longer block RTSP open. |
| 2026-12-11 | HLS cache, RTSP timeout setting, edit site | Live tiles use 8 MB RAM buffer, no mpv disk cache. RTSP→HLS delay is a Settings slider (0.5–5s). Sites page can edit name/URL/user/password. |
| 2026-12-11 | Light accents + 1.5s HLS fallback | Light mode uses deeper Royal/Ocean/Forest/Ember/Graphite (white on filled buttons). Dark pastels unchanged. Live RTSP waits 1.5s for a real frame, then VMS go2rtc HLS. |
| 2026-12-11 | Multi-site names, health, shared wall | Site name on login/Add site. Title bar lists names and checks sites onto one wall. Online/Offline from probe (not “current session”). Multiple VmsClients; tree folders per site; tiles/PTZ use that site’s client. |
| 2026-12-11 | Live grouped alerts | Root cause of one-by-one toasts: each detection has a unique API `id`, so every poll looked “new”. Now group by camera + event type. Badge uses `/unread-count/` (was inflated because `is_read` was ignored). Poll every 5s; failed fetch keeps last list. |
| 2026-12-11 | White frame + alert toast repeats | Suppress DWM border (`DWMWA_COLOR_NONE` + client-area NCCALCSIZE). Alert fingerprints ignore changing timestamps; after the first summary, 4+ “new” items do not toast (sliding 50-window). Fetch up to 200 alerts. |
| 2026-12-11 | Alerts B+C+D, title-bar drag, dark window frame | One summary toast for unread backlog, then new-only (cap 3); Settings → Desktop notifications. Drag custom title bar except search and caption buttons. Force dark DWM border + backdrop so startup is not a white ring. |
| 2026-12-11 | Added `startup.local.md` and this `TODO.md` | Documented Flutter run (`flutter run -d windows`) after a successful debug launch on this machine. No product code change. |
| 2026-12-11 | Flutter desktop client in repo (`6c00b53`) | Login, live wall, playback, PTZ, sites, GIS, alerts, lite window, media_kit. |

---

## How to update these files

1. **Run command / PATH / device changed** → edit `startup.local.md` (commands + session log).
2. **Feature shipped or scope changed** → move items between **Done** and **Remaining**, add a **Change log** row.
3. Do not treat this as a git commit message dump — write what the operator or next developer needs to know.
