# Top-3-Robustness 1.10.0: Config/State-Backup mit Repair, Lauf-Lock,
# Start-Housekeeping und State/Ordner/Junction-Sanity.
Describe 'Robustness Top 3' {
    BeforeAll {
        $script:ScriptFile = (Resolve-Path (Join-Path $PSScriptRoot '..\\Setup-Apps.ps1')).Path
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
        $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
            ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
        function Show-SafeColorText { param([string]$Text, [string]$Color, $Segments, [switch]$NoNewline) $script:Out += $Text }
    }

    BeforeEach {
        $script:Out = @()
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('sa-top3-' + [guid]::NewGuid().ToString('N'))
        $AppDir = Join-Path $script:Root 'app'
        $CacheDir = Join-Path $AppDir 'setup-apps-Cache'
        $ConfigDir = Join-Path $script:Root 'cfg'
        $ConfigFile = Join-Path $ConfigDir 'setup-apps.config.json'
        $StateFile = Join-Path $ConfigDir 'apps.state.json'
        $ScriptDir = Join-Path $AppDir 'setup-apps'
        $StartMenu = Join-Path $script:Root 'startmenu'
        New-Item -ItemType Directory -Path $AppDir, $CacheDir, $ConfigDir, $ScriptDir, $StartMenu -Force | Out-Null
        $script:SchemaVersion = 1
        $script:ConfigSchemaTooNew = $false
        $script:StateSchemaTooNew = $false
        $script:Elevated = $false
        $script:RunLockHeld = $false
        $script:RunLockWaitSeconds = 0
        $DryRun = $false
        $NoShortcut = $true
    }

    AfterEach {
        if ($script:RunLockHeld) { Exit-RunLock }
        Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue
    }

    Describe 'Config atomar + Backup + Repair' {
        It 'zweites Save legt .bak mit der ersten Fassung an' {
            Save-Config $AppDir 'lokal' @() @()
            "$ConfigFile.bak" | Should -Not -Exist
            Save-Config $AppDir 'https://example.org/apps.csv' @() @()
            "$ConfigFile.bak" | Should -Exist
            (Get-Content "$ConfigFile.bak" -Raw | ConvertFrom-Json).ListUrl | Should -Be 'lokal'
            (Read-Config).ListUrl | Should -Be 'https://example.org/apps.csv'
        }

        It 'korrupte Config wird aus .bak repariert, kaputte Datei weggelegt' {
            Save-Config $AppDir 'lokal' @() @()
            Save-Config $AppDir 'lokal' @() @()
            Set-Content $ConfigFile '{"schema":1,"AppDir' -NoNewline
            $cfg = Read-Config
            $cfg.AppDir | Should -Be $AppDir
            @(Get-ChildItem $ConfigDir -Filter 'setup-apps.config.json.corrupt-*').Count | Should -Be 1
            (Get-Content $ConfigFile -Raw | ConvertFrom-Json).AppDir | Should -Be $AppDir
        }

        It '.bak mit neuerem Schema wird nicht zurueckgespielt' {
            Set-Content $ConfigFile '{"schema":1,"AppDir' -NoNewline
            Set-Content "$ConfigFile.bak" '{"schema":99,"AppDir":"C:\\x"}' -NoNewline
            Read-Config -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            $ConfigFile | Should -Not -Exist
            @(Get-ChildItem $ConfigDir -Filter 'setup-apps.config.json.corrupt-*').Count | Should -Be 1
        }

        It 'State: .bak vorhanden, korrupter State repariert' {
            Save-State @{ Demo = [pscustomobject]@{ Version = '1.0'; Folder = 'Demo-1.0' } }
            Save-State @{ Demo = [pscustomobject]@{ Version = '2.0'; Folder = 'Demo-2.0' } }
            (Get-Content "$StateFile.bak" -Raw | ConvertFrom-Json).Demo.Version | Should -Be '1.0'
            Set-Content $StateFile '{"Demo": {"Ver' -NoNewline
            (Get-State).Demo.Version | Should -Be '1.0'
            @(Get-ChildItem $ConfigDir -Filter 'apps.state.json.corrupt-*').Count | Should -Be 1
        }
    }

    Describe 'Lauf-Lock' {
        It 'Entscheidung frei/aktiv/stale' {
            $now = Get-Date
            Get-RunLockDecision $null $false $now | Should -Be 'free'
            $aktiv = [pscustomobject]@{ Pid = 424242; Started = $now.ToString('o'); Mode = 'Update' }
            Get-RunLockDecision $aktiv $true $now | Should -Be 'active'
            Get-RunLockDecision $aktiv $false $now | Should -Be 'stale'
            $alt = [pscustomobject]@{ Pid = 424242; Started = $now.AddHours(-5).ToString('o'); Mode = 'Update' }
            Get-RunLockDecision $alt $true $now | Should -Be 'stale'
        }

        It 'aktives fremdes Lock blockiert, totes wird uebernommen, Freigabe raeumt auf' {
            $exe = (Get-Process -Id $PID).Path
            $sleeper = Start-Process $exe -PassThru -ArgumentList '-NoProfile -Command "Start-Sleep -Seconds 30"'
            try {
                [pscustomobject]@{ Pid = $sleeper.Id; Started = (Get-Date).ToString('o'); Mode = 'Update' } |
                    ConvertTo-Json | Set-Content (Get-RunLockPath)
                Enter-RunLock 'Update' | Should -BeFalse
                $script:Out -join ' ' | Should -Match "PID $($sleeper.Id)"
            } finally { Stop-Process -Id $sleeper.Id -Force -ErrorAction SilentlyContinue }
            Start-Sleep -Milliseconds 300
            Enter-RunLock 'Update' | Should -BeTrue
            (Read-RunLock).Pid | Should -Be $PID
            Exit-RunLock
            Get-RunLockPath | Should -Not -Exist
        }

        It 'DryRun nimmt kein Lock' {
            $DryRun = $true
            Enter-RunLock 'Update' | Should -BeTrue
            Get-RunLockPath | Should -Not -Exist
        }
    }

    Describe 'Housekeeping' {
        BeforeEach {
            $script:Now = Get-Date
            $staging = Join-Path $CacheDir 'staging'
            $downloads = Join-Path $CacheDir 'downloads'
            New-Item -ItemType Directory -Path (Join-Path $staging 'install-Demo-1.0-abc'), (Join-Path $staging 'install-Demo-2.0-xyz'),
                (Join-Path $staging 'fremd-ordner'), $downloads, (Join-Path $AppDir 'Demo-0.9.old-1234abcd') -Force | Out-Null
            Set-Content (Join-Path $downloads 'gross.zip.part') 'x'
            Set-Content (Join-Path $downloads 'neu.zip.part') 'x'
            Set-Content (Join-Path $ConfigDir 'apps.state.json.tmp-0123456789abcdef0123456789abcdef') 'x'
            foreach ($old in @((Join-Path $staging 'install-Demo-1.0-abc'), (Join-Path $staging 'fremd-ordner'),
                    (Join-Path $downloads 'gross.zip.part'), (Join-Path $AppDir 'Demo-0.9.old-1234abcd'),
                    (Join-Path $ConfigDir 'apps.state.json.tmp-0123456789abcdef0123456789abcdef'))) {
                (Get-Item $old).LastWriteTime = $script:Now.AddHours(-25)
            }
        }

        It 'findet nur eigene alte Reste' {
            $items = @(Get-HousekeepingItems $CacheDir $AppDir $ConfigDir $script:Now)
            $items.Count | Should -Be 4
            $items -join ' ' | Should -Match 'install-Demo-1.0'
            $items -join ' ' | Should -Not -Match 'install-Demo-2.0'
            $items -join ' ' | Should -Not -Match 'fremd-ordner'
            $items -join ' ' | Should -Not -Match 'neu.zip.part'
        }

        It 'DryRun meldet nur, echter Lauf loescht' {
            $DryRun = $true
            Invoke-Housekeeping
            Join-Path $CacheDir 'staging\\install-Demo-1.0-abc' | Should -Exist
            $DryRun = $false
            Invoke-Housekeeping
            Join-Path $CacheDir 'staging\\install-Demo-1.0-abc' | Should -Not -Exist
            Join-Path $CacheDir 'staging\\fremd-ordner' | Should -Exist
            Join-Path $CacheDir 'downloads\\neu.zip.part' | Should -Exist
        }
    }

    Describe 'State/Ordner-Sanity im Optimierungs-Check' {
        BeforeEach {
            $script:DemoApp = [pscustomobject]@{ Name = 'Demo'; Type = 'github'; Source = 'o/demo'; Exe = 'Demo.exe' }
            New-Item -ItemType Directory -Path (Join-Path $AppDir 'Demo-1.0') -Force | Out-Null
            Set-Content (Join-Path $AppDir 'Demo-1.0\\Demo.exe') 'x'
        }

        It 'State zeigt auf geloeschten Ordner, vorhandene Version wird Fund' {
            $state = @{ Demo = [pscustomobject]@{ Version = '9.9'; Folder = 'Demo-9.9'; History = @('Demo-9.9') } }
            $issues = @(Get-OptimizationIssues @($script:DemoApp) $state)
            @($issues | Where-Object Type -eq 'State').Count | Should -Be 1
            [void](Invoke-Optimization @($script:DemoApp) $state $false)
            $state.Demo.Folder | Should -Be 'Demo-1.0'
            $state.Demo.Version | Should -Be '1.0'
        }

        It 'Version im State passt nicht zum Ordnernamen' {
            $state = @{ Demo = [pscustomobject]@{ Version = '0.9'; Folder = 'Demo-1.0'; History = @('Demo-1.0') } }
            $issues = @(Get-OptimizationIssues @($script:DemoApp) $state)
            @($issues | Where-Object Type -eq 'StateVersion').Count | Should -Be 1
        }

        It 'State ohne vorhandene Version ist nur Meldung, keine Reparatur' {
            Remove-Item (Join-Path $AppDir 'Demo-1.0') -Recurse -Force
            $state = @{ Demo = [pscustomobject]@{ Version = '9.9'; Folder = 'Demo-9.9'; History = @('Demo-9.9') } }
            $issues = @(Get-OptimizationIssues @($script:DemoApp) $state)
            @($issues | Where-Object Type -eq 'StateMissing').Count | Should -Be 1
        }
    }
}
