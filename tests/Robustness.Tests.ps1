# Betriebsfälle, die im unbeaufsichtigten Lauf schon schiefgegangen sind.
Describe 'Unbeaufsichtigter Lauf' {
    BeforeAll {
        $script:ScriptFile = (Resolve-Path (Join-Path $PSScriptRoot '..\Setup-Apps.ps1')).Path
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
        $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
            ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }

        function Show-SafeColorText { param([string]$Text, [string]$Color, $Segments, [switch]$NoNewline) $script:Out += $Text }

        # Skript wie im Task starten: eigener Prozess, eigene Liste, ohne Netz
        function Invoke-SetupApps([string]$root, [string]$arguments) {
            $exe = (Get-Process -Id $PID).Path
            $log = Join-Path $root 'out.log'
            $p = Start-Process $exe -PassThru -Wait -RedirectStandardOutput $log -ArgumentList (
                "-NoProfile -ExecutionPolicy Bypass -File `"$root\setup-apps\Setup-Apps.ps1`" $arguments -LocalOnly -NoShortcut -AllowElevated -AppDir `"$root`"")
            return $p.ExitCode
        }
        function New-SetupAppsRoot([string[]]$rows) {
            $root = Join-Path ([IO.Path]::GetTempPath()) ('sa-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path (Join-Path $root 'setup-apps'), (Join-Path $root 'cfg'), (Join-Path $root 'Demo-1.0') -Force | Out-Null
            Copy-Item $script:ScriptFile (Join-Path $root 'setup-apps')
            Set-Content (Join-Path $root 'Demo-1.0\Demo.exe') 'x'
            Set-Content (Join-Path $root 'setup-apps\apps.csv') (@('Name,Type,Source,AssetPattern,Channel,TagFilter,Exe,Description') + $rows)
            return $root
        }
        $script:OldConfigDir = $env:SETUP_APPS_CONFIG_DIR
    }

    BeforeEach {
        $script:Out = @()
        $script:SelfFailed = $false
        $script:StateSchemaTooNew = $false
        $script:SchemaVersion = 1
        $script:Version = '1.0.0'
        $DryRun = $false
        $Interactive = $false
        $CacheDir = Join-Path ([IO.Path]::GetTempPath()) ('sa-' + [guid]::NewGuid().ToString('N'))
        $DownloadDir = Join-Path $CacheDir 'downloads'
        $ConfigDir = Join-Path $CacheDir 'cfg'
        $StateFile = Join-Path $ConfigDir 'apps.state.json'
        $ScriptDir = Join-Path $CacheDir 'setup-apps'
        New-Item -ItemType Directory -Path $ConfigDir, $ScriptDir -Force | Out-Null
        $selfRow = [pscustomobject]@{
            Name = 'setup-apps'; Status = 'Update'; Neueste = '9.9.9'
            App = [pscustomobject]@{ Name = 'setup-apps'; Source = 'josy1024/setup-apps' }
            Latest = [pscustomobject]@{ Version = '9.9.9' }
        }
    }

    AfterEach { Remove-Item $CacheDir -Recurse -Force -ErrorAction SilentlyContinue }

    AfterAll { $env:SETUP_APPS_CONFIG_DIR = $script:OldConfigDir }

    Describe 'Selbst-Update anwenden' {
        It 'startet den Updater, und der tauscht die Dateien' {
            $src = Join-Path $CacheDir 'neu'
            New-Item -ItemType Directory -Path $src -Force | Out-Null
            Set-Content (Join-Path $src 'Setup-Apps.ps1') 'neu'
            Set-Content (Join-Path $ScriptDir 'Setup-Apps.ps1') 'alt'
            $script:Call = $null
            function Start-Process { param($FilePath, $ArgumentList, $WindowStyle) $script:Call = $ArgumentList }

            Start-SelfApply $src $false

            $script:Call | Should -Match 'self-update\.log'
            # Skripte in %TEMP% sind per Gruppenrichtlinie oft gesperrt
            $script:Call | Should -Match ([regex]::Escape("-File `"$CacheDir\setup-apps-apply-"))
            # ohne auf diesen Testprozess zu warten
            $cmd = $script:Call -replace '-WaitPid \d+', '-WaitPid 999999'
            Microsoft.PowerShell.Management\Start-Process (Get-Process -Id $PID).Path -ArgumentList $cmd -Wait
            (Get-Content (Join-Path $ScriptDir 'Setup-Apps.ps1') -Raw).Trim() | Should -Be 'neu'
            Join-Path $CacheDir 'self-update.log' | Should -Exist
            Get-ChildItem $CacheDir -Filter 'setup-apps-apply-*.ps1' | Should -BeNullOrEmpty
            Join-Path $CacheDir 'self-update.pending' | Should -Not -Exist
        }
    }

    Describe 'Selbst-Update scheitert' {
        BeforeEach {
            $src = Join-Path $CacheDir 'staging\setup-apps-9.9.9'
            New-Item -ItemType Directory -Path $src -Force | Out-Null
            foreach ($name in 'Setup-Apps.ps1', 'apps.csv') {
                Set-Content (Join-Path $src $name) 'neu'
                Set-Content (Join-Path $ScriptDir $name) 'alt'
            }
            $pending = Join-Path $CacheDir 'self-update.pending'
            $logFile = Join-Path $CacheDir 'self-update.log'
            $script:Call = $null
            function Start-Process { param($FilePath, $ArgumentList, $WindowStyle) $script:Call = $ArgumentList }
            function Start-Updater {
                Start-SelfApply $src $false
                $p = Microsoft.PowerShell.Management\Start-Process (Get-Process -Id $PID).Path -PassThru -ArgumentList ($script:Call -replace '-WaitPid \d+', '-WaitPid 999999')
                return $p
            }
            # Aufruf eines Updaters, dessen Pending-Datei ein anderer schon weggeräumt hat
            function Get-SecondCall {
                Start-SelfApply $src $false
                Remove-Item $pending -Force
                return $script:Call
            }
            function Get-InstalledText { foreach ($name in 'Setup-Apps.ps1', 'apps.csv') { (Get-Content (Join-Path $ScriptDir $name) -Raw).Trim() } }
        }
        It 'gesperrte Datei: alter Stand komplett, Paket bleibt, nächster Start meldet es' {
            $lock = [IO.File]::Open((Join-Path $ScriptDir 'apps.csv'), 'Open', 'Read', 'Read')
            try { (Start-Updater).WaitForExit() } finally { $lock.Close() }
            Get-InstalledText | Should -Be @('alt', 'alt')
            Join-Path $src 'Setup-Apps.ps1' | Should -Exist
            "$src.alt" | Should -Not -Exist
            Get-Content $logFile -Raw | Should -Match 'FEHLER'
            Get-Content $logFile -Raw | Should -Not -Match 'Paket angewendet'
            Show-PendingSelfUpdate
            $script:Out -join ' ' | Should -Match '9\.9\.9 nicht angewendet\. .*apps\.csv'
        }
        It 'kurz gesperrte Datei: wartet und wendet an' {
            $lock = [IO.File]::Open((Join-Path $ScriptDir 'apps.csv'), 'Open', 'Read', 'Read')
            try {
                $p = Start-Updater
                foreach ($i in 1..100) { if ((Get-Content (Join-Path $ScriptDir 'Setup-Apps.ps1') -Raw) -match 'neu') { break }; Start-Sleep -Milliseconds 100 }
                Start-Sleep -Milliseconds 700
            } finally { $lock.Close() }
            $p.WaitForExit()
            Get-InstalledText | Should -Be @('neu', 'neu')
            $pending | Should -Not -Exist
        }
        It 'kein Schreibrecht: nichts angefasst, Paket bleibt' {
            $rule = New-Object Security.AccessControl.FileSystemAccessRule([Security.Principal.WindowsIdentity]::GetCurrent().User, 'Write', 'ContainerInherit,ObjectInherit', 'None', 'Deny')
            $acl = Get-Acl $ScriptDir; $acl.AddAccessRule($rule); Set-Acl $ScriptDir $acl
            try { (Start-Updater).WaitForExit() }
            finally { $acl = Get-Acl $ScriptDir; [void]$acl.RemoveAccessRule($rule); Set-Acl $ScriptDir $acl }
            Get-InstalledText | Should -Be @('alt', 'alt')
            Join-Path $src 'Setup-Apps.ps1' | Should -Exist
            Get-Content $logFile -Raw | Should -Match 'FEHLER'
            @(Get-Content $pending).Count | Should -BeGreaterThan 1
        }
        It 'zweimal angewendet: der zweite Updater findet die Version vor und meldet keinen Fehler' {
            Set-Content (Join-Path $src 'Setup-Apps.ps1') "`$script:Version = '9.9.9'"
            (Start-Updater).WaitForExit()
            $src | Should -Not -Exist
            # Der zweite wurde vorher gestartet und hat nur länger gewartet: keine neue Pending-Datei
            Microsoft.PowerShell.Management\Start-Process (Get-Process -Id $PID).Path -Wait -ArgumentList ((Get-SecondCall) -replace '-WaitPid \d+', '-WaitPid 999999')
            $text = Get-Content $logFile -Raw
            $text | Should -Not -Match 'FEHLER'
            $text | Should -Match '9\.9\.9 ist schon installiert'
            $pending | Should -Not -Exist
            (Get-InstalledText)[0] | Should -Match '9\.9\.9'
            Show-PendingSelfUpdate
            $script:Out | Should -BeNullOrEmpty
        }
        It 'Paket weg, aber alte Version installiert: bleibt ein Fehler und nennt die Version' {
            Set-Content (Join-Path $ScriptDir 'Setup-Apps.ps1') "`$script:Version = '1.0.0'"
            $call = Get-SecondCall
            Remove-Item $src -Recurse -Force
            Microsoft.PowerShell.Management\Start-Process (Get-Process -Id $PID).Path -Wait -ArgumentList ($call -replace '-WaitPid \d+', '-WaitPid 999999')
            Get-Content $logFile -Raw | Should -Match 'FEHLER'
            @(Get-Content $pending)[0] | Should -Be '9.9.9'
            Show-PendingSelfUpdate
            $script:Out -join ' ' | Should -Match '9\.9\.9 nicht angewendet\. .*fehlt im Paket'
        }
        It 'zwei Updater gleichzeitig: der zweite wartet, bis der erste fertig ist' {
            $lock = [IO.File]::Open((Join-Path (Split-Path $src -Parent) 'apply.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
            try {
                $p = Start-Updater
                foreach ($i in 1..100) { if (Test-Path $logFile) { if ((Get-Content $logFile -Raw) -match 'Updater startet') { break } }; Start-Sleep -Milliseconds 100 }
                Start-Sleep -Milliseconds 1500
                Get-InstalledText | Should -Be @('alt', 'alt')
                # der erste wird fertig
                Set-Content (Join-Path $ScriptDir 'Setup-Apps.ps1') "`$script:Version = '9.9.9'"
                Remove-Item $src -Recurse -Force
            } finally { $lock.Close() }
            $p.WaitForExit()
            Get-Content $logFile -Raw | Should -Not -Match 'FEHLER'
            (Get-InstalledText)[0] | Should -Match '9\.9\.9'
        }
        It 'Updater darf nicht starten: erst Ruhe, nach 3 Minuten Meldung' {
            Start-SelfApply $src $false
            Show-PendingSelfUpdate
            $script:Out | Should -BeNullOrEmpty
            (Get-Item $pending).LastWriteTime = (Get-Date).AddMinutes(-5)
            Show-PendingSelfUpdate
            $script:Out -join ' ' | Should -Match 'Updater ist nicht gelaufen'
        }
        It 'Version ist inzwischen da: Meldung weg' {
            Set-Content $pending '1.0.0', 'alter Fehler'
            Show-PendingSelfUpdate
            $script:Out | Should -BeNullOrEmpty
            $pending | Should -Not -Exist
        }
    }

    Describe 'API-Cache-Alter' {
        It 'stimmt auch unter <Culture>, wenn pwsh aus dem Text ein Datum macht' -ForEach @(
            @{ Culture = 'de-AT' }, @{ Culture = 'en-US' }
        ) {
            $old = [Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [Threading.Thread]::CurrentThread.CurrentCulture = $Culture
                $jan = (@{ Fetched = '2027-01-05T08:00:00' } | ConvertTo-Json | ConvertFrom-Json).Fetched
                Test-CacheFresh $jan ([datetime]'2027-02-20T08:00:00') | Should -BeFalse
                $dez = (@{ Fetched = '2026-12-22T08:00:00' } | ConvertTo-Json | ConvertFrom-Json).Fetched
                Test-CacheFresh $dez ([datetime]'2026-12-22T08:05:00') | Should -BeTrue
                Test-CacheFresh $dez ([datetime]'2026-12-22T08:20:00') | Should -BeFalse
            } finally { [Threading.Thread]::CurrentThread.CurrentCulture = $old }
        }
        It 'Zeitstempel aus der Zukunft gilt als abgelaufen' {
            Test-CacheFresh '2027-05-01T08:00:00' ([datetime]'2027-02-20T08:00:00') | Should -BeFalse
        }
    }

    Describe 'Mehrere Läufe gleichzeitig' {
        It 'API-Cache und Installationsstand halten parallele Läufe aus' {
            $worker = {
                param($file, $dir)
                $ErrorActionPreference = 'Stop'
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
                $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
                function Invoke-WebRequest { [pscustomobject]@{ Headers = @{ ETag = '"x"' }; Content = '{"tag_name":"v1.0.0"}' } }
                function Test-CacheFresh { $false }
                $CacheDir = $dir; $ConfigDir = $dir; $StateFile = Join-Path $dir 'apps.state.json'; $script:SchemaVersion = 1
                Set-Content (Join-Path $dir "bereit-$PID") 'x'
                while (@(Get-ChildItem $dir -Filter 'bereit-*').Count -lt 3) { Start-Sleep -Milliseconds 10 }
                foreach ($i in 1..40) {
                    try {
                        if ((Invoke-GitHubApi 'https://api.github.com/x').tag_name -ne 'v1.0.0') { throw 'falsche Antwort' }
                        Save-State @{ Demo = @{ Version = '1.0' } }
                        if (-not (Get-State).ContainsKey('Demo')) { throw 'Installationsstand leer gelesen' }
                    } catch { "$_" }
                }
            }
            $jobs = 1..3 | ForEach-Object { Start-Job -ScriptBlock $worker -ArgumentList $script:ScriptFile, $CacheDir }
            try {
                $jobs | Wait-Job -Timeout 90 | Should -HaveCount 3
                $jobs | Receive-Job | Should -BeNullOrEmpty
            } finally { $jobs | Remove-Job -Force }
            Get-ChildItem $CacheDir -Recurse -Filter '*.tmp-*' | Should -BeNullOrEmpty
        }
        It 'nicht schreibbarer Cache: die Antwort zählt trotzdem' {
            function Invoke-WebRequest { [pscustomobject]@{ Headers = @{}; Content = '{"tag_name":"v2.0.0"}' } }
            function Write-SharedFile { throw 'gesperrt' }
            (Invoke-GitHubApi 'https://api.github.com/x').tag_name | Should -Be 'v2.0.0'
        }
    }

    Describe 'Fehler enden nicht als "Nichts zu tun"' {
        It 'nicht prüfbare App: Invoke-Install meldet Fehler und nennt sie' {
            $row = [pscustomobject]@{ Name = 'FreeCAD'; Status = 'FEHLER'; Neueste = 'Rate-Limit'; App = [pscustomobject]@{ Name = 'FreeCAD'; Source = 'x/y' }; Latest = $null }
            Invoke-Install @($row) @{} | Should -BeFalse
            ($script:Out -join "`n") | Should -Match 'FreeCAD.*Rate-Limit'
        }
        It 'wirklich nichts zu tun bleibt ok' {
            Invoke-Install @() @{} | Should -BeTrue
        }
        It 'Selbst-Update ohne Netz wird vermerkt' {
            function Invoke-GitHubApi { throw 'kein Netz' }
            Invoke-SelfUpdate
            $script:SelfFailed | Should -BeTrue
        }
        It 'Exitcode im echten Lauf: <Arguments> -> <Expected>' -Skip:($env:OS -ne 'Windows_NT') -ForEach @(
            @{ Arguments = '-Update'; Rows = @('Demo,url,https://example.org/Demo-1.0.zip,,,,Demo.exe,'); Expected = 0 }
            @{ Arguments = '-Update'; Rows = @('Demo,url,https://example.org/Demo-1.0.zip,,,,Demo.exe,', 'Kaputt,gibtsnicht,x,,,,x.exe,'); Expected = 2 }
            @{ Arguments = '-Install Vertippt'; Rows = @('Demo,url,https://example.org/Demo-1.0.zip,,,,Demo.exe,'); Expected = 2 }
            # kommt über -File als ein Text an, wie aus Setup-Apps.cmd
            @{ Arguments = '-Install Demo,Zwei -DryRun'; Rows = @('Demo,url,https://example.org/Demo-1.0.zip,,,,Demo.exe,', 'Zwei,url,https://example.org/Zwei-1.0.zip,,,,Zwei.exe,'); Expected = 0 }
        ) {
            $root = New-SetupAppsRoot $Rows
            try {
                $env:SETUP_APPS_CONFIG_DIR = Join-Path $root 'cfg'
                $code = Invoke-SetupApps $root $Arguments
                $code | Should -Be $Expected -Because (Get-Content (Join-Path $root 'out.log') -Raw)
            } finally { Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    Describe 'DryRun und Checkout lassen setup-apps in Ruhe' {
        BeforeEach {
            $script:Touched = @()
            function Stage-SelfUpdate { $script:Touched += 'stage'; return 'x' }
            function Start-SelfApply { $script:Touched += 'apply' }
            function Start-Job { $script:Touched += 'job' }
            function Update-GitCheckout { $script:Touched += 'pull' }
        }
        It '-Update -DryRun lädt und tauscht nichts' {
            $DryRun = $true
            Invoke-Install @($selfRow) @{} | Should -BeTrue
            $script:Touched | Should -BeNullOrEmpty
        }
        It 'Probelauf im Menü startet keinen Download' {
            $DryRun = $true; $Interactive = $true
            Invoke-Install @($selfRow) @{} | Should -BeTrue
            $script:Touched | Should -BeNullOrEmpty
        }
        It '-SelfUpdate -DryRun lädt und tauscht nichts' {
            $DryRun = $true
            function Invoke-GitHubApi { [pscustomobject]@{ tag_name = 'v9.9.9'; assets = @([pscustomobject]@{ name = 'setup-apps-9.9.9.zip'; browser_download_url = 'x' }) } }
            function Read-Host { 'n' }
            Invoke-SelfUpdate
            $script:Touched | Should -BeNullOrEmpty
            $script:SelfFailed | Should -BeFalse
        }
        It 'im Git-Checkout git pull statt ZIP drüberkopieren' {
            New-Item -ItemType Directory -Path (Join-Path $ScriptDir '.git') | Out-Null
            Invoke-Install @($selfRow) @{} | Should -BeTrue
            $script:Touched | Should -Be @('pull')
        }
    }

    Describe 'apps.state.json' {
        It 'kaputte Datei: weglegen und leer weitermachen' {
            Set-Content $StateFile '{"FreeCAD": {"Ver' -NoNewline
            $state = Get-State 3>$null
            $state.Count | Should -Be 0
            $StateFile | Should -Not -Exist
            $corrupt = @(Get-ChildItem (Split-Path $StateFile) -Filter 'apps.state.json.corrupt-*')
            $corrupt.Count | Should -Be 1
            (Get-Content $corrupt[0].FullName -Raw) | Should -Match 'FreeCAD'
        }
        It 'schreiben und lesen, ohne Temp-Rest' {
            Save-State @{ Demo = [pscustomobject]@{ Version = '1.0'; Folder = 'Demo-1.0' } }
            (Get-State).Demo.Version | Should -Be '1.0'
            "$StateFile.tmp" | Should -Not -Exist
        }
        It 'Abbruch beim Schreiben lässt die alte Datei heil' {
            Save-State @{ Demo = [pscustomobject]@{ Version = '1.0' } }
            function Set-Content { param($Path, $Encoding) [IO.File]::WriteAllText($Path, '{"De'); throw 'abgeschossen' }
            { Save-State @{ Demo = [pscustomobject]@{ Version = '2.0' } } } | Should -Throw
            (Get-State).Demo.Version | Should -Be '1.0'
        }
    }

    Describe 'Automatisches Update als eigener User-Task' {
        It 'nie als SYSTEM: das Skript gehört dem User, der könnte sonst SYSTEM werden' -Skip:($env:OS -ne 'Windows_NT') {
            $root = New-SetupAppsRoot @('Demo,url,https://example.org/Demo-1.0.zip,,,,Demo.exe,')
            $task = 'setup-apps-test-' + [guid]::NewGuid().ToString('N')
            try {
                $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$root\setup-apps\Setup-Apps.ps1`" -Update -LocalOnly -AllowElevated -AppDir `"$root`""
                Register-ScheduledTask -TaskName $task -Action $action -User 'SYSTEM' -RunLevel Highest | Out-Null
                Start-ScheduledTask -TaskName $task
                $end = (Get-Date).AddSeconds(60)
                do { Start-Sleep -Seconds 1; $rc = (Get-ScheduledTaskInfo -TaskName $task).LastTaskResult } while ($rc -in 267009, 267011 -and (Get-Date) -lt $end)
                $rc | Should -Be 1
                Join-Path $root 'setup-apps-Cache' | Should -Not -Exist
            } finally {
                Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
                Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        It 'Task läuft als angemeldeter User ohne Adminrechte, nur für Installiertes, mit Log' -Skip:($env:OS -ne 'Windows_NT') {
            Set-Content (Join-Path $ScriptDir 'Setup-Apps.ps1') 'x'
            try {
                Get-UpdateTaskStatus | Should -Be 'aus'
                Register-UpdateTask
                Register-UpdateTask   # zweimal = einmal
                $task = @(Get-ScheduledTask -TaskName (Get-UpdateTaskName))
                $task.Count | Should -Be 1
                $task[0].Principal.RunLevel | Should -Be 'Limited'
                $task[0].Principal.UserId | Should -Match ([regex]::Escape($env:USERNAME))
                $task[0].Settings.MultipleInstances | Should -Be 'IgnoreNew'
                $task[0].Actions[0].Arguments | Should -Match '-Update -InstalledOnly -Log'
                Get-UpdateTaskStatus | Should -Be 'an, noch nicht gelaufen'
            } finally { Unregister-UpdateTask }
            Get-UpdateTaskStatus | Should -Be 'aus'
        }
        It '-Log schreibt ein Monatslog' -Skip:($env:OS -ne 'Windows_NT') {
            $root = New-SetupAppsRoot @('Demo,url,https://example.org/Demo-1.0.zip,,,,Demo.exe,')
            try {
                $env:SETUP_APPS_CONFIG_DIR = Join-Path $root 'cfg'
                Invoke-SetupApps $root '-Update -InstalledOnly -Log' | Should -Be 0
                Get-Content (Join-Path $root 'setup-apps-Cache\logs\update-*.log') -Raw | Should -Match 'Nichts zu tun'
            } finally { Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    Describe 'Auswahl für -Update' {
        BeforeEach {
            $rows = @(
                [pscustomobject]@{ Name = 'neu'; Status = 'fehlt'; Installiert = $null }
                [pscustomobject]@{ Name = 'alt'; Status = 'Update'; Installiert = '1.0' }
                [pscustomobject]@{ Name = 'ok'; Status = 'aktuell'; Installiert = '1.0' }
                [pscustomobject]@{ Name = 'fehlerDa'; Status = 'FEHLER'; Installiert = '1.0' }
                [pscustomobject]@{ Name = 'fehlerNeu'; Status = 'FEHLER'; Installiert = $null }
            )
        }
        It '-InstalledOnly fasst nur Installiertes an' {
            @(Select-UpdateRows $rows $true).Name | Should -Be @('alt', 'fehlerDa')
        }
        It 'ohne Schalter bleibt es bei fehlend + veraltet' {
            @(Select-UpdateRows $rows $false).Name | Should -Be @('neu', 'alt', 'fehlerDa', 'fehlerNeu')
        }
    }

    Describe 'Junction ist weiter als der State' {
        BeforeEach {
            $AppDir = $CacheDir
            foreach ($v in '26.3', '26.4') { New-Item -ItemType Directory -Path (Join-Path $AppDir "FreeCAD-$v") | Out-Null }
            $app = [pscustomobject]@{ Name = 'FreeCAD'; Source = 'x/y'; Exe = '' }
            $linkType = if ($env:OS -eq 'Windows_NT') { 'Junction' } else { 'SymbolicLink' }
            function New-Entry($v) { [pscustomobject]@{ Version = $v; Folder = "FreeCAD-$v" } }
        }
        It 'neuere Junction gewinnt, sonst würde die Optimierung zurückdrehen' {
            New-Item -ItemType $linkType -Path (Join-Path $AppDir 'FreeCAD') -Target (Join-Path $AppDir 'FreeCAD-26.4') | Out-Null
            Get-Installed $app @{ FreeCAD = (New-Entry '26.3') } | Should -Be '26.4'
            Get-InstalledFolder $app @{ FreeCAD = (New-Entry '26.3') } | Should -Be 'FreeCAD-26.4'
        }
        It 'ältere Junction wird weiter als Reparaturfall erkannt' {
            New-Item -ItemType $linkType -Path (Join-Path $AppDir 'FreeCAD') -Target (Join-Path $AppDir 'FreeCAD-26.3') | Out-Null
            Get-Installed $app @{ FreeCAD = (New-Entry '26.4') } | Should -Be '26.4'
            Get-InstalledFolder $app @{ FreeCAD = (New-Entry '26.4') } | Should -Be 'FreeCAD-26.4'
        }
        It 'bewusstes Downgrade ohne neuere Junction bleibt' {
            New-Item -ItemType $linkType -Path (Join-Path $AppDir 'FreeCAD') -Target (Join-Path $AppDir 'FreeCAD-26.3') | Out-Null
            Get-Installed $app @{ FreeCAD = (New-Entry '26.3') } | Should -Be '26.3'
        }
    }

    Describe 'Downloads' {
        It 'jeder Netzaufruf hat ein Timeout' {
            foreach ($file in $script:ScriptFile, (Join-Path (Split-Path $script:ScriptFile) 'install.ps1')) {
                $tree = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
                $calls = $tree.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true) |
                    Where-Object { $_.GetCommandName() -in 'Invoke-WebRequest', 'Invoke-RestMethod' -or $_.Extent.Text -match '^& \$curl' }
                @($calls | Where-Object { $_.Extent.Text -notmatch '-TimeoutSec|--speed-time' } | ForEach-Object { $_.Extent.Text }) | Should -BeNullOrEmpty
            }
        }
        It 'alte Archive fliegen raus, frische bleiben' {
            New-Item -ItemType Directory -Path $DownloadDir | Out-Null
            Set-Content (Join-Path $DownloadDir 'alt.zip') 'x'
            Set-Content (Join-Path $DownloadDir 'neu.zip') 'x'
            (Get-Item (Join-Path $DownloadDir 'alt.zip')).LastWriteTime = (Get-Date).AddDays(-40)
            Clear-OldDownloads
            @(Get-ChildItem $DownloadDir).Name | Should -Be @('neu.zip')
        }
    }
}
