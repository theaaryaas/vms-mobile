# Local startup — Flutter (BitVivid VMS)

Living runbook for this machine. Update this file whenever the Flutter command, app path, or device target changes.

**App package:** `apps/bitvivid_vms` (`bitvivid_vms`)  
**Flutter (verified 2026-12-11):** 3.47.3 stable · Dart 3.13.3  
**Primary device:** Windows desktop (`windows`)

## One-time / whenever dependencies change

From PowerShell:

```powershell
cd C:\WORK\FLUTTER\vms-native-client-desktop\apps\bitvivid_vms
flutter pub get
```

If `flutter` is not on `PATH`:

```powershell
$env:Path = "$env:USERPROFILE\flutter\bin;$env:Path"
```

## GitHub Releases PAT (required for Updates)

Private repo. **No token in Settings.** Paste a fine-grained PAT (Contents: Read) into the asset that ships in the app:

`apps/bitvivid_vms/assets/github_defines.json`

```json
{
  "GITHUB_RELEASES_PAT": "github_pat_..."
}
```

Do not commit a real PAT (keep the committed file empty, fill it before you run or pack). After editing the json, stop and run again — hot restart does not rebundle assets.

## Run (debug)

Windows desktop (default for this project). Use F5 config **bitvivid_vms (windows)** or:

```powershell
cd C:\WORK\FLUTTER\vms-native-client-desktop\apps\bitvivid_vms
flutter run -d windows
```

Other devices on this machine:

```powershell
flutter devices
flutter run -d chrome
flutter run -d edge
```

While `flutter run` is attached:

| Key | Action |
| --- | --- |
| `r` | Hot reload |
| `R` | Hot restart |
| `q` | Quit app and session |
| `d` | Detach (leave the window running) |

Closing the window ends the session with `Lost connection to device` (exit code 0). That is expected.

## Release / installable build

Fill `assets/github_defines.json` first, then:

```powershell
cd C:\WORK\FLUTTER\vms-native-client-desktop\apps\bitvivid_vms
flutter build windows --release
```

Optional repo override: `--dart-define=GITHUB_RELEASES_REPO=owner/name` (default `bitvividsolutions/vms-native-client-desktop`).

Output exe:

`apps/bitvivid_vms/build/windows/x64/runner/Release/bitvivid_vms.exe`

## MSIX installer

From `apps/bitvivid_vms`. Identity, publisher, and cert path live in `pubspec.yaml` (`msix_config`). Pass the PFX password on the command line — do not commit it.

```powershell
cd C:\WORK\FLUTTER\vms-native-client-desktop\apps\bitvivid_vms
powershell -File pack-msix.ps1 -CertificatePassword "<pfx-password>"
```

`pack-msix.ps1` requires a PAT in `assets/github_defines.json` (it is copied into the MSIX as a Flutter asset). `dart run msix:create` also ships that same file.

Output (this is the **only** GitHub Release asset):

`apps/bitvivid_vms/build/windows/x64/runner/Release/BitVividVMS.msix`

This PFX is issued by **Bitvivid Solutions Root CA**. Other PCs must trust `bitvivid-root-ca.crt` (or sideload with a trusted publisher) or Windows will block the install. Logo used is `assets/brand/bitvivid_logo.png` (`icon_mark.png` is not in the repo).

## GitHub Release (MSIX only)

Do not upload a zip. The in-app updater looks for **`BitVividVMS.msix`**.

GitHub CLI is at `C:\Program Files\GitHub CLI\gh.exe`. Existing PowerShell windows do not see it until you open a **new** window. In this session, use the full path:

```powershell
& "C:\Program Files\GitHub CLI\gh.exe" auth login
```

Then publish **only** the MSIX (use the file path, not an empty `$msix` variable):

```powershell
cd C:\WORK\FLUTTER\vms-native-client-desktop\apps\bitvivid_vms

# Stable (next unused tag)
gh release create v1.0.0.23 "build\windows\x64\runner\Release\BitVividVMS.msix" --title "v1.0.0.23" --notes "BitVivid VMS 1.0.0.23" --repo bitvividsolutions/vms-native-client-desktop

# Beta
gh release create v1.0.0.23-beta.1 "build\windows\x64\runner\Release\BitVividVMS.msix" --title "v1.0.0.23-beta.1" --notes "BitVivid VMS 1.0.0.23 beta" --prerelease --repo bitvividsolutions/vms-native-client-desktop
```

- Stable: tag `vX.Y.Z`, no `--prerelease`
- Beta: tag `vX.Y.Z-beta.N` with `--prerelease`
- Put the GitHub PAT in `assets/github_defines.json` before `pack-msix.ps1`.

The in-app updater (Settings → Updates) installs the MSIX with `Add-AppxPackage`. Install applies only in a release build, not `flutter run`.

## Sanity checks

```powershell
flutter doctor
flutter devices
```

First Windows debug build can take a couple of minutes (CMake + plugins, including `media_kit`). Later runs are much faster.

## Session log

Update this table when run steps, PATH, or devices change.

| Date | What changed |
| --- | --- |
| 2026-12-11 | First Flutter run on this workspace: `flutter pub get` then `flutter run -d windows`. App launched (`bitvivid_vms.exe`). Session ended when the window was closed. |
