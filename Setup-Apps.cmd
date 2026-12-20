@echo off
rem setup-apps: startet Setup-Apps.ps1 als normaler Benutzer (pwsh, sonst Windows PowerShell)
where pwsh >nul 2>nul
if %errorlevel%==0 (
  pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup-Apps.ps1" %*
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup-Apps.ps1" %*
)
if "%~1"=="" pause
