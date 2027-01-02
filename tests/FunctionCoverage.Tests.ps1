# Jede Funktion in Setup-Apps.ps1 wird in CI wirklich aufgerufen:
# pure Funktionen direkt, Datei/Git/Config mit Temp-Fixtures, Netzwerk nur
# als Mock oder Cache-Fixture, Menues ueber Mock-Auswahl/Read-Host-Antworten.
# Der Guard-Test unten macht CI rot, wenn eine neue Funktion keinen Test hat.
Describe 'FunctionCoverage' {
    BeforeAll {
        $script:ScriptFile = (Resolve-Path (Join-Path $PSScriptRoot '..\\Setup-Apps.ps1')).Path
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
        $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
            ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
        $script:OrigShow = ${function:Show-SafeColorText}
        $script:OrigCursor = ${function:Invoke-CursorMenu}
        $script:OrigApi = ${function:Invoke-GitHubApi}

        function Show-SafeColorText {
            param([string]$Text, [string]$Color, $Segments, [switch]$NoNewline)
            if ($Segments) { $script:Out += (($Segments | ForEach-Object { [string]$_.Text }) -join '') }
            else { $script:Out += $Text }
        }
        function Write-Host {
            param([object]$Object, [switch]$NoNewline, $ForegroundColor, $BackgroundColor)
            $script:HostOut += [string]$Object
        }
        function Read-Host {
            param([string]$Prompt)
            if ($script:Answers.Count -gt 0) { return [string]$script:Answers.Dequeue() }
            return ''
        }
        function Invoke-CursorMenu {
            param([string]$name, $items, [string]$escapeKey = 'z')
            $script:MenuShown += $name
            if ($script:MenuChoices.Count -gt 0) { return [string]$script:MenuChoices.Dequeue() }
            return $escapeKey
        }
        function Invoke-WebRequest {
            param([string]$Uri, $Headers, [switch]$UseBasicParsing, [int]$TimeoutSec, [string]$OutFile)
            if ($script:WebThrow) { throw 'kein Netz (Mock)' }
            if ($OutFile) { Set-Content $OutFile $script:WebContent -NoNewline }
            return [pscustomobject]@{ Headers = @{}; Content = $script:WebContent }
        }
        function Clear-Host { }
        function Start-Process {
            param([string]$FilePath, $ArgumentList, $WindowStyle, $WorkingDirectory, [switch]$Wait)
            $script:Started += "$FilePath $ArgumentList"
        }
        function Start-Transcript {
            param([string]$Path, [switch]$Append)
            $script:TranscriptPath = $Path
        }
        function New-GitRepo([string]$dir) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            & git -C $dir init -q
            & git -C $dir symbolic-ref HEAD refs/heads/main
            & git -C $dir config user.email 'test@example.org'
            & git -C $dir config user.name 'Test'
            & git -C $dir config core.autocrlf false
            Set-Content (Join-Path $dir 'datei.txt') 'eins'
            & git -C $dir add .
            & git -C $dir commit -q -m eins
            return $dir
        }
    }

    AfterAll {
        foreach ($n in 'Read-Host', 'Write-Host', 'Invoke-WebRequest', 'Clear-Host', 'Start-Process', 'Start-Transcript') {
            Remove-Item "Function:\\$n" -Force -ErrorAction SilentlyContinue
        }
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
        $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
            ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
    }

    BeforeEach {
        $script:Out = @(); $script:HostOut = @(); $script:Started = @(); $script:MenuShown = @()
        $script:Answers = New-Object Collections.Queue
        $script:MenuChoices = New-Object Collections.Queue
        $script:WebContent = ''; $script:WebThrow = $false; $script:TranscriptPath = $null
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('sa-fcov-' + [guid]::NewGuid().ToString('N'))
        $AppDir = Join-Path $script:Root 'app'
        $CacheDir = Join-Path $AppDir 'setup-apps-Cache'
        $ConfigDir = Join-Path $script:Root 'cfg'
        $ConfigFile = Join-Path $ConfigDir 'setup-apps.config.json'
        $StateFile = Join-Path $ConfigDir 'apps.state.json'
        $ScriptDir = Join-Path $AppDir 'setup-apps'
        $StartMenu = Join-Path $script:Root 'startmenu'
        $DownloadDir = Join-Path $CacheDir 'downloads'
        $ListCacheDir = Join-Path $CacheDir 'lists'
        $LocalList = Join-Path $ConfigDir 'apps.local.csv'
        $RepoList = Join-Path $ScriptDir 'apps.csv'
        $SharedConfigDir = Join-Path $AppDir 'setup-apps-Config'
        New-Item -ItemType Directory -Path $AppDir, $CacheDir, $ConfigDir, $ScriptDir, $StartMenu, $DownloadDir, $ListCacheDir, $SharedConfigDir -Force | Out-Null
        $ListUrl = ''; $Branch = 'main'; $Keep = 2; $DryRun = $false; $Interactive = $false
        $LocalOnly = $true; $NoShortcut = $true; $config = $null
        $script:DryRun = $false; $script:NoShortcut = $true; $script:Keep = 2
        $script:Version = '1.10.0'; $script:SchemaVersion = 1; $script:Elevated = $false
        $script:ConfigSchemaTooNew = $false; $script:StateSchemaTooNew = $false
        $script:CustomLists = @(); $script:GitFolders = @(); $script:CustomListInfo = @(); $script:CustomRunCache = @{}
        $script:MenuApps = @(); $script:MenuRows = @(); $script:MenuState = @{}; $script:MenuExit = $false
        $script:SelfJob = $null; $script:SelfStaged = $null; $script:SelfError = $null; $script:SelfPrompted = $null
        $script:SelfFailed = $false; $script:RunLockHeld = $false; $script:RunLockWaitSeconds = 0
        $script:NoColor = $true; $script:InputRedirected = $true; $script:MenuSelection = @{}
        $script:SemanticColors = @{ Nav = 'Cyan'; Action = 'Yellow'; Warn = 'Yellow'; Ok = 'Green'; Error = 'Red'; Muted = 'Gray'; Text = 'White' }
        $script:ListSource = 'test'
        $script:DemoApp = [pscustomobject]@{ Name = 'Demo'; Type = 'url'; Source = 'https://example.org/Demo-1.0.zip'
            AssetPattern = ''; Channel = 'stable'; TagFilter = ''; Exe = 'Demo.exe'; Description = '' }
    }

    AfterEach {
        if ($script:RunLockHeld) { Exit-RunLock }
        Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue
    }

    Describe 'Embedded ConsoleMenu' {
        It 'Write-MenuItem, New-MenuItem, Write-CursorMenuItems' {
            $item = New-MenuItem '1' 'Installieren' ' (2)'
            $item.Key | Should -Be '1'
            Write-MenuItem $item.Key $item.Label $item.Suffix
            Write-CursorMenuItems @($item, (New-MenuItem 'z' 'Zurück')) 0
            ($script:Out -join ' ') | Should -Match 'Installieren'
            ($script:HostOut -join ' ') | Should -Match '\[1\]'
        }
        It 'Read-MenuChoice und Read-YesNo ueber Read-Host-Mock' {
            $script:Answers.Enqueue(' 2 ')
            Read-MenuChoice | Should -Be '2'
            $script:Answers.Enqueue('j')
            Read-YesNo 'Weiter?' | Should -BeTrue
            $script:Answers.Enqueue('n')
            Read-YesNo 'Weiter?' | Should -BeFalse
        }
        It 'Show-Help listet Parameter' {
            Show-Help
            ($script:Out -join "`n") | Should -Match '\-Update'
            ($script:Out -join "`n") | Should -Match '\-Config'
        }
        It 'Show-SafeColorText original, Plaintext und Segmente' {
            & $script:OrigShow -Text 'hallo' -Color Nav
            & $script:OrigShow -Segments @(@{ Text = 'a'; Color = 'Ok' }, @{ Text = 'b'; Color = 'Muted' })
            $script:HostOut | Should -Contain 'hallo'
            $script:HostOut | Should -Contain 'ab'
        }
        It 'Invoke-CursorMenu original: Texteingabe-Fallback' {
            $script:Answers.Enqueue('x'); $script:Answers.Enqueue('2')
            $items = @((New-MenuItem '1' 'Eins'), (New-MenuItem '2' 'Zwei'))
            & $script:OrigCursor 'Test' $items | Should -Be '2'
        }
        It 'Invoke-CursorMenu original: Pfeil runter + Enter ueber ReadKey-Mock' {
            $script:InputRedirected = $false; $script:NoColor = $false
            $keys = New-Object Collections.Queue
            $keys.Enqueue([pscustomobject]@{ Key = 'DownArrow'; KeyChar = [char]0 })
            $keys.Enqueue([pscustomobject]@{ Key = 'Enter'; KeyChar = [char]13 })
            $script:ReadKey = { $keys.Dequeue() }.GetNewClosure()
            $items = @((New-MenuItem '1' 'Eins'), (New-MenuItem '2' 'Zwei'))
            & $script:OrigCursor 'Test2' $items | Should -Be '2'
        }
    }

    Describe 'Config, Listen, Cache' {
        It 'Get-DefaultAppDir und Move-LegacySettings' {
            Get-DefaultAppDir | Should -Be $AppDir
            Set-Content (Join-Path $ScriptDir 'setup-apps.config.json') '{"schema":1}'
            Set-Content (Join-Path $ScriptDir 'apps.local.csv') 'Name'
            Move-LegacySettings
            $ConfigFile | Should -Exist
            $LocalList | Should -Exist
        }
        It 'Get-JsonFileObject, Save-FileBackup, Repair-JsonFileFromBackup direkt' {
            Set-Content $ConfigFile '{"schema":1,"AppDir":"C:\\x"}' -NoNewline
            (Get-JsonFileObject $ConfigFile).AppDir | Should -Be 'C:\x'
            Save-FileBackup $ConfigFile | Should -BeTrue
            Set-Content $ConfigFile 'kaputt' -NoNewline
            (Repair-JsonFileFromBackup $ConfigFile 'Konfiguration').AppDir | Should -Be 'C:\x'
        }
        It 'Test-ListUrl mit Web-Mock, Fehler gibt -1' {
            $script:WebContent = "Name,Source`nDemo,o/demo`nZwei,o/zwei"
            Test-ListUrl 'https://example.org/apps.csv' | Should -Be 2
            $script:WebThrow = $true
            Test-ListUrl 'https://example.org/apps.csv' | Should -Be -1
        }
        It 'Invoke-FirstStart lokal mit Antworten' {
            $script:Answers.Enqueue('lokal'); $script:Answers.Enqueue('')
            $cfg = Invoke-FirstStart ([pscustomobject]@{ ListUrl = ''; AppDir = $AppDir })
            $cfg.AppDir | Should -Be $AppDir
            (Read-Config).ListUrl | Should -Be ''
        }
        It 'Get-GitHubHeaders mit und ohne Token' {
            $old = $env:GITHUB_TOKEN
            try {
                $env:GITHUB_TOKEN = $null
                (Get-GitHubHeaders).ContainsKey('Authorization') | Should -BeFalse
                $env:GITHUB_TOKEN = 'test-token-nur-fixture'
                (Get-GitHubHeaders)['Authorization'] | Should -Match '^Bearer '
            } finally { $env:GITHUB_TOKEN = $old }
        }
        It 'Read-SharedFile Roundtrip und fehlend' {
            $f = Join-Path $CacheDir 'x.txt'
            Write-SharedFile $f 'inhalt'
            Read-SharedFile $f | Should -Be 'inhalt'
            Read-SharedFile (Join-Path $CacheDir 'fehlt.txt') | Should -BeNullOrEmpty
        }
        It 'Invoke-WithRunLock gibt Ergebnis zurueck und gibt Lock frei' {
            Invoke-WithRunLock 'Test' { return 42 } | Should -Be 42
            Get-RunLockPath | Should -Not -Exist
        }
        It 'Add-CsvApps, ListCache, Get-CustomList, Write-ListInfo, Add-CustomList' {
            $apps = [ordered]@{}
            $rows = @(ConvertTo-AppRows "Name,Source`nDemo,o/demo`n#kommentar,o/x")
            Add-CsvApps $apps $rows 'custom' | Should -Be 1
            $apps['Demo'].SourceList | Should -Be 'custom'
            $url = 'https://example.org/apps.csv'
            Get-ListCacheBase $url | Should -Be (Get-ListCacheBase $url)
            Save-ListCache $url "Name,Source`nDemo,o/demo" 1
            (Read-ListCache $url).Rows[0].Name | Should -Be 'Demo'
            (Get-CustomList $url).FromCache | Should -BeTrue
            $script:CustomListInfo = @((Get-CustomList $url))
            Write-ListInfo
            ($script:Out -join ' ') | Should -Match 'Custom'
            Add-CustomList $url | Should -BeTrue
            Add-CustomList $url | Should -BeFalse
            $script:CustomLists | Should -Contain $url
        }
        It 'Import-AppList: Repo-CSV, Custom gewinnt, lokal gewinnt gegen alle' {
            Set-Content $RepoList @('Name,Type,Source,AssetPattern,Channel,TagFilter,Exe,Description',
                'Demo,url,https://example.org/Demo-1.0.zip,,stable,,Demo.exe,aus Repo',
                'NurRepo,url,https://example.org/NurRepo-1.0.zip,,stable,,NurRepo.exe,')
            $url = 'https://example.org/apps.csv'
            Save-ListCache $url "Name,Type,Source`nDemo,url,https://example.org/Demo-2.0.zip" 1
            $script:CustomLists = @($url)
            Set-Content $LocalList @('Name,Type,Source,AssetPattern,Channel,TagFilter,Exe,Description',
                'Demo,url,https://example.org/Demo-3.0.zip,,stable,,Demo.exe,lokal')
            $apps = @(Import-AppList)
            $apps.Count | Should -Be 2
            ($apps | Where-Object Name -eq 'Demo').Source | Should -Match 'Demo-3.0'
            $script:ListSource | Should -Match 'apps.local.csv'
        }
    }

    Describe 'Selbst-Update und Install' {
        It 'Write-SelfLog, Get-SelfStagingDir, Stage-SelfUpdate aus vorhandenem Staging' {
            Write-SelfLog 'testzeile'
            Get-Content (Join-Path $CacheDir 'self-update.log') -Raw | Should -Match 'testzeile'
            $staging = Get-SelfStagingDir '9.9.9'
            $staging | Should -Match 'setup-apps-9.9.9$'
            New-Item -ItemType Directory -Path $staging -Force | Out-Null
            Set-Content (Join-Path $staging 'Setup-Apps.ps1') 'neu'
            Stage-SelfUpdate ([pscustomobject]@{ Version = '9.9.9'; File = 'x.zip'; Url = 'x'; Sha256 = $null }) | Should -Be $staging
        }
        It 'Start-SelfUpdateJob DryRun, Receive-SelfUpdateJob mit echtem Job' {
            $DryRun = $true
            Start-SelfUpdateJob
            ($script:Out -join ' ') | Should -Match 'DryRun'
            $DryRun = $false
            $script:SelfJob = Start-Job { [pscustomobject]@{ Version = '9.9.9'; Staging = 'x' } }
            [void](Wait-Job $script:SelfJob)
            Receive-SelfUpdateJob | Should -BeTrue
            $script:SelfStaged.Version | Should -Be '9.9.9'
        }
        It 'Show-PendingSelfUpdate: alt raeumt auf, neu meldet Fehler' {
            $pending = Join-Path $CacheDir 'self-update.pending'
            Set-Content $pending '1.0.0'
            Show-PendingSelfUpdate
            $pending | Should -Not -Exist
            Set-Content $pending @('9.9.9', 'Grund xyz')
            Show-PendingSelfUpdate
            $script:SelfError | Should -Match 'Grund xyz'
        }
        It 'Update-GitCheckout pullt aus lokalem Origin, Invoke-SelfUpdate DryRun im Checkout' {
            $src = New-GitRepo (Join-Path $script:Root 'origin')
            $clone = Join-Path $script:Root 'clone'
            & git clone -q $src $clone
            Set-Content (Join-Path $src 'zwei.txt') 'zwei'
            & git -C $src add .; & git -C $src commit -q -m zwei
            $ScriptDir = $clone
            $DryRun = $true
            Invoke-SelfUpdate
            Join-Path $clone 'zwei.txt' | Should -Not -Exist
            $DryRun = $false
            Update-GitCheckout
            Join-Path $clone 'zwei.txt' | Should -Exist
        }
        It 'ConvertTo-Version und Get-Latest url + github aus API-Cache-Fixture' {
            ConvertTo-Version 'version_3.0.0-beta1' | Should -Be '3.0.0-beta1'
            (Get-Latest $script:DemoApp).Version | Should -Be '1.0'
            $ghApp = [pscustomobject]@{ Name = 'Demo'; Type = 'github'; Source = 'o/demo'
                AssetPattern = 'demo-.*\.zip'; Channel = 'stable'; TagFilter = ''; Exe = 'Demo.exe' }
            $uri = 'https://api.github.com/repos/o/demo/releases?per_page=30'
            $apiDir = Join-Path $CacheDir 'api'
            New-Item -ItemType Directory -Path $apiDir -Force | Out-Null
            $body = '[{"tag_name":"v2.0.0","draft":false,"prerelease":false,"assets":[{"name":"demo-2.0.0.zip","browser_download_url":"https://example.org/demo.zip"}]}]'
            $entry = [pscustomobject]@{ Uri = $uri; ETag = $null; Fetched = (Get-Date).ToString('s'); Body = $body }
            Write-SharedFile (Join-Path $apiDir (Get-ApiCacheName $uri)) ($entry | ConvertTo-Json -Depth 3)
            (Get-Latest $ghApp).Version | Should -Be '2.0.0'
        }
        It 'Save-Download vorhandene Datei mit SHA, Expand-Package exe und zip' {
            $file = Join-Path $DownloadDir 'Demo.exe'
            Set-Content $file 'exe-inhalt' -NoNewline
            $sha = (Get-FileHash $file -Algorithm SHA256).Hash
            Save-Download ([pscustomobject]@{ File = 'Demo.exe'; Url = 'https://example.org/Demo.exe'; Sha256 = $sha }) | Should -Be $file
            $dest1 = Join-Path $script:Root 'expand-exe'
            Expand-Package $file $dest1
            Join-Path $dest1 'Demo.exe' | Should -Exist
            $zipSrc = Join-Path $script:Root 'zipsrc\inner'
            New-Item -ItemType Directory -Path $zipSrc -Force | Out-Null
            Set-Content (Join-Path $zipSrc 'Demo.exe') 'x'
            $zip = Join-Path $script:Root 'demo.zip'
            Compress-Archive -Path (Join-Path $script:Root 'zipsrc\inner') -DestinationPath $zip
            $dest2 = Join-Path $script:Root 'expand-zip'
            Expand-Package $zip $dest2
            Join-Path $dest2 'Demo.exe' | Should -Exist
        }
        It 'Set-Junction, Set-Shortcut, Get-ShortcutTarget, Find-AppExe' {
            $ver = Join-Path $AppDir 'Demo-1.0'
            New-Item -ItemType Directory -Path (Join-Path $ver 'bin') -Force | Out-Null
            Set-Content (Join-Path $ver 'bin\Demo.exe') 'x'
            Find-AppExe $script:DemoApp $ver | Should -Match 'bin\\Demo.exe$'
            Find-AppExe $script:DemoApp (Join-Path $AppDir 'fehlt') | Should -BeNullOrEmpty
            $link = Join-Path $AppDir 'Demo'
            Set-Junction $link $ver | Should -BeTrue
            Set-Junction $link $ver | Should -BeTrue
            $real = Join-Path $AppDir 'Echt'
            New-Item -ItemType Directory -Path $real -Force | Out-Null
            Set-Junction $real $ver -WarningAction SilentlyContinue | Should -BeFalse
            Set-Shortcut $script:DemoApp $link
            Get-ShortcutTarget (Join-Path $StartMenu 'Demo.lnk') | Should -Match 'Demo\.exe$'
            Get-ShortcutTarget (Join-Path $StartMenu 'fehlt.lnk') | Should -BeNullOrEmpty
        }
        It 'Move-StagedInstall tauscht, Install-App frisch aus Download-ZIP' {
            $staging = Join-Path $script:Root 'staging1'
            $dest = Join-Path $AppDir 'Demo-1.0'
            New-Item -ItemType Directory -Path $staging, $dest -Force | Out-Null
            Set-Content (Join-Path $dest 'alt.txt') 'alt'
            Set-Content (Join-Path $staging 'Demo.exe') 'neu'
            Move-StagedInstall $staging $dest
            Join-Path $dest 'Demo.exe' | Should -Exist
            Join-Path $dest 'alt.txt' | Should -Not -Exist
            Remove-Item $dest -Recurse -Force
            $zipSrc = Join-Path $script:Root 'installsrc'
            New-Item -ItemType Directory -Path $zipSrc -Force | Out-Null
            Set-Content (Join-Path $zipSrc 'Demo.exe') 'x'
            Compress-Archive -Path (Join-Path $zipSrc 'Demo.exe') -DestinationPath (Join-Path $DownloadDir 'Demo-1.0.zip')
            $state = @{}
            $latest = [pscustomobject]@{ Version = '1.0'; Tag = '1.0'; File = 'Demo-1.0.zip'; Url = 'https://example.org/Demo-1.0.zip'; Sha256 = $null }
            Install-App $script:DemoApp $latest $state
            Join-Path $AppDir 'Demo-1.0\Demo.exe' | Should -Exist
            $state['Demo'].Version | Should -Be '1.0'
            (Get-State)['Demo'].Folder | Should -Be 'Demo-1.0'
        }
        It 'Invoke-PruneCore und Invoke-Prune loeschen alte Versionen ueber Keep' {
            foreach ($v in '0.8', '0.9', '1.0') {
                New-Item -ItemType Directory -Path (Join-Path $AppDir "Demo-$v") -Force | Out-Null
            }
            $state = @{ Demo = [pscustomobject]@{ Version = '1.0'; Folder = 'Demo-1.0'; History = @('Demo-0.8', 'Demo-0.9', 'Demo-1.0') } }
            Invoke-PruneCore @($script:DemoApp) $state
            Join-Path $AppDir 'Demo-0.8' | Should -Not -Exist
            Join-Path $AppDir 'Demo-0.9' | Should -Exist
            Invoke-Prune @($script:DemoApp) $state | Should -BeTrue
            Get-RunLockPath | Should -Not -Exist
        }
        It 'Test-HousekeepingCandidate Alter und Muster' {
            $now = Get-Date
            Test-HousekeepingCandidate 'install-Demo-1.0-x' $now.AddHours(-25) $now | Should -BeTrue
            Test-HousekeepingCandidate 'install-Demo-1.0-x' $now.AddHours(-1) $now | Should -BeFalse
            Test-HousekeepingCandidate 'fremd.txt' $now.AddHours(-25) $now | Should -BeFalse
        }
    }

    Describe 'Git-Ordner und Status' {
        It 'Invoke-Git, Get-ExistingGitFolderInfo, Find-GitFolderCandidates' {
            (Invoke-Git @('--version')).Code | Should -Be 0
            $repo = New-GitRepo (Join-Path $AppDir 'meinrepo')
            & git -C $repo remote add origin https://github.com/o/meinrepo.git
            $info = Get-ExistingGitFolderInfo $repo ''
            $info.Entry.Repo | Should -Be 'o/meinrepo'
            $info.Entry.Branch | Should -Be 'main'
            @(Find-GitFolderCandidates) | Should -Contain $repo
        }
        It 'Get-GitFolderRows aktuell, Update-GitFolder pullt neuen Commit' {
            $src = New-GitRepo (Join-Path $script:Root 'gitsrc')
            $work = Join-Path $script:Root 'gitwork'
            & git clone -q $src $work
            & git -C $work config core.autocrlf false
            & git -C $work checkout -q -- .
            $g = [pscustomobject]@{ Name = 'gitwork'; Repo = $src; Path = $work; Branch = 'main' }
            $script:GitFolders = @($g)
            $rows = @(Get-GitFolderRows 0)
            $rows[0].Status | Should -Be 'aktuell'
            Set-Content (Join-Path $src 'neu.txt') 'neu'
            & git -C $src add .; & git -C $src commit -q -m neu
            $rows2 = @(Get-GitFolderRows 0)
            $rows2[0].Status | Should -Be 'Update' -Because "Neueste: $($rows2[0].Neueste)" 
            Update-GitFolder $g
            Join-Path $work 'neu.txt' | Should -Exist
            $DryRun = $true
            Update-GitFolder ([pscustomobject]@{ Name = 'x'; Repo = $src; Path = (Join-Path $script:Root 'fehlt'); Branch = 'main' })
            Join-Path $script:Root 'fehlt' | Should -Not -Exist
        }
        It 'Show-GitFolders anzeigen und entfernen' {
            $script:GitFolders = @([pscustomobject]@{ Name = 'demo'; Repo = 'o/demo'; Path = 'C:\demo'; Branch = 'main' })
            $script:Answers.Enqueue('-1'); $script:Answers.Enqueue('j')
            $script:Answers.Enqueue(''); $script:Answers.Enqueue('')
            Show-GitFolders
            $script:GitFolders.Count | Should -Be 0
        }
        It 'Get-StatusRows, Write-StatusTable, Invoke-InstallCore leer' {
            $script:GitFolders = @()
            $rows = @(Get-StatusRows @($script:DemoApp) @{})
            $rows[0].Status | Should -Be 'fehlt'
            Write-StatusTable $rows @(1)
            ($script:Out -join ' ') | Should -Match 'Demo'
            Invoke-InstallCore @() @{} | Should -BeTrue
        }
        It 'Start-UpdateLog mit Transcript-Mock, alte Logs weg' {
            $logDir = Join-Path $CacheDir 'logs'
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
            $old = Join-Path $logDir 'update-2020-01.log'
            Set-Content $old 'alt'
            (Get-Item $old).LastWriteTime = (Get-Date).AddDays(-100)
            Start-UpdateLog
            $old | Should -Not -Exist
            $script:TranscriptPath | Should -Match 'update-.*\.log$'
        }
        It 'Clear-Screen, Wait-Enter, Select-Apps' {
            Clear-Screen
            $script:Answers.Enqueue('')
            Wait-Enter
            $rows = @([pscustomobject]@{ Nr = 1; Name = 'Demo'; Installiert = $null; Neueste = '1.0'; Status = 'fehlt'; Quelle = 'online' },
                      [pscustomobject]@{ Nr = 2; Name = 'Zwei'; Installiert = '1.0'; Neueste = '1.0'; Status = 'aktuell'; Quelle = 'online' })
            $script:Answers.Enqueue('a'); $script:Answers.Enqueue('i')
            @(Select-Apps $rows).Count | Should -Be 2
            $script:Answers.Enqueue('z')
            @(Select-Apps $rows).Count | Should -Be 0
        }
        It 'Add-SoftwareInteractive mit API-Mock schreibt apps.local.csv' {
            function Invoke-GitHubApi {
                param([string]$uri)
                if ($uri -match '/releases') {
                    return @([pscustomobject]@{ tag_name = 'v1.0.0'; draft = $false; prerelease = $false
                        assets = @([pscustomobject]@{ name = 'demo-1.0.0-win-x64.zip'; browser_download_url = 'https://example.org/d.zip' }) })
                }
                return [pscustomobject]@{ description = 'Demo App' }
            }
            try {
                $script:Answers.Enqueue(''); $script:Answers.Enqueue('')
                $script:Answers.Enqueue(''); $script:Answers.Enqueue('j')
                $row = Add-SoftwareInteractive 'https://github.com/o/demo'
                $row.Name | Should -Be 'demo'
                Get-Content $LocalList -Raw | Should -Match 'o/demo'
            } finally { Set-Item Function:\Invoke-GitHubApi $script:OrigApi }
        }
        It 'Show-CustomLists anzeigen und entfernen' {
            $script:CustomLists = @('https://example.org/apps.csv')
            $script:Answers.Enqueue('-1'); $script:Answers.Enqueue(''); $script:Answers.Enqueue('')
            Show-CustomLists
            $script:CustomLists.Count | Should -Be 0
        }
    }

    Describe 'Env-Config und Menues' {
        It 'Get-EnvExampleIn, Get-ConfigEditorExe fehlt, Get-EnvSearchRoots, Find-EnvConfigsIn' {
            $dir = Join-Path $script:Root 'envroot\sub'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Set-Content (Join-Path $dir '.env.example') 'A=1'
            Get-EnvExampleIn $dir | Should -Match '\.env\.example$'
            Get-EnvExampleIn $script:Root | Should -BeNullOrEmpty
            (Get-ConfigEditorExe).Problem | Should -Match 'nicht installiert'
            $gitDir = Join-Path $script:Root 'gitenv'
            New-Item -ItemType Directory -Path $gitDir -Force | Out-Null
            $script:GitFolders = @([pscustomobject]@{ Name = 'gitenv'; Repo = 'o/gitenv'; Path = $gitDir; Branch = 'main' })
            $roots = @(Get-EnvSearchRoots @('Demo'))
            @($roots | ForEach-Object { $_.Name }) | Should -Contain 'gitenv'
            @($roots | ForEach-Object { $_.Name }) | Should -Contain 'setup-apps-Config'
            $finds = @(Find-EnvConfigsIn 'envroot' (Join-Path $script:Root 'envroot') (Join-Path $script:Root 'envroot'))
            $finds.Count | Should -Be 1
            $finds[0].HasExample | Should -BeTrue
        }
        It 'Write-EnvConfigFinds, Show-EnvConfigList zurueck, Invoke-MenuConfigEditor' {
            $find = [pscustomobject]@{ Name = 'Demo'; Dir = $AppDir; HasEnv = $false; HasExample = $true
                Example = (Join-Path $AppDir '.env.example'); State = 'nur Beispiel'; Display = $AppDir }
            Write-EnvConfigFinds @($find)
            ($script:Out -join ' ') | Should -Match 'nur Beispiel'
            $script:MenuChoices.Enqueue('z')
            Show-EnvConfigList $false $false '' | Should -BeTrue
            $script:MenuChoices.Enqueue('z'); $script:Answers.Enqueue('')
            Invoke-MenuConfigEditor
            $script:MenuShown | Should -Contain 'ConfigListe'
        }
        It 'Show-StartProgramMenu leer und DryRun-Start' {
            $script:MenuRows = @()
            $script:Answers.Enqueue('')
            Show-StartProgramMenu
            $ver = Join-Path $AppDir 'Demo'
            New-Item -ItemType Directory -Path $ver -Force | Out-Null
            Set-Content (Join-Path $ver 'Demo.exe') 'x'
            $script:MenuRows = @([pscustomobject]@{ Nr = 1; Name = 'Demo'; Installiert = '1.0'; Neueste = '1.0'
                Status = 'aktuell'; Quelle = 'online'; App = $script:DemoApp })
            $script:DryRun = $true
            $script:MenuChoices.Enqueue('1'); $script:Answers.Enqueue('')
            Show-StartProgramMenu
            ($script:HostOut -join ' ') | Should -Match 'DryRun.*Demo\.exe'
        }
        It 'Write-MenuHeader und Update-MenuRows' {
            $script:MenuApps = @($script:DemoApp)
            $script:MenuState = @{}
            Update-MenuRows
            $script:MenuRows[0].Name | Should -Be 'Demo'
            Write-MenuHeader 'Apps'
            ($script:Out -join ' ') | Should -Match 'setup-apps > Apps'
        }
        It 'Invoke-MenuInstall leer und mit DryRun-Zeile' {
            Invoke-MenuInstall @()
            $script:MenuApps = @()
            $row = [pscustomobject]@{ Nr = 1; Name = 'Demo'; Installiert = $null; Neueste = '1.0'
                Status = 'fehlt'; Quelle = 'online'; App = $script:DemoApp
                Latest = [pscustomobject]@{ Version = '1.0'; Tag = '1.0'; File = 'Demo-1.0.zip'; Url = 'https://example.org/Demo-1.0.zip'; Sha256 = $null } }
            $DryRun = $true; $script:DryRun = $true
            $script:Answers.Enqueue('')
            Invoke-MenuInstall @($row)
            ($script:HostOut -join ' ') | Should -Match 'DryRun'
        }
        It 'Invoke-MenuAddSoftware mit ungueltigem Link' {
            $script:Answers.Enqueue('kein-link'); $script:Answers.Enqueue('')
            Invoke-MenuAddSoftware
            ($script:Out -join ' ') | Should -Match 'Kein GitHub-Link'
        }
        It 'Invoke-MenuEditLocal legt Liste an, Editor gemockt, Zeilen neu' {
            Set-Content $RepoList @('Name,Type,Source,AssetPattern,Channel,TagFilter,Exe,Description',
                'Demo,url,https://example.org/Demo-1.0.zip,,stable,,Demo.exe,')
            Invoke-MenuEditLocal
            $LocalList | Should -Exist
            ($script:Started -join ' ') | Should -Match 'notepad'
            $script:MenuRows[0].Name | Should -Be 'Demo'
        }
        It 'Invoke-MenuConfigure mit FirstStart-Antworten' {
            Save-Config $AppDir '' @() @()
            $script:Answers.Enqueue('lokal'); $script:Answers.Enqueue(''); $script:Answers.Enqueue('')
            Invoke-MenuConfigure
            $script:MenuExit | Should -BeTrue
        }
        It 'Alle Untermenues gehen mit z zurueck, Einstellungen toggelt DryRun' {
            $script:MenuRows = @(); $script:MenuApps = @()
            $script:MenuChoices.Enqueue('z'); Show-AppsMenu
            $script:MenuChoices.Enqueue('z'); Show-SoftwareMenu
            $script:MenuChoices.Enqueue('1'); $script:MenuChoices.Enqueue('z'); Show-SettingsMenu
            $script:DryRun | Should -BeTrue
            $script:MenuChoices.Enqueue('z'); Show-MaintenanceMenu
            $script:MenuShown | Should -Contain 'Apps'
            $script:MenuShown | Should -Contain 'Wartung'
        }
        It 'Show-Menu startet, zeigt Status, q beendet' {
            $script:MenuChoices.Enqueue('q')
            Show-Menu @($script:DemoApp) @{}
            $script:MenuShown | Should -Contain 'Haupt'
            $script:MenuRows[0].Status | Should -Be 'fehlt'
        }
    }

    Describe 'Coverage-Guard' {
        It 'jede AST-Funktion kommt in den Tests vor, keine Ausnahmen' {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
            $funcs = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
                ForEach-Object { $_.Name } | Select-Object -Unique)
            $funcs.Count | Should -BeGreaterThan 140
            # Embedded ConsoleMenu getrennt ausweisen: 9 Funktionen zwischen den Markern
            $text = Get-Content $script:ScriptFile -Raw
            $embedded = [regex]::Matches($text, '(?ms)BEGIN embedded.*?END embedded')[0].Value
            $embeddedFuncs = @([regex]::Matches($embedded, '(?m)^function ([A-Za-z-]+)') | ForEach-Object { $_.Groups[1].Value })
            $embeddedFuncs.Count | Should -Be 9
            foreach ($n in $embeddedFuncs) { $funcs | Should -Contain $n }
            # Ausnahmen: keine. Die 4 Funktionen im Updater-String (Log, Copy-Retry,
            # Enter-ApplyLock, Get-InstalledVersion) sind keine AST-Funktionen und
            # laufen im Start-SelfApply-Integrationstest in Robustness.Tests.ps1.
            $allowlist = @{}
            $testText = (Get-ChildItem (Join-Path $PSScriptRoot '*.Tests.ps1') |
                ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n"
            $missing = @($funcs | Where-Object { -not $allowlist.ContainsKey($_) -and $testText -notmatch ('\b' + [regex]::Escape($_) + '\b') })
            $missing | Should -BeNullOrEmpty -Because "Funktionen ohne Test: $($missing -join ', ')"
        }
    }
}
