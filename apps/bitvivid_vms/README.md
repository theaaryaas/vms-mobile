# BitVivid VMS (Flutter)

Monitor Live Wall UI in Flutter. Sign-in uses Keycloak ROPC (`vmsfe`, `scope=openid`) and loads `/api/group/` + `/api/camera/`. TLS verification is skipped.

```powershell
$env:Path = "$env:USERPROFILE\flutter\bin;$env:Path"
cd D:\work\vms_native_client\apps\bitvivid_vms
flutter pub get
flutter run -d windows
# or: flutter run -d chrome
```
