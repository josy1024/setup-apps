# GitFolders in der Config: Save/Load-Roundtrip und Reparatur kaputter
# String-Eintraege aus dem ConvertTo-Json-Depth-Bug (bis 1.9.0).
Describe 'GitFolders Config' {
    BeforeAll {
        $script:ScriptFile = (Resolve-Path (Join-Path $PSScriptRoot '..\Setup-Apps.ps1')).Path
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptFile, [ref]$null, [ref]$null)
        $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
            ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
        function Show-SafeColorText { param([string]$Text, [string]$Color, $Segments, [switch]$NoNewline) }
    }

    BeforeEach {
        $script:Root = Join-Path ([IO.Path]::GetTempPath()) ('sa-gitcfg-' + [guid]::NewGuid().ToString('N'))
        $ConfigDir = $script:Root
        $ConfigFile = Join-Path $script:Root 'setup-apps.config.json'
        $script:SchemaVersion = 1
        $script:ConfigSchemaTooNew = $false
        New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
    }

    AfterEach { Remove-Item $script:Root -Recurse -Force -ErrorAction SilentlyContinue }

    Describe 'Save-Config / Read-Config Roundtrip' {
        It 'ein GitFolder bleibt echtes Objekt, kein String' {
            $g = [pscustomobject]@{ Name = 'prusaslicer-lua'; Repo = 'josy1024/prusaslicer-lua'; Path = '$env:APPDATA\PrusaSlicer3-dev\lua'; Branch = 'main' }
            Save-Config 'C:\Setup\app' 'lokal' @('https://example.org/apps.csv') @($g)
            $raw = Get-Content $ConfigFile -Raw
            $raw | Should -Not -Match '@\{Name='
            $cfg = Read-Config
            @($cfg.GitFolders).Count | Should -Be 1
            $cfg.GitFolders[0].Name | Should -Be 'prusaslicer-lua'
            $cfg.GitFolders[0].Repo | Should -Be 'josy1024/prusaslicer-lua'
            $cfg.GitFolders[0].Path | Should -Be '$env:APPDATA\PrusaSlicer3-dev\lua'
            $cfg.GitFolders[0].Branch | Should -Be 'main'
            @($cfg.CustomLists)[0] | Should -Be 'https://example.org/apps.csv'
        }

        It 'mehrere GitFolders und leere Liste gehen' {
            $a = [pscustomobject]@{ Name = 'a'; Repo = 'o/a'; Path = 'C:\a'; Branch = 'main' }
            $b = [pscustomobject]@{ Name = 'b'; Repo = 'o/b'; Path = 'C:\b'; Branch = 'dev' }
            Save-Config 'C:\Setup\app' 'lokal' @() @($a, $b)
            $cfg = Read-Config
            @($cfg.GitFolders).Count | Should -Be 2
            $cfg.GitFolders[1].Branch | Should -Be 'dev'
            Save-Config 'C:\Setup\app' 'lokal' @() @()
            @((Read-Config).GitFolders).Count | Should -Be 0
        }

        It 'Save ohne GitFolders-Parameter erhaelt vorhandene Eintraege' {
            $g = [pscustomobject]@{ Name = 'a'; Repo = 'o/a'; Path = 'C:\a'; Branch = 'main' }
            Save-Config 'C:\Setup\app' 'lokal' @() @($g)
            Save-Config 'C:\Setup\app' 'lokal'
            (Read-Config).GitFolders[0].Repo | Should -Be 'o/a'
        }
    }

    Describe 'Repair-GitFolderEntry' {
        It 'kaputter String-Eintrag wird wieder Objekt' {
            $r = Repair-GitFolderEntry '@{Name=prusaslicer-lua; Repo=josy1024/prusaslicer-lua; Path=$env:APPDATA\PrusaSlicer3-dev\lua; Branch=main}'
            $r.Name | Should -Be 'prusaslicer-lua'
            $r.Repo | Should -Be 'josy1024/prusaslicer-lua'
            $r.Path | Should -Be '$env:APPDATA\PrusaSlicer3-dev\lua'
            $r.Branch | Should -Be 'main'
        }

        It 'Reihenfolge egal, Semikolon im Pfad bleibt' {
            $r = Repair-GitFolderEntry '@{Path=C:\a;b\lua; Branch=dev; Repo=o/r; Name=x}'
            $r.Path | Should -Be 'C:\a;b\lua'
            $r.Branch | Should -Be 'dev'
            $r.Name | Should -Be 'x'
        }

        It 'fehlender Name/Branch bekommt Defaults' {
            $r = Repair-GitFolderEntry '@{Repo=josy1024/prusaslicer-lua; Path=C:\lua}'
            $r.Name | Should -Be 'prusaslicer-lua'
            $r.Branch | Should -Be 'main'
        }

        It 'unparsbar bleibt unveraendert, Objekt bleibt Objekt' {
            Repair-GitFolderEntry 'kaputt' | Should -Be 'kaputt'
            Repair-GitFolderEntry '@{Name=ohne-repo}' | Should -Be '@{Name=ohne-repo}'
            $o = [pscustomobject]@{ Name = 'a'; Repo = 'o/a'; Path = 'C:\a'; Branch = 'main' }
            (Repair-GitFolderEntry $o).Repo | Should -Be 'o/a'
        }

        It 'Read-Config repariert, Save schreibt dann echte Objekte' {
            $json = '{"schema":1,"AppDir":"C:\\Setup\\app","ListUrl":"lokal","CustomLists":[],"GitFolders":["@{Name=prusaslicer-lua; Repo=josy1024/prusaslicer-lua; Path=$env:APPDATA\\PrusaSlicer3-dev\\lua; Branch=main}"]}'
            Set-Content $ConfigFile $json -Encoding UTF8
            $cfg = Read-Config
            $cfg.GitFolders[0].Repo | Should -Be 'josy1024/prusaslicer-lua'
            Save-Config $cfg.AppDir $cfg.ListUrl @($cfg.CustomLists) @($cfg.GitFolders)
            (Get-Content $ConfigFile -Raw) | Should -Not -Match '@\{Name='
            (Read-Config).GitFolders[0].Path | Should -Be '$env:APPDATA\PrusaSlicer3-dev\lua'
        }

        It 'unparsbarer Eintrag geht beim Save nicht verloren' {
            $json = '{"schema":1,"AppDir":"C:\\Setup\\app","ListUrl":"lokal","CustomLists":[],"GitFolders":["kaputt"]}'
            Set-Content $ConfigFile $json -Encoding UTF8
            Save-Config 'C:\Setup\app' 'lokal' @() @() -WarningAction SilentlyContinue
            @((Read-Config -WarningAction SilentlyContinue).GitFolders)[0] | Should -Be 'kaputt'
        }
    }
}
