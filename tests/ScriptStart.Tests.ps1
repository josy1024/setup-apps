# Regression: [switch]$Config kollidierte mit $config = Read-Config (1.9.1 Startfehler).
# PowerShell-Variablen sind case-insensitiv, typisierte Parameter bleiben typisiert.
BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot '..\Setup-Apps.ps1'
    $tokens = $null; $errors = $null
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
    $script:ParseErrors = @($errors)
}

Describe 'ScriptStart Parameter-Kollisionen' {
    It 'Setup-Apps.ps1 parst ohne Fehler' {
        $script:ParseErrors.Count | Should -Be 0
    }

    It 'kein typisierter Parameter wird auf Skript-Ebene mit fremdem Wert ueberschrieben' {
        $params = @{}
        foreach ($p in $script:Ast.ParamBlock.Parameters) {
            $type = $p.StaticType.Name
            if ($type -in @('SwitchParameter', 'Int32')) { $params[$p.Name.VariablePath.UserPath.ToLower()] = $type }
        }
        $bad = @()
        foreach ($stmt in $script:Ast.EndBlock.Statements) {
            if ($stmt -isnot [System.Management.Automation.Language.AssignmentStatementAst]) { continue }
            $left = $stmt.Left
            if ($left -isnot [System.Management.Automation.Language.VariableExpressionAst]) { continue }
            $name = $left.VariablePath.UserPath.ToLower()
            if ($params.ContainsKey($name)) { $bad += $name }
        }
        $bad | Should -BeNullOrEmpty
    }

    It 'CLI-Namen -Config und -ConfigDir bleiben als Alias erhalten' {
        $aliases = @()
        foreach ($p in $script:Ast.ParamBlock.Parameters) {
            foreach ($attr in $p.Attributes) {
                if ($attr.TypeName.Name -eq 'Alias') { $aliases += $attr.PositionalArguments[0].Value }
            }
        }
        $aliases | Should -Contain 'Config'
        $aliases | Should -Contain 'ConfigDir'
    }
}

Describe 'ScriptStart mit vorhandener Config' {
    It 'startet ueber das Config-Lesen hinaus (kein SwitchParameter-Fehler)' {
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('setup-apps-test-' + [guid]::NewGuid().ToString('N'))
        $cfgDir = Join-Path $tmp 'config'; $appDir = Join-Path $tmp 'app'
        New-Item -ItemType Directory -Path $cfgDir, $appDir -Force | Out-Null
        try {
            @{ schema = 1; AppDir = $appDir; ListUrl = ''; CustomLists = @(); GitFolders = @() } |
                ConvertTo-Json -Depth 5 | Set-Content (Join-Path $cfgDir 'setup-apps.config.json') -Encoding UTF8
            $old = $env:SETUP_APPS_CONFIG_DIR
            $env:SETUP_APPS_CONFIG_DIR = $cfgDir
            try {
                $exe = (Get-Process -Id $PID).Path
                # -AddGit ohne -GitPath: bricht erst nach dem Config-Lesen mit klarer Meldung ab
                $out = & $exe -NoProfile -File $script:ScriptPath -AddGit 'josy1024/prusaslicer-lua' -LocalOnly -AllowElevated 2>&1 | Out-String
                $code = $LASTEXITCODE
            } finally { $env:SETUP_APPS_CONFIG_DIR = $old }
            $out | Should -Not -Match 'SwitchParameter'
            $out | Should -Match 'AddGit braucht'
            $code | Should -Be 1
        } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
