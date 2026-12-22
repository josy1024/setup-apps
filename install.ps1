<#  setup-apps installieren, ohne Adminrechte, ohne git:
      irm https://raw.githubusercontent.com/josy1024/setup-apps/main/install.ps1 | iex
    Laedt das Paket-ZIP aus dem neuesten GitHub-Release (Fallback: main als ZIP),
    installiert nach C:\Setup\app\setup-apps, behaelt eine vorhandene
    setup-apps.config.json und startet danach das Menue.  #>
[CmdletBinding()]
param(
    [string]$InstallDir = 'C:\Setup\app\setup-apps',
    [switch]$NoStart
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$repo = 'josy1024/setup-apps'
$headers = @{ 'User-Agent' = 'setup-apps-install'; 'Accept' = 'application/vnd.github+json' }

$url = $null; $tag = $null
try {
    $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers $headers -TimeoutSec 30
    $asset = $rel.assets | Where-Object { $_.name -match '^setup-apps-.*\.zip$' } | Select-Object -First 1
    if ($asset) { $url = $asset.browser_download_url; $tag = $rel.tag_name }
} catch { }
if (-not $url) {
    $url = "https://codeload.github.com/$repo/zip/refs/heads/main"
    $tag = 'main'
}
Write-Host "setup-apps $tag wird installiert nach $InstallDir ..." -ForegroundColor Cyan
$tmp = Join-Path $env:TEMP ("setup-apps-install-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
try {
    $zip = Join-Path $tmp 'setup-apps.zip'
    Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 300 -Headers $headers
    Expand-Archive -Path $zip -DestinationPath $tmp -Force
    $src = $tmp
    if (-not (Test-Path (Join-Path $src 'Setup-Apps.ps1'))) {
        $inner = Get-ChildItem $tmp -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'Setup-Apps.ps1') } | Select-Object -First 1
        if (-not $inner) { throw 'Setup-Apps.ps1 im Paket nicht gefunden.' }
        $src = $inner.FullName
    }
    if (-not (Test-Path $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
    Get-ChildItem $src | Where-Object { $_.Name -ne 'setup-apps.config.json' } | ForEach-Object {
        Copy-Item $_.FullName -Destination $InstallDir -Recurse -Force
    }
} finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "Installiert: $InstallDir" -ForegroundColor Green
if (-not $NoStart) {
    & (Join-Path $InstallDir 'Setup-Apps.cmd')
}
