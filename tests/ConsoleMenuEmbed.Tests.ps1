BeforeAll {
    $script:Text = (Get-Content -Raw (Join-Path $PSScriptRoot '..\Setup-Apps.ps1')).TrimStart([char]0xFEFF) -replace "`r`n", "`n"
    $script:Begin = '# === BEGIN embedded RelaxedIT.ConsoleMenu (source: josy1024/RelaxedIT src/RelaxedIT.ConsoleMenu) - do not edit here, run tools/Sync-ConsoleMenu.ps1 ==='
    $script:End = '# === END embedded RelaxedIT.ConsoleMenu ==='
}

Describe 'Embedded RelaxedIT.ConsoleMenu' {
    It 'markers exist exactly once' {
        ([regex]::Matches($script:Text, [regex]::Escape($script:Begin))).Count | Should -Be 1
        ([regex]::Matches($script:Text, [regex]::Escape($script:End))).Count | Should -Be 1
    }
    It 'embedded-sha256 matches region body' {
        $pattern = '(?s)' + [regex]::Escape($script:Begin) + "`n# embedded-sha256: ([0-9a-f]{64})`n(.*?)`n" + [regex]::Escape($script:End)
        ($script:Text -match $pattern) | Should -BeTrue
        $declared = $Matches[1]
        $body = $Matches[2]
        $actual = [BitConverter]::ToString(
            [Security.Cryptography.SHA256]::Create().ComputeHash(
                [Text.Encoding]::UTF8.GetBytes($body))).Replace('-', '').ToLower()
        $actual | Should -Be $declared
    }
    It 'region carries menu and colors, no module export' {
        $script:Text | Should -Match 'function Invoke-CursorMenu'
        $script:Text | Should -Match 'function Show-SafeColorText'
        $script:Text | Should -Not -Match 'Export-ModuleMember'
    }
}
