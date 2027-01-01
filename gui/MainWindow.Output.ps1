# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# A saída de uma ação na tela de execução: os detalhes técnicos, linha a linha, o resumo em cima deles e o tamanho de cada
# um conforme a janela.
#
# Uma parte do WinForge.Gui.ps1, que a carrega: usa as variáveis dele (os elementos da janela e o estado).

function Get-GuiConsoleBrush {
    param ($Color)

    $key = [string]$Color

    if (-not $script:BrushCache.ContainsKey($key)) {
        $hex = $script:ColorMap[$key]
        if ($null -eq $hex) { $hex = $script:ColorMap["Gray"] }
        $script:BrushCache[$key] = New-GuiBrush $hex
    }

    return $script:BrushCache[$key]
}

function Update-GuiOutputColors {
    # Os detalhes técnicos já escritos ganham as cores do console do tema novo (cada trecho guarda o nome da cor).
    try {
        foreach ($block in @($outputBox.Document.Blocks)) {
            foreach ($inline in @($block.Inlines)) {
                if ($inline -is [System.Windows.Documents.Run]) {
                    $inline.Foreground = Get-GuiConsoleBrush $inline.Tag
                }
            }
        }
    }
    catch {
        # Cosmético.
    }
}

function Reset-GuiOutput {
    $outputBox.Document.Blocks.Clear()
    $paragraph = New-Object System.Windows.Documents.Paragraph
    $paragraph.Margin = New-Object System.Windows.Thickness 0
    [void]$outputBox.Document.Blocks.Add($paragraph)

    $script:OutPara = $paragraph
    $script:CurrentRuns = New-Object System.Collections.ArrayList
    $script:CurrentText = ""
    $script:LastLineInlines = @()
    $script:LastLineProgress = $false
    $script:LastLineBlank = $false
    $script:LineCount = 0
    $outputEmpty.Visibility = "Visible"
}

function Test-GuiOutputHasText {
    # A ação já escreveu alguma coisa nos detalhes técnicos (sem contar linhas em branco)?
    if (-not [string]::IsNullOrWhiteSpace([string]$script:CurrentText)) { return $true }

    foreach ($inline in $script:OutPara.Inlines) {
        if ($inline -is [System.Windows.Documents.Run] -and -not [string]::IsNullOrWhiteSpace($inline.Text)) { return $true }
    }

    return $false
}

function Complete-GuiOutputLine {
    $text = $script:CurrentText
    $runs = @($script:CurrentRuns)

    $script:CurrentRuns = New-Object System.Collections.ArrayList
    $script:CurrentText = ""

    # Setas giratórias de programas nativos (- \ | /) não acrescentam informação.
    if (Test-WinForgeSpinnerLine -Text $text) {
        foreach ($run in $runs) { [void]$script:OutPara.Inlines.Remove($run) }
        return
    }

    # Uma linha em branco separa; a segunda em diante só empurraria o texto para fora dos detalhes técnicos, que acompanham o
    # fim da saída: dezenas delas, e o painel aberto parece vazio.
    $isBlank = [string]::IsNullOrWhiteSpace($text)

    if ($isBlank -and $script:LastLineBlank) {
        foreach ($run in $runs) { [void]$script:OutPara.Inlines.Remove($run) }
        return
    }

    $script:LastLineBlank = $isBlank

    # O resumo da execução: as mensagens de estado, as etapas, as linhas "rótulo : valor" e os títulos de seção
    # (confirmados pela linha de traços que vem logo depois deles).
    Add-GuiActivityFromLine -Text $text -Colors @($runs | ForEach-Object { [string]$_.Tag })

    $isProgress = Test-WinForgeProgressLine -Text $text

    # Linhas de progresso consecutivas substituem a anterior em vez de empilhar.
    if ($isProgress -and $script:LastLineProgress) {
        foreach ($old in $script:LastLineInlines) { [void]$script:OutPara.Inlines.Remove($old) }
    }

    $lineBreak = New-Object System.Windows.Documents.LineBreak
    [void]$script:OutPara.Inlines.Add($lineBreak)

    $script:LastLineInlines = @($runs) + @($lineBreak)
    $script:LastLineProgress = $isProgress
    $script:LineCount++

    # Mantém o painel leve em execuções muito longas.
    if ($script:LineCount -gt 5000) {
        $removed = 0

        while ($removed -lt 1000 -and $null -ne $script:OutPara.Inlines.FirstInline) {
            $first = $script:OutPara.Inlines.FirstInline

            if ($first -is [System.Windows.Documents.LineBreak]) { $removed++ }

            [void]$script:OutPara.Inlines.Remove($first)
        }

        $script:LineCount -= $removed
    }
}

function Add-GuiOutputItem {
    param ($Item)

    if ($Item.Clear) {
        Reset-GuiOutput
        return
    }

    $color = [string]$Item.Color
    $brush = Get-GuiConsoleBrush $color
    $parts = ([string]$Item.Text).Split("`n")

    for ($i = 0; $i -lt $parts.Length; $i++) {
        $segment = $parts[$i]

        if ($segment.Length -gt 0) {
            $run = New-Object System.Windows.Documents.Run $segment
            $run.Foreground = $brush

            # O nome da cor fica no trecho: o resumo reconhece títulos de seção por ela e a troca de tema recolore.
            $run.Tag = $color
            [void]$script:OutPara.Inlines.Add($run)
            [void]$script:CurrentRuns.Add($run)
            $script:CurrentText += $segment
        }

        $isLast = ($i -eq $parts.Length - 1)

        if ((-not $isLast) -or $Item.NewLine) {
            Complete-GuiOutputLine
        }
    }

    if ($outputEmpty.Visibility -eq "Visible" -and (Test-GuiOutputHasText)) { $outputEmpty.Visibility = "Collapsed" }
}

function Get-GuiOutputColumns {
    # Largura dos detalhes técnicos em caracteres, para as tabelas e barras da saída caberem sem quebrar linha. Com os
    # detalhes fechados, usa a largura da tela de execução.
    try {
        $width = $outputBox.ActualWidth
        if ($width -le 0) { $width = $runView.ActualWidth - 44 }
        if ($width -le 0) { $width = 760 }

        $typeface = New-Object System.Windows.Media.Typeface ($outputBox.FontFamily, $outputBox.FontStyle, $outputBox.FontWeight, $outputBox.FontStretch)
        $sample = New-Object System.Windows.Media.FormattedText ("0", [System.Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, $typeface, $outputBox.FontSize, [System.Windows.Media.Brushes]::White)
        $columns = [int][Math]::Floor(($width - 34) / $sample.WidthIncludingTrailingWhitespace)

        return [Math]::Max(80, [Math]::Min(160, $columns))
    }
    catch {
        return 100
    }
}

function Set-GuiRunStatus {
    param ([string]$Text, [string]$DotColor)

    $runStatus.Text = $Text
    $runDot.Fill = New-GuiBrush $DotColor
}

function Reset-GuiActivity {
    $script:ActivityEntries = New-Object System.Collections.ArrayList
    $script:PendingSection = $null
    $script:UncoveredLines = 0
    $script:SummaryExpanded = $false
    $script:RunStepSeen = $false
    $script:RunStepIndex = 0
    $script:RunStepTotal = 0
    $script:RunStepDone = $false
    $script:PromptContextHidden = New-Object System.Collections.ArrayList
    $script:PromptNotes = $null
    $script:SummaryCount = -1
    $activityList.Children.Clear()
    $activityPanel.Visibility = "Collapsed"
    $activitySeparator.Visibility = "Visible"
}

function Add-GuiActivityFromLine {
    # Decide se uma linha completa da saída entra no resumo. Um título de seção só entra quando a linha seguinte é a de
    # traços; até lá fica guardado em PendingSection. Colors: as cores dos pedaços da linha, na ordem.
    # UncoveredLines conta as linhas com texto que o resumo não mostra (tabelas, saída de programas, um título que não
    # virou seção): sem nenhuma, o resumo diz tudo o que a ação escreveu (Test-GuiSummaryIsContent).
    param (
        [AllowEmptyString()][string]$Text,
        [string[]]$Colors = @()
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return
    }

    $color = $(if (@($Colors).Count -gt 0) { [string]$Colors[0] } else { "" })
    $isRule = Test-WinForgeRuleLine -Text $Text

    if ($null -ne $script:PendingSection -and $isRule) {
        $title = $script:PendingSection
        $script:PendingSection = $null
        Add-GuiActivity -Kind "Section" -Text $title
        return
    }

    # O título guardado não foi confirmado pela linha de traços: era um texto ciano qualquer, que o resumo não mostra.
    if ($null -ne $script:PendingSection) {
        $script:PendingSection = $null
        $script:UncoveredLines++
    }

    $entry = Get-WinForgeActivityEntry -Text $Text

    if ($null -ne $entry) {
        # A cor da marca diz que a linha só serve até a ação terminar (Write-WinForgeStatus -Passing).
        Add-GuiActivity -Kind $entry.Kind -Text $entry.Text -Passing ($color -in @("DarkCyan", "DarkGreen", "DarkYellow"))
        return
    }

    $fact = Get-WinForgeFactEntry -Text $Text -Colors $Colors

    if ($null -ne $fact) {
        Add-GuiActivity -Kind "Fact" -Text $fact.Text -Label $fact.Label -Value $fact.Value -Level $fact.Level -Passing $fact.Passing
        return
    }

    $script:PendingSection = Get-WinForgeSectionTitle -Text $Text -Color $color

    if ($null -eq $script:PendingSection) {
        $script:UncoveredLines++
    }
}

function Test-GuiSummaryIsContent {
    # O resumo diz tudo o que a ação escreveu: só mensagens do WinForge, linhas "rótulo : valor" e seções, sem tabela nem
    # texto de programa (que só os detalhes técnicos mostram).
    return ($script:ActivityEntries.Count -gt 0 -and $script:UncoveredLines -eq 0 -and $null -eq $script:PendingSection)
}

function New-GuiActivityRow {
    # Uma linha do resumo: ícone do tipo (feito, atenção, erro, informação, em andamento, ignorado) e o texto; seções e
    # etapas viram um subtítulo discreto; um fato ("rótulo : valor") vira rótulo apagado e valor, como no resumo do alto
    # das páginas.
    param ([Parameter(Mandatory)]$Entry)

    if ($Entry.Kind -eq "Section" -or $Entry.Kind -eq "Step" -or $Entry.Kind -eq "Phase") {
        $heading = New-GuiText -Text ([string]$Entry.Text) -Size $script:Type.Caption -Color $script:Theme.Muted -Bold $true
        $heading.Margin = New-Object System.Windows.Thickness (0, 10, 0, 3)
        $heading.Tag = [string]$Entry.Kind
        return $heading
    }

    if ($Entry.Kind -eq "Fact") {
        $line = New-Object System.Windows.Controls.DockPanel
        # No alinhamento do texto das outras linhas, que vem depois do ícone.
        $line.Margin = New-Object System.Windows.Thickness ([Math]::Round(10 + (17 * $script:IconFactor)), 2, 0, 2)
        $line.Tag = [string]$Entry.Kind

        $label = New-GuiText -Text ([string]$Entry.Label) -Size $script:Type.Body -Color $script:Theme.Muted
        [void]$line.Children.Add($label)

        # O valor que pede atenção (ou que confirma que está tudo certo) vem na cor do nível, como no console.
        $value = switch ([string]$Entry.Level) {
            "Ok"    { New-GuiText -Text ([string]$Entry.Value) -Size $script:Type.Body -Color $script:Theme.Ok }
            "Warn"  { New-GuiText -Text ([string]$Entry.Value) -Size $script:Type.Body -Color $script:Theme.Warn -Bold $true }
            "Bad"   { New-GuiText -Text ([string]$Entry.Value) -Size $script:Type.Body -Color $script:Theme.Bad -Bold $true }
            default { New-GuiText -Text ([string]$Entry.Value) -Size $script:Type.Body }
        }
        [void]$line.Children.Add($value)
        Resize-GuiFactRow -Row $line

        return $line
    }

    $looks = @{
        Ok   = @{ Icon = "check-circle"; Color = $script:Theme.Ok }
        Warn = @{ Icon = "warning"; Color = $script:Theme.Warn }
        Bad  = @{ Icon = "error-circle"; Color = $script:Theme.Bad }
        Info = @{ Icon = "info"; Color = $script:Theme.Muted }
        Run  = @{ Icon = "dots"; Color = $script:Theme.AccentText }
        Skip = @{ Icon = "minus-circle"; Color = $script:Theme.Dim }
    }

    $look = $looks[[string]$Entry.Kind]
    if ($null -eq $look) { $look = $looks.Info }

    $row = New-Object System.Windows.Controls.DockPanel
    $row.Margin = New-Object System.Windows.Thickness (0, 3, 0, 3)
    $row.Tag = [string]$Entry.Kind

    $glyph = New-GuiIcon -Name $look.Icon -Size 17 -Color $look.Color
    $glyph.Margin = New-Object System.Windows.Thickness (0, (Get-GuiIconTop -Size 17), 10, 0)
    $glyph.VerticalAlignment = "Top"
    Set-GuiDock -Element $glyph -Side "Left"
    [void]$row.Children.Add($glyph)

    [void]$row.Children.Add((New-GuiActivityText -Text ([string]$Entry.Text)))

    return $row
}

function Resize-GuiFactRow {
    <#
    O lugar do rótulo de um fato do resumo: ao lado do valor, numa coluna que cresce com o texto do Windows e é a mesma em
    todas as linhas; ou em cima dele, quando a palavra mais comprida do rótulo não cabe na coluna (ela sairia partida),
    quando sobra pouco para o valor ou quando, com o texto grande, só assim uma senha ou um endereço cabe numa linha. A
    largura é a da tela de execução (Update-GuiRunViewWidth), menos o cartão, o recuo e a barra de rolagem.
    #>
    param ([Parameter(Mandatory)]$Row)

    $label = $Row.Children[0]
    $value = $Row.Children[1]
    $room = [double]$runView.Width - 58 - $Row.Margin.Left
    $known = -not [double]::IsNaN($room)
    $grow = [Math]::Min([double]$script:TextScale, 1.5)
    $column = 210 * $grow

    if ($known -and ($room - $column - 12) -lt (150 * $grow)) { $column = 210.0 }

    $beside = ((Get-GuiWordWidth -Element $label -Room $column) -le $column)
    $left = $room - $column - 12
    if ($beside -and $known -and $left -lt (120 * $grow)) { $beside = ((Measure-GuiNaturalWidth -Element $value) -le $left) }

    if ($beside -and $known -and $script:TextScale -gt 1) {
        $word = Get-GuiWordWidth -Element $value -Room $left
        $beside = ($word -le $left -or $word -gt $room)
    }

    Set-GuiDock -Element $label -Side $(if ($beside) { "Left" } else { "Top" })
    $label.Width = $(if ($beside) { $column } else { [double]::NaN })
    $label.Margin = New-Object System.Windows.Thickness (0, 0, $(if ($beside) { 12 } else { 0 }), 0)
}

function New-GuiActivityText {
    # O texto de uma linha do resumo.
    param ([string]$Text)

    $block = New-GuiText -Text "" -Size $script:Type.Body
    Write-GuiLinkedText -Block $block -Text $Text

    return $block
}

function Write-GuiLinkedText {
    # Escreve o texto num TextBlock. Cada referência "Página > Item" ("Use Limpeza > Limpeza rápida para...") vira um link que
    # abre o item, como os botões dos pontos de atenção do Início: o próximo passo fica a um clique.
    param (
        [Parameter(Mandatory)]$Block,
        [string]$Text
    )

    $Block.Inlines.Clear()
    $reference = Find-WinForgeNavReference -Text $Text

    if ($null -eq $reference) {
        $Block.Text = $Text
        return
    }

    $rest = $Text

    while ($null -ne $reference) {
        $before = $rest.Substring(0, $reference.Start)
        $linked = $rest.Substring($reference.Start, $reference.Length)

        if ($before) { [void]$Block.Inlines.Add((New-Object System.Windows.Documents.Run $before)) }

        $link = New-Object System.Windows.Documents.Hyperlink
        [void]$link.Inlines.Add((New-Object System.Windows.Documents.Run $linked))
        $link.Style = $window.FindResource("SummaryLink")
        $link.Tag = $reference.ItemId
        $link.ToolTip = (Get-WinForgeText 'Abrir {0}' "$linked")
        $link.Add_Click({
            param ($sender, $eventArgs)
            $item = Get-WinForgeNavItem -Id ([string]$sender.Tag)
            if ($null -ne $item) { Invoke-GuiNavItem -Item $item }
        })
        [void]$Block.Inlines.Add($link)

        $rest = $rest.Substring($reference.Start + $reference.Length)
        $reference = Find-WinForgeNavReference -Text $rest
    }

    if ($rest) { [void]$Block.Inlines.Add((New-Object System.Windows.Documents.Run $rest)) }
}

function Add-GuiActivity {
    param (
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Text,

        # Só para um fato ("rótulo : valor"); Level pinta o valor (Ok, Warn, Bad).
        [string]$Label = "",
        [string]$Value = "",
        [string]$Level = "Normal",

        # Sai do resumo quando a ação termina (Complete-GuiSummary).
        [bool]$Passing = $false
    )

    # O título de seção que uma etapa escreve logo depois da marca "Etapa 3 de 9: título" repetiria a marca: a etapa em
    # destaque e o resumo ficam com a marca, que diz também em que ponto do fluxo se está.
    if ($Kind -eq "Section" -and $script:ActivityEntries.Count -gt 0) {
        $last = $script:ActivityEntries[$script:ActivityEntries.Count - 1]

        if ($last.Kind -eq "Step" -and ([string]$last.Text).EndsWith(": $Text", [StringComparison]::Ordinal)) { return }
    }

    $entry = [PSCustomObject]@{ Kind = $Kind; Text = $Text; Label = $Label; Value = $Value; Level = $Level; Passing = $Passing; Uncovered = $script:UncoveredLines }
    [void]$script:ActivityEntries.Add($entry)
    [void]$activityList.Children.Add((New-GuiActivityRow -Entry $entry))

    # O resumo guarda as últimas 300 linhas; os detalhes técnicos têm tudo.
    while ($script:ActivityEntries.Count -gt 300) {
        $script:ActivityEntries.RemoveAt(0)
        $activityList.Children.RemoveAt(0)
    }

    # Com uma pergunta na tela, o resumo pode estar escondido para a lista ter espaço (Update-GuiPromptFit). Uma linha que
    # chega com a pergunta já à vista aumenta o cartão do andamento e empurra a pergunta: a conta é refeita.
    if ($null -eq $script:ShownPrompt) { $activityPanel.Visibility = "Visible" } else { Request-GuiPromptFit }

    # A frase em destaque é a etapa: depois da primeira "Etapa N de M" (o Otimizar), só outra etapa a troca; um título no
    # meio dela ("Lixeira", "Reparar imagem e componentes") a faria parecer outra etapa. Sem etapas, vale o último título.
    # O padrão sai do mesmo texto que o Otimizar escreve ("Etapa {0} de {1}: {2}"), no idioma da tela.
    if ($null -eq $script:RunStepPattern) {
        $script:RunStepPattern = '^' + ([regex]::Escape((Get-WinForgeText 'Etapa {0} de {1}: {2}')) -replace '\\\{0}', '(?<index>[0-9]+)' -replace '\\\{1}', '(?<total>[0-9]+)' -replace '\\\{2}.*$', '')
    }

    if ($Kind -eq "Step" -and $Text -match $script:RunStepPattern) {
        $script:RunStepSeen = $true
        $script:RunStepIndex = [int]$Matches["index"]
        $script:RunStepTotal = [int]$Matches["total"]
        $script:RunStepDone = $false
        Set-GuiRunStep -Text $Text
        [void](Update-GuiOverallProgress -Fraction 0.0)
        Send-GuiAnnouncement -Element $runStepText
    }
    elseif ($Kind -eq "Phase") {
        # Uma parte do fluxo que não é etapa (as perguntas antes da parte automática, o fim do Otimizar): ela toma o lugar
        # da etapa em destaque, que já terminou, e a barra mostra essa etapa inteira feita. A conta das etapas não muda.
        Set-GuiRunStep -Text $Text
        $script:RunStepDone = $script:RunStepSeen
        [void](Update-GuiOverallProgress)
        Send-GuiAnnouncement -Element $runStepText
    }
    elseif (($Kind -eq "Section" -or $Kind -eq "Step") -and -not $script:RunStepSeen) {
        Set-GuiRunStep -Text $Text
    }

    $activityScroll.ScrollToEnd()
}

function Update-GuiOverallProgress {
    # Com etapas numeradas (o Otimizar), a barra e o botão na barra de tarefas mostram a execução inteira: as etapas já
    # feitas mais a parte da etapa atual que a ferramenta informa (Fraction, de 0 a 1). Falso quando não há etapas.
    param ([double]$Fraction = 0.0)

    if ($script:RunStepTotal -le 0) { return $false }
    if ($script:RunStepDone) { $Fraction = 1.0 }

    $value = Get-WinForgeOverallProgress -Index $script:RunStepIndex -Total $script:RunStepTotal -Fraction $Fraction
    $runProgress.IsIndeterminate = $false
    $runProgress.Value = $value
    Set-GuiTaskbarProgress -State Normal -Value ($value / 100)

    return $true
}

function Show-GuiSummarySection {
    # Rola o resumo até o último título de seção com este nome (sem nome, o último título, qualquer que seja), que fica no
    # alto da área visível.
    param ([string]$Title)

    try {
        for ($i = $script:ActivityEntries.Count - 1; $i -ge 0; $i--) {
            $entry = $script:ActivityEntries[$i]

            if ([string]$entry.Kind -eq "Section" -and ([string]::IsNullOrEmpty($Title) -or [string]$entry.Text -eq $Title) -and $i -lt $activityList.Children.Count) {
                $activityScroll.UpdateLayout()
                $offset = $activityList.Children[$i].TranslatePoint((New-Object System.Windows.Point (0, 0)), $activityList).Y
                $activityScroll.ScrollToVerticalOffset([Math]::Max(0.0, $offset - 4))
                return
            }
        }
    }
    catch {
        Write-Verbose "Resumo: $($_.Exception.Message)"
    }
}

function Complete-GuiSummary {
    # O resumo de uma ação que terminou fica só com o que ainda interessa (Select-WinForgeResultLine).
    param ([Parameter(Mandatory)]$View)

    $entries = $script:ActivityEntries
    $lines = Select-WinForgeResultLine -Entries $entries.ToArray() -View $View

    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        if ($null -eq $lines[$i]) {
            $entries.RemoveAt($i)
            $activityList.Children.RemoveAt($i)
        }
        elseif ($lines[$i] -cne [string]$entries[$i].Text) {
            $entries[$i].Text = $lines[$i]
            $activityList.Children.RemoveAt($i)
            $activityList.Children.Insert($i, (New-GuiActivityRow -Entry $entries[$i]))
        }
    }

    if ($entries.Count -eq 0) { $activityPanel.Visibility = "Collapsed" }
}

function Update-GuiActivityList {
    # Redesenha o resumo (troca de tema).
    $activityList.Children.Clear()

    foreach ($entry in @($script:ActivityEntries)) {
        [void]$activityList.Children.Add((New-GuiActivityRow -Entry $entry))
    }
}

function Set-GuiRunStep {
    # A etapa em andamento, em destaque no alto da execução.
    param ([string]$Text)

    $runStepText.Text = $Text
}

function Set-GuiDetailsOpen {
    # Mostra ou esconde os detalhes técnicos (a saída completa da ação). Abertos, eles ocupam o resto da tela e o resumo
    # encolhe.
    param ([bool]$Open)

    $script:DetailsOpen = $Open
    $detailsPanel.Visibility = $(if ($Open) { "Visible" } else { "Collapsed" })
    $detailsActions.Visibility = $detailsPanel.Visibility
    Set-GuiAutomationName -Element $detailsToggle -Name $(if ($Open) { (Get-WinForgeText 'Ocultar os detalhes técnicos') } else { (Get-WinForgeText 'Mostrar os detalhes técnicos') })
    $detailsCard.VerticalAlignment = $(if ($Open) { "Stretch" } else { "Top" })
    Update-GuiSummaryHeight -Refresh

    # Com uma pergunta na tela, abrir os detalhes não pode empurrar os botões de resposta para fora.
    if ($promptBar.Visibility -eq "Visible") { Update-GuiPromptFit }

    try {
        $detailsChevron.Data = [System.Windows.Media.Geometry]::Parse((Get-WinForgeIconData -Name $(if ($Open) { "chevron-down" } else { "chevron-right" })))
    }
    catch {
        # Cosmético.
    }

    if ($Open) { $outputBox.ScrollToEnd() }
}

function Sync-GuiGrowingSummary {
    # Com a ação andando, refaz a altura do resumo enquanto as primeiras linhas chegam: calculada com ele vazio, ela não deixa
    # lugar para o cartão dos detalhes técnicos numa janela baixa. Passados os 96 do mínimo (Get-WinForgeSummaryLayout), mais
    # linhas não mudam a conta.
    $count = $script:ActivityEntries.Count
    if ($count -eq 0 -or $count -eq $script:SummaryCount -or $null -ne $script:ShownPrompt -or $runView.Visibility -ne "Visible") { return }

    if ($script:SummaryCount -gt 0 -and [double]$activityList.DesiredSize.Height -ge 96) { return }

    Update-GuiSummaryHeight -Refresh
    $script:SummaryCount = $count
    $activityScroll.ScrollToEnd()
}

function Get-GuiRunViewHeight {
    # A altura do lugar da tela de execução na janela. A ActualHeight dela não serve: com o nome da ação e o cartão do
    # andamento mais altos que o lugar, o WPF dá a ela a altura do conteúdo, e a conta deixaria os botões fora da janela.
    return [Math]::Max(0.0, [double]$runView.Parent.ActualHeight - $runView.Margin.Top - $runView.Margin.Bottom)
}

function Sync-GuiRunViewLayout {
    # Põe em dia as medidas da tela de execução, com os botões do alto (e o do resultado) já no lugar deles. Eles descem para
    # baixo do texto num evento de tamanho, que o WPF só entrega depois de quem está medindo agora terminar: medida antes
    # disso, a tela sairia com menos altura do que vai ficar.
    $runView.UpdateLayout()
    Resize-GuiRunHeader
    if ($runHero.Visibility -eq "Visible") { Resize-GuiResultBody }
    $runView.UpdateLayout()
}

function Resize-GuiRunView {
    <#
    Refaz as medidas da tela de execução quando o lugar dela na janela muda: a janela mudou de tamanho, ou a tela voltou a
    aparecer depois disso. Só o lugar conta: medir a pergunta muda o tamanho da própria tela por um instante, e refazer a
    conta a cada mudança dessas recomeçaria sem parar, com a janela presa.
    #>
    if ($runView.Visibility -ne "Visible") { return }

    $slot = "{0:0.#}x{1:0.#}" -f [double]$runView.Parent.ActualWidth, [double]$runView.Parent.ActualHeight
    if ($slot -eq $script:RunViewSlot) { return }

    $script:RunViewSlot = $slot

    # Os avisos de tamanho não têm ordem garantida: a largura da tela pode ainda ser a de antes.
    Update-GuiRunViewWidth

    if ($promptBar.Visibility -eq "Visible") { Update-GuiPromptFit } else { Update-GuiSummaryHeight -Refresh }
}

function Update-GuiSummaryHeight {
    # A altura do resumo (Get-WinForgeSummaryLayout): menor com os detalhes técnicos abertos (eles ocupam o resto da tela), a
    # de sempre com eles fechados e, quando o resumo é o conteúdo da tela (uma consulta como Sobre este PC), todo o espaço até
    # o cartão dos detalhes, que fica inteiro. Com uma pergunta na tela, quem decide é Update-GuiPromptFit. -Refresh refaz o
    # layout antes de medir.
    param ([switch]$Refresh)

    $usual = $(if ($script:DetailsOpen) { 132 } else { 232 })
    $activityScroll.MaxHeight = $usual
    $runHeroScroll.MaxHeight = [double]::PositiveInfinity
    $activityScroll.Focusable = $true
    $runHeroScroll.Focusable = $false

    if ($promptBar.Visibility -eq "Visible" -or $runHero.Visibility -ne "Visible") { return }

    try {
        if ($Refresh) { Sync-GuiRunViewLayout }

        $zero = New-Object System.Windows.Point (0, 0)
        $heroTop = $runHero.TranslatePoint($zero, $runView).Y
        $hasSummary = ($activityPanel.Visibility -eq "Visible")
        $inner = $(if ($hasSummary) { $activityScroll.TranslatePoint($zero, $runHeroBody).Y } else { [double]$runHeroBody.DesiredSize.Height })
        $details = $(if ($script:DetailsOpen) { [double]$detailsToggle.ActualHeight + 18 + 150 } else { Get-GuiClosedDetailsHeight })

        $layout = Get-WinForgeSummaryLayout -ViewHeight (Get-GuiRunViewHeight) -HeroTop $heroTop -SummaryTop ($heroTop + 21 + $inner) `
            -SummaryHeight $(if ($hasSummary) { [double]$activityList.DesiredSize.Height } else { 0.0 }) -DetailsHeight $details -Usual $usual `
            -Expanded:($script:SummaryExpanded -and -not $script:DetailsOpen)

        $activityScroll.MaxHeight = $layout.SummaryMaxHeight
        $runHeroScroll.MaxHeight = $layout.CardMaxHeight

        # O teclado rola quem de fato rola: o cartão inteiro ou só o resumo.
        $wholeCard = -not [double]::IsInfinity($layout.CardMaxHeight)
        $activityScroll.Focusable = -not $wholeCard
        $runHeroScroll.Focusable = $wholeCard
    }
    catch {
        Write-Verbose "Altura do resumo: $($_.Exception.Message)"
    }
}

function Get-GuiOutputText {
    $range = New-Object System.Windows.Documents.TextRange ($outputBox.Document.ContentStart, $outputBox.Document.ContentEnd)
    return $range.Text
}

# A tela de execução tem a largura da área (menos as margens), até a das páginas (PageMaxWidth). Largura fixa, e não
# alinhada pelo conteúdo: assim ela não começa estreita e cresce conforme chegam linhas compridas.
function Update-GuiRunViewWidth {
    try {
        $available = $runView.Parent.ActualWidth - $runView.Margin.Left - $runView.Margin.Right
        if ($available -le 0) { return }

        $width = [Math]::Min($script:PageMaxWidth, [double]$available)
        if ($runView.Width -eq $width) { return }

        $runView.Width = $width
        foreach ($row in @($activityList.Children) + @($promptContext.Children)) { if ([string]$row.Tag -eq "Fact") { Resize-GuiFactRow -Row $row } }
    }
    catch {
        Write-Verbose "Largura da tela de execução: $($_.Exception.Message)"
    }
}
