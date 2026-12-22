<#
.SYNOPSIS
  Syncs the embedded RelaxedIT.ConsoleMenu region in Setup-Apps.ps1.
.DESCRIPTION
  Source of truth is the module in josy1024/RelaxedIT
  (src/RelaxedIT.ConsoleMenu/RelaxedIT.ConsoleMenu.psm1). setup-apps stays
  one dependency-free file, so the module body (header comment and
  Export-ModuleMember stripped) is embedded between BEGIN/END markers in
  Setup-Apps.ps1. Edit the module, then run this script; never edit the
  embedded region by hand.
  -Check: exit 1 if the embedded region differs from the source, change
  nothing. -Path: use a local psm1 copy instead of downloading.
#>
param(
    [switch]$Check,
    [string]$Path,
    [string]$Target = (Join-Path (Split-Path $PSScriptRoot -Parent) 'Setup-Apps.ps1')
)

$ErrorActionPreference = 'Stop'
$url = 'https://raw.githubusercontent.com/josy1024/RelaxedIT/main/src/RelaxedIT.ConsoleMenu/RelaxedIT.ConsoleMenu.psm1'

if ($Path) {
    $module = Get-Content -Raw -LiteralPath $Path
} else {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $module = (Invoke-WebRequest -Uri $url -UseBasicParsing).Content
}
$module = $module.TrimStart([char]0xFEFF) -replace "`r`n", "`n"
$body = $module -replace '(?s)^<#.*?#>\s*', ''
$body = ($body -replace '(?s)\nExport-ModuleMember.*$', "`n").Trim("`n")
$sha = [BitConverter]::ToString(
    [Security.Cryptography.SHA256]::Create().ComputeHash(
        [Text.Encoding]::UTF8.GetBytes($body))).Replace('-', '').ToLower()

$begin = '# === BEGIN embedded RelaxedIT.ConsoleMenu (source: josy1024/RelaxedIT src/RelaxedIT.ConsoleMenu) - do not edit here, run tools/Sync-ConsoleMenu.ps1 ==='
$end = '# === END embedded RelaxedIT.ConsoleMenu ==='
$region = "$begin`n# embedded-sha256: $sha`n$body`n$end"

$text = (Get-Content -Raw -LiteralPath $Target).TrimStart([char]0xFEFF) -replace "`r`n", "`n"
$pattern = '(?s)' + [regex]::Escape($begin) + '.*?' + [regex]::Escape($end)
if ($text -notmatch $pattern) { throw "Embed markers not found in $Target" }
$current = $Matches[0]

if ($Check) {
    if ($current -eq $region) { Write-Host 'Embedded ConsoleMenu is in sync.'; exit 0 }
    Write-Host 'Embedded ConsoleMenu differs from source. Run tools/Sync-ConsoleMenu.ps1'
    exit 1
}
if ($current -eq $region) { Write-Host 'Already in sync, nothing changed.'; exit 0 }
$new = [regex]::Replace($text, $pattern, { param($m) $region })
[IO.File]::WriteAllText($Target, $new, (New-Object Text.UTF8Encoding($true)))
Write-Host "Synced embedded ConsoleMenu (sha256 $sha)."
