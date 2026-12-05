# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

#requires -Version 5.1

<#
.SYNOPSIS
    Grava, em JSON, o que a janela do WinForge desenha: as cores dos dois temas, os ícones de traço, a escala de tamanhos
    e o desenho do ícone.

.DESCRIPTION
    O Brand Kit (tools/brand-kit/build.py) lê este JSON, e não uma cópia das cores ou dos ícones: o que vai para o kit é
    sempre o que está no GuiDesign.psm1.

.PARAMETER Destination
    O arquivo a gravar. Sem ele, o JSON sai na tela.
#>
[CmdletBinding()]
param (
    [string]$Destination
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

Import-Module (Join-Path $root "modules/Core.psm1") -Force -DisableNameChecking -WarningAction SilentlyContinue
$design = Import-Module (Join-Path $root "modules/GuiDesign.psm1") -Force -DisableNameChecking -WarningAction SilentlyContinue -PassThru

function ConvertTo-SortedTable {
    param ($Table)

    $sorted = [ordered]@{}
    foreach ($key in @($Table.Keys | Sort-Object)) { $sorted[[string]$key] = $Table[$key] }
    return $sorted
}

# Os ícones ficam numa tabela do módulo, sem função que devolva todos: lidos no escopo dele.
$icons = & $design { $script:WinForgeIcons }

$data = [ordered]@{
    Palettes = [ordered]@{
        Light = ConvertTo-SortedTable (Get-WinForgePalette -Name "Light")
        Dark  = ConvertTo-SortedTable (Get-WinForgePalette -Name "Dark")
    }
    Icons    = ConvertTo-SortedTable $icons
    TypeRamp = ConvertTo-SortedTable (Get-WinForgeTypeRamp -Scale 1.0)
    Logo     = Get-WinForgeLogoDrawing
}

$json = $data | ConvertTo-Json -Depth 6

if ([string]::IsNullOrWhiteSpace($Destination)) { return $json }

[System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($Destination), $json + "`n", (New-Object System.Text.UTF8Encoding($false)))
