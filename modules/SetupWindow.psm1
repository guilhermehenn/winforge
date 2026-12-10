# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# A janela do instalador (WinForge.Setup.ps1): instalar, atualizar, desinstalar e o andamento da atualização com um
# clique. Três partes:
# - as telas, como dados (Get-WinForgeSetup*Screen): o que cada uma diz e que botões tem, já traduzido. Sem WPF: tudo
#   pode ser conferido fora do Windows;
# - o visual (Get-WinForgeSetupLook) e a conversão de uma tela no que a janela mostra (ConvertTo-WinForgeSetupView):
#   ícones, cores e botões, com as cores e a escala de texto da janela principal (GuiDesign.psm1);
# - a janela em si (Start-WinForgeSetupWindow), numa thread STA à parte. O instalador continua fazendo o trabalho na
#   thread dele e só troca a tela (Show-WinForgeSetupScreen) e espera a resposta (Wait-WinForgeSetupAnswer). Se a janela
#   não abre (sem WPF, ou um erro ao montá-la), quem chama segue no console.

# Por que a última janela não abriu (Get-WinForgeSetupWindowFailure).
$script:WinForgeSetupWindowFailure = ""

# ---------------------------------------------------------------------------
# Telas
# ---------------------------------------------------------------------------

# Os desenhos que não estão em GuiDesign.psm1: o círculo vazio de um passo que ainda não começou e o de um passo em
# andamento (o círculo com um ponto no meio). Mesma caixa de 24 e mesmo traço dos outros ícones.
$script:WinForgeSetupIcons = @{
    "pending" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z"
    "running" = "M 12 20.5 A 8.5 8.5 0 1 1 12 3.5 A 8.5 8.5 0 1 1 12 20.5 Z M 12 12 L 12.01 12"
}


function New-WinForgeSetupScreen {
    <#
    Uma tela da janela do instalador. Kind diz o ícone do alto: Confirm, Wait, Progress e Info não têm; Done (verde),
    Warning (âmbar) e Error (vermelho) têm. Details: linhas @{ Label; Value } num cartão; Options: caixas de marcação
    @{ Id; Label; Hint; Checked }; Notice: uma faixa @{ Level = Info|Warning|Error; Text }; Steps: a lista do andamento
    @{ Text; State = Pending|Running|Done|Warning|Error; Detail }; Note: uma linha discreta no fim. Primary: o botão da
    direita @{ Text; Style = Accent|Danger|Standard }; Close: o da esquerda (e o Esc), @{ Text }. DefaultButton diz qual
    responde ao Enter. Busy: a janela não fecha (o trabalho está no meio). Progress: -1 sem barra, 0 a 1 o andamento;
    Indeterminate, a barra que corre.
    #>
    param (
        [ValidateSet("Confirm", "Wait", "Progress", "Done", "Warning", "Error", "Info")][string]$Kind = "Info",
        [string]$Title = "",
        [string]$Text = "",
        [string]$Version = "",
        [object[]]$Details = @(),
        [object[]]$Options = @(),
        [hashtable]$Notice = $null,
        [object[]]$Steps = @(),
        [string]$Note = "",
        [hashtable]$Primary = $null,
        [hashtable]$Close = $null,
        [ValidateSet("Primary", "Close", "")][string]$DefaultButton = "Primary",
        [double]$Progress = -1,
        [switch]$Indeterminate,
        [switch]$Busy
    )

    return @{
        Kind          = $Kind
        Title         = $Title
        Text          = $Text
        Version       = $Version
        Details       = @($Details | Where-Object { $null -ne $_ })
        Options       = @($Options | Where-Object { $null -ne $_ })
        Notice        = $Notice
        Steps         = @($Steps | Where-Object { $null -ne $_ })
        Note          = $Note
        Primary       = $Primary
        Close         = $Close
        DefaultButton = $DefaultButton
        Progress      = $Progress
        Indeterminate = [bool]$Indeterminate
        Busy          = [bool]$Busy
    }
}


function Get-WinForgeSetupVersionLabel {
    # "Versão 5.0" no alto da janela ("" sem versão).
    param ([string]$Build = "")

    if ([string]::IsNullOrWhiteSpace($Build)) { return "" }

    return (Get-WinForgeText 'Versão {0}' "$Build")
}


function ConvertTo-WinForgeSetupSentence {
    # As linhas que a desinstalação devolve ("atalhos removidos") começam com minúscula, para o console; na lista da
    # janela, cada uma é uma frase: a primeira letra em maiúscula.
    param ([AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) { return "" }

    return ($Text.Substring(0, 1).ToUpper([System.Globalization.CultureInfo]::CurrentCulture) + $Text.Substring(1))
}


function Get-WinForgeSetupInstallSteps {
    <#
    Os passos da instalação, na ordem da tela de andamento: os arquivos, a entrada em Configurações > Aplicativos, os
    atalhos e o monitor com a manutenção agendada. Done: quantos já terminaram (o seguinte está em andamento);
    Problems: @{ <índice> = "o aviso" } nos que terminaram com um aviso; Failed: o índice do passo que falhou (-1 nenhum).
    #>
    param (
        [int]$Done = 0,
        [hashtable]$Problems = @{},
        [hashtable]$Notes = @{},
        [int]$Failed = -1
    )

    $names = @(
        (Get-WinForgeText 'Arquivos do programa'),
        (Get-WinForgeText 'Configurações > Aplicativos'),
        (Get-WinForgeText 'Atalhos'),
        (Get-WinForgeText 'Monitor e manutenção agendada')
    )

    $steps = @()

    for ($i = 0; $i -lt $names.Count; $i++) {
        $state = $(if ($i -eq $Failed) { "Error" } elseif ($i -lt $Done) { $(if ($Problems.ContainsKey($i)) { "Warning" } else { "Done" }) } elseif ($i -eq $Done -and $Failed -lt 0) { "Running" } else { "Pending" })
        $detail = $(if ($Problems.ContainsKey($i)) { [string]$Problems[$i] } elseif ($Notes.ContainsKey($i)) { [string]$Notes[$i] } else { "" })
        $steps += @{ Text = $names[$i]; State = $state; Detail = $detail }
    }

    return $steps
}


function Get-WinForgeSetupConfirmScreen {
    <#
    A primeira tela do instalador aberto da pasta extraída: o que vai acontecer, a pasta e a versão, e o atalho na Área
    de Trabalho (só na primeira instalação: numa atualização, o que já existe continua). Mode: o de
    Get-WinForgeSetupInstallMode.
    #>
    param (
        [ValidateSet("Install", "Update", "Reinstall", "Downgrade")][string]$Mode = "Install",
        [string]$Build = "",
        [string]$Current = "",
        [string]$Root = "",
        [bool]$OfferDesktop = $true
    )

    $details = @(@{ Label = (Get-WinForgeText 'Pasta'); Value = $Root })
    $options = @()
    $notice = $null
    $default = "Primary"
    $style = "Accent"

    switch ($Mode) {
        "Update" {
            $title = Get-WinForgeText 'Atualizar o WinForge'
            $text = Get-WinForgeText 'Da versão {0} para a {1}. Os dados e os ajustes do WinForge continuam.' "$Current" "$Build"
            $button = Get-WinForgeText 'Atualizar'
        }
        "Reinstall" {
            $title = Get-WinForgeText 'Reinstalar o WinForge'
            $text = Get-WinForgeText 'A versão {0} já está instalada. Instalar de novo troca os arquivos do programa pelos desta pasta; os dados e os ajustes continuam.' "$Build"
            $button = Get-WinForgeText 'Reinstalar'
        }
        "Downgrade" {
            $title = Get-WinForgeText 'Instalar uma versão anterior'
            $text = Get-WinForgeText 'Esta pasta tem a versão {0}.' "$Build"
            $notice = @{ Level = "Warning"; Text = (Get-WinForgeText 'A pasta já tem uma versão mais nova ({0}).' "$Current") }
            $button = Get-WinForgeText 'Instalar a {0} mesmo assim' "$Build"
            $default = "Close"
            $style = "Standard"
        }
        default {
            $title = Get-WinForgeText 'Instalar o WinForge'
            $text = Get-WinForgeText 'Ele fica no Menu Iniciar e em Configurações > Aplicativos, de onde também se desinstala.'
            $button = Get-WinForgeText 'Instalar'
            if ($OfferDesktop) { $options += @{ Id = "Desktop"; Label = (Get-WinForgeText 'Criar um atalho na Área de Trabalho'); Checked = $true } }
        }
    }

    return (New-WinForgeSetupScreen -Kind Confirm -Title $title -Text $text -Version (Get-WinForgeSetupVersionLabel -Build $Build) -Details $details `
            -Options $options -Notice $notice -Primary @{ Text = $button; Style = $style } -Close @{ Text = (Get-WinForgeText 'Cancelar') } -DefaultButton $default)
}


function Get-WinForgeSetupWaitScreen {
    # O WinForge desta pasta está aberto: a tela espera ele fechar e segue sozinha.
    param (
        [string]$Title = "",
        [string]$Build = ""
    )

    return (New-WinForgeSetupScreen -Kind Wait -Title $Title -Text (Get-WinForgeText 'Continua sozinho assim que o WinForge fechar.') -Version (Get-WinForgeSetupVersionLabel -Build $Build) `
            -Notice @{ Level = "Warning"; Text = (Get-WinForgeText 'O WinForge está aberto. Feche a janela (ou o menu) do WinForge para continuar.') } `
            -Close @{ Text = (Get-WinForgeText 'Cancelar') } -DefaultButton Close -Indeterminate)
}


function Get-WinForgeSetupProgressScreen {
    # O andamento da instalação: a lista de passos e a barra. A janela não fecha enquanto isso.
    param (
        [ValidateSet("Install", "Update", "Reinstall", "Downgrade")][string]$Mode = "Install",
        [string]$Build = "",
        [object[]]$Steps = @()
    )

    $title = switch ($Mode) {
        "Update" { Get-WinForgeText 'Atualizando o WinForge' }
        "Reinstall" { Get-WinForgeText 'Reinstalando o WinForge' }
        default { Get-WinForgeText 'Instalando o WinForge' }
    }

    $done = @($Steps | Where-Object { $_.State -in @("Done", "Warning") }).Count
    $value = $(if ($Steps.Count -gt 0) { [double]$done / [double]$Steps.Count } else { 0.0 })

    return (New-WinForgeSetupScreen -Kind Progress -Title $title -Version (Get-WinForgeSetupVersionLabel -Build $Build) -Steps $Steps -Progress $value -DefaultButton "" -Busy)
}


function Get-WinForgeSetupInstallResultScreen {
    <#
    O fim da instalação. Outcome: o de Install-WinForgePackage (Ok, Reason, ErrorText, RollbackFailed, BackupFolder,
    Warnings). Steps: a lista final. Source e Root: a pasta extraída, que já pode ser apagada quando não é a instalada.
    Current: a versão que estava instalada (com um erro, ela continua). OpenNow: a caixa "Abrir o WinForge agora" (só
    quando deu certo).
    #>
    param (
        [ValidateSet("Install", "Update", "Reinstall", "Downgrade")][string]$Mode = "Install",
        [Parameter(Mandatory)]$Outcome,
        [string]$Build = "",
        [string]$Current = "",
        [string]$Root = "",
        [string]$Source = "",
        [object[]]$Steps = @()
    )

    $version = Get-WinForgeSetupVersionLabel -Build $Build

    if (-not $Outcome.Ok) {
        $title = $(if ($Mode -eq "Update") { (Get-WinForgeText 'Não foi possível atualizar') } else { (Get-WinForgeText 'Não foi possível instalar') })

        # O título já diz que não deu: o texto é o motivo, como frase, e o que ficou.
        $text = [string]$Outcome.ErrorText
        $reason = ([string]$Outcome.Reason).Trim().TrimEnd('.')

        if ($reason) {
            $text = (ConvertTo-WinForgeSetupSentence -Text $reason) + "."
            if ($Outcome.RollbackFailed) { $text += " " + (Get-WinForgeText 'Alguns arquivos não voltaram sozinhos. A cópia dos arquivos anteriores está em {0}.' "$($Outcome.BackupFolder)") }
            elseif ($Current) { $text += " " + (Get-WinForgeText 'Nada mudou: o WinForge continua na versão {0}.' "$Current") }
        }

        return (New-WinForgeSetupScreen -Kind Error -Title $title -Text $text -Version $version -Steps $Steps `
                -Primary @{ Text = (Get-WinForgeText 'Fechar'); Style = "Accent" } -DefaultButton Primary)
    }

    $title = switch ($Mode) {
        "Update" { Get-WinForgeText 'WinForge atualizado' }
        "Reinstall" { Get-WinForgeText 'WinForge reinstalado' }
        default { Get-WinForgeText 'WinForge instalado' }
    }

    $text = $(if ($Mode -eq "Update" -or $Mode -eq "Downgrade") { (Get-WinForgeText 'Agora na versão {0}.' "$Build") } else { (Get-WinForgeText 'Ele está no Menu Iniciar e em Configurações > Aplicativos.') })
    $note = ""

    if ($Source -and $Root -and -not (Test-WinForgePathInside -Path $Source -Folder $Root)) {
        $note = Get-WinForgeText 'A pasta extraída do zip já pode ser apagada: {0}' "$Source"
    }

    # Warnings: @{ <passo> = "aviso" } (Install-WinForgePackage); vazio, o visto verde.
    $warnings = $Outcome.Warnings
    $count = $(if ($warnings -is [System.Collections.IDictionary]) { $warnings.Count } else { @($warnings | Where-Object { $_ }).Count })
    $kind = $(if ($count -gt 0) { "Warning" } else { "Done" })

    return (New-WinForgeSetupScreen -Kind $kind -Title $title -Text $text -Version $version -Steps $Steps -Note $note `
            -Options @(@{ Id = "OpenNow"; Label = (Get-WinForgeText 'Abrir o WinForge agora'); Checked = $true }) `
            -Primary @{ Text = (Get-WinForgeText 'Concluir'); Style = "Accent" } -DefaultButton Primary)
}


function Get-WinForgeSetupUninstallScreen {
    # A pergunta da desinstalação: o que sai, a pasta, a versão, o aviso dos ajustes e os dados (desmarcado).
    param (
        [string]$Root = "",
        [string]$Build = "",
        [string]$DataFolder = ""
    )

    return (New-WinForgeSetupScreen -Kind Confirm -Title (Get-WinForgeText 'Desinstalar o WinForge') `
            -Text (Get-WinForgeText 'Os arquivos do programa, os atalhos, o monitor na bandeja e a manutenção agendada saem deste PC.') `
            -Version (Get-WinForgeSetupVersionLabel -Build $Build) -Details @(@{ Label = (Get-WinForgeText 'Pasta'); Value = $Root }) `
            -Notice @{ Level = "Info"; Text = (Get-WinForgeText 'Os ajustes do Windows que o WinForge aplicou continuam. Para voltar ao que era antes, use Ajustes do Windows > Desfazer ajustes do WinForge antes de desinstalar.') } `
            -Options @(@{ Id = "RemoveData"; Label = (Get-WinForgeText 'Apagar também os dados do WinForge'); Hint = (Get-WinForgeText 'Históricos, relatórios, logs e backups em {0}' "$DataFolder"); Checked = $false }) `
            -Primary @{ Text = (Get-WinForgeText 'Desinstalar'); Style = "Danger" } -Close @{ Text = (Get-WinForgeText 'Cancelar') } -DefaultButton Close)
}


function Get-WinForgeSetupUninstallingScreen {
    param ([string]$Build = "")

    return (New-WinForgeSetupScreen -Kind Progress -Title (Get-WinForgeText 'Desinstalando o WinForge') -Version (Get-WinForgeSetupVersionLabel -Build $Build) -DefaultButton "" -Indeterminate -Busy)
}


function Get-WinForgeSetupUninstallResultScreen {
    # O fim da desinstalação: o que saiu (com o visto) e o que não saiu (com o aviso). Outcome: o de Uninstall-WinForge.
    param (
        [Parameter(Mandatory)]$Outcome,
        [string]$Build = ""
    )

    $steps = @()
    foreach ($step in @($Outcome.Steps)) { if ($step) { $steps += @{ Text = (ConvertTo-WinForgeSetupSentence -Text ([string]$step)); State = "Done"; Detail = "" } } }
    foreach ($problem in @($Outcome.Problems)) { if ($problem) { $steps += @{ Text = (ConvertTo-WinForgeSetupSentence -Text ([string]$problem)); State = "Warning"; Detail = "" } } }

    if ($Outcome.Ok) {
        return (New-WinForgeSetupScreen -Kind Done -Title (Get-WinForgeText 'WinForge desinstalado') -Version (Get-WinForgeSetupVersionLabel -Build $Build) -Steps $steps `
                -Primary @{ Text = (Get-WinForgeText 'Fechar'); Style = "Accent" } -DefaultButton Primary)
    }

    return (New-WinForgeSetupScreen -Kind Warning -Title (Get-WinForgeText 'Desinstalado em parte') -Text (Get-WinForgeText 'O que não saiu está na lista.') `
            -Version (Get-WinForgeSetupVersionLabel -Build $Build) -Steps $steps -Primary @{ Text = (Get-WinForgeText 'Fechar'); Style = "Accent" } -DefaultButton Primary)
}


function Get-WinForgeSetupNotInstalledScreen {
    # Desinstalar de uma pasta sem o WinForge: nada a fazer, só o Fechar.
    param ([string]$Root = "")

    return (New-WinForgeSetupScreen -Kind Warning -Title (Get-WinForgeText 'Nada para desinstalar') -Text (Get-WinForgeText 'Não há um WinForge nesta pasta: {0}' "$Root") `
            -Primary @{ Text = (Get-WinForgeText 'Fechar'); Style = "Accent" } -DefaultButton Primary)
}


function Get-WinForgeSetupInstalledHereScreen {
    # O instalador aberto da própria pasta instalada: não há o que instalar; dali, só desinstalar.
    param (
        [string]$Root = "",
        [string]$Build = ""
    )

    return (New-WinForgeSetupScreen -Kind Info -Title (Get-WinForgeText 'O WinForge já está instalado') `
            -Text (Get-WinForgeText 'Para atualizar, use Sobre o WinForge > Verificar nova versão.') -Version (Get-WinForgeSetupVersionLabel -Build $Build) `
            -Details @(@{ Label = (Get-WinForgeText 'Pasta'); Value = $Root }) `
            -Primary @{ Text = (Get-WinForgeText 'Desinstalar'); Style = "Danger" } -Close @{ Text = (Get-WinForgeText 'Fechar') } -DefaultButton Close)
}


function Get-WinForgeSetupElevationScreen {
    # O Windows recusou o pedido de Administrador (Não no aviso): dá para pedir de novo.
    param (
        [switch]$Uninstall,
        [string]$Build = ""
    )

    $text = $(if ($Uninstall) { (Get-WinForgeText 'Desinstalar o WinForge pede a permissão de Administrador, e o pedido do Windows foi recusado.') } else { (Get-WinForgeText 'Instalar o WinForge pede a permissão de Administrador, e o pedido do Windows foi recusado.') })

    return (New-WinForgeSetupScreen -Kind Warning -Title (Get-WinForgeText 'Precisa do Administrador') -Text $text -Version (Get-WinForgeSetupVersionLabel -Build $Build) `
            -Primary @{ Text = (Get-WinForgeText 'Pedir de novo'); Style = "Accent" } -Close @{ Text = (Get-WinForgeText 'Fechar') } -DefaultButton Primary)
}


function Get-WinForgeSetupErrorScreen {
    # Um erro inesperado do instalador (Text já é a frase com o motivo).
    param (
        [string]$Text = "",
        [string]$Build = ""
    )

    return (New-WinForgeSetupScreen -Kind Error -Title (Get-WinForgeText 'O instalador encontrou um erro') -Text $Text -Version (Get-WinForgeSetupVersionLabel -Build $Build) `
            -Primary @{ Text = (Get-WinForgeText 'Fechar'); Style = "Accent" } -DefaultButton Primary)
}


function Get-WinForgeSetupUpdatingScreen {
    # A atualização com um clique (WinForge.Setup.ps1 -Update): enquanto os arquivos são trocados, sem botões. O WinForge
    # abre de novo sozinho no fim. To: a versão nova.
    param ([string]$To = "")

    $text = $(if ($To) { (Get-WinForgeText 'Para a versão {0}. Ele abre de novo sozinho em instantes.' "$To") } else { (Get-WinForgeText 'Ele abre de novo sozinho em instantes.') })

    return (New-WinForgeSetupScreen -Kind Progress -Title (Get-WinForgeText 'Atualizando o WinForge') -Text $text -Version (Get-WinForgeSetupVersionLabel -Build $To) -DefaultButton "" -Indeterminate -Busy)
}


# ---------------------------------------------------------------------------
# Visual
# ---------------------------------------------------------------------------

function Get-WinForgeSetupLook {
    <#
    O visual da janela, como na janela principal: o tema (o escolhido em Sobre o WinForge ou o do Windows; com o
    contraste alto ligado, as cores do sistema, SystemColors de Get-WinForgeHighContrastPalette), os pincéis
    (<Chave>Brush = "#cor"), os tamanhos da escala do Windows 11 multiplicados pelo tamanho do texto do Windows, o tamanho
    da janela (que cresce com o texto, até 1,6 vez) e as animações (desligadas com os efeitos do Windows desligados).
    Compact: a janela menor da atualização com um clique.
    #>
    param (
        [string]$Preference = "System",
        [string]$SystemTheme = "Light",
        [bool]$HighContrast = $false,
        [hashtable]$SystemColors = $null,
        [double]$TextScale = 1.0,
        [bool]$Animate = $true,
        [switch]$Compact
    )

    if ($HighContrast -and $null -ne $SystemColors) {
        $name = "Contrast"
        $palette = Get-WinForgeHighContrastPalette -Colors $SystemColors
        $dark = Test-WinForgeSetupDarkColor -Hex ([string]$SystemColors.Window)
    }
    else {
        $name = Resolve-WinForgeTheme -Preference $Preference -SystemTheme $SystemTheme
        $palette = Get-WinForgePalette -Name $name
        $dark = ($name -eq "Dark")
    }

    $brushes = @{}
    foreach ($key in @($palette.Keys)) { $brushes["$($key)Brush"] = [string]$palette[$key] }

    if ($TextScale -lt 1.0 -or $TextScale -gt 2.25) { $TextScale = 1.0 }

    $type = Get-WinForgeTypeRamp -Scale $TextScale
    $lines = Get-WinForgeLineRamp -Scale $TextScale
    $sizes = @{}
    foreach ($key in @("Caption", "Body", "BodyLarge", "Subtitle", "Title")) { $sizes["$($key)Size"] = [double]$type[$key] }
    $sizes["BodyLineHeight"] = [double]$lines.Body
    $sizes["CaptionLineHeight"] = [double]$lines.Caption

    # Na janela menor, o título no tamanho dos diálogos do Windows 11 (o subtítulo da escala).
    if ($Compact) { $sizes["TitleSize"] = $sizes["SubtitleSize"] }

    $grow = [Math]::Min([Math]::Max($TextScale, 1.0), 1.6)
    $width = $(if ($Compact) { 460 } else { 580 })
    $height = $(if ($Compact) { 260 } else { 560 })

    return @{
        Theme   = $name
        Dark    = [bool]$dark
        Brushes = $brushes
        Sizes   = $sizes
        Width   = [double][Math]::Round($width * [Math]::Min($grow, 1.4))
        Height  = [double][Math]::Round($height * $grow)
        Animate = [bool]$Animate
    }
}


function Test-WinForgeSetupDarkColor {
    # Uma cor "#RRGGBB" escura: com o contraste alto preto, a barra de título também fica escura.
    param ([string]$Hex = "")

    if ($Hex -notmatch '^#([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})([0-9A-Fa-f]{2})$') { return $false }

    $r = [Convert]::ToInt32($Matches[1], 16)
    $g = [Convert]::ToInt32($Matches[2], 16)
    $b = [Convert]::ToInt32($Matches[3], 16)

    return ((0.299 * $r + 0.587 * $g + 0.114 * $b) -lt 128)
}


function Read-WinForgeSetupLook {
    <#
    Lê o que o visual pede no Windows (o tema dos aplicativos, o contraste alto e as cores do sistema, o tamanho do texto
    e os efeitos de animação) e devolve Get-WinForgeSetupLook. Precisa do WPF carregado (Start-WinForgeSetupWindow o
    carrega antes).
    #>
    param ([switch]$Compact)

    $preference = "System"
    try { $preference = Get-WinForgeThemePreference } catch { $preference = "System" }

    $systemTheme = "Light"

    try {
        $value = Get-ItemPropertyValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "AppsUseLightTheme" -ErrorAction Stop
        if ([int]$value -eq 0) { $systemTheme = "Dark" }
    }
    catch {
        $systemTheme = "Light"
    }

    $scale = $null
    try { $scale = Get-ItemPropertyValue -Path "HKCU:\Software\Microsoft\Accessibility" -Name "TextScaleFactor" -ErrorAction Stop } catch { $scale = $null }

    $contrast = $false
    $colors = $null
    $animate = $true

    try { $contrast = [bool][System.Windows.SystemParameters]::HighContrast } catch { $contrast = $false }
    try { $animate = [bool][System.Windows.SystemParameters]::ClientAreaAnimation } catch { $animate = $true }

    if ($contrast) {
        try {
            $toHex = { param ($color) "#{0:X2}{1:X2}{2:X2}" -f $color.R, $color.G, $color.B }
            $colors = @{
                Window        = (& $toHex ([System.Windows.SystemColors]::WindowColor))
                WindowText    = (& $toHex ([System.Windows.SystemColors]::WindowTextColor))
                Highlight     = (& $toHex ([System.Windows.SystemColors]::HighlightColor))
                HighlightText = (& $toHex ([System.Windows.SystemColors]::HighlightTextColor))
                HotTrack      = (& $toHex ([System.Windows.SystemColors]::HotTrackColor))
            }
        }
        catch {
            $contrast = $false
        }
    }

    return (Get-WinForgeSetupLook -Preference $preference -SystemTheme $systemTheme -HighContrast $contrast -SystemColors $colors `
            -TextScale (Get-WinForgeTextScale -Value $scale) -Animate $animate -Compact:$Compact)
}


function Get-WinForgeSetupIconData {
    # O desenho de um ícone da janela do instalador: os dois daqui (pending, running) e os de GuiDesign.psm1.
    param ([Parameter(Mandatory)][string]$Name)

    if ($script:WinForgeSetupIcons.ContainsKey($Name)) { return [string]$script:WinForgeSetupIcons[$Name] }

    return (Get-WinForgeIconData -Name $Name)
}


function ConvertTo-WinForgeSetupView {
    <#
    O que a janela mostra para uma tela (New-WinForgeSetupScreen): o ícone do alto e a cor dele, a faixa com as cores do
    nível, cada passo com o ícone do estado, a barra e os botões com o estilo do XAML (PrimaryButton, DangerButton ou
    PillButton) e qual responde ao Enter. As cores vão como nomes de pincel (OkBrush...), que a janela troca com o tema.
    Assim a janela só aplica o que recebe, e tudo isto pode ser conferido fora do Windows.
    #>
    param ([Parameter(Mandatory)][hashtable]$Screen)

    $icon = switch ([string]$Screen.Kind) {
        "Done" { @{ Data = (Get-WinForgeSetupIconData -Name "check-circle"); Brush = "OkBrush" } }
        "Warning" { @{ Data = (Get-WinForgeSetupIconData -Name "warning"); Brush = "WarnBrush" } }
        "Error" { @{ Data = (Get-WinForgeSetupIconData -Name "error-circle"); Brush = "BadBrush" } }
        default { $null }
    }

    $notice = $null

    if ($null -ne $Screen.Notice -and [string]$Screen.Notice.Text) {
        $notice = switch ([string]$Screen.Notice.Level) {
            "Warning" { @{ Data = (Get-WinForgeSetupIconData -Name "warning"); Brush = "WarnBrush"; Back = "WarnSoftBrush"; Line = "WarnLineBrush" } }
            "Error" { @{ Data = (Get-WinForgeSetupIconData -Name "error-circle"); Brush = "BadBrush"; Back = "BadSoftBrush"; Line = "BadLineBrush" } }
            default { @{ Data = (Get-WinForgeSetupIconData -Name "info"); Brush = "AccentTextBrush"; Back = "AccentCardBrush"; Line = "AccentLineBrush" } }
        }
        $notice.Text = [string]$Screen.Notice.Text
    }

    $steps = @()

    foreach ($step in @($Screen.Steps)) {
        $look = switch ([string]$step.State) {
            "Running" { @{ Icon = "running"; Brush = "AccentTextBrush"; Strong = $true; Text = "TextBrush" } }
            "Done" { @{ Icon = "check-circle"; Brush = "OkBrush"; Strong = $false; Text = "TextBrush" } }
            "Warning" { @{ Icon = "warning"; Brush = "WarnBrush"; Strong = $false; Text = "TextBrush" } }
            "Error" { @{ Icon = "error-circle"; Brush = "BadBrush"; Strong = $true; Text = "TextBrush" } }
            default { @{ Icon = "pending"; Brush = "DimBrush"; Strong = $false; Text = "MutedBrush" } }
        }

        $steps += @{ Data = (Get-WinForgeSetupIconData -Name $look.Icon); Brush = $look.Brush; TextBrush = $look.Text; Strong = [bool]$look.Strong; Text = [string]$step.Text; Detail = [string]$step.Detail }
    }

    $primary = $null

    if ($null -ne $Screen.Primary -and [string]$Screen.Primary.Text) {
        $style = switch ([string]$Screen.Primary.Style) { "Danger" { "DangerButton" } "Standard" { "PillButton" } default { "PrimaryButton" } }
        $primary = @{ Text = [string]$Screen.Primary.Text; Style = $style; IsDefault = ($Screen.DefaultButton -eq "Primary") }
    }

    $close = $null
    if ($null -ne $Screen.Close -and [string]$Screen.Close.Text) { $close = @{ Text = [string]$Screen.Close.Text; IsDefault = ($Screen.DefaultButton -eq "Close") } }

    $focus = $(if ($Screen.DefaultButton -eq "Primary" -and $null -ne $primary) { "Primary" } elseif ($Screen.DefaultButton -eq "Close" -and $null -ne $close) { "Close" } elseif ($null -ne $primary) { "Primary" } elseif ($null -ne $close) { "Close" } else { "" })

    $progress = @{ Visible = ($Screen.Indeterminate -or $Screen.Progress -ge 0); Indeterminate = [bool]$Screen.Indeterminate; Value = $(if ($Screen.Progress -ge 0) { [Math]::Round([Math]::Min([double]$Screen.Progress, 1.0) * 100.0, 1) } else { 0.0 }) }

    return @{
        # Na barra de título e na de tarefas: o título da tela, com o nome do programa quando ele não está nela.
        WindowTitle = $(if (-not [string]$Screen.Title) { "WinForge" } elseif ([string]$Screen.Title -match 'WinForge') { [string]$Screen.Title } else { "$($Screen.Title) - WinForge" })
        Version     = [string]$Screen.Version
        Icon        = $icon
        Title       = [string]$Screen.Title
        Text        = [string]$Screen.Text
        Details     = @($Screen.Details | ForEach-Object { @{ Label = [string]$_.Label; Value = [string]$_.Value } })
        Options     = @($Screen.Options | ForEach-Object { @{ Id = [string]$_.Id; Label = [string]$_.Label; Hint = [string]$_.Hint; Checked = [bool]$_.Checked } })
        Notice      = $notice
        Steps       = $steps
        Progress    = $progress
        Note        = [string]$Screen.Note
        Primary     = $primary
        Close       = $close
        Focus       = $focus
        Busy        = [bool]$Screen.Busy
    }
}


# ---------------------------------------------------------------------------
# A janela
# ---------------------------------------------------------------------------

# O corpo da janela, numa thread STA própria (Start-WinForgeSetupWindow). Recebe o estado compartilhado (Sync) e o que
# não muda (Context: o XAML, o ícone, os pincéis, os tamanhos e o tamanho da janela). Mostra Sync.View a cada Revision
# nova, grava em Sync.Reply o botão apertado (Answer "primary" ou "close", também o X e o Esc), as caixas (Options) e a
# tela em que ele foi apertado (For, a Revision dela), e fecha quando Sync.Shutdown fica verdadeiro. Com Sync.Busy, o X e
# o Esc não fecham. Sem módulos: só o WPF.
$script:WinForgeSetupWindowUi = {
    param ($Sync, $Context)

    try {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

        [xml]$xaml = [string]$Context.Xaml
        $window = [System.Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))

        # Um recurso vai ao WPF como o objeto de verdade, como em Set-GuiResource (WinForge.Gui.ps1): pelo indexador, o
        # PowerShell entregaria o embrulho (PSObject) de um objeto criado pelo New-Object, e o WPF o recusa ao aplicar o
        # recurso ("'#FF171A1C' is not a valid value for property 'Background'"), e a janela não abre.
        $setResource = {
            param ([string]$Key, $Value)

            if ($null -ne $Value) { $Value = $Value.psobject.BaseObject }
            $window.Resources[$Key] = $Value
        }

        foreach ($key in @($Context.Brushes.Keys)) {
            $brush = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString([string]$Context.Brushes[$key]))
            $brush.Freeze()
            & $setResource $key $brush
        }

        foreach ($key in @($Context.Sizes.Keys)) { & $setResource $key ([double]$Context.Sizes[$key]) }

        # A fonte da janela principal: a Segoe UI Variable do Windows 11, quando o WPF a tem com o peso de verdade (um peso
        # que o WPF engrossasse sozinho ficaria borrado); senão, a Segoe UI.
        $faces = @{ "UiFont" = @("Segoe UI Variable Text", [System.Windows.FontWeights]::SemiBold); "DisplayFont" = @("Segoe UI Variable Display", [System.Windows.FontWeights]::Bold) }

        foreach ($key in @($faces.Keys)) {
            try {
                foreach ($family in [System.Windows.Media.Fonts]::SystemFontFamilies) {
                    if ([string]$family.Source -ne $faces[$key][0]) { continue }

                    foreach ($face in $family.GetTypefaces()) {
                        if ($face.Weight -eq $faces[$key][1] -and $face.Style -eq [System.Windows.FontStyles]::Normal -and -not $face.IsBoldSimulated) {
                            & $setResource $key (New-Object System.Windows.Media.FontFamily ($faces[$key][0]))
                            break
                        }
                    }
                }
            }
            catch {
                Write-Verbose "Fonte: $($_.Exception.Message)"
            }
        }

        # O tamanho: o que o texto do Windows pede, sem passar da área de trabalho da tela.
        $area = [System.Windows.SystemParameters]::WorkArea
        $window.Width = [Math]::Min([double]$Context.Width, $area.Width - 24)
        $window.Height = [Math]::Min([double]$Context.Height, $area.Height - 24)

        # O ícone, lido para a memória (funciona com qualquer caractere no caminho).
        if ([string]$Context.IconPath -and (Test-Path -LiteralPath ([string]$Context.IconPath) -PathType Leaf)) {
            try {
                $stream = New-Object System.IO.MemoryStream (, [System.IO.File]::ReadAllBytes([string]$Context.IconPath))
                $decoder = [System.Windows.Media.Imaging.BitmapDecoder]::Create($stream, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
                if ($decoder.Frames.Count -gt 0) { $window.Icon = $decoder.Frames[0] }
            }
            catch {
                Write-Verbose "Ícone: $($_.Exception.Message)"
            }
        }

        $el = @{}
        foreach ($name in @("HeaderVersion", "StatusIcon", "StatusPath", "TitleText", "BodyText", "DetailsCard", "DetailsRows", "OptionsPanel", "NoticeBorder",
                "NoticeLine", "NoticePath", "NoticeText", "StepsPanel", "Progress", "NoteText", "Footer", "PrimaryButton", "CloseButton", "BodyScroll")) {
            $el[$name] = $window.FindName($name)
            if ($null -eq $el[$name]) { throw "SetupWindow.xaml: $name" }
        }

        # O título e o texto mudam a cada tela: o leitor de tela os lê de novo (.NET 4.7.1 ou mais novo; sem ele, nada muda).
        try {
            [System.Windows.Automation.AutomationProperties]::SetLiveSetting($el.TitleText, [System.Windows.Automation.AutomationLiveSetting]::Assertive)
            [System.Windows.Automation.AutomationProperties]::SetLiveSetting($el.BodyText, [System.Windows.Automation.AutomationLiveSetting]::Polite)
        }
        catch {
            Write-Verbose "Leitor de tela: $($_.Exception.Message)"
        }

        $script:Checks = @{}
        $script:Seen = -1
        $script:Geometry = @{}
        $script:FocusTarget = $null

        $newIcon = {
            # Um ícone de traço na caixa de 24, no tamanho e no pincel pedidos (o traço fica com 1,5 px na tela).
            param ([string]$Data, [string]$Brush, [double]$Size)

            if (-not $script:Geometry.ContainsKey($Data)) {
                $geometry = [System.Windows.Media.Geometry]::Parse($Data)
                $geometry.Freeze()
                $script:Geometry[$Data] = $geometry
            }

            $path = New-Object System.Windows.Shapes.Path
            $path.Data = $script:Geometry[$Data]
            $path.StrokeThickness = 36.0 / $Size
            $path.StrokeStartLineCap = "Round"
            $path.StrokeEndLineCap = "Round"
            $path.StrokeLineJoin = "Round"
            $path.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, $Brush)

            $canvas = New-Object System.Windows.Controls.Canvas
            $canvas.Width = 24
            $canvas.Height = 24
            [void]$canvas.Children.Add($path)

            $box = New-Object System.Windows.Controls.Viewbox
            $box.Width = $Size
            $box.Height = $Size
            $box.Child = $canvas
            $box.IsHitTestVisible = $false
            $box.VerticalAlignment = "Top"
            return $box
        }

        $newText = {
            param ([string]$Text, [string]$Size, [string]$Brush, [bool]$Strong)

            $block = New-Object System.Windows.Controls.TextBlock
            $block.Text = $Text
            $block.TextWrapping = "Wrap"
            $block.SetResourceReference([System.Windows.Controls.TextBlock]::FontSizeProperty, $Size)
            $block.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $Brush)
            if ($Strong) { $block.FontWeight = [System.Windows.FontWeights]::SemiBold }
            return $block
        }

        $show = {
            # Aplica uma vista (ConvertTo-WinForgeSetupView) à janela.
            param ($View)

            $window.Title = [string]$View.WindowTitle
            $el.HeaderVersion.Text = [string]$View.Version
            $el.HeaderVersion.Visibility = $(if ([string]$View.Version) { "Visible" } else { "Collapsed" })

            if ($null -ne $View.Icon) {
                $el.StatusPath.Data = [System.Windows.Media.Geometry]::Parse([string]$View.Icon.Data)
                $el.StatusPath.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, [string]$View.Icon.Brush)
                $el.StatusIcon.Visibility = "Visible"
            }
            else {
                $el.StatusIcon.Visibility = "Collapsed"
            }

            $el.TitleText.Text = [string]$View.Title
            $el.BodyText.Text = [string]$View.Text
            $el.BodyText.Visibility = $(if ([string]$View.Text) { "Visible" } else { "Collapsed" })

            $el.DetailsRows.Children.Clear()

            foreach ($row in @($View.Details)) {
                $grid = New-Object System.Windows.Controls.Grid
                $grid.Margin = New-Object System.Windows.Thickness (0, 3, 0, 3)
                $first = New-Object System.Windows.Controls.ColumnDefinition
                $first.Width = New-Object System.Windows.GridLength (1, [System.Windows.GridUnitType]::Auto)
                $second = New-Object System.Windows.Controls.ColumnDefinition
                $second.Width = New-Object System.Windows.GridLength (1, [System.Windows.GridUnitType]::Star)
                [void]$grid.ColumnDefinitions.Add($first)
                [void]$grid.ColumnDefinitions.Add($second)

                $label = & $newText ([string]$row.Label) "BodySize" "MutedBrush" $false
                $label.Margin = New-Object System.Windows.Thickness (0, 0, 16, 0)
                $label.MinWidth = 72
                $value = & $newText ([string]$row.Value) "BodySize" "TextBrush" $false
                [System.Windows.Controls.Grid]::SetColumn($value, 1)
                [void]$grid.Children.Add($label)
                [void]$grid.Children.Add($value)
                [void]$el.DetailsRows.Children.Add($grid)
            }

            $el.DetailsCard.Visibility = $(if (@($View.Details).Count -gt 0) { "Visible" } else { "Collapsed" })

            $el.OptionsPanel.Children.Clear()
            $script:Checks = @{}

            foreach ($option in @($View.Options)) {
                $content = New-Object System.Windows.Controls.StackPanel
                [void]$content.Children.Add((& $newText ([string]$option.Label) "BodySize" "TextBrush" $false))
                if ([string]$option.Hint) { [void]$content.Children.Add((& $newText ([string]$option.Hint) "CaptionSize" "MutedBrush" $false)) }

                $box = New-Object System.Windows.Controls.CheckBox
                $box.Style = $window.FindResource("ListCheckBox")
                $box.Content = $content
                $box.IsChecked = [bool]$option.Checked
                [System.Windows.Automation.AutomationProperties]::SetName($box, [string]$option.Label)
                [void]$el.OptionsPanel.Children.Add($box)
                $script:Checks[[string]$option.Id] = $box
            }

            $el.OptionsPanel.Visibility = $(if (@($View.Options).Count -gt 0) { "Visible" } else { "Collapsed" })

            if ($null -ne $View.Notice) {
                $el.NoticeBorder.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, [string]$View.Notice.Back)
                $el.NoticeLine.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, [string]$View.Notice.Line)
                $el.NoticePath.Data = [System.Windows.Media.Geometry]::Parse([string]$View.Notice.Data)
                $el.NoticePath.SetResourceReference([System.Windows.Shapes.Shape]::StrokeProperty, [string]$View.Notice.Brush)
                $el.NoticeText.Text = [string]$View.Notice.Text
                $el.NoticeBorder.Visibility = "Visible"
            }
            else {
                $el.NoticeBorder.Visibility = "Collapsed"
            }

            $el.StepsPanel.Children.Clear()

            foreach ($step in @($View.Steps)) {
                $grid = New-Object System.Windows.Controls.Grid
                $grid.Margin = New-Object System.Windows.Thickness (0, 4, 0, 4)
                $first = New-Object System.Windows.Controls.ColumnDefinition
                $first.Width = New-Object System.Windows.GridLength (1, [System.Windows.GridUnitType]::Auto)
                $second = New-Object System.Windows.Controls.ColumnDefinition
                $second.Width = New-Object System.Windows.GridLength (1, [System.Windows.GridUnitType]::Star)
                [void]$grid.ColumnDefinitions.Add($first)
                [void]$grid.ColumnDefinitions.Add($second)

                $icon = & $newIcon ([string]$step.Data) ([string]$step.Brush) 18
                $icon.Margin = New-Object System.Windows.Thickness (0, 1, 12, 0)

                $texts = New-Object System.Windows.Controls.StackPanel
                [System.Windows.Controls.Grid]::SetColumn($texts, 1)
                [void]$texts.Children.Add((& $newText ([string]$step.Text) "BodySize" ([string]$step.TextBrush) ([bool]$step.Strong)))
                if ([string]$step.Detail) { [void]$texts.Children.Add((& $newText ([string]$step.Detail) "CaptionSize" "MutedBrush" $false)) }

                [void]$grid.Children.Add($icon)
                [void]$grid.Children.Add($texts)
                [System.Windows.Automation.AutomationProperties]::SetName($grid, (@([string]$step.Text, [string]$step.Detail) | Where-Object { $_ }) -join ". ")
                [void]$el.StepsPanel.Children.Add($grid)
            }

            $el.StepsPanel.Visibility = $(if (@($View.Steps).Count -gt 0) { "Visible" } else { "Collapsed" })

            $el.Progress.Visibility = $(if ($View.Progress.Visible) { "Visible" } else { "Collapsed" })
            $el.Progress.IsIndeterminate = [bool]$View.Progress.Indeterminate
            $el.Progress.Value = [double]$View.Progress.Value

            $el.NoteText.Text = [string]$View.Note
            $el.NoteText.Visibility = $(if ([string]$View.Note) { "Visible" } else { "Collapsed" })

            foreach ($pair in @(@($el.PrimaryButton, $View.Primary), @($el.CloseButton, $View.Close))) {
                $button = $pair[0]
                $spec = $pair[1]

                if ($null -eq $spec) {
                    $button.Visibility = "Collapsed"
                    $button.IsDefault = $false
                    $button.IsCancel = $false
                    continue
                }

                if ($button -eq $el.CloseButton) { $button.IsCancel = $true }

                $button.Content = [string]$spec.Text
                $button.IsDefault = [bool]$spec.IsDefault
                $button.IsEnabled = $true
                $button.Visibility = "Visible"
                [System.Windows.Automation.AutomationProperties]::SetName($button, [string]$spec.Text)
                if ($spec.ContainsKey("Style")) { $button.Style = $window.FindResource([string]$spec.Style) }
            }

            $el.Footer.Visibility = $(if ($null -ne $View.Primary -or $null -ne $View.Close) { "Visible" } else { "Collapsed" })
            $el.BodyScroll.ScrollToTop()

            $script:FocusTarget = $(if ($View.Focus -eq "Primary") { $el.PrimaryButton } elseif ($View.Focus -eq "Close") { $el.CloseButton } else { $null })
            if ($null -ne $script:FocusTarget) { [void]$script:FocusTarget.Focus() }
        }

        $answer = {
            # A resposta vai de uma vez (um objeto só), com a tela em que foi dada: um clique duplo, que chegasse depois de
            # o instalador trocar a tela, não vale para a tela nova. Os botões ficam desligados até a próxima tela.
            param ([string]$Value)

            $options = @{}
            foreach ($id in @($script:Checks.Keys)) { $options[$id] = [bool]$script:Checks[$id].IsChecked }
            $Sync.Reply = @{ Answer = $Value; Options = $options; For = [int]$script:Seen }

            $el.PrimaryButton.IsEnabled = $false
            $el.CloseButton.IsEnabled = $false
        }

        $el.PrimaryButton.Add_Click({ & $answer "primary" })
        $el.CloseButton.Add_Click({ & $answer "close" })

        $window.Add_Closing({
                # $args: a janela e o pedido de fechar (CancelEventArgs).
                $closing = $args[1]

                if ($Sync.Busy -and -not $Sync.Shutdown) {
                    $closing.Cancel = $true
                    return
                }

                $reply = $Sync.Reply
                if ($null -eq $reply -or [int]$reply.For -ne [int]$script:Seen) { & $answer "close" }
            })

        # O Esc fecha também as telas sem o botão de fechar (o fim, com só o Concluir), como o X; não no meio do trabalho.
        $window.Add_PreviewKeyDown({
                param ($origin, $key)

                if ($key.Key -eq [System.Windows.Input.Key]::Escape -and -not $Sync.Busy -and $el.CloseButton.Visibility -ne "Visible") {
                    $key.Handled = $true
                    $origin.Close()
                }
            })

        # A barra de título no modo claro ou escuro da janela (Windows 10 20H1 e 11) e, no Windows 11, na cor dela. Com o
        # contraste alto, as cores do Windows. Cosmético: sem suporte, fica a barra padrão.
        $window.Add_SourceInitialized({
                try {
                    if (-not ("WinForgeSetup.NativeWindow" -as [type])) {
                        Add-Type -Namespace WinForgeSetup -Name NativeWindow -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("dwmapi.dll")]
public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attribute, ref int value, int size);
'@
                    }

                    $handle = (New-Object System.Windows.Interop.WindowInteropHelper $window).Handle
                    $dark = $(if ($Context.Dark) { 1 } else { 0 })
                    if ([WinForgeSetup.NativeWindow]::DwmSetWindowAttribute($handle, 20, [ref]$dark, 4) -ne 0) { [void][WinForgeSetup.NativeWindow]::DwmSetWindowAttribute($handle, 19, [ref]$dark, 4) }

                    foreach ($pair in @(@(35, [int]$Context.Caption), @(36, [int]$Context.CaptionText), @(34, [int]$Context.Border))) {
                        $value = $pair[1]
                        [void][WinForgeSetup.NativeWindow]::DwmSetWindowAttribute($handle, $pair[0], [ref]$value, 4)
                    }
                }
                catch {
                    Write-Verbose "Barra de título: $($_.Exception.Message)"
                }
            })

        # Na primeira vez que aparece: à frente das outras janelas e com o foco no botão padrão (antes de aparecer, o foco
        # não pega).
        $window.Add_ContentRendered({
                [void]$window.Activate()
                if ($null -ne $script:FocusTarget) { [void]$script:FocusTarget.Focus() }
                $Sync.Ready = $true
            })

        $timer = New-Object System.Windows.Threading.DispatcherTimer
        $timer.Interval = [TimeSpan]::FromMilliseconds(80)
        $timer.Add_Tick({
                try {
                    if ($Sync.Shutdown) {
                        $timer.Stop()
                        $window.Close()
                        return
                    }

                    $revision = [int]$Sync.Revision

                    if ($revision -ne $script:Seen -and $null -ne $Sync.View) {
                        $script:Seen = $revision
                        & $show $Sync.View
                    }
                }
                catch {
                    $Sync.RenderError = [string]$_.Exception.Message
                }
            })

        if ($null -ne $Sync.View) {
            $script:Seen = [int]$Sync.Revision
            & $show $Sync.View
        }

        $timer.Start()
        [void]$window.ShowDialog()
        $timer.Stop()
    }
    catch {
        $Sync.Failed = [string]$_.Exception.Message
    }
    finally {
        $Sync.Closed = $true
    }
}


function Start-WinForgeSetupWindow {
    <#
    Abre a janela do instalador numa thread STA à parte, já com a primeira tela (Screen), e devolve a sessão (Sync,
    PowerShell, Runspace) ou $null quando ela não abre: sem o WPF, sem o arquivo da janela, ou um erro ao montá-la.
    WaitSeconds: quanto esperar a janela aparecer (0: não espera, como na atualização com um clique, que segue sem ela
    se ela não abrir). UiScript: outro corpo para a janela, no lugar do WPF.
    #>
    param (
        [Parameter(Mandatory)][string]$XamlPath,
        [string]$IconPath = "",
        [hashtable]$Screen = $null,
        [int]$WaitSeconds = 20,
        [switch]$Compact,
        [scriptblock]$UiScript = $null
    )

    $session = $null
    $script:WinForgeSetupWindowFailure = ""

    try {
        if (-not (Test-Path -LiteralPath $XamlPath -PathType Leaf)) { throw "SetupWindow.xaml: $XamlPath" }

        $body = $UiScript

        if ($null -eq $body) {
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction Stop
            $body = $script:WinForgeSetupWindowUi
        }

        $look = $(if ($null -eq $UiScript) { Read-WinForgeSetupLook -Compact:$Compact } else { Get-WinForgeSetupLook -Compact:$Compact })
        $palette = @{ Window = $look.Brushes.WindowBrush; Text = $look.Brushes.TextBrush; Line = $look.Brushes.LineBrush; Card = $look.Brushes.CardBrush }

        # A barra de título do Windows 11 na cor da janela (COLORREF); com o contraste alto, a do Windows (-1).
        $caption = -1
        $captionText = -1
        $border = -1

        if ($look.Theme -ne "Contrast") {
            $caption = ConvertTo-WinForgeColorRef -Hex $palette.Window
            $captionText = ConvertTo-WinForgeColorRef -Hex $palette.Text
            $border = ConvertTo-WinForgeColorRef -Hex (ConvertTo-WinForgeOpaqueColor -Hex $palette.Line -Background $palette.Card)
        }

        $context = @{
            Xaml        = (Convert-WinForgeXamlMotion -Xaml ([System.IO.File]::ReadAllText($XamlPath)) -Animate $look.Animate)
            IconPath    = $IconPath
            Brushes     = $look.Brushes
            Sizes       = $look.Sizes
            Width       = $look.Width
            Height      = $look.Height
            Dark        = $look.Dark
            Caption     = $caption
            CaptionText = $captionText
            Border      = $border
        }

        $sync = [hashtable]::Synchronized(@{
                Revision = 0; View = $null; Reply = $null; Busy = $false; Shutdown = $false
                Ready = $false; Failed = ""; Closed = $false; RenderError = ""
            })

        if ($null -ne $Screen) {
            $sync.View = ConvertTo-WinForgeSetupView -Screen $Screen
            $sync.Busy = [bool]$Screen.Busy
        }

        $runspace = [runspacefactory]::CreateRunspace()

        # O WPF só abre janelas numa thread STA. Fora do Windows, o .NET não deixa escolher; tanto faz.
        try { $runspace.ApartmentState = [System.Threading.ApartmentState]::STA } catch { Write-Verbose "STA: $($_.Exception.Message)" }

        $runspace.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
        $runspace.Open()

        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        [void]$shell.AddScript($body.ToString()).AddArgument($sync).AddArgument($context)

        $session = [PSCustomObject]@{ Sync = $sync; PowerShell = $shell; Runspace = $runspace; Handle = $shell.BeginInvoke() }
    }
    catch {
        $script:WinForgeSetupWindowFailure = [string]$_.Exception.Message
        Write-Verbose "Janela do instalador: $($script:WinForgeSetupWindowFailure)"
        if ($null -ne $session) { Close-WinForgeSetupWindow -Session $session }
        return $null
    }

    if ($WaitSeconds -le 0) { return $session }

    $deadline = (Get-Date).AddSeconds($WaitSeconds)

    while ((Get-Date) -lt $deadline -and -not $session.Sync.Ready -and -not [string]$session.Sync.Failed -and -not $session.Sync.Closed) {
        Start-Sleep -Milliseconds 50
    }

    if ($session.Sync.Ready -and -not [string]$session.Sync.Failed -and -not $session.Sync.Closed) { return $session }

    $script:WinForgeSetupWindowFailure = $(if ([string]$session.Sync.Failed) { [string]$session.Sync.Failed } elseif ($session.Sync.Closed) { "fechou antes de aparecer" } else { "não apareceu a tempo" })
    Write-Verbose "Janela do instalador: $($script:WinForgeSetupWindowFailure)"
    Close-WinForgeSetupWindow -Session $session
    return $null
}


function Get-WinForgeSetupWindowFailure {
    # Por que a última janela pedida a Start-WinForgeSetupWindow não abriu; "" quando abriu.
    return [string]$script:WinForgeSetupWindowFailure
}


function Test-WinForgeSetupWindowOpen {
    # Se a janela continua aberta (uma sessão $null, que nunca abriu, não está).
    param ($Session)

    return ($null -ne $Session -and -not $Session.Sync.Closed -and -not [string]$Session.Sync.Failed)
}


function Show-WinForgeSetupScreen {
    # Troca a tela da janela. A resposta da tela anterior é esquecida; com Busy, o X deixa de fechar a janela.
    param (
        $Session,
        [Parameter(Mandatory)][hashtable]$Screen
    )

    if ($null -eq $Session) { return }

    $Session.Sync.Reply = $null
    $Session.Sync.Busy = [bool]$Screen.Busy
    $Session.Sync.View = ConvertTo-WinForgeSetupView -Screen $Screen
    $Session.Sync.Revision = [int]$Session.Sync.Revision + 1
}


function Wait-WinForgeSetupAnswer {
    <#
    Espera um botão da tela de agora: devolve @{ Answer = "primary" | "close"; Options = @{ Id = marcado } }. A resposta
    dada numa tela anterior não conta. Uma janela que fechou (ou caiu) conta como "close". Poll: o que conferir a cada
    PollSeconds enquanto espera; quando devolve verdadeiro, a espera termina com Answer "poll" (a tela "feche o
    WinForge" segue sozinha assim).
    #>
    param (
        $Session,
        [scriptblock]$Poll = $null,
        [double]$PollSeconds = 1.0
    )

    if ($null -eq $Session) { return @{ Answer = "close"; Options = @{} } }

    $next = (Get-Date).AddSeconds($PollSeconds)

    while ($true) {
        $reply = $Session.Sync.Reply

        if ($null -ne $reply -and [string]$reply.Answer -and [int]$reply.For -eq [int]$Session.Sync.Revision) {
            # Usada uma vez: esperar de novo na mesma tela espera outro botão.
            $Session.Sync.Reply = $null
            return @{ Answer = [string]$reply.Answer; Options = $(if ($reply.Options -is [hashtable]) { $reply.Options } else { @{} }) }
        }

        if (-not (Test-WinForgeSetupWindowOpen -Session $Session)) { return @{ Answer = "close"; Options = @{} } }

        if ($null -ne $Poll -and (Get-Date) -ge $next) {
            if (& $Poll) { return @{ Answer = "poll"; Options = @{} } }
            $next = (Get-Date).AddSeconds($PollSeconds)
        }

        Start-Sleep -Milliseconds 50
    }
}


function Close-WinForgeSetupWindow {
    # Fecha a janela e a thread dela. TimeoutMilliseconds: quanto esperar a janela fechar. Uma janela que não fechou a
    # tempo fica para o fim do processo: descartar a thread presa nela travaria o instalador.
    param (
        $Session,
        [int]$TimeoutMilliseconds = 3000
    )

    if ($null -eq $Session) { return }

    $done = $false

    try {
        $Session.Sync.Busy = $false
        $Session.Sync.Shutdown = $true
        $done = ($null -eq $Session.Handle -or $Session.Handle.AsyncWaitHandle.WaitOne($TimeoutMilliseconds))
    }
    catch {
        Write-Verbose "Fechar a janela do instalador: $($_.Exception.Message)"
    }

    if (-not $done) {
        Write-Verbose "Janela do instalador: não fechou a tempo"
        return
    }

    try { if ($null -ne $Session.Handle) { [void]$Session.PowerShell.EndInvoke($Session.Handle) } } catch { Write-Verbose "Janela: $($_.Exception.Message)" }
    try { $Session.PowerShell.Dispose() } catch { Write-Verbose "Janela: $($_.Exception.Message)" }
    try { $Session.Runspace.Dispose() } catch { Write-Verbose "Janela: $($_.Exception.Message)" }
}


Export-ModuleMember -Function *
