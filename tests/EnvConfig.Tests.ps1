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
}
