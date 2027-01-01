# Robustness: Parameter duerfen nicht mit internen Variablen kollidieren.
# 1.9.1: [switch]$Config vs $config = Read-Config -> Startfehler bei jedem Start.
# PowerShell ist case-insensitiv und typisierte Parameter bleiben typisiert.
BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot '..\Setup-Apps.ps1'
    $tokens = $null; $errors = $null
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
    $script:Params = @{}
    foreach ($p in $script:Ast.ParamBlock.Parameters) {
        $aliases = @()
        foreach ($attr in $p.Attributes) {
            if ($attr.TypeName.Name -eq 'Alias') { $aliases += $attr.PositionalArguments[0].Value }
        }
        $script:Params[$p.Name.VariablePath.UserPath.ToLower()] = @{
            Name = $p.Name.VariablePath.UserPath; Type = $p.StaticType.Name; Aliases = $aliases
        }
    }
    # Bewusste Top-Level-Wiederverwendung, gleicher Typ, mit Grund:
    $script:AllowTopLevel = @{
        install = 'Normalisierung "A,B" zu Array direkt nach param()'
        appdir  = 'String, Fallback Parameter > Config > Standard'
        listurl = 'String, Fallback Parameter > Config > Standard'
    }
    # Bekannte Funktions-lokale Schatten (eigener Scope, sicher, aber sichtbar):
    $script:AllowFunctionLocal = @('log', 'repo', 'all', 'add', 'appdir', 'branch')

    function Get-Assignments($ast, [bool]$inFunction) {
        $found = @()
        $nodes = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)
        foreach ($node in $nodes) {
            $left = $node.Left
            if ($left -isnot [System.Management.Automation.Language.VariableExpressionAst]) { continue }
            if ($left.VariablePath.IsScript -or $left.VariablePath.IsGlobal) { continue }
            $parent = $node.Parent; $inside = $false
            while ($parent) {
                if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $inside = $true; break }
                $parent = $parent.Parent
            }
            if ($inside -eq $inFunction) { $found += $left.VariablePath.UserPath.ToLower() }
        }
        return @($found | Select-Object -Unique)
    }
    $script:TopLevelAssign = Get-Assignments $script:Ast $false
    $script:FunctionAssign = Get-Assignments $script:Ast $true
}

Describe 'ParameterRobustness Kollisionen' {
    It 'param-Block wird vollstaendig gelesen' {
        $script:Params.Count | Should -BeGreaterThan 20
        $script:Params['configmode'].Aliases | Should -Contain 'Config'
        $script:Params['configdirparam'].Aliases | Should -Contain 'ConfigDir'
    }

    It 'kein Switch/Int-Parameter wird auf Skript-Ebene ueberschrieben' {
        $bad = @($script:TopLevelAssign | Where-Object {
            $script:Params.ContainsKey($_) -and $script:Params[$_].Type -in @('SwitchParameter', 'Int32')
        })
        $bad | Should -BeNullOrEmpty
    }

    It 'Top-Level-Kollisionen nur aus der Allowlist mit Grund' {
        $bad = @($script:TopLevelAssign | Where-Object {
            $script:Params.ContainsKey($_) -and -not $script:AllowTopLevel.ContainsKey($_)
        })
        $bad | Should -BeNullOrEmpty
    }

    It 'neue Funktions-lokale Schatten von Parametern fallen auf' {
        $bad = @($script:FunctionAssign | Where-Object {
            $script:Params.ContainsKey($_) -and $_ -notin $script:AllowFunctionLocal
        })
        $bad | Should -BeNullOrEmpty
    }
}

Describe 'ParameterRobustness Smoke-Start' {
    It 'startet mit vorhandener Config offline, Exit 0, kein SwitchParameter-Fehler' {
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('setup-apps-smoke-' + [guid]::NewGuid().ToString('N'))
        $cfgDir = Join-Path $tmp 'config'; $appDir = Join-Path $tmp 'app'
        New-Item -ItemType Directory -Path $cfgDir, $appDir -Force | Out-Null
        try {
            @{ schema = 1; AppDir = $appDir; ListUrl = ''; CustomLists = @(); GitFolders = @() } |
                ConvertTo-Json -Depth 5 | Set-Content (Join-Path $cfgDir 'setup-apps.config.json') -Encoding UTF8
            $old = $env:SETUP_APPS_CONFIG_DIR
            $env:SETUP_APPS_CONFIG_DIR = $cfgDir
            try {
                $exe = (Get-Process -Id $PID).Path
                $out = & $exe -NoProfile -File $script:ScriptPath -Prune -DryRun -LocalOnly -AllowElevated 2>&1 | Out-String
                $code = $LASTEXITCODE
            } finally { $env:SETUP_APPS_CONFIG_DIR = $old }
            $out | Should -Not -Match 'SwitchParameter'
            $code | Should -Be 0
        } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
