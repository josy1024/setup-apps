# -Config: .env aus .example.env/.env.example kopieren und im json-config-editor öffnen.
Describe 'Config bearbeiten (.env)' {
    BeforeAll {
        $script:ScriptFile = (Resolve-Path (Join-Path $PSScriptRoot '..\\Setup-Apps.ps1')).Path
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
        $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
            ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
        function Show-SafeColorText { param([string]$Text, [string]$Color, $Segments, [switch]$NoNewline) $script:Out += $Text }
    }

    BeforeEach {
        $script:Out = @()
        $DryRun = $false
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('sa-env-' + [guid]::NewGuid().ToString('N'))
        $script:Tools = Join-Path $script:Root 'repo\\tools'
        $script:Cfg = Join-Path $script:Root 'config\\prusaslicer-lua'
        $AppDir = Join-Path $script:Root 'apps'
        New-Item -ItemType Directory -Path $script:Tools, $script:Cfg, $AppDir -Force | Out-Null
    }

    AfterEach { Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

    Describe 'Expand-EnvPathVars' {
        It 'expandiert $env:VAR, ${VAR} und %VAR%' {
            $env:SA_ENV_TEST = 'C:\\ziel'
            Expand-EnvPathVars '$env:SA_ENV_TEST\\tools' | Should -Be 'C:\\ziel\\tools'
            Expand-EnvPathVars '${SA_ENV_TEST}\\tools' | Should -Be 'C:\\ziel\\tools'
            Expand-EnvPathVars '%SA_ENV_TEST%\\tools' | Should -Be 'C:\\ziel\\tools'
            Remove-Item Env:SA_ENV_TEST
        }
    }

    Describe 'Resolve-EnvConfigPath' {
        It 'Beispiel-Datei plus Zielordner: .env entsteht im Zielordner' {
            Set-Content (Join-Path $script:Tools '.env.example') 'A=1'
            $r = Resolve-EnvConfigPath (Join-Path $script:Tools '.env.example') $script:Cfg
            $r.Error | Should -BeNullOrEmpty
            $r.Example | Should -Be (Join-Path $script:Tools '.env.example')
            $r.User | Should -Be (Join-Path $script:Cfg '.env')
        }

        It 'Ordner nur mit .example.env: .env daneben' {
            Set-Content (Join-Path $script:Tools '.example.env') 'A=1'
            $r = Resolve-EnvConfigPath $script:Tools ''
            $r.Example | Should -Be (Join-Path $script:Tools '.example.env')
            $r.User | Should -Be (Join-Path $script:Tools '.env')
        }

        It '.example.env gewinnt gegen .env.example' {
            Set-Content (Join-Path $script:Tools '.example.env') 'A=1'
            Set-Content (Join-Path $script:Tools '.env.example') 'A=2'
            (Resolve-EnvConfigPath $script:Tools '').Example | Should -Be (Join-Path $script:Tools '.example.env')
        }

        It '.env allein geht auch, ohne Beispiel' {
            Set-Content (Join-Path $script:Cfg '.env') 'A=1'
            $r = Resolve-EnvConfigPath (Join-Path $script:Cfg '.env') ''
            $r.Error | Should -BeNullOrEmpty
            $r.Example | Should -BeNullOrEmpty
        }

        It 'beides fehlt: Fehler, nichts angelegt' {
            $r = Resolve-EnvConfigPath $script:Tools $script:Cfg
            $r.Error | Should -Match 'Weder'
            Join-Path $script:Cfg '.env' | Should -Not -Exist
        }

        It 'falsche Datei: Fehler' {
            Set-Content (Join-Path $script:Tools 'config.json') '{}'
            (Resolve-EnvConfigPath (Join-Path $script:Tools 'config.json') '').Error | Should -Match 'Keine .env-Datei'
        }
    }

    Describe 'Get-EnvCopyDecision' {
        It 'kopieren nur, wenn .env fehlt und Beispiel da ist' {
            Get-EnvCopyDecision $true $false | Should -Be 'copy'
            Get-EnvCopyDecision $true $true | Should -Be 'keep'
            Get-EnvCopyDecision $false $true | Should -Be 'keep'
            Get-EnvCopyDecision $false $false | Should -Be 'missing'
        }
    }

    Describe 'Invoke-ConfigEditor' {
        It 'kopiert Beispiel in den Zielordner und startet Editor mit --base/--user' {
            Set-Content (Join-Path $script:Tools '.env.example') 'SAVE_3MF_FOLDER=$env:OneDrive\\3dp'
            $editorDir = Join-Path $AppDir 'json-config-editor'
            New-Item -ItemType Directory -Path $editorDir -Force | Out-Null
            Set-Content (Join-Path $editorDir 'JsonConfigEditor.exe') 'x'
            $script:Started = $null
            function Start-Process { param($FilePath, $ArgumentList) $script:Started = "$FilePath $ArgumentList" }

            Invoke-ConfigEditor (Join-Path $script:Tools '.env.example') $script:Cfg $false | Should -Be $true
            Join-Path $script:Cfg '.env' | Should -Exist
            $script:Started | Should -Match '--base'
            $script:Started | Should -Match '--user'
        }

        It 'vorhandene .env wird nie überschrieben' {
            Set-Content (Join-Path $script:Tools '.env.example') 'A=standard'
            Set-Content (Join-Path $script:Cfg '.env') 'A=meins'
            $editorDir = Join-Path $AppDir 'json-config-editor'
            New-Item -ItemType Directory -Path $editorDir -Force | Out-Null
            Set-Content (Join-Path $editorDir 'JsonConfigEditor.exe') 'x'
            function Start-Process { param($FilePath, $ArgumentList) }

            Invoke-ConfigEditor (Join-Path $script:Tools '.env.example') $script:Cfg $false | Should -Be $true
            (Get-Content (Join-Path $script:Cfg '.env') -Raw).Trim() | Should -Be 'A=meins'
        }

        It 'DryRun kopiert und startet nichts' {
            Set-Content (Join-Path $script:Tools '.env.example') 'A=1'
            $DryRun = $true
            function Start-Process { param($FilePath, $ArgumentList) throw 'darf nicht starten' }

            Invoke-ConfigEditor (Join-Path $script:Tools '.env.example') $script:Cfg $false | Should -Be $false
            Join-Path $script:Cfg '.env' | Should -Not -Exist
        }

        It 'Editor fehlt: klare Meldung mit -Install, Kopie bleibt' {
            Set-Content (Join-Path $script:Tools '.env.example') 'A=1'
            Invoke-ConfigEditor (Join-Path $script:Tools '.env.example') $script:Cfg $false | Should -Be $false
            Join-Path $script:Cfg '.env' | Should -Exist
            ($script:Out -join ' ') | Should -Match '-Install json-config-editor'
        }

        It 'beides fehlt: Fehler und nichts angelegt' {
            Invoke-ConfigEditor $script:Tools $script:Cfg $false | Should -Be $false
            Join-Path $script:Cfg '.env' | Should -Not -Exist
        }
    }
    Describe 'Get-EnvFindState' {
        It 'Zustand aus .env und Beispiel' {
            Get-EnvFindState $true $true | Should -Be 'beides'
            Get-EnvFindState $true $false | Should -Be '.env vorhanden'
            Get-EnvFindState $false $true | Should -Be 'nur Beispiel'
            Get-EnvFindState $false $false | Should -BeNullOrEmpty
        }
    }

    Describe 'Merge-EnvFinds' {
        It 'gleicher Ordner wird ein Eintrag, .example.env gewinnt, Anzeige in $env:-Form' {
            $roots = @{ APPDATA = 'C:\Users\AdmJosy\AppData\Roaming' }
            $dir = 'C:\Users\AdmJosy\AppData\Roaming\PrusaSlicer3-dev\lua\tools'
            $finds = @(
                [pscustomobject]@{ Name = 'prusaslicer-lua'; Dir = $dir; HasEnv = $false; HasExample = $true; Example = "$dir\.env.example" }
                [pscustomobject]@{ Name = 'PrusaSlicer3-dev'; Dir = $dir.ToLower(); HasEnv = $true; HasExample = $true; Example = "$dir\.example.env" }
            )
            $merged = @(Merge-EnvFinds $finds $roots)
            $merged.Count | Should -Be 1
            $merged[0].Name | Should -Be 'prusaslicer-lua'
            $merged[0].State | Should -Be 'beides'
            $merged[0].Example | Should -Match '\.example\.env$'
            $merged[0].Display | Should -Be '$env:APPDATA\PrusaSlicer3-dev\lua\tools'
        }

        It 'verschiedene Ordner bleiben getrennt und sortiert' {
            $finds = @(
                [pscustomobject]@{ Name = 'zeta'; Dir = 'D:\zeta'; HasEnv = $true; HasExample = $false; Example = $null }
                [pscustomobject]@{ Name = 'alpha'; Dir = 'D:\alpha'; HasEnv = $false; HasExample = $true; Example = 'D:\alpha\.env.example' }
            )
            $merged = @(Merge-EnvFinds $finds @{})
            $merged.Count | Should -Be 2
            $merged[0].Name | Should -Be 'alpha'
            $merged[0].State | Should -Be 'nur Beispiel'
            $merged[1].State | Should -Be '.env vorhanden'
            $merged[1].Display | Should -Be 'D:\zeta'
        }
    }

    Describe 'Env-Suche Tiefe und Ausschluss' {
        It 'Tiefe relativ zum Startordner, max. 3 Ebenen' {
            Get-EnvRelativeDepth 'C:\app\Prog' 'C:\app\Prog' | Should -Be 0
            Get-EnvRelativeDepth 'C:\app\Prog' 'C:\app\Prog\tools' | Should -Be 1
            Get-EnvRelativeDepth 'C:\app\Prog' 'C:\app\Prog\a\b\c' | Should -Be 3
            Get-EnvRelativeDepth 'C:\app\Prog' 'C:\app\Anderes' | Should -Be -1
            Test-EnvDepthOk 'C:\app\Prog' 'C:\app\Prog\a\b\c' | Should -Be $true
            Test-EnvDepthOk 'C:\app\Prog' 'C:\app\Prog\a\b\c\d' | Should -Be $false
        }

        It '.git und Cache werden nicht durchsucht' {
            Test-EnvSearchSkip '.git' | Should -Be $true
            Test-EnvSearchSkip 'setup-apps-Cache' | Should -Be $true
            Test-EnvSearchSkip 'tools' | Should -Be $false
        }
    }

    Describe 'Get-EnvConfigFinds' {
        It 'findet Git-Ordner, Junction, APPDATA und setup-apps-Config, aber keine Alt-Version, Cache, .git oder zu tief' {
            $oldAppData = $env:APPDATA
            try {
                # Programm: aktuelle Version ueber Junction, alte Version daneben
                $cur = Join-Path $AppDir 'Prog-2.0'
                $old = Join-Path $AppDir 'Prog-1.0'
                New-Item -ItemType Directory -Path (Join-Path $cur 'tools'), (Join-Path $old 'tools') -Force | Out-Null
                Set-Content (Join-Path $cur 'tools\.env.example') 'A=1'
                Set-Content (Join-Path $old 'tools\.env') 'A=alt'
                New-Item -ItemType Junction -Path (Join-Path $AppDir 'Prog') -Target $cur | Out-Null
                # Cache und .git und zu tief: duerfen nicht auftauchen
                $cache = Join-Path $AppDir 'setup-apps-Cache\lists'
                New-Item -ItemType Directory -Path $cache -Force | Out-Null
                Set-Content (Join-Path $cache '.env') 'A=cache'
                $deep = Join-Path $cur 'a\b\c\d'
                New-Item -ItemType Directory -Path $deep -Force | Out-Null
                Set-Content (Join-Path $deep '.env') 'A=tief'
                # Git-Ordner mit Beispiel in tools, .git daneben
                $repo = Join-Path $script:Root 'lua'
                New-Item -ItemType Directory -Path (Join-Path $repo 'tools'), (Join-Path $repo '.git') -Force | Out-Null
                Set-Content (Join-Path $repo 'tools\.example.env') 'A=1'
                Set-Content (Join-Path $repo '.git\.env') 'A=git'
                $script:GitFolders = @([pscustomobject]@{ Name = 'prusaslicer-lua'; Repo = 'josy1024/prusaslicer-lua'; Path = $repo; Branch = 'main' })
                # %APPDATA%\<Programm> und setup-apps-Config
                $env:APPDATA = Join-Path $script:Root 'appdata'
                New-Item -ItemType Directory -Path (Join-Path $env:APPDATA 'Prog') -Force | Out-Null
                Set-Content (Join-Path $env:APPDATA 'Prog\.env') 'A=1'
                $SharedConfigDir = Join-Path $AppDir 'setup-apps-Config'
                New-Item -ItemType Directory -Path $SharedConfigDir -Force | Out-Null
                Set-Content (Join-Path $SharedConfigDir '.env') 'A=1'
                Set-Content (Join-Path $SharedConfigDir '.env.example') 'A=1'

                $finds = @(Get-EnvConfigFinds @('Prog'))
                $byName = @{}
                foreach ($f in $finds) { $byName["$($f.Name)|$($f.State)"] = $f }
                $byName.ContainsKey('prusaslicer-lua|nur Beispiel') | Should -Be $true
                $byName.ContainsKey('Prog|nur Beispiel') | Should -Be $true
                $byName.ContainsKey('Prog|.env vorhanden') | Should -Be $true
                $byName.ContainsKey('setup-apps-Config|beides') | Should -Be $true
                # genau diese vier: keine Alt-Version, kein Cache, kein .git, nichts zu tiefes
                $finds.Count | Should -Be 4
                ($finds | ForEach-Object { $_.Dir }) -join ' ' | Should -Not -Match 'Prog-1\.0|setup-apps-Cache|\.git|\\a\\b\\c\\d'
            } finally {
                $env:APPDATA = $oldAppData
                $script:GitFolders = @()
            }
        }
    }
}
