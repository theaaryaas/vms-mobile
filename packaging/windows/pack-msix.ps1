param(
  [string]$Exe = "$PSScriptRoot\..\..\target\release\bitvivid-vms.exe",
  [string]$Out = "$PSScriptRoot\..\..\dist\BitVividVMS.msix"
)
$ErrorActionPreference = "Stop"
$payload = Join-Path $PSScriptRoot "payload"
New-Item -ItemType Directory -Force -Path $payload | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $payload "Assets") | Out-Null
Copy-Item $Exe (Join-Path $payload "bitvivid-vms.exe") -Force
Copy-Item (Join-Path $PSScriptRoot "AppxManifest.xml") (Join-Path $payload "AppxManifest.xml") -Force
$logo = Join-Path $PSScriptRoot "..\..\ui\assets\bitvivid-logo.png"
if (Test-Path $logo) {
  Copy-Item $logo (Join-Path $payload "Assets\StoreLogo.png") -Force
  Copy-Item $logo (Join-Path $payload "Assets\Square150x150Logo.png") -Force
  Copy-Item $logo (Join-Path $payload "Assets\Square44x44Logo.png") -Force
  Copy-Item $logo (Join-Path $payload "Assets\Wide310x150Logo.png") -Force
}
New-Item -ItemType Directory -Force -Path (Split-Path $Out) | Out-Null
$makeappx = "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.0.26100.0\x64\MakeAppx.exe"
if (-not (Test-Path $makeappx)) {
  $makeappx = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin" -Recurse -Filter MakeAppx.exe -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
}
if (-not $makeappx) { throw "MakeAppx.exe not found. Install the Windows SDK." }
& $makeappx pack /d $payload /p $Out /o
Write-Host "Packed $Out"
