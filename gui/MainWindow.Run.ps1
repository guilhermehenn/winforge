# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# A execução de uma ação: começar, acompanhar, mostrar o resultado e o próximo passo.
#
# A barra lateral continua livre durante uma ação: a pessoa pode olhar outras páginas (Diagnóstico enquanto o SFC roda, por
# exemplo), e a faixa no alto da página mostra o andamento e leva de volta à execução.
#
# Uma parte do WinForge.Gui.ps1, que a carrega: usa as variáveis dele (os elementos da janela e o estado).

function Get-GuiRunElapsed {
    $session = $script:GuiSession

    if ($null -eq $session -or $null -eq $session.StartedAt) { return [TimeSpan]::Zero }

    $end = $session.EndedAt
    if ($null -eq $end) { $end = Get-Date }

    # Sem o tempo em que ela esperou uma resposta: a duração é a do trabalho, e não a da pessoa lendo a pergunta.
    $elapsed = $end - $session.StartedAt - $script:RunWaited
    if ($null -ne $script:PromptShownAt -and $end -gt $script:PromptShownAt) { $elapsed -= ($end - $script:PromptShownAt) }

    return $(if ($elapsed.Ticks -gt 0) { $elapsed } else { [TimeSpan]::Zero })
}

function Show-GuiRunView {
    # Mostra a tela de execução (saída, andamento, perguntas) no lugar da página aberta. Uma chave que mudava na própria
    # linha passa a ser uma ação como as outras (a pergunta dela, o resultado com algo a ler).
    $script:InPlaceRun = $null
    $pagesView.Visibility = "Collapsed"
    $runView.Visibility = "Visible"
    $script:RunUnseen = $false
    Update-GuiRunStrip
    Set-GuiSelectedNav -Id $script:RunPage
}

function Update-GuiRunStrip {
    # A faixa no alto das páginas: mostra a ação em andamento (ou o resultado que ainda não foi visto). A chave que muda na
    # própria linha não ganha a faixa enquanto a página dela está aberta: a linha diz "Alterando…".
    $showStrip = ($script:Running -or $script:RunUnseen) -and ($runView.Visibility -ne "Visible") -and -not (Test-GuiInPlaceHere)

    if (-not $showStrip) {
        $runStrip.Visibility = "Collapsed"
        return
    }

    $runStrip.Visibility = "Visible"
    $runStripTitle.Text = $runTitle.Text

    if ($script:Running) {
        $runStripDot.Fill = New-GuiBrush $script:Theme.Accent
        $text = (Get-WinForgeText 'Em execução · {0}' "$(Format-WinForgeClock -Span (Get-GuiRunElapsed))")

        # A etapa do Otimizar diz mais do que a ferramenta da vez ("Etapa 9 de 22: Reparar o Windows").
        if ($script:RunStepSeen -and -not [string]::IsNullOrWhiteSpace($runStepText.Text)) {
            $text += " · $($runStepText.Text)"
        }
        elseif (-not [string]::IsNullOrWhiteSpace($progressText.Text)) {
            $text += " · $($progressText.Text)"
        }
        elseif (-not [string]::IsNullOrWhiteSpace($runStepText.Text) -and $runStepText.Text -ne (Get-WinForgeText 'Em andamento')) {
            $text += " · $($runStepText.Text)"
        }

        if ($null -ne $script:ShownPrompt) {
            $text = (Get-WinForgeText 'Esperando a sua resposta')
            $runStripDot.Fill = New-GuiBrush $script:Theme.Warn
        }

        $runStripText.Text = $text
        $runStripStop.Visibility = "Visible"
        $runStripDismiss.Visibility = "Collapsed"
        $runStripView.Content = (Get-WinForgeText 'Ver')
        Set-GuiAutomationName -Element $runStripView -Name (Get-WinForgeText 'Ver a ação em andamento: {0}' "$($runTitle.Text)")
    }
    else {
        $view = $script:LastRunView
        $colors = $script:LevelColors[[string]$view.Level]
        $runStripDot.Fill = New-GuiBrush $colors.Dot
        $runStripText.Text = (@([string]$view.StatusText, [string]$view.ElapsedText) | Where-Object { $_ }) -join " · "
        $runStripStop.Visibility = "Collapsed"
        $runStripDismiss.Visibility = "Visible"
        $runStripView.Content = (Get-WinForgeText 'Ver resultado')
        Set-GuiAutomationName -Element $runStripView -Name (Get-WinForgeText 'Ver o resultado: {0}' "$($runTitle.Text)")
    }
}

function Set-GuiResultView {
    # O resultado no alto da execução: ícone e cor do desfecho, título e a frase do que aconteceu. Telas que só mostram
    # informações não têm resultado: o resumo vira o conteúdo da tela quando diz tudo (SummaryExpanded); senão some e
    # ficam os detalhes.
    param ([Parameter(Mandatory)]$View)

    $colors = $script:LevelColors[[string]$View.Level]

    Set-GuiRunStatus -Text $View.StatusText -DotColor $colors.Dot
    $runElapsed.Text = $(if ($View.ElapsedText) { "· $($View.ElapsedText)" } else { "" })

    # Com a faixa, o desfecho e a duração estão nela: a linha embaixo do título diria a mesma coisa.
    $runStatusRow.Visibility = $(if ($View.ShowBanner) { "Collapsed" } else { "Visible" })

    # O leitor de tela lê o desfecho inteiro quando a ação termina (Complete-GuiRun pede a leitura).
    $spoken = "$($View.StatusText). $($View.ResultText)".Trim()
    Set-GuiAutomationName -Element $runStatus -Name $spoken
    Set-GuiAutomationName -Element $resultBannerTitle -Name $spoken

    # O próximo passo que o resultado pede (abrir a Segurança do Windows com ameaças pendentes) é o botão de destaque da
    # tela; o Voltar fica discreto (um destaque só por tela).
    $next = [string](Get-WinForgeJsonValue -Object $View -Name "Next" -Default "")
    $hasNext = ($View.ShowBanner -and -not [string]::IsNullOrWhiteSpace($next))
    $resultAction.Visibility = $(if ($hasNext) { "Visible" } else { "Collapsed" })
    $resultAction.Tag = $(if ($hasNext) { $next } else { $null })
    $backButton.Style = $window.FindResource($(if ($hasNext) { "PillButton" } else { "PrimaryButton" }))

    if ($hasNext) {
        $label = [string](Get-WinForgeJsonValue -Object $View -Name "NextLabel" -Default "")

        if ([string]::IsNullOrWhiteSpace($label)) {
            $item = Get-WinForgeNavItem -Id $next
            $label = $(if ($null -ne $item) { [string]$item.Label } else { (Get-WinForgeText 'Abrir') })
        }

        $resultAction.Content = $label
    }

    if ($View.ShowBanner) {
        # A faixa entra uma vez, quando aparece (só ela: o resumo que já estava aberto embaixo não pisca); refeita no
        # lugar (troca de tema), ela não se mexe.
        if ($resultBanner.Visibility -ne "Visible") { Start-GuiEntrance -Element $resultBanner -Offset 6 -Milliseconds 200 }

        $resultIcon.Background = New-GuiBrush $colors.Back
        $resultIcon.Child = New-GuiIcon -Name ([string]$colors.Icon) -Size 26 -Color $colors.Dot -Fixed
        $resultBannerTitle.Text = $View.BannerTitle
        Write-GuiLinkedText -Block $resultBannerText -Text ([string]$View.ResultText)
        $resultBannerText.Visibility = $(if ([string]::IsNullOrWhiteSpace([string]$View.ResultText)) { "Collapsed" } else { "Visible" })
        $resultBanner.Visibility = "Visible"
        $runHero.Visibility = "Visible"
        $activitySeparator.Visibility = "Visible"

        # A faixa já diz tudo (nada encontrado na verificação de vírus): o resumo só a repetiria, e os detalhes técnicos
        # continuam à mão.
        if ([bool](Get-WinForgeJsonValue -Object $View -Name "HideSummary" -Default $false)) {
            $activityPanel.Visibility = "Collapsed"
        }
    }
    else {
        # Sem nada acima do resumo, a linha que o separa do resultado sobraria no alto do cartão.
        $resultBanner.Visibility = "Collapsed"
        $runHero.Visibility = $(if ($script:SummaryExpanded) { "Visible" } else { "Collapsed" })
        $activitySeparator.Visibility = "Collapsed"
    }
}

function Invoke-GuiNextStep {
    # Um próximo passo (o botão da faixa de resultado, o de um ponto da nota de saúde): um item da navegação (outra ação
    # ou página) ou um atalho do Windows (Shortcuts.psm1), aberto com o título dado.
    param (
        [AllowEmptyString()][string]$Next,
        [string]$Title = ""
    )

    if ([string]::IsNullOrWhiteSpace($Next)) { return }

    $item = Get-WinForgeNavItem -Id $Next

    if ($null -ne $item) {
        Invoke-GuiNavItem -Item $item
        return
    }

    Open-GuiShortcut -Name $Next -Title $Title
}

function Invoke-GuiResultAction {
    # O botão do próximo passo na faixa de resultado.
    Invoke-GuiNextStep -Next ([string]$resultAction.Tag) -Title ([string]$resultAction.Content)
}

function Complete-GuiRun {
    param (
        [string]$Status,
        $Outcome = $null
    )

    $script:Timer.Stop()
    $script:Running = $false
    $script:ShownPrompt = $null
    $promptBar.Visibility = "Collapsed"
    Restore-GuiAroundPrompt
    $progressPanel.Visibility = "Collapsed"
    $stopButton.Visibility = "Collapsed"
    $backButton.Visibility = "Visible"
    # Um ajuste é liga/desliga: "Executar de novo" o desfaria sem perguntar. Para ele, a volta é pela lista de ajustes. O
    # Otimizar começa pela escolha do nível e pergunta tudo de novo: o botão do lado do resultado seria só ruído.
    $isTweak = ($script:LastAction -is [hashtable] -and -not [string]::IsNullOrEmpty([string]$script:LastAction["FocusTweak"]))
    $isLong = ($script:LastAction -is [hashtable] -and [string]$script:LastAction["Command"] -eq "Invoke-WinForgeRecommendedMaintenance")
    Set-GuiTaskbarProgress -State None

    # A ação pode ter mudado o PC (espaço livre, última manutenção...): a próxima leitura do Início não usa a guardada.
    Clear-GuiHomeCache

    # O desfecho vem da própria ação (OK, ressalvas, falha); sem ele, só se sabe que o PowerShell terminou.
    $view = Get-WinForgeRunView -Status $Status -Outcome $Outcome -Elapsed (Get-GuiRunElapsed)
    $script:LastRunView = $view
    $script:PromptShownAt = $null
    $runElapsed.Visibility = "Visible"
    Complete-GuiSummary -View $view

    # A chave que mudou na própria linha (a tela de execução não abriu): sem nada a ler além do novo estado, a linha mostra
    # como o recurso ficou, e a janela fica na página.
    $inPlace = $script:InPlaceRun
    $script:InPlaceRun = $null
    $quietDone = ($null -ne $inPlace -and $runView.Visibility -ne "Visible" -and (Test-GuiQuietOutcome -Status $Status -Outcome $Outcome))

    # Com um próximo passo na faixa (ameaças que pedem ação), rodar de novo não resolve nada: o botão sairia do lugar dele.
    $hasNext = -not [string]::IsNullOrWhiteSpace([string](Get-WinForgeJsonValue -Object $view -Name "Next" -Default ""))
    $hideSummary = [bool](Get-WinForgeJsonValue -Object $view -Name "HideSummary" -Default $false)
    # "Nada a fazer" (outro antivírus no lugar, nada para limpar) também não muda rodando de novo; "Cancelado" muda.
    $nothing = ($null -ne $Outcome -and [string]$Outcome.Kind -eq "Skipped" -and -not (Test-WinForgeCanceledText -Text ([string]$Outcome.Detail)) -and -not (Test-WinForgeRestartingText -Text ([string]$Outcome.Detail)))
    # Os históricos, só de ver (sem veredito), mostrariam a mesma coisa de novo.
    $viewOnly = (-not $view.ShowBanner -and $script:LastAction -is [hashtable] -and [string]$script:LastAction["Command"] -in @("Show-WinForgeMaintenanceHistory", "Show-WinForgeChangeHistory"))
    $rerunButton.Visibility = $(if ($null -ne $script:LastAction -and -not $isTweak -and -not $isLong -and -not $hasNext -and -not $nothing -and -not $viewOnly) { "Visible" } else { "Collapsed" })

    # Uma tela que só mostra informações não tem veredito. Quando o resumo diz tudo o que ela escreveu (dados "rótulo :
    # valor", mensagens e seções, como as do Diagnóstico), ele é o conteúdo: aparece com toda a altura e os detalhes
    # técnicos ficam fechados, à mão. Com saída que o resumo não mostra (tabelas, texto de programas), ou quando a ação
    # quebrou, os detalhes se abrem: o conteúdo, ou o motivo, está lá. Com a faixa de resultado, o resumo também usa a
    # altura que sobra (o resumo do Otimizar tem uma linha por etapa), em vez de deixar a janela grande vazia embaixo.
    $script:SummaryExpanded = ($Status -ne "Failed" -and -not $hideSummary -and (($view.ShowBanner -and $script:ActivityEntries.Count -gt 0) -or (-not $view.ShowBanner -and (Test-GuiSummaryIsContent))))
    Set-GuiResultView -View $view

    if ($Status -eq "Failed" -or (-not $view.ShowBanner -and -not $script:SummaryExpanded)) {
        Set-GuiDetailsOpen -Open $true
    }
    else {
        Update-GuiSummaryHeight -Refresh

        # Com o resumo de etapas (o "Resumo" do fim do Otimizar), a tela abre nele, e não no fim da lista: é lá que está a
        # etapa que o botão da faixa resolve. Com um próximo passo na faixa de outra ação (as ameaças que pedem ação), abre
        # na última seção, a da lista: numa janela baixa, o fim dela deixaria a primeira ameaça cortada.
        if ($view.ShowBanner) { Show-GuiSummarySection -Title $(if ($hasNext -and -not $isLong) { "" } else { (Get-WinForgeText 'Resumo') }) }
    }

    if ($null -ne $inPlace -and -not $quietDone -and $script:CurrentPage -eq $inPlace.Page -and $pagesView.Visibility -eq "Visible") {
        # A chave terminou com algo a ler (ficou como estava, falhou, pede reinício): o resultado abre, como nas outras ações.
        Show-GuiRunView
    }

    # Se a pessoa estava em outra página, o resultado fica na faixa até ela ver; se a janela não está em primeiro
    # plano, o botão pisca na barra de tarefas e mostra a cor do resultado. A chave que terminou na linha não tem o que ver.
    $script:RunUnseen = ($runView.Visibility -ne "Visible" -and -not $quietDone)
    Update-GuiRunStrip

    if (-not $window.IsActive -and $view.Notify -and -not $quietDone) {
        Set-GuiTaskbarProgress -State $view.Taskbar -Value 1
        Set-GuiTaskbarFlash -On $true
    }

    if ($quietDone) {
        # A linha mostra o estado lido de novo; o leitor de tela ouve como o recurso ficou. O Modo escuro troca o tema da
        # janela (com a aparência Automática), e a página é refeita com o estado novo: aí o foco e o aviso vão para a linha
        # nova, quando a lista fica pronta.
        if ($script:CurrentPage -eq $inPlace.Page) {
            $themed = $false
            try { $themed = [bool](Update-GuiTheme) } catch { Write-Verbose "Tema: $($_.Exception.Message)" }

            if ($themed) {
                $script:TweakRefocus = @{ Id = [string]$inPlace.Id; Page = [string]$inPlace.Page; Refocus = [bool]$inPlace.HadFocus }
            }
            else {
                try { Update-GuiTweakRow -Id ([string]$inPlace.Id) -Refocus ([bool]$inPlace.HadFocus) } catch { Write-Verbose "Linha do ajuste: $($_.Exception.Message)" }
            }
        }
    }
    else {
        Send-GuiAnnouncement -Element $(if ($view.ShowBanner) { $resultBannerTitle } else { $runStatus })
    }

    if ($runView.Visibility -eq "Visible") {
        # O foco vai para o botão de destaque: o do próximo passo, quando há um, senão o Voltar.
        if ($hasNext) { [void]$resultAction.Focus() } else { [void]$backButton.Focus() }
    }
    elseif ($script:CurrentPage -eq "home") {
        # Os cartões do Início (última manutenção, espaço livre...) mudaram com a ação: lê de novo, no lugar.
        Request-GuiHomeRefresh -Force
    }

    # Uma ação pode ter trocado o tema do Windows (o ajuste Modo escuro): com "Automático", a janela acompanha já.
    try { [void](Update-GuiTheme) } catch { Write-Verbose "Tema: $($_.Exception.Message)" }

    # A atualização com um clique: o instalador da versão nova espera esta janela fechar para trocar os arquivos. Um
    # instante para a faixa "Instalando a..." aparecer antes.
    if ((Get-WinForgeAppExitRequest) -eq "update") { $script:UpdateExitTimer.Start() }
}

function Show-GuiUpdateResult {
    # Aberta pelo instalador depois de uma atualização: diz como ela terminou, uma vez.
    $update = $null

    try { $update = Read-WinForgeUpdateResult } catch { $update = $null }

    if ($null -eq $update) { return }

    $message = Get-WinForgeUpdateResultText -Result $update
    [void](Show-GuiMessage -Icon $(if ($message.Ok) { "Information" } else { "Warning" }) -Title $message.Title -Text $message.Text)
}

function Update-GuiRunView {
    try {
        if ($null -eq $script:GuiSession) { return }

        $atBottom = (($outputBox.VerticalOffset + $outputBox.ViewportHeight) -ge ($outputBox.ExtentHeight - 24))
        $update = Read-WinForgeGuiUpdate -Session $script:GuiSession

        foreach ($item in $update.Items) {
            $script:OutputBacklog.Enqueue($item)
        }

        # Desenhar a saída custa caro (o resumo classifica cada linha): cada volta do relógio desenha o que couber em
        # alguns milésimos e deixa o resto para a próxima, e a janela continua respondendo durante uma saída enorme.
        $shown = 0
        $watch = [System.Diagnostics.Stopwatch]::StartNew()

        while ($script:OutputBacklog.Count -gt 0 -and ($shown -lt $script:OutputMinItems -or $watch.ElapsedMilliseconds -lt $script:OutputBudgetMs)) {
            $item = $script:OutputBacklog.Dequeue()

            # Uma linha que a janela não consegue desenhar fica de fora da tela (o log da sessão tem todas): ela não pode
            # interromper uma ação de uma hora no meio do DISM.
            try {
                Add-GuiOutputItem -Item $item
            }
            catch {
                Write-Verbose "Linha da saída: $($_.Exception.Message)"
                $script:CurrentRuns = New-Object System.Collections.ArrayList
                $script:CurrentText = ""
            }

            $shown++
        }

        if ($shown -gt 0 -and $atBottom) {
            $outputBox.ScrollToEnd()
        }

        Sync-GuiGrowingSummary

        # A ação só termina na tela quando tudo o que ela escreveu já foi desenhado.
        $backlogEmpty = ($script:OutputBacklog.Count -eq 0)

        if ($update.Status -eq "Running") {
            $runElapsed.Text = "· $(Format-WinForgeClock -Span (Get-GuiRunElapsed))"
        }

        if ($update.ProgressVersion -ne $script:ProgressVersionShown) {
            $script:ProgressVersionShown = $update.ProgressVersion
            $info = $update.Progress

            if ($null -ne $info -and -not $info.Completed) {
                # A porcentagem da ferramenta vai no texto (a barra pode ser a do Otimizar inteiro), salvo quando ela já diz.
                $percentText = $(if ($info.Percent -ge 0 -and "$($info.Activity) $($info.Status)" -notmatch '[0-9]\s*%') { "$([int][Math]::Min(100, $info.Percent))%" } else { "" })
                $progressText.Text = (@($info.Activity, $info.Status, $percentText) | Where-Object { $_ }) -join " · "

                # Uma ação que ainda não escreveu nenhum título (o Verificar o PC lendo o PC, o ponto de restauração sendo
                # criado) mostra o que está fazendo em destaque, em vez de "Em andamento".
                if ($runStepText.Text -eq (Get-WinForgeText 'Em andamento') -and -not [string]::IsNullOrWhiteSpace([string]$info.Activity)) { Set-GuiRunStep -Text ([string]$info.Activity) }

                # Com etapas numeradas, a barra é a da execução inteira, e a porcentagem da ferramenta fica no texto. Sem
                # porcentagem (a verificação de vírus, o Windows Update procurando), a faixa corre por cima da barra: parada,
                # ela pareceria travada por minutos.
                $fraction = $(if ($info.Percent -ge 0) { [Math]::Min([double]100, [double]$info.Percent) / 100 } else { 0.0 })
                $overall = Update-GuiOverallProgress -Fraction $fraction
                $runProgress.Tag = $(if ($overall -and $info.Percent -lt 0) { "busy" } else { $null })

                if (-not $overall) {
                    if ($info.Percent -ge 0) {
                        $runProgress.IsIndeterminate = $false
                        $runProgress.Value = [Math]::Min([double]100, [double]$info.Percent)
                        Set-GuiTaskbarProgress -State Normal -Value ($runProgress.Value / 100)
                    }
                    else {
                        $runProgress.IsIndeterminate = $true
                        Set-GuiTaskbarProgress -State Indeterminate
                    }
                }
            }
            else {
                $progressText.Text = ""
                $runProgress.Tag = $null

                if (-not (Update-GuiOverallProgress -Fraction 0.0)) {
                    $runProgress.IsIndeterminate = $true
                    Set-GuiTaskbarProgress -State Indeterminate
                }
            }
        }

        # A pergunta espera o texto que veio antes dela (a explicação do que vai ser perguntado) aparecer na tela.
        if ($backlogEmpty -and $null -ne $update.Prompt -and $null -eq $script:ShownPrompt -and -not $update.Prompt.Done.WaitOne(0)) {
            # Uma pergunta é a ação esperando pela pessoa: traz a execução de volta e, com outra janela na frente (a da Steam
            # depois de desinstalar um jogo, por exemplo), avisa na barra de tarefas.
            if ($runView.Visibility -ne "Visible") { Show-GuiRunView }
            if (-not $window.IsActive) { Set-GuiTaskbarFlash -On $true }

            Show-GuiPromptBar -Prompt $update.Prompt
        }

        if ($update.Status -ne "Running" -and $backlogEmpty) {
            Complete-GuiRun -Status $update.Status -Outcome $update.Outcome
        }
        else {
            Update-GuiRunStrip
        }
    }
    catch {
        $failure = $_.Exception.Message
        $elapsed = Get-GuiRunElapsed

        # Sem a saída na tela não há como acompanhar a ação: interrompe-a em vez de deixá-la rodando escondida. A sessão
        # é descartada (a próxima ação abre outra): parada assim, ela ficaria marcada como "em execução" para sempre e
        # recusaria qualquer ação nova até a janela ser reaberta.
        try { Stop-WinForgeGuiCommand -Session $script:GuiSession } catch { Write-Verbose "Parar a ação: $($_.Exception.Message)" }
        try { Close-WinForgeGuiSession -Session $script:GuiSession } catch { Write-Verbose "Fechar a sessão: $($_.Exception.Message)" }
        $script:GuiSession = $null
        $script:OutputBacklog.Clear()

        $script:Timer.Stop()
        $script:Running = $false
        $script:ShownPrompt = $null
        $promptBar.Visibility = "Collapsed"
        try { Restore-GuiAroundPrompt } catch { Write-Verbose "Pergunta: $($_.Exception.Message)" }
        $progressPanel.Visibility = "Collapsed"
        $stopButton.Visibility = "Collapsed"
        $backButton.Visibility = "Visible"
        $runStrip.Visibility = "Collapsed"
        Set-GuiTaskbarProgress -State None

        # O resultado aparece como o de uma ação interrompida (com os detalhes abertos), e não uma tela parada.
        try {
            $script:LastRunView = Get-WinForgeRunView -Status "Stopped" -Elapsed $elapsed
            Set-GuiResultView -View $script:LastRunView
            Set-GuiDetailsOpen -Open $true
        }
        catch {
            Set-GuiRunStatus -Text (Get-WinForgeText 'Não foi concluído') -DotColor $script:Theme.Bad
        }

        [void](Show-GuiMessage -Icon Error -Title (Get-WinForgeText 'Ação interrompida') -Text (Get-WinForgeText "A janela parou de acompanhar a ação e, por segurança, ela foi interrompida.`n`nO que já foi feito continua feito. Tente de novo; se acontecer outra vez, abra Sobre o WinForge > Pasta de logs e relatórios e envie o log mais recente ao suporte.`n`nDetalhe técnico: {0}" "$failure"))
    }
}

function Get-GuiModifierFlags {
    # As teclas Alt, Ctrl e Shift apertadas agora (System.Windows.Input.ModifierKeys como número).
    return [int][System.Windows.Input.Keyboard]::Modifiers
}

function Get-GuiBasePage {
    # A página aberta de verdade. Durante uma busca, é a de onde ela começou ("search" não é uma página).
    if ($script:CurrentPage -eq "search") { return $script:SearchBack }

    return $script:CurrentPage
}

function Request-GuiAdministrator {
    # A janela fica sem Administrador quando o aviso do Windows foi recusado ao abrir (ou o Windows não elevou). Quando uma
    # ação exige, oferece reabrir elevada, na mesma página e já rodando a ação pedida (Action = Id da navegação). Devolve
    # verdadeiro se a ação pode seguir agora (já é Administrador).
    param (
        [Parameter(Mandatory)][string]$Reason,
        [string]$Action = ""
    )

    if ($script:IsAdmin) { return $true }

    $answer = Show-GuiMessage -Buttons YesNo -Icon Question -Default Yes -Title (Get-WinForgeText 'Reabrir como Administrador?') -Text (Get-WinForgeText "{0}`n`nPara continuar, o WinForge precisa ser reaberto como Administrador, na mesma página." "$Reason") `
        -YesText (Get-WinForgeText 'Reabrir') -YesIcon "admin" -NoText (Get-WinForgeText 'Cancelar')

    if ($answer -ne "Yes") { return $false }

    $page = Get-GuiBasePage
    if ($page -notmatch '^[a-z]+$') { $page = "home" }

    if (Start-GuiRelaunch -Page $page -Action $Action -Elevated -Handover) {
        # A janela nova já foi aberta: fecha esta sem perguntar de novo.
        $script:ForceClose = $true
        $window.Close()
    }
    else {
        [void](Show-GuiMessage -Icon Warning -Title (Get-WinForgeText 'O WinForge continua sem Administrador') -Text (Get-WinForgeText 'O Windows não concedeu a permissão. Tente de novo e aceite o aviso do Windows (Controle de Conta de Usuário).'))
    }

    return $false
}

function Update-GuiHintPosition {
    # Move a dica para onde o cursor de um campo vazio fica (GetRectFromCharacterIndex), no mesmo contêiner da dica. Com
    # texto, nada muda: a dica está escondida, e um texto longo rolado para o lado deslocaria a conta.
    param (
        [Parameter(Mandatory)]$TextBox,
        [Parameter(Mandatory)]$Hint
    )

    if ([string]$TextBox.Text -ne "") { return }

    try {
        $caret = $TextBox.GetRectFromCharacterIndex(0)
        if ($caret.IsEmpty -or [double]::IsNaN($caret.X) -or [double]::IsInfinity($caret.X)) { return }

        $parent = [System.Windows.Media.VisualTreeHelper]::GetParent($Hint)
        $caretX = $TextBox.TranslatePoint((New-Object System.Windows.Point ($caret.X, 0)), $parent).X
        $hintX = $Hint.TranslatePoint((New-Object System.Windows.Point (0, 0)), $parent).X
        $margin = $Hint.Margin
        $left = $margin.Left + ($caretX - $hintX)

        if ([Math]::Abs($left - $margin.Left) -ge 0.5 -and $left -ge 0) {
            $Hint.Margin = New-Object System.Windows.Thickness ($left, $margin.Top, $margin.Right, $margin.Bottom)
        }
    }
    catch {
        # Sem a posição (campo ainda não desenhado), vale a margem do XAML.
    }
}

function Wait-GuiWarmup {
    # Uma ação pedida enquanto o host da janela ainda compila em segundo plano espera por ele (no máximo 30 segundos), em
    # vez de compilar outro igual ao mesmo tempo.
    $reader = $script:WarmupReader

    if ($null -eq $reader) { return }

    $deadline = (Get-Date).AddSeconds(30)

    while ($null -ne $reader.Ps -and (Get-Date) -lt $deadline) {
        if ($null -ne (Receive-WinForgeGuiRead -Reader $reader)) { break }
        Start-Sleep -Milliseconds 50
    }

    Close-WinForgeGuiReader -Reader $reader
    $script:WarmupReader = $null
}

function Start-GuiAction {
    param (
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][string]$Command,
        [bool]$RequiresAdmin = $false,

        # Só para a página de ajustes: o ajuste que a lista deve mostrar de novo ao voltar da ação.
        [string]$FocusTweak = "",

        # O item da navegação que pediu a ação: se for preciso reabrir como Administrador, a janela nova já o roda.
        [string]$NavId = "",

        # A chave de um ajuste (FocusTweak): a ação roda com a página na tela, e a linha diz "Alterando…". A tela de
        # execução só abre se a ação perguntar algo ou terminar com algo a ler (Complete-GuiRun).
        [switch]$InPlace
    )

    if ($script:Running) {
        [void](Show-GuiMessage -Icon Information -Title (Get-WinForgeText 'Já existe uma ação em andamento') -Text (Get-WinForgeText "`"{0}`" ainda está rodando. Aguarde terminar ou use Parar.`n`nPara voltar a ela, use o botão Ver, na faixa no alto da página." "$($runTitle.Text)"))
        return
    }

    if ($RequiresAdmin -and -not (Request-GuiAdministrator -Reason (Get-WinForgeText 'A ação ''{0}'' precisa de permissão de Administrador.' "$Label") -Action $NavId)) {
        return
    }

    try {
        if ($null -eq $script:GuiSession) {
            Wait-GuiWarmup
            $script:GuiSession = New-WinForgeGuiSession -ModuleRoot $moduleRoot -Modules $script:ActionModules
        }

        Reset-GuiOutput
        Reset-GuiActivity
        $script:OutputBacklog.Clear()
        $script:LastAction = @{ Label = $Label; Command = $Command; RequiresAdmin = $RequiresAdmin; FocusTweak = $FocusTweak }
        $script:InPlaceRun = $null
        $script:RunPage = $script:CurrentPage
        $script:RunUnseen = $false
        $script:LastRunView = $null
        $runTitle.Text = $Label
        try { $runStatus.ClearValue([System.Windows.Automation.AutomationProperties]::NameProperty) } catch { Write-Verbose "Leitor de tela: $($_.Exception.Message)" }
        Set-GuiRunStatus -Text (Get-WinForgeText 'Em execução') -DotColor $script:Theme.Accent
        $runElapsed.Text = "· 00:00"
        $runElapsed.Visibility = "Visible"
        $script:RunWaited = [TimeSpan]::Zero
        $script:PromptShownAt = $null
        $runStatusRow.Visibility = "Visible"
        Set-GuiRunStep -Text (Get-WinForgeText 'Em andamento')
        $progressText.Text = ""
        $runProgress.IsIndeterminate = $true
        $runProgress.Tag = $null
        $runProgress.Visibility = "Visible"
        $progressPanel.Visibility = "Visible"
        $resultBanner.Visibility = "Collapsed"
        $runHero.Visibility = "Visible"
        $stopButton.Visibility = "Visible"
        $backButton.Visibility = "Collapsed"
        $rerunButton.Visibility = "Collapsed"
        $promptBar.Visibility = "Collapsed"
        Set-GuiDetailsOpen -Open $false
        $copyButton.Content = (Get-WinForgeText 'Copiar')
        $saveButton.Content = (Get-WinForgeText 'Salvar')
        $script:ShownPrompt = $null
        $script:ProgressVersionShown = -1
        Set-GuiTaskbarFlash -On $false

        if ($InPlace -and -not [string]::IsNullOrEmpty($FocusTweak) -and $script:TweakRows.ContainsKey($FocusTweak)) {
            # A página fica: a linha diz que está mudando, e a faixa do alto não aparece enquanto ela está na tela.
            $script:InPlaceRun = @{ Id = $FocusTweak; Page = $script:CurrentPage; HadFocus = (Set-GuiTweakRowBusy -Id $FocusTweak) }
            $runStrip.Visibility = "Collapsed"
        }
        else {
            $pagesView.Visibility = "Collapsed"
            $runView.Visibility = "Visible"
            $runStrip.Visibility = "Collapsed"
            $window.UpdateLayout()

            # O foco do teclado sai da caixa de busca (ou do cartão clicado, que sumiu): um Enter a mais não abre a ação
            # de novo.
            [void]$runView.Focus()
        }

        $started = Start-WinForgeGuiCommand -Session $script:GuiSession -Command $Command -Columns (Get-GuiOutputColumns)

        if (-not $started) { throw (Get-WinForgeText 'Já existe uma ação em execução.') }

        $script:Running = $true
        Set-GuiTaskbarProgress -State Indeterminate
        $script:Timer.Start()
    }
    catch {
        # A linha que dizia "Alterando…" volta ao estado lido.
        if ($null -ne $script:InPlaceRun) {
            $id = [string]$script:InPlaceRun.Id
            $script:InPlaceRun = $null
            try { Update-GuiTweakRow -Id $id } catch { Write-Verbose "Linha do ajuste: $($_.Exception.Message)" }
        }

        $pagesView.Visibility = "Visible"
        $runView.Visibility = "Collapsed"
        Set-GuiTaskbarProgress -State None
        [void](Show-GuiMessage -Icon Error -Title (Get-WinForgeText "`"{0}`" não começou" "$Label") -Text (Get-WinForgeText "Tente de novo. Se continuar, feche e abra o WinForge.`n`nDetalhe técnico: {0}" "$(ConvertTo-WinForgeReadableError -Text $_.Exception.Message)"))
    }
}

function Test-GuiInPlaceHere {
    # Se uma chave está mudando na própria linha e a página dela está na tela.
    return ($null -ne $script:InPlaceRun -and $script:Running -and $script:CurrentPage -eq [string]$script:InPlaceRun.Page -and $pagesView.Visibility -eq "Visible")
}

function Test-GuiQuietOutcome {
    # Se o fim de uma ação não tem nada a ler além do novo estado (a chave de um ajuste que mudou sem aviso: Quiet, de
    # Set-WinForgeResultView): ela terminou, deu certo e não pede reinício nem um próximo passo.
    param (
        [string]$Status,
        $Outcome = $null
    )

    if ($Status -ne "Completed" -or $null -eq $Outcome) { return $false }
    if ([string]$Outcome.Kind -ne "Ok") { return $false }
    if ([bool](Get-WinForgeJsonValue -Object $Outcome -Name "RebootRequired" -Default $false)) { return $false }
    if (-not [string]::IsNullOrWhiteSpace([string](Get-WinForgeJsonValue -Object $Outcome -Name "Next" -Default ""))) { return $false }

    return [bool](Get-WinForgeJsonValue -Object $Outcome -Name "Quiet" -Default $false)
}

function Get-GuiOutsideNote {
    # O que a dica e o leitor de tela dizem de um item que abre fora do WinForge: o site abre no navegador; os outros, no
    # Windows (uma janela dele ou o Explorador de Arquivos).
    param ([Parameter(Mandatory)]$Item)

    if ([string](Get-WinForgeJsonValue -Object $Item -Name "Shortcut" -Default "") -eq "Website") { return (Get-WinForgeText 'Abre no navegador') }
    return (Get-WinForgeText 'Abre no Windows')
}

function Open-GuiShortcut {
    param ([Parameter(Mandatory)][string]$Name, [string]$Title = "")

    if ([string]::IsNullOrWhiteSpace($Title)) { $Title = $Name }

    $opened = $false

    try {
        $opened = [bool](Open-WinForgeShortcut -Name $Name -Quiet)
    }
    catch {
        # O motivo fica no log detalhado; a mensagem abaixo diz o que fazer.
        Write-Verbose "Atalho ${Name}: $($_.Exception.Message)"
        $opened = $false
    }

    # Recusar o aviso de Administrador do Windows (a Restauração do Sistema pede) foi a resposta da pessoa: sem mensagem.
    if (-not $opened) {
        $cancelled = $false
        try { $cancelled = ([string](Get-WinForgeShortcutLastError) -eq "Cancelled") } catch { Write-Verbose "Atalho cancelado: $($_.Exception.Message)"; $cancelled = $false }
        if ($cancelled) { return }
    }

    if (-not $opened) {
        # As pastas (Downloads e logs) existem em qualquer edição; para elas, "recurso inexistente" seria enganoso.
        $reason = $(if ($Name -in @("Downloads", "LogFolder")) { (Get-WinForgeText 'O Explorador de Arquivos não abriu a pasta. Tente abri-la manualmente.') } elseif ($Name -eq "Website") { (Get-WinForgeText 'O navegador não abriu. O endereço do site é {0}.' "$(Get-WinForgeWebsiteUrl)") } else { (Get-WinForgeText 'O recurso pode não existir nesta edição do Windows.') })
        [void](Show-GuiMessage -Icon Warning -Title (Get-WinForgeText "`"{0}`" não abriu" "$Title") -Text $reason)
    }
}

function Get-GuiNavCommand {
    # O comando de um cartão vem da tabela de navegação; só nomes de função válidos chegam ao executor.
    param ([Parameter(Mandatory)]$Item)

    if ([string]$Item.Command -notmatch '^[A-Za-z]+-[A-Za-z0-9]+$') {
        throw (Get-WinForgeText 'Comando inválido na navegação: {0}' "$($Item.Command)")
    }

    return [string]$Item.Command
}

function Get-GuiTweakCommand {
    # O comando da chave de um ajuste. A chave já é a confirmação; -Ask deixa a ação perguntar (estado não identificado).
    # -Want: o estado que a chave pediu ("On" ou "Off"); se o Windows já está assim, a ação não muda nada.
    param (
        [Parameter(Mandatory)][string]$Id,
        [switch]$Ask,
        [ValidateSet("", "On", "Off")][string]$Want = ""
    )

    if ($Id -notmatch '^[a-z0-9][a-z0-9-]*$') {
        throw (Get-WinForgeText 'Identificador de ajuste inválido: {0}' "$Id")
    }

    $command = "Invoke-WinForgeTweakToggle -Tweak (Get-WinForgeTweakById -Id '$Id')"
    if (-not $Ask) { $command += " -AlreadyConfirmed" }
    if ($Want) { $command += " -Want $Want" }

    return $command
}

function Hide-GuiRunView {
    # A página (ou a busca) toma o lugar da tela de execução. A ação que ainda roda, ou que terminou sem a pessoa ver o
    # resultado, continua na faixa do alto da página; a que ela já viu terminar sai da faixa.
    if ($runView.Visibility -eq "Visible" -and -not $script:Running) { $script:RunUnseen = $false }

    $runView.Visibility = "Collapsed"
    $pagesView.Visibility = "Visible"
    Update-GuiRunStrip
}

function Show-GuiRunBack {
    # Sai da tela de execução. Uma ação aberta a partir da busca volta para os resultados dela; as demais, para a página.
    $copyButton.Content = (Get-WinForgeText 'Copiar')

    if ($script:SearchActive -and -not [string]::IsNullOrWhiteSpace($searchBox.Text)) {
        Show-GuiSearchResults -Query $searchBox.Text
        return
    }

    # Depois de ligar ou desligar um ajuste, a lista volta já nele (com o novo estado), em vez de voltar ao topo.
    $page = Get-GuiBasePage
    $focus = ""

    $navPage = Get-WinForgeNavPage -Id $page

    if ($null -ne $navPage -and $navPage.Kind -eq "Tweaks" -and $script:LastAction -is [hashtable]) {
        $focus = [string]$script:LastAction.FocusTweak
    }

    Show-GuiPage -Id $page -FocusTweak $focus
}
