BeforeAll {
    # nur die Versionsfunktionen aus dem Skript laden, ohne es auszuführen
    $script = Join-Path $PSScriptRoot '..\Setup-Apps.ps1'
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $script), [ref]$null, [ref]$null)
    $script:SchemaVersion = 1
    $script:SemanticColors = @{ Nav = 'Cyan'; Action = 'Yellow'; Warn = 'Yellow'; Ok = 'Green'; Error = 'Red'; Muted = 'Gray'; Text = 'White' }
    $ast.FindAll({
        $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $args[0].Name -in 'Test-YesAnswer', 'Split-VersionTokens', 'Compare-Version', 'Resolve-ListUrl', 'Test-ShortcutAllowed',
        'Resolve-GitHubRepo', 'Get-PortableAssets', 'ConvertTo-AssetPattern', 'ConvertTo-AppRows', 'Select-PackageAsset', 'Get-SemanticColor', 'Get-PlainText', 'Test-SelfApp', 'Get-SelfUpdaterScript', 'Get-DefaultAppDirFromPath', 'Get-ConfigDirFromEnv', 'Move-MenuSelection', 'Get-SelfInstallDir', 'Test-SamePath', 'Get-ApiCacheName', 'Test-CacheFresh', 'Get-SchemaVersion', 'Test-SchemaSupported', 'Get-InstallStagingPath', 'Test-InstallFolderTrusted', 'Resolve-EnvPath', 'ConvertTo-EnvPath', 'Resolve-GitRepoUrl', 'Get-GitFolderName', 'Get-GitFolderStatus', 'Format-StatusCheckLine'
    }, $true) | ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
}

Describe 'Compare-Version' {
    It '<A> vs <B> = <Expected>' -ForEach @(
        @{ A = '3.0.0-beta1';                B = '3.0.0-beta1';      Expected = 0 }
        @{ A = '3.0.0-alpha15';              B = '3.0.0-beta1';      Expected = -1 }
        @{ A = '3.0.0-beta1';                B = '3.0.0-beta2';      Expected = -1 }
        @{ A = '3.0.0-beta9';                B = '3.0.0-beta10';     Expected = -1 }
        @{ A = '3.0.0-rc1';                  B = '3.0.0';            Expected = -1 }
        @{ A = '3.0.0-beta1';                B = '2.9.8';            Expected = 1 }
        @{ A = '2.9.8';                      B = '2.9.10';           Expected = -1 }
        @{ A = '1.1.4-Windows-x86_64-py311'; B = '26.3';             Expected = -1 }
        @{ A = '26.3';                       B = '26.3.0';           Expected = 0 }
        @{ A = '2021.01';                    B = '2026.11-RC1';      Expected = -1 }
        @{ A = '2026.11-RC0';                B = '2026.11-RC1';      Expected = -1 }
        @{ A = '2026.11-RC1';                B = '2026.11';          Expected = -1 }
        @{ A = '0.5.1';                      B = '0.5.2';            Expected = -1 }
        @{ A = '1.0.0+03d7f23';              B = '1.0.0';            Expected = 0 }
        @{ A = '3.0.0-Beta1';                B = '3.0.0-beta1';      Expected = 0 }
        @{ A = '1.0.0-alpha';                B = '1.0.0-alpha.1';    Expected = -1 }
        @{ A = '1.0.0-alpha.1';              B = '1.0.0-alpha.beta'; Expected = -1 }
        @{ A = '2026.12.09';                 B = '2026.12.16';       Expected = -1 }
    ) {
        Compare-Version $A $B | Should -Be $Expected
        Compare-Version $B $A | Should -Be (-$Expected)
    }
}

Describe 'Resolve-ListUrl' {
    It '<In> -> <Out>' -ForEach @(
        @{ In = 'josy1024/setup-apps'; Out = 'https://raw.githubusercontent.com/josy1024/setup-apps/main/apps.csv' }
        @{ In = 'https://github.com/josy1024/setup-apps'; Out = 'https://raw.githubusercontent.com/josy1024/setup-apps/main/apps.csv' }
        @{ In = 'https://github.com/josy1024/setup-apps.git'; Out = 'https://raw.githubusercontent.com/josy1024/setup-apps/main/apps.csv' }
        @{ In = 'https://github.com/someone/lists/blob/dev/win/apps.csv'; Out = 'https://raw.githubusercontent.com/someone/lists/dev/win/apps.csv' }
        @{ In = 'https://example.org/apps.csv'; Out = 'https://example.org/apps.csv' }
    ) {
        Resolve-ListUrl $In | Should -Be $Out
    }
}

Describe 'Test-ShortcutAllowed' {
    It 'Benutzer ohne -NoShortcut: erlaubt' {
        Test-ShortcutAllowed $false $false | Should -BeTrue
    }
    It 'erhöht (System-Updater): keine Verknüpfungen ins falsche Profil' {
        Test-ShortcutAllowed $true $false | Should -BeFalse
    }
    It '-NoShortcut: keine Verknüpfungen' {
        Test-ShortcutAllowed $false $true | Should -BeFalse
        Test-ShortcutAllowed $true $true | Should -BeFalse
    }
}

Describe 'Parameter -AllowElevated' {
    It 'existiert, -AllowAdmin bleibt Alias' {
        $script = Join-Path $PSScriptRoot '..\Setup-Apps.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $script), [ref]$null, [ref]$null)
        $param = $ast.ParamBlock.Parameters |
            Where-Object { $_.Name.VariablePath.UserPath -eq 'AllowElevated' }
        $param | Should -Not -BeNullOrEmpty
        $aliases = $param.Attributes |
            Where-Object { $_.TypeName.Name -eq 'Alias' } |
            ForEach-Object { $_.PositionalArguments.Value }
        $aliases | Should -Contain 'AllowAdmin'
    }
    It 'Set-ScriptShortcut (Startmenü-Eintrag Setup-Apps Script) existiert' {
        $script = Join-Path $PSScriptRoot '..\Setup-Apps.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $script), [ref]$null, [ref]$null)
        $fn = $ast.FindAll({
            $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $args[0].Name -eq 'Set-ScriptShortcut'
        }, $true)
        $fn.Count | Should -Be 1
        $fn[0].Extent.Text | Should -Match 'Setup-Apps Script\.lnk'
    }
}

Describe 'Resolve-GitHubRepo' {
    It '<In> -> <Out>' -ForEach @(
        @{ In = 'owner/repo'; Out = 'owner/repo' }
        @{ In = 'https://github.com/owner/repo'; Out = 'owner/repo' }
        @{ In = 'https://github.com/owner/repo.git'; Out = 'owner/repo' }
        @{ In = 'https://github.com/owner/repo/releases'; Out = 'owner/repo' }
        @{ In = 'https://github.com/owner/repo/releases/tag/v1.2.3'; Out = 'owner/repo' }
    ) {
        Resolve-GitHubRepo $In | Should -Be $Out
    }
    It 'kein GitHub-Link -> null' {
        Resolve-GitHubRepo 'https://example.org/apps.csv' | Should -BeNullOrEmpty
        Resolve-GitHubRepo '' | Should -BeNullOrEmpty
    }
}

Describe 'Get-PortableAssets' {
    It 'portable Windows-Assets zuerst, Installer und Checksums raus' {
        $assets = @(
            [pscustomobject]@{ name = 'app-1.0-linux-x64.tar.gz' }
            [pscustomobject]@{ name = 'app-1.0-setup.exe' }
            [pscustomobject]@{ name = 'checksums.txt' }
            [pscustomobject]@{ name = 'app-1.0-win-x64.zip' }
            [pscustomobject]@{ name = 'app-1.0.msi' }
        )
        $ok = @(Get-PortableAssets $assets)
        $ok.Count | Should -Be 2
        $ok[0].name | Should -Be 'app-1.0-win-x64.zip'
    }
}

Describe 'ConvertTo-AssetPattern' {
    It 'Version im Dateinamen wird zu .*' {
        ConvertTo-AssetPattern 'audiosynth-0.5.1-win-x64.zip' '0.5.1' | Should -Be 'audiosynth-.*-win-x64\.zip$'
        'audiosynth-0.6.0-win-x64.zip' -match (ConvertTo-AssetPattern 'audiosynth-0.5.1-win-x64.zip' '0.5.1') | Should -BeTrue
    }
    It 'ohne Versionstreffer wird die erste Versionsnummer verallgemeinert' {
        ConvertTo-AssetPattern 'FreeCAD_1.0.0-Windows-x86_64.7z' '26.3' | Should -Be 'FreeCAD_.*-Windows-x86_64\.7z$'
    }
}

Describe 'ConvertTo-AppRows' {
    It 'kaputte Zeilen überspringen, fehlende Spalten reparieren' {
        $csv = "Name,Source`nGood,owner/repo`n,owner/ohne-name`n#Kommentar,owner/x`nOhneSource,`n"
        $rows = @(ConvertTo-AppRows $csv)
        $rows.Count | Should -Be 1
        $rows[0].Name | Should -Be 'Good'
        $rows[0].Type | Should -Be 'github'
        $rows[0].Channel | Should -Be 'stable'
    }
    It 'leer oder Muell -> keine Apps (Cache bleibt gueltig)' {
        @(ConvertTo-AppRows '').Count | Should -Be 0
        @(ConvertTo-AppRows '<html>404</html>').Count | Should -Be 0
    }
}

Describe 'Select-PackageAsset' {
    It 'findet das setup-apps-Paket-ZIP im Release' {
        $assets = @(
            [pscustomobject]@{ name = 'Source code.zip' }
            [pscustomobject]@{ name = 'setup-apps-1.0.0.zip' }
        )
        (Select-PackageAsset $assets).name | Should -Be 'setup-apps-1.0.0.zip'
        Select-PackageAsset @() | Should -BeNullOrEmpty
    }
}

Describe 'RelaxedNight Farben' {
    It 'semantisches Mapping' {
        Get-SemanticColor 'Nav' | Should -Be 'Cyan'
        Get-SemanticColor 'Action' | Should -Be 'Yellow'
        Get-SemanticColor 'Ok' | Should -Be 'Green'
        Get-SemanticColor 'Error' | Should -Be 'Red'
        Get-SemanticColor 'Muted' | Should -Be 'Gray'
        Get-SemanticColor 'Unbekannt' | Should -Be 'White'
    }
    It 'Plaintext bleibt vollstaendig (Farbe ist nur Verstaerker)' {
        $seg = @(@{ Text = '  [1] '; Color = 'Action' }, @{ Text = 'Updates'; Color = 'Text' }, @{ Text = ' (3)'; Color = 'Action' })
        Get-PlainText $seg | Should -Be '  [1] Updates (3)'
    }
}

Describe 'Ja/Nein-Fragen' {
    It "'<A>' ist Ja" -ForEach @(@{ A = 'j' }, @{ A = 'ja' }, @{ A = 'JA ' }, @{ A = 'y' }, @{ A = 'Yes' }, @{ A = 'ok' }) {
        Test-YesAnswer $A | Should -BeTrue
    }
    It "'<A>' ist Nein" -ForEach @(@{ A = 'n' }, @{ A = 'nein' }, @{ A = 'no' }, @{ A = '' }, @{ A = 'jein' }) {
        Test-YesAnswer $A | Should -BeFalse
    }
}

Describe 'Selbst-Update' {
    It 'erkennt nur die eigene CSV-Zeile' {
        Test-SelfApp ([pscustomobject]@{ Name = 'setup-apps'; Source = 'josy1024/setup-apps' }) | Should -BeTrue
        Test-SelfApp ([pscustomobject]@{ Name = 'setup-apps'; Source = 'anderer/setup-apps' }) | Should -BeFalse
        Test-SelfApp ([pscustomobject]@{ Name = 'FreeCAD'; Source = 'josy1024/setup-apps' }) | Should -BeFalse
    }
    It 'Updater wartet, kopiert Paketdateien, startet optional neu' {
        $u = Get-SelfUpdaterScript
        $u | Should -Match 'WaitPid'
        $u | Should -Match 'Setup-Apps\.ps1'
        $u | Should -Match 'Restart'
        $u | Should -Not -Match 'setup-apps\.config\.json'
    }
}

Describe 'Get-DefaultAppDirFromPath' {
    It 'flache Installation: Zielordner ist der Elternordner' {
        Get-DefaultAppDirFromPath 'C:\Setup\app\setup-apps' $false | Should -Be 'C:\Setup\app'
    }
    It 'Versionsordner: Zielordner ist der Elternordner' {
        Get-DefaultAppDirFromPath 'C:\Setup\app\setup-apps-1.1.0' $false | Should -Be 'C:\Setup\app'
    }
    It 'Checkout: Zielordner ist der Elternordner' {
        Get-DefaultAppDirFromPath 'C:\Setup\app\mein-checkout' $true | Should -Be 'C:\Setup\app'
    }
    It 'sonst Skriptordner selbst' {
        Get-DefaultAppDirFromPath 'D:\Tools\portable' $false | Should -Be 'D:\Tools\portable'
    }
}

Describe 'Get-ConfigDirFromEnv' {
    It 'Default ist AppData, nie Programmordner' {
        Get-ConfigDirFromEnv '' 'C:\Users\j\AppData\Roaming' 'C:\Setup\app\setup-apps-Config' $false $false |
            Should -Be 'C:\Users\j\AppData\Roaming\setup-apps'
    }
    It 'existierende Shared-Config gewinnt (elevated Task)' {
        Get-ConfigDirFromEnv '' 'C:\Users\admin\AppData\Roaming' 'C:\Setup\app\setup-apps-Config' $false $true |
            Should -Be 'C:\Setup\app\setup-apps-Config'
    }
    It 'AppData-Config gewinnt gegen Shared' {
        Get-ConfigDirFromEnv '' 'C:\Users\j\AppData\Roaming' 'C:\Setup\app\setup-apps-Config' $true $true |
            Should -Be 'C:\Users\j\AppData\Roaming\setup-apps'
    }
    It 'Override und kein AppData' {
        Get-ConfigDirFromEnv 'D:\cfg' 'C:\x' 'C:\Setup\app\setup-apps-Config' $true $true | Should -Be 'D:\cfg'
        Get-ConfigDirFromEnv '' '' 'C:\Setup\app\setup-apps-Config' $false $false |
            Should -Be 'C:\Setup\app\setup-apps-Config'
    }
}

Describe 'Move-MenuSelection' {
    It 'bewegt und wrapt' {
        Move-MenuSelection 0 7 1 | Should -Be 1
        Move-MenuSelection 6 7 1 | Should -Be 0
        Move-MenuSelection 0 7 -1 | Should -Be 6
        Move-MenuSelection 3 7 -1 | Should -Be 2
    }
    It 'leer bleibt 0' {
        Move-MenuSelection 0 0 1 | Should -Be 0
    }
}

Describe 'Get-SelfInstallDir' {
    It 'Versionsordner wird flach' {
        Get-SelfInstallDir 'C:\Setup\app\setup-apps-1.1.0' | Should -Be 'C:\Setup\app\setup-apps'
    }
    It 'flach bleibt flach' {
        Get-SelfInstallDir 'C:\Setup\app\setup-apps' | Should -Be 'C:\Setup\app\setup-apps'
    }
    It 'anderer Ordner bleibt' {
        Get-SelfInstallDir 'C:\dev\setup-apps' | Should -Be 'C:\dev\setup-apps'
    }
}

Describe 'Test-SamePath' {
    It 'gleich trotz Schreibweise und Slash' {
        Test-SamePath 'C:\Setup\app\FreeCAD\' 'c:\setup\app\freecad' | Should -BeTrue
        Test-SamePath 'C:\Setup\app\FreeCAD-1.0' 'C:\Setup\app\FreeCAD' | Should -BeFalse
        Test-SamePath $null 'C:\x' | Should -BeFalse
    }
}

Describe 'GitHub-API-Cache' {
    It 'Cache-Name ist stabil und dateisicher' {
        $a = Get-ApiCacheName 'https://api.github.com/repos/a/b/releases?per_page=30'
        $a | Should -Be (Get-ApiCacheName 'https://api.github.com/repos/a/b/releases?per_page=30')
        $a | Should -Match '^[0-9a-f]{64}\.json$'
        $a | Should -Not -Be (Get-ApiCacheName 'https://api.github.com/repos/a/c/releases?per_page=30')
    }
    It 'frisch nur innerhalb der TTL' {
        $now = [datetime]'2026-12-22T12:00:00'
        Test-CacheFresh '2026-12-22T11:50:00' $now | Should -BeTrue
        Test-CacheFresh '2026-12-22T11:40:00' $now | Should -BeFalse
        Test-CacheFresh 'kaputt' $now | Should -BeFalse
    }
}

Describe 'Schema-Version' {
    It 'fehlendes schema ist 1 (alte Dateien)' {
        Get-SchemaVersion ([pscustomobject]@{ AppDir = 'C:\Setup\app' }) | Should -Be 1
        Get-SchemaVersion $null | Should -Be 1
    }
    It 'schema wird gelesen' {
        Get-SchemaVersion ([pscustomobject]@{ schema = 1 }) | Should -Be 1
        Get-SchemaVersion ([pscustomobject]@{ schema = 2 }) | Should -Be 2
        Get-SchemaVersion ([pscustomobject]@{ schema = 'kaputt' }) | Should -Be 1
    }
    It 'hoeheres Schema ist nicht unterstuetzt' {
        Test-SchemaSupported 1 | Should -BeTrue
        Test-SchemaSupported 2 | Should -BeFalse
    }
}

Describe 'Transaktionaler Install' {
    It 'Staging liegt unter dem Cache' {
        Get-InstallStagingPath 'C:\Setup\app\setup-apps-Cache' 'FreeCAD' '26.3' 'abc123' |
            Should -Be 'C:\Setup\app\setup-apps-Cache\staging\install-FreeCAD-26.3-abc123'
    }
    It 'Ordner nur mit State-Eintrag vertrauen' {
        Test-InstallFolderTrusted ([pscustomobject]@{ Folder = 'FreeCAD-26.3' }) 'FreeCAD-26.3' | Should -BeTrue
        Test-InstallFolderTrusted ([pscustomobject]@{ Folder = 'FreeCAD-26.2' }) 'FreeCAD-26.3' | Should -BeFalse
        Test-InstallFolderTrusted $null 'FreeCAD-26.3' | Should -BeFalse
    }
}

Describe 'Git-Ordner Pfade' {
    It 'absoluter APPDATA-Pfad wird $env:-Form' {
        $roots = @{ APPDATA = 'C:\Users\AdmJosy\AppData\Roaming'; USERPROFILE = 'C:\Users\AdmJosy' }
        ConvertTo-EnvPath 'C:\Users\AdmJosy\AppData\Roaming\PrusaSlicer3-dev\lua' $roots |
            Should -Be '$env:APPDATA\PrusaSlicer3-dev\lua'
    }
    It '$env:-Form bleibt, fremder Pfad bleibt' {
        ConvertTo-EnvPath '$env:APPDATA\lua' @{} | Should -Be '$env:APPDATA\lua'
        ConvertTo-EnvPath 'D:\repos\lua' @{ APPDATA = 'C:\Users\AdmJosy\AppData\Roaming' } | Should -Be 'D:\repos\lua'
    }
    It 'aufloesen $env: und %NAME%' {
        $envMap = @{ APPDATA = 'C:\Users\AdmJosy\AppData\Roaming' }
        Resolve-EnvPath '$env:APPDATA\PrusaSlicer3-dev\lua' $envMap |
            Should -Be 'C:\Users\AdmJosy\AppData\Roaming\PrusaSlicer3-dev\lua'
        Resolve-EnvPath '%APPDATA%\lua' $envMap | Should -Be 'C:\Users\AdmJosy\AppData\Roaming\lua'
    }
    It 'fehlende Variable wirft klar' {
        { Resolve-EnvPath '$env:GIBTSNICHT_XYZ\lua' @{} } | Should -Throw '*GIBTSNICHT_XYZ*'
    }
}

Describe 'Git-Ordner Status' {
    It 'fehlt / kein Repo / dirty / divergiert / aktuell / Update' {
        Get-GitFolderStatus $false $false $false $null 'abc' $false | Should -Be 'fehlt'
        Get-GitFolderStatus $true $false $false $null 'abc' $false | Should -Be 'FEHLER'
        Get-GitFolderStatus $true $true $true 'abc' 'def' $false | Should -Be 'FEHLER'
        Get-GitFolderStatus $true $true $false 'abc' 'def' $true | Should -Be 'FEHLER'
        Get-GitFolderStatus $true $true $false 'abc' 'abc' $false | Should -Be 'aktuell'
        Get-GitFolderStatus $true $true $false 'abc' 'def' $false | Should -Be 'Update'
        Get-GitFolderStatus $true $true $false 'abc' $null $false | Should -Be 'FEHLER'
    }
    It 'Repo-Normalisierung' {
        Resolve-GitRepoUrl 'josy1024/prusaslicer-lua' | Should -Be 'https://github.com/josy1024/prusaslicer-lua.git'
        Resolve-GitRepoUrl 'https://github.com/josy1024/prusaslicer-lua' | Should -Be 'https://github.com/josy1024/prusaslicer-lua.git'
        Resolve-GitRepoUrl 'https://github.com/josy1024/prusaslicer-lua.git' | Should -Be 'https://github.com/josy1024/prusaslicer-lua.git'
        Resolve-GitRepoUrl 'git@github.com:josy1024/prusaslicer-lua.git' | Should -Be 'git@github.com:josy1024/prusaslicer-lua.git'
        Get-GitFolderName 'josy1024/prusaslicer-lua' | Should -Be 'prusaslicer-lua'
    }
}

Describe 'Format-StatusCheckLine' {
    It '<Apps> Apps, <Repos> Repos' -ForEach @(
        @{ Apps = 0; Repos = 0; Expected = 'Prüfe 0 Apps und 0 GitHub-Repos ...' }
        @{ Apps = 1; Repos = 1; Expected = 'Prüfe 1 App und 1 GitHub-Repo ...' }
        @{ Apps = 6; Repos = 3; Expected = 'Prüfe 6 Apps und 3 GitHub-Repos ...' }
        @{ Apps = 1; Repos = 0; Expected = 'Prüfe 1 App und 0 GitHub-Repos ...' }
        @{ Apps = 0; Repos = 1; Expected = 'Prüfe 0 Apps und 1 GitHub-Repo ...' }
    ) {
        Format-StatusCheckLine $Apps $Repos | Should -Be $Expected
    }
}
