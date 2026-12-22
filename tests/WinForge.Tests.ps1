# SPDX-License-Identifier: GPL-3.0-only
# Pester 5 tests run by .github/workflows/ci.yml. Locally: Invoke-Pester -Path tests

BeforeAll {
    $root = Split-Path -Parent $PSScriptRoot

    # The msgid values of a .po or .pot file, with the continuation lines joined, as written in the file.
    function Get-PoMessageIds([string]$Path) {
        $ids = New-Object 'System.Collections.Generic.HashSet[string]'
        $current = $null
        foreach ($line in [System.IO.File]::ReadAllLines($Path, [System.Text.Encoding]::UTF8)) {
            if ($line -match '^msgid "(.*)"$') {
                $current = $Matches[1]
            } elseif ($null -ne $current -and $line -match '^"(.*)"$') {
                $current += $Matches[1]
            } else {
                if ($current) { [void]$ids.Add($current) }
                $current = $null
            }
        }
        if ($current) { [void]$ids.Add($current) }
        return , $ids
    }
}

Describe 'Translations' {
    It 'lang/<Language>.po has every text from tools/WinForge.pot' -ForEach @(
        @{ Language = 'en' }
        @{ Language = 'es' }
    ) {
        $template = Get-PoMessageIds (Join-Path $root 'tools/WinForge.pot')
        $translation = Get-PoMessageIds (Join-Path $root "lang/$Language.po")
        $missing = @($template | Where-Object { -not $translation.Contains($_) })

        $template.Count | Should -BeGreaterThan 0
        $missing.Count | Should -Be 0 -Because ("these texts are missing: " + (($missing | Select-Object -First 5) -join ' | '))
    }
}

Describe 'Catalog' {
    It 'catalog/catalog.json is valid JSON with Format and Version' {
        $catalog = Get-Content -LiteralPath (Join-Path $root 'catalog/catalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json

        $catalog.Format | Should -Be 'WinForge.Catalog'
        $catalog.Version | Should -Not -BeNullOrEmpty
    }
}
