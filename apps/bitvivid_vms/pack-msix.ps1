# Build a signed MSIX. PAT is read at runtime from assets/github_defines.json.
# Usage:
#   Paste a Contents:Read PAT into assets/github_defines.json
#   powershell -File pack-msix.ps1 -CertificatePassword "<pfx-password>"

param(
  [string]$CertificatePassword = $env:MSIX_CERTIFICATE_PASSWORD
)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$defines = Join-Path $PSScriptRoot 'assets\github_defines.json'
if (-not (Test-Path $defines)) {
  throw 'Missing assets/github_defines.json. Add GITHUB_RELEASES_PAT and re-run.'
}

$json = Get-Content $defines -Raw | ConvertFrom-Json
$pat = [string]$json.GITHUB_RELEASES_PAT
if ([string]::IsNullOrWhiteSpace($pat) -or $pat -match 'REPLACE_ME') {
  throw 'assets/github_defines.json has no PAT. Paste a fine-grained PAT with Contents: Read.'
}
if ([string]::IsNullOrWhiteSpace($CertificatePassword)) {
  throw 'Pass -CertificatePassword or set MSIX_CERTIFICATE_PASSWORD.'
}

dart run msix:create --certificate-password $CertificatePassword --install-certificate false
