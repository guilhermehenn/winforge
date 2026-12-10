# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# Reparo: DISM, SFC, CHKDSK, a otimização da unidade do sistema, a busca de dispositivos e a fila de impressão.
# As que entram no Otimizar (DISM, SFC, CHKDSK, otimização e dispositivos) aceitam -Embedded (sem cabeçalho, pergunta nem
# pausa) e -PassThru (devolvem um WinForge.Result em vez de não devolver nada).

$script:WinForgeChkdskRepairPending = $false


# ---------------------------------------------------------------------------
# Interpretação das saídas
# ---------------------------------------------------------------------------

function Test-WinForgeChkdskRepairRequired {
    param (
        [int]$ExitCode,
        [string]$OutputText
    )

    # Códigos do CHKDSK: 0 = sem erros; 1 = erros encontrados e corrigidos;
    # 2 = limpeza/avisos sem /f (não exige reparo offline por si só); 3 = não foi possível verificar/reparar.
    # O código de saída e o nome do comando (/spotfix) não mudam com o idioma; as frases, sim (e aceitam letras trocadas).
    if ($ExitCode -ge 3) {
        return $true
    }

    return (
        $OutputText -match "(?i)spotfix" -or
        $OutputText -match "(?i)offline repair" -or
        $OutputText -match "(?i)reparo offline" -or
        $OutputText -match "(?i)next restart" -or
        $OutputText -match "(?i)pr.{1,3}xima reinicializa" -or
        $OutputText -match "(?i)reparaci.{1,3}n sin conexi.{1,3}n|pr.{1,3}ximo reinicio|siguiente reinicio"
    )
}


function Get-WinForgeCbsLogPath {
    # Montado como texto: o caminho também aparece na tela, e o Join-Path recusaria uma unidade que não existe.
    return ((Get-WinForgeWindowsFolder) + "\Logs\CBS\CBS.log")
}


function Get-WinForgeDismLogPath {
    # O registro do DISM, onde ele grava por padrão (%WINDIR%\Logs\DISM\dism.log, o caminho que ele mesmo diz ao falhar).
    return ((Get-WinForgeWindowsFolder) + "\Logs\DISM\dism.log")
}


function Read-WinForgeCbsLogTail {
    # O final do CBS.log (o arquivo pode ter centenas de megabytes e está em uso pelo Windows). Devolve as linhas,
    # ou lista vazia se não for possível ler.
    param ([int]$MaxBytes = 8MB)

    try {
        $path = Get-WinForgeCbsLogPath

        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }

        $stream = New-Object System.IO.FileStream ($path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)

        try {
            if ($stream.Length -gt $MaxBytes) { [void]$stream.Seek(-$MaxBytes, [System.IO.SeekOrigin]::End) }

            $reader = New-Object System.IO.StreamReader ($stream, [System.Text.Encoding]::UTF8)
            $text = $reader.ReadToEnd()
        }
        finally {
            $stream.Dispose()
        }

        return @($text -split "\r?\n")
    }
    catch {
        return @()
    }
}


function Get-WinForgeSfcLogFileName {
    # O nome do arquivo numa linha [SR] do CBS.log, sem a pasta: "[l:16]'WSHost.exe' of ..." (Windows 10 e 11),
    # "[l:14{7}]"url.dll" of ..." (formato da documentação), "\??\C:\WINDOWS\WinStore\\WSHost.exe; ..." ou
    # "[ml:...]"??\C:\WINDOWS\WinStore"[l:20{10}]"WSHost.exe"; ...". "" quando não há nome reconhecível.
    param ([string]$Text)

    $name = ""

    if ($Text -match "^\s*\[[^\]]*\]'([^']+)'") { $name = $Matches[1] }
    else {
        $quoted = @([regex]::Matches(($Text -split ";")[0], '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })

        if ($quoted.Count -gt 0) { $name = $quoted[$quoted.Count - 1] }
        else { $name = (($Text -split ";")[0] -split " of ")[0].Trim() }
    }

    $name = ($name -split "\\")[-1].Trim()

    return $name
}


function Get-WinForgeSfcLogSummary {
    <#
    O que o CBS.log registrou do SFC desde $Since (as linhas [SR] não mudam com o idioma do Windows). CannotRepair =
    arquivos que o SFC não conseguiu reparar, cada um uma vez: o SFC repete "Cannot repair member file" a cada passada
    e ainda escreve "Could not reproject corrupted file" para o mesmo arquivo. CannotRepairNames = os nomes desses
    arquivos; Repaired = linhas de arquivos reparados. Linhas sem data (continuações) valem para a última data lida.
    Um arquivo que aparece como "sem reparo" e depois como reparado ("Repairing corrupted file", "Repaired file") sai da
    lista: o SFC tenta de novo por outro caminho e consegue.
    O CBS.log grava a hora sem frações de segundo: a margem de 2 segundos cobre isso sem alcançar uma passada anterior.
    #>
    param (
        [AllowEmptyCollection()][string[]]$Lines = @(),
        [Parameter(Mandatory)][datetime]$Since
    )

    $limit = $Since.AddSeconds(-2)
    $current = $null
    $cannot = [ordered]@{}
    $unnamed = 0
    $repaired = 0

    foreach ($line in @($Lines)) {
        if ($line -match '^([0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2})') {
            try { $current = [datetime]::ParseExact($Matches[1], "yyyy-MM-dd HH:mm:ss", [System.Globalization.CultureInfo]::InvariantCulture) } catch { $current = $null }
        }

        if ($null -eq $current -or $current -lt $limit) { continue }

        if ($line -match '\[SR\] (Cannot repair member file|Could not reproject corrupted file)(.*)$') {
            $name = Get-WinForgeSfcLogFileName -Text $Matches[2]

            if ($name) {
                $key = $name.ToLowerInvariant()
                if (-not $cannot.Contains($key)) { $cannot[$key] = $name }
            }
            else {
                $unnamed++
            }
        }
        elseif ($line -match '\[SR\] (Repairing (corrupted )?file|Repaired file)(.*)$') {
            $repaired++
            # "... WSHost.exe from store" e "... by copying from backup": a origem do reparo não faz parte do nome.
            $name = Get-WinForgeSfcLogFileName -Text ($Matches[3] -replace '\s+(from store|by copying).*$', '')

            if ($name) { $cannot.Remove($name.ToLowerInvariant()) }
        }
    }

    # Sem nenhum nome legível, o total são as linhas: o fato de haver arquivos sem reparo continua valendo.
    $count = $cannot.Count
    if ($count -eq 0) { $count = $unnamed }

    return [PSCustomObject]@{
        CannotRepair      = $count
        CannotRepairNames = @($cannot.Values)
        Repaired          = $repaired
    }
}


function Format-WinForgeExitCode {
    # Códigos pequenos ficam em decimal ("87"); os negativos ou grandes (HRESULT do DISM, como 0x800F081F) vão em
    # hexadecimal, que é como se pesquisa o erro.
    param ([int]$ExitCode)

    if ($ExitCode -lt 0 -or $ExitCode -gt 65535) {
        return ("0x{0:X8}" -f $ExitCode)
    }

    return [string]$ExitCode
}


function Get-WinForgeSfcUnrepairedResult {
    # A ressalva "o SFC não reparou tudo": com o CBS.log lido, diz quantos arquivos e quais; sem ele, só o fato.
    param ($LogSummary = $null)

    # A quantidade só é dita quando os nomes foram lidos (linhas sem nome podem repetir o mesmo arquivo).
    $names = @()

    if ($null -ne $LogSummary) {
        $names = @($LogSummary.CannotRepairNames | Where-Object { $_ })
    }

    $count = $names.Count
    $detail = (Get-WinForgeText 'há arquivos corrompidos que o SFC não conseguiu reparar')

    if ($count -eq 1) { $detail = (Get-WinForgeText '1 arquivo corrompido não pôde ser reparado') }
    elseif ($count -gt 1) { $detail = (Get-WinForgeText '{0} arquivos corrompidos não puderam ser reparados' "$count") }

    $notes = @()

    if ($count -gt 0) {
        $shown = @($names | Select-Object -First 5)
        $text = Join-WinForgeList -Items $shown
        if ($count -gt $shown.Count) { $text = ($shown -join ", ") + (Get-WinForgeText ' e mais {0}' "$($count - $shown.Count)") }
        $notes += (Get-WinForgeText 'Arquivos que o SFC não reparou: {0}.' "$text")
    }

    $notes += (Get-WinForgeText 'O registro completo fica em {0}.' "$(Get-WinForgeCbsLogPath)")

    return (New-WinForgeResult -Kind Warning -Detail $detail -Data @{ Unrepaired = $true; Notes = $notes })
}


function Get-WinForgeSfcResult {
    # O SFC devolve 0 mesmo quando encontra arquivos que não consegue reparar; a conclusão está no texto. As frases
    # mudam com o idioma e a página de código (aceitam letras trocadas), então o CBS.log (LogSummary) confirma.
    param (
        [int]$ExitCode,
        [string]$OutputText,
        $LogSummary = $null
    )

    # Em espanhol, as frases do SFC são "Protección de recursos de Windows ..." (e a da reparação pendente pede reiniciar).
    if ($OutputText -match "(?i)repair pending|reparo.{0,40}pendente|requires reboot|requer.{0,20}rein|exige.{0,20}reinicializa|reparaci.{1,3}n del sistema pendiente|requiere reiniciar") {
        return (New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'há um reparo do Windows pendente; depois de reiniciar, rode o SFC de novo') -Data @{ RebootRequired = $true })
    }

    if ($OutputText -match "(?i)unable to fix|n.{1,3}o p.{1,3}de (corrigir|reparar)|n.{1,3}o foi poss.{1,3}vel (corrigir|reparar)|n.{1,3}o conseguiu (corrigir|reparar)|no (pudo|consigui.{1,3}) (corregir|reparar)") {
        # Unrepaired: quem chama (DISM + SFC) usa o fato para decidir se vale reparar a imagem e repetir o SFC.
        return (Get-WinForgeSfcUnrepairedResult -LogSummary $LogSummary)
    }

    # O SFC pode avisar que não conseguiu rodar e ainda assim sair com código 0; isso não é "tudo certo".
    if ($OutputText -match "(?i)could not (perform|start)|n.{1,3}o p.{1,3}de (executar|iniciar)|no pudo (realizar|iniciar)") {
        # O SFC depende do serviço Instalador de Módulos do Windows (TrustedInstaller); desativado por algum "otimizador",
        # o SFC nem começa.
        return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o SFC não conseguiu executar a verificação') -Data @{ Notes = @((Get-WinForgeText 'Se o serviço Instalador de Módulos do Windows estiver desativado, volte-o para Manual, reinicie e tente de novo.')) })
    }

    $saysRepaired = ($OutputText -match "(?i)successfully repaired|reparou com .{1,3}xito|reparad[oa]s? com .{1,3}xito|los repar.{1,3}\s+correctamente")
    $saysClean = ($OutputText -match "(?i)did not find any integrity violations|n.{1,3}o encontrou nenhuma viola|no encontr.{1,3}\s+ninguna\s+infracci")

    # O CBS.log só decide quando o SFC não disse com clareza como terminou. A Microsoft documenta linhas "Cannot repair
    # member file" de arquivos que o SFC não protege, enquanto ele mesmo diz que deu tudo certo: com elas valendo mais que
    # a frase, a Manutenção avisava de arquivos não reparados (e repetia DISM e SFC, de 30 a 60 minutos) todo mês.
    if (-not $saysRepaired -and -not $saysClean -and $null -ne $LogSummary -and [int]$LogSummary.CannotRepair -gt 0) {
        return (Get-WinForgeSfcUnrepairedResult -LogSummary $LogSummary)
    }

    if ($ExitCode -ne 0) {
        return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'código de saída {0}' "$(Format-WinForgeExitCode -ExitCode $ExitCode)"))
    }

    # Sfc: o que o SFC concluiu, para a faixa (Repaired ou Clean).
    if ($saysRepaired -or ($null -ne $LogSummary -and [int]$LogSummary.Repaired -gt 0)) {
        return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'arquivos corrompidos foram encontrados e reparados') -Data @{ Sfc = "Repaired" })
    }

    if ($saysClean) {
        return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'nenhum arquivo corrompido foi encontrado') -Data @{ Sfc = "Clean" })
    }

    return (New-WinForgeResult -Kind Ok)
}


function Get-WinForgeExitCodeResult {
    # Resultado padrão de ferramentas do sistema: 0 = OK; 3010 = OK, mas exige reinício; outros = falha. Só o código:
    # quem precisa ler o texto da saída (o SFC, o DISM) tem o seu analisador.
    param ([int]$ExitCode)

    if ($ExitCode -eq 0) {
        return (New-WinForgeResult -Kind Ok)
    }

    if ($ExitCode -eq 3010) {
        # A faixa da janela já acrescenta "Reinicie o PC para concluir."; o detalhe só diz o que falta.
        return (New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'o Windows termina a operação na próxima reinicialização') -Data @{ RebootRequired = $true })
    }

    return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'código de saída {0}' "$(Format-WinForgeExitCode -ExitCode $ExitCode)"))
}


function Get-WinForgeDismResult {
    <#
    O DISM /RestoreHealth: os códigos comuns de falha viram uma frase (o código vai junto, para pesquisa)
    e uma dica do que fazer. Os três códigos são os da documentação da Microsoft para "arquivos de origem não
    encontrados", "não foi possível baixá-los" e "uma política de rede impediu o download".
    #>
    param (
        [int]$ExitCode,
        [string]$OutputText
    )

    # O DISM busca os arquivos do reparo no Windows Update; num PC de empresa, a política ou o WSUS é que decide.
    # 0x80070422: um "bloqueador de atualizações" costuma desativar o serviço; o Corrigir o Windows Update o volta ao padrão.
    $code = Format-WinForgeExitCode -ExitCode $ExitCode
    $internet = (Get-WinForgeText 'Confira a internet e o Windows Update (Atualizações > Instalar atualizações do Windows) e tente de novo.')
    $company = (Get-WinForgeText 'Num PC de empresa, fale com o suporte de TI.')

    switch ($code) {
        "0x800F081F" { return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o DISM não encontrou os arquivos de que precisa para o reparo — erro {0}' "$code") -Data @{ Notes = @($internet) }) }
        "0x800F0906" { return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o DISM não conseguiu baixar os arquivos de que precisa para o reparo — erro {0}' "$code") -Data @{ Notes = @($internet) }) }
        "0x800F0907" { return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'uma política de rede impediu o DISM de baixar os arquivos do reparo — erro {0}' "$code") -Data @{ Notes = @($company) }) }
        "0x800F0954" { return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o PC busca atualizações num servidor da empresa (WSUS), sem os arquivos do reparo — erro {0}' "$code") -Data @{ Notes = @($company, (Get-WinForgeText 'Num PC de casa, um bloqueador de atualizações pode ter feito isso: desfaça por ele e tente de novo.')) }) }
        "0x80070422" { return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'um serviço de que o DISM precisa está desativado (em geral, o Windows Update) — erro {0}' "$code") -Data @{ Notes = @((Get-WinForgeText 'Use Atualizações > Corrigir o Windows Update para religar o serviço.')) }) }
    }

    # Operações do Windows esperando um reinício (0x800F0806 é o CBS_E_PENDING; 0x800F082F e o 3017 aparecem no mesmo
    # caso): o DISM não repara antes disso, e o que resolve é reiniciar.
    # O conselho de reiniciar vai na faixa (Set-WinForgeDismFailureView): no resumo, a linha final já diz "Reinicie o PC e
    # tente de novo", e uma observação repetiria isso.
    if ($code -in @("0x800F0806", "0x800F082F", "3017")) {
        return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o Windows espera um reinício para terminar outra instalação, e o DISM só repara depois disso — erro {0}' "$code") -Data @{ RebootRequired = $true })
    }

    if ($ExitCode -eq 0) {
        if ($OutputText -match "(?i)corruption was repaired|corrup.{0,40}(foi|foram) reparad|se repar.{1,6}\s+(los\s+)?da.{1,3}os") {
            return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'a imagem do Windows tinha danos e foi reparada') -Data @{ ImageRepaired = $true })
        }

        return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'a imagem do Windows está íntegra'))
    }

    if ($ExitCode -eq 3010) {
        return (New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'o reparo da imagem termina na próxima reinicialização') -Data @{ RebootRequired = $true })
    }

    # Um código sem frase própria (o 1726, de um pedido interno que caiu; o próprio DISM interrompido): o que fazer e onde
    # o DISM anotou o motivo, como o SFC faz com o CBS.log. A faixa (Set-WinForgeDismFailureView) usa a primeira observação.
    return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'código de saída {0}' "$code") -Data @{ Notes = @((Get-WinForgeText 'Reinicie o PC e tente de novo.'), (Get-WinForgeText 'O registro completo fica em {0}.' "$(Get-WinForgeDismLogPath)")) })
}


# ---------------------------------------------------------------------------
# Executor comum
# ---------------------------------------------------------------------------

function Test-WinForgeWindowsBuildBelow {
    # Verdadeiro quando este Windows 10 ou 11 é mais antigo que o build pedido. Sem um build do Windows 10 ou mais novo
    # (leitura falhou), devolve falso: a ferramenta roda e diz o que houver.
    param ([Parameter(Mandatory)][int]$Minimum)

    $build = [int](Get-WinForgeWindowsBuild)

    return ($build -ge 10240 -and $build -lt $Minimum)
}


function Show-WinForgeBatteryNotice {
    <#
    O cuidado com a bateria antes de uma ação longa pedida sozinha, o mesmo do Otimizar, da verificação completa do
    antivírus e da instalação das atualizações: num notebook na bateria, o aviso de ligar o carregador, e a pergunta
    começa no Não. O próprio Windows só desfragmenta e verifica na tomada. Devolve a tecla padrão da pergunta: "N" na
    bateria; "S" na tomada, num desktop ou sem leitura.
    #>
    param ([Parameter(Mandatory)][string]$Message)

    if (-not (Test-WinForgeOnBattery)) { return "S" }

    Write-WinForgeStatus -Type Warning -Notice -Message $Message
    return "N"
}


function Write-WinForgeToolOutcome {
    # A linha final de uma ferramenta: o nome da etapa e o que aconteceu (o ícone já diz se deu certo), seguida das
    # observações que o analisador anexou (Notes: arquivos não reparados, o que fazer diante de um código conhecido).
    param (
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)]$Result
    )

    $detail = ([string]$Result.Detail).Trim().TrimEnd(".")

    switch ($Result.Kind) {
        "Ok" {
            $text = $(if ($detail) { $detail } else { (Get-WinForgeText 'concluído') })
            Write-WinForgeStatus -Type Success -Message "${Title}: $text."
        }
        "Warning" {
            $text = $(if ($detail) { $detail } else { (Get-WinForgeText 'concluído com ressalvas') })
            Write-WinForgeStatus -Type Warning -Message "${Title}: $text."
        }
        "Skipped" {
            $text = $(if ($detail) { $detail } else { (Get-WinForgeText 'não executado') })
            Write-WinForgeStatus -Type Warning -Message "${Title}: $text."
        }
        default {
            # Um detalhe que é só o código ("código de saída 5") precisa do "falhou"; uma frase já diz o que houve.
            $text = (Get-WinForgeText 'falhou')
            if ($detail -match "^código" -or $detail -like (Get-WinForgeText 'código de saída {0}' '*')) { $text = (Get-WinForgeText 'falhou ({0})' "$detail") }
            elseif ($detail) { $text = $detail }
            Write-WinForgeStatus -Type Error -Message "${Title}: $text."
        }
    }

    foreach ($note in @(Get-WinForgeResultData -Result $Result -Name "Notes")) {
        if (-not [string]::IsNullOrWhiteSpace([string]$note)) { Write-WinForgeStatus -Type Info -Message ([string]$note) }
    }
}


function Invoke-WinForgeTool {
    param (
        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$FilePath,

        [string[]]$Arguments = @(),
        [string[]]$Description = @(),
        [string[]]$Warnings = @(),

        # Recebe ExitCode, OutputText, a hora em que a ferramenta começou e se a ação roda dentro de um fluxo (-Embedded),
        # e devolve um WinForge.Result.
        # Padrão: Get-WinForgeExitCodeResult.
        [scriptblock]$ResultParser,

        # Detalhe do resultado "Ok" quando o analisador não deu nenhum (o que a ferramenta fez, para a faixa).
        [string]$SuccessDetail = "",

        # Build mínimo do Windows para a ferramenta (0 = qualquer um) e a versão por extenso, para a mensagem.
        [int]$MinimumBuild = 0,
        [string]$MinimumVersion = "",

        # O que fazer quando o Windows é antigo demais para a ferramenta.
        [string]$UnavailableHint = "",

        # Recebe o WinForge.Result depois da mensagem final, só quando a ação roda sozinha: lugar de um "próximo passo".
        [scriptblock]$AfterResult,

        # A pergunta antes de começar, quando a ação roda sozinha ("Iniciar a verificação agora?"). YesLabel e NoLabel:
        # na janela, os botões dizem o que fazem ("Limpar" e "Cancelar") no lugar de Sim e Não.
        [string]$Question = (Get-WinForgeText 'Deseja continuar?'),
        [string]$YesLabel = "",
        [string]$NoLabel = "",

        # Recebe o WinForge.Result no fim, só quando a ação roda sozinha e a ferramenta rodou: monta a faixa da janela
        # (Set-WinForgeResultView).
        [scriptblock]$ResultView,

        # A ferramenta depende da manutenção dos componentes do Windows (DISM e SFC): com ela esperando um reinício, a
        # ação sozinha não roda e oferece reiniciar (Request-WinForgeRepairRestart).
        [switch]$NeedsServicing,

        # Os textos desse aviso (os parâmetros de Request-WinForgeRepairRestart), quando a ferramenta não é um reparo.
        [hashtable]$ServicingText = @{},

        # Enquanto a ferramenta roda depois do fim da saída (a espera que vem no analisador), o texto ao lado da barra.
        [string]$FinishingStatus = "",

        # Na bateria, quando a ação roda sozinha: o aviso de ligar o carregador, e a pergunta começa no Não
        # (Show-WinForgeBatteryNotice). Para as que levam muitos minutos mexendo no Windows ou no disco.
        [string]$BatteryNotice = "",

        [switch]$Embedded,
        [switch]$PassThru
    )

    Enter-WinForgeAction -Title $Title -Embedded:$Embedded

    $result = $null

    try {
        if (-not (Test-WinForgeElevation -Reason (Get-WinForgeText 'Esta ação exige privilégios de Administrador.'))) {
            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'requer Administrador')
        }
        elseif (-not (Get-Command $FilePath -ErrorAction SilentlyContinue)) {
            Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Comando não encontrado: {0}' "$FilePath")
            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'comando não encontrado')
        }
        elseif ($MinimumBuild -gt 0 -and (Test-WinForgeWindowsBuildBelow -Minimum $MinimumBuild)) {
            # Pedida sozinha, a ação não pôde ser feita (vermelho); num fluxo, a etapa fica de fora (ignorada).
            $detail = (Get-WinForgeText 'esta função exige o {0} ou mais novo' "$MinimumVersion")
            Write-WinForgeStatus -Type $(if ($Embedded) { "Warning" } else { "Error" }) -Message (Get-WinForgeText 'Esta função exige o {0} ou mais novo.' "$MinimumVersion")
            if ($UnavailableHint) { Write-WinForgeStatus -Type Info -Message $UnavailableHint }
            $result = New-WinForgeResult -Kind $(if ($Embedded) { "Skipped" } else { "Failed" }) -Detail $detail
        }
        elseif ($NeedsServicing -and -not $Embedded -and (Test-WinForgeServicingRebootPending)) {
            $result = Request-WinForgeRepairRestart @ServicingText
        }
        else {
            # Sozinha, a ação diz o que a ferramenta faz e quanto pode demorar como mensagens: na janela elas aparecem
            # no resumo, acima da pergunta "Deseja continuar?" (os detalhes técnicos ficam recolhidos durante uma
            # pergunta de Sim e Não). Dentro de um fluxo não há pergunta, e o texto iria só alongar o resumo do fluxo.
            foreach ($line in @($Description) + @($Warnings)) {
                if ($Embedded) { Write-Host "  $line" -ForegroundColor DarkGray }
                else { Write-WinForgeStatus -Type Info -Message $line }
            }

            $defaultKey = "S"
            if (-not $Embedded -and $BatteryNotice) { $defaultKey = Show-WinForgeBatteryNotice -Message $BatteryNotice }

            if ($Description.Count -gt 0 -or $Warnings.Count -gt 0 -or $defaultKey -eq "N") { Write-Host "" }

            Write-WinForgeCommand -Command "$FilePath $($Arguments -join ' ')"
            Write-Host ""

            if (-not $Embedded -and -not (Confirm-WinForgeAction $Question -DefaultKey $defaultKey -YesLabel $YesLabel -NoLabel $NoLabel)) {
                Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Operação cancelada.')
                $result = New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'cancelado pelo usuário')
            }
            else {
                # O andamento vai para a barra de progresso (na janela, o texto ao lado da barra): uma linha
                # "executando" ficaria no resumo depois do fim. DISM e SFC dizem o percentual, e a barra enche com ele.
                Write-Progress -Activity $Title -Status (Get-WinForgeText 'em andamento; não feche o WinForge até terminar')

                # DISM, SFC e a otimização do disco levam minutos: o PC não pode dormir no meio, nem quando a ação roda
                # sozinha (dentro da Manutenção o pedido dela já vale; os pedidos se somam).
                $keepAwake = $false

                try {
                    $keepAwake = Set-WinForgeKeepAwake -Enabled $true
                    $startedAt = Get-Date
                    $run = Invoke-WinForgeCapture -FilePath $FilePath -Arguments $Arguments -Echo -ProgressActivity $Title
                }
                finally {
                    if ($keepAwake) { [void](Set-WinForgeKeepAwake -Enabled $false) }
                    Write-Progress -Activity $Title -Completed
                }

                if ($null -ne $ResultParser) {
                    if ($FinishingStatus) { Write-Progress -Activity $Title -Status $FinishingStatus }

                    try {
                        $result = & $ResultParser $run.ExitCode $run.Text $startedAt ([bool]$Embedded)
                    }
                    finally {
                        if ($FinishingStatus) { Write-Progress -Activity $Title -Completed }
                    }
                }
                else {
                    $result = Get-WinForgeExitCodeResult -ExitCode $run.ExitCode
                }

                if ($result.Kind -eq "Ok" -and [string]::IsNullOrWhiteSpace($result.Detail) -and $SuccessDetail) {
                    $result = New-WinForgeResult -Kind Ok -Detail $SuccessDetail -Data $result.Data
                }

                Write-Host ""
                Write-WinForgeToolOutcome -Title $Title -Result $result

                if ($null -ne $AfterResult -and -not $Embedded) {
                    & $AfterResult $result
                }

                if ($null -ne $ResultView -and -not $Embedded) {
                    [void](& $ResultView $result)
                }
            }
        }
    }
    catch {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Ocorreu um erro ao executar ''{0}'': {1}' "$Title" "$($_.Exception.Message)")
        $result = New-WinForgeResult -Kind Failed -Detail $_.Exception.Message
    }

    $result.Etapa = $Title
    Exit-WinForgeAction -Embedded:$Embedded -Result $result

    if ($PassThru) {
        return $result
    }
}


# ---------------------------------------------------------------------------
# DISM e SFC
# ---------------------------------------------------------------------------

function Request-WinForgeRepairRestart {
    <#
    O DISM e o SFC pedidos sozinhos, com a manutenção dos componentes do Windows esperando um reinício (uma atualização
    que termina de instalar ao reiniciar, Test-WinForgeServicingRebootPending): os dois recusariam o reparo depois de
    minutos (o DISM com 0x800F0806, o SFC com "reparo pendente"). Nada roda: a tela diz por quê e oferece reiniciar, com
    Não como padrão. Devolve o WinForge.Result (ressalva, com o pedido de reinício). Os textos dizem "reparo"; a limpeza
    dos componentes (o DISM /StartComponentCleanup, que recusa do mesmo jeito) passa os dela.
    #>
    param (
        [string]$Note = (Get-WinForgeText 'O Windows espera um reinício para terminar uma atualização: o DISM e o SFC só reparam depois de reiniciar.'),
        [string]$Detail = (Get-WinForgeText 'o Windows espera um reinício para terminar uma atualização; o reparo só roda depois de reiniciar'),
        [string]$Headline = (Get-WinForgeText 'Reinicie antes de reparar'),
        [string]$Reason = (Get-WinForgeText 'Reiniciar agora deixa o Windows pronto para o reparo.'),
        [string]$Comment = (Get-WinForgeText 'Reinicialização solicitada pelo WinForge antes do reparo do Windows (DISM e SFC).'),
        [string]$DeclinedMessage = (Get-WinForgeText 'Reinicialização não iniciada. Depois de reiniciar, rode o reparo de novo.')
    )

    Write-WinForgeStatus -Type Warning -Message $Note

    # Um problema ao oferecer o reinício não muda o resultado: a tela já disse o que fazer.
    try {
        [void](Request-WinForgeRestart -Reason $Reason -Comment $Comment -DeclinedMessage $DeclinedMessage)
    }
    catch {
        Write-Verbose "Oferta de reinício antes do DISM: $($_.Exception.Message)"
    }

    $result = New-WinForgeResult -Kind Warning -Detail $Detail -Data @{ RebootRequired = $true }

    return (Set-WinForgeResultView -Result $result -Headline $Headline -Note $Note)
}


function Invoke-WinForgeDism {
    param (
        [switch]$Embedded,
        [switch]$PassThru
    )

    $parser = {
        param ($ExitCode, $Text)
        Get-WinForgeDismResult -ExitCode $ExitCode -OutputText $Text
    }

    # A faixa: a imagem íntegra ou reparada (aí o próximo passo é o SFC, que tira dela os arquivos bons) e, com o Windows
    # Update desativado, o botão para religá-lo.
    $view = {
        param ($Result)

        if ($Result.Kind -eq "Ok") {
            if (Test-WinForgeResultFlag -Result $Result -Name "ImageRepaired") {
                Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Imagem do Windows reparada') -Note (Get-WinForgeText 'Agora, o SFC confere os arquivos do Windows usando a imagem reparada.') `
                    -Next "repair.sfc" -NextLabel (Get-WinForgeText 'Verificar os arquivos (SFC)')
            }
            else {
                Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Imagem do Windows íntegra') -Note (Get-WinForgeText 'O DISM não encontrou dano a reparar.')
            }
        }
        elseif ($Result.Kind -eq "Warning" -and (Test-WinForgeResultFlag -Result $Result -Name "RebootRequired")) {
            Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reinicie para concluir o reparo') -Note (Get-WinForgeText 'O reparo da imagem do Windows termina ao reiniciar.')
        }
        else {
            Set-WinForgeDismFailureView -Result $Result
        }
    }

    Invoke-WinForgeTool `
        -Title (Get-WinForgeText 'Reparar imagem e componentes (DISM)') `
        -FilePath "dism.exe" `
        -Arguments @("/Online", "/Cleanup-Image", "/RestoreHealth") `
        -Description @((Get-WinForgeText 'Repara a imagem de componentes do Windows, pela internet, em 10 a 30 minutos.')) `
        -Warnings @((Get-WinForgeText 'Parar um tempo em 20% ou 62% é normal.')) `
        -Question (Get-WinForgeText 'Iniciar o reparo da imagem agora?') -YesLabel (Get-WinForgeText 'Reparar') -NoLabel (Get-WinForgeText 'Cancelar') `
        -BatteryNotice (Get-WinForgeText 'Ligue o carregador: o reparo da imagem pode levar até meia hora.') `
        -ResultParser $parser `
        -ResultView $view `
        -NeedsServicing `
        -Embedded:$Embedded -PassThru:$PassThru
}


function Invoke-WinForgeSfc {
    param (
        [switch]$Embedded,
        [switch]$PassThru
    )

    # O CBS.log confirma o que o texto do SFC diz (e cobre o que o texto não deixar claro em outro idioma). Vale o que
    # foi registrado a partir da hora em que o SFC começou.
    $parser = {
        param ($ExitCode, $Text, $StartedAt)

        $summary = $null

        try { $summary = Get-WinForgeSfcLogSummary -Lines (Read-WinForgeCbsLogTail) -Since $StartedAt } catch { $summary = $null }

        Get-WinForgeSfcResult -ExitCode $ExitCode -OutputText $Text -LogSummary $summary
    }

    # Sozinho, o SFC não corrige a imagem de onde tira os arquivos bons: o próximo passo vem no fim da tela, só quando
    # ele não conseguiu reparar tudo.
    $nextStep = {
        param ($Result)

        if (Test-WinForgeResultFlag -Result $Result -Name "Unrepaired") {
            # O reparo completo corrige a imagem do Windows (de onde o SFC tira os arquivos bons) e repete o SFC.
            Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Próximo passo: use Reparo > Reparar o Windows (DISM + SFC).')
        }
    }

    # A faixa: o que o SFC concluiu e, com arquivos sem reparo, o botão para o reparo completo.
    $view = {
        param ($Result)

        if (Test-WinForgeResultFlag -Result $Result -Name "Unrepaired") {
            Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Arquivos corrompidos sem reparo') -Note (Get-WinForgeText 'O reparo completo (DISM + SFC) conserta a imagem de onde o SFC tira os arquivos bons.') `
                -Next "repair.dism-sfc" -NextLabel (Get-WinForgeText 'Fazer o reparo completo')
        }
        elseif ($Result.Kind -eq "Warning" -and (Test-WinForgeResultFlag -Result $Result -Name "RebootRequired")) {
            Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reinicie e verifique de novo') -Note (Get-WinForgeText 'Há um reparo do Windows pendente: depois de reiniciar, rode o SFC de novo.')
        }
        elseif ($Result.Kind -eq "Failed") {
            Set-WinForgeSfcFailureView -Result $Result
        }
        elseif ($Result.Kind -eq "Ok") {
            switch ([string](Get-WinForgeResultData -Result $Result -Name "Sfc")) {
                "Repaired" { Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Arquivos reparados') -Note (Get-WinForgeText 'O SFC encontrou arquivos corrompidos e os reparou.') }
                "Clean" { Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Nenhum arquivo corrompido') -Note (Get-WinForgeText 'O SFC conferiu os arquivos protegidos do Windows.') }
                default { Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Verificação concluída') -Note (Get-WinForgeText 'O SFC terminou sem erros.') }
            }
        }
    }

    Invoke-WinForgeTool `
        -Title (Get-WinForgeText 'Verificar arquivos do sistema (SFC)') `
        -FilePath "sfc.exe" `
        -Arguments @("/scannow") `
        -Description @((Get-WinForgeText 'Verifica os arquivos protegidos do Windows e repara os corrompidos, em 5 a 20 minutos.')) `
        -Question (Get-WinForgeText 'Iniciar a verificação agora?') -YesLabel (Get-WinForgeText 'Verificar') -NoLabel (Get-WinForgeText 'Cancelar') `
        -BatteryNotice (Get-WinForgeText 'Ligue o carregador: a verificação pode levar até 20 minutos.') `
        -ResultParser $parser `
        -AfterResult $nextStep `
        -ResultView $view `
        -NeedsServicing `
        -Embedded:$Embedded -PassThru:$PassThru
}


function Set-WinForgeDismFailureView {
    <#
    A faixa do DISM que falhou ($Dism; no reparo completo, $Result é o do reparo inteiro): o Windows Update desativado
    (0x80070422, em geral por um bloqueador de atualizações), com o botão que o religa; um reinício pendente (0x800F0806 e
    os do mesmo caso), que pede reiniciar antes; ou um erro conhecido (os arquivos do reparo que não vieram, uma política),
    com o que fazer na frase. Outra falha fica com a faixa de sempre. Devolve o próprio resultado.
    #>
    param (
        [Parameter(Mandatory)]$Result,
        $Dism = $null
    )

    if ($null -eq $Dism) { $Dism = $Result }
    if ($Result.Kind -ne "Failed" -or $Dism.Kind -ne "Failed") { return $Result }

    if ([string]$Dism.Detail -match '0x80070422') {
        return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Windows Update desativado') -Note (Get-WinForgeText 'O DISM precisa dele para baixar os arquivos do reparo (erro 0x80070422).') `
                -Next "updates.repair" -NextLabel (Get-WinForgeText 'Corrigir o Windows Update'))
    }

    if (Test-WinForgeResultFlag -Result $Dism -Name "RebootRequired") {
        return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reinicie antes de reparar') -Note (Get-WinForgeText 'Reinicie o PC e rode o reparo de novo.'))
    }

    $note = [string](@(Get-WinForgeResultData -Result $Dism -Name "Notes") | Where-Object { $_ } | Select-Object -First 1)

    if ($note) {
        return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'A imagem do Windows não foi reparada') -Note $note)
    }

    return $Result
}


function Set-WinForgeSfcFailureView {
    # A faixa do SFC que não conseguiu rodar (o serviço Instalador de Módulos do Windows desativado, em geral): o título
    # diz isso, e a frase, o que fazer. Outra falha fica com a faixa de sempre. Devolve o próprio resultado.
    param (
        [Parameter(Mandatory)]$Result,
        $Sfc = $null
    )

    if ($null -eq $Sfc) { $Sfc = $Result }

    $note = [string](@(Get-WinForgeResultData -Result $Sfc -Name "Notes") | Where-Object { $_ } | Select-Object -First 1)

    if ($Result.Kind -ne "Failed" -or $Sfc.Kind -ne "Failed" -or -not $note) { return $Result }

    return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'O SFC não conseguiu rodar') -Note $note)
}


function Invoke-WinForgeTimedRepairStep {
    # Uma etapa do reparo (DISM ou SFC, dentro do fluxo) com o tempo que levou, para o resumo.
    param (
        [Parameter(Mandatory)]
        [ValidateSet("Dism", "Sfc")]
        [string]$Tool
    )

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    if ($Tool -eq "Dism") {
        $result = Invoke-WinForgeDism -Embedded -PassThru
    }
    else {
        $result = Invoke-WinForgeSfc -Embedded -PassThru
    }

    $stopwatch.Stop()
    $result.Duracao = Format-WinForgeDuration -Span $stopwatch.Elapsed

    return $result
}


function Get-WinForgeRepairFailureText {
    # "o DISM falhou (código de saída 5)" para a faixa do reparo completo; um detalhe que já começa pela ferramenta
    # ("o SFC não conseguiu executar a verificação") fica como está.
    param (
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Result
    )

    $detail = ([string]$Result.Detail).Trim()

    # Com ou sem o artigo de cada idioma ("o DISM...", "DISM...", "el DISM...").
    if ($detail -match "^(o |the |el )?$([regex]::Escape($Name)) ") { return $detail }

    # "o Windows espera um reinício..." não é o DISM falhando: ele nem chegou a reparar.
    if ($detail -match "^(o |el )?Windows ") { return (Get-WinForgeText 'o {0} não rodou: {1}' "$Name" "$detail") }
    if ($detail) { return (Get-WinForgeText 'o {0} falhou ({1})' "$Name" "$detail") }

    return (Get-WinForgeText 'o {0} falhou' "$Name")
}


function Set-WinForgeRepairView {
    <#
    A faixa do reparo completo (DISM + SFC): o título diz o que ele concluiu ("Nenhum problema encontrado", "Windows
    reparado", "Arquivos corrompidos sem reparo"), e a frase, o que isso quer dizer. Com arquivos que o SFC não reparou
    mesmo depois do DISM, o botão abre a Recuperação do Windows (no Windows 11, ela reinstala o Windows pelo Windows
    Update mantendo arquivos e programas); com um reinício no meio, o título diz para reiniciar. Um caso sem frase própria
    fica com a faixa de sempre. Devolve o próprio resultado.
    #>
    param (
        [Parameter(Mandatory)]$Result,
        [Parameter(Mandatory)]$Sfc,
        [Parameter(Mandatory)]$Dism,
        [switch]$Pending
    )

    if ($Result.Kind -eq "Ok") {
        $sfcState = [string](Get-WinForgeResultData -Result $Sfc -Name "Sfc")
        $imageRepaired = (Test-WinForgeResultFlag -Result $Dism -Name "ImageRepaired")

        if ($imageRepaired -or $sfcState -eq "Repaired") {
            $note = ([string]$Result.Detail).Trim().TrimEnd(".")
            $note = $(if ($note) { $note.Substring(0, 1).ToUpperInvariant() + $note.Substring(1) + "." } else { "" })
            return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Windows reparado') -Note $note)
        }

        if ($sfcState -eq "Clean") {
            return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Nenhum problema encontrado') -Note (Get-WinForgeText 'O DISM e o SFC conferiram o Windows: nenhum arquivo corrompido.'))
        }

        return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reparo concluído') -Note (Get-WinForgeText 'O DISM e o SFC terminaram sem erros.'))
    }

    if ($Result.Kind -eq "Warning") {
        if ((Test-WinForgeResultFlag -Result $Sfc -Name "Unrepaired") -and -not $Pending) {
            return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Arquivos corrompidos sem reparo') -Note (Get-WinForgeText 'Mesmo depois do DISM, o SFC encontra arquivos que não consegue reparar.') `
                    -Next "repair.recovery" -NextLabel (Get-WinForgeText 'Abrir a Recuperação'))
        }

        if (Test-WinForgeResultFlag -Result $Sfc -Name "RebootRequired") {
            return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reinicie e repita o reparo') -Note (Get-WinForgeText 'Há um reparo do Windows pendente: depois de reiniciar, repita o reparo.'))
        }

        if (Test-WinForgeResultFlag -Result $Result -Name "RebootRequired") {
            return (Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reinicie para concluir o reparo') -Note (Get-WinForgeText 'O reparo da imagem do Windows termina ao reiniciar.'))
        }

        return $Result
    }

    # A falha: a mesma faixa do DISM ou do SFC sozinhos, com o detalhe do reparo completo.
    if ($Result.Kind -eq "Failed") {
        if ($Dism.Kind -eq "Failed") { return (Set-WinForgeDismFailureView -Result $Result -Dism $Dism) }
        if ($Sfc.Kind -eq "Failed") { return (Set-WinForgeSfcFailureView -Result $Result -Sfc $Sfc) }
    }

    return $Result
}


function Invoke-WinForgeDismAndSfc {
    <#
    Reparo completo: o DISM repara a imagem do Windows e depois o SFC verifica os arquivos usando essa imagem, a ordem que
    a Microsoft indica. Com o DISM falhando, o SFC roda mesmo assim. Sozinho, confere antes se o Windows espera um
    reinício e, na bateria, avisa e pergunta com Não; no Otimizar (-Embedded), quem confere isso é o Otimizar.
    #>
    param (
        [switch]$Embedded,
        [switch]$PassThru
    )

    $title = (Get-WinForgeText 'Reparar o Windows (DISM + SFC)')

    Enter-WinForgeAction -Title $title -Embedded:$Embedded

    $result = $null
    $keepAwake = $false

    try {
        $proceed = $true

        if (-not (Test-WinForgeElevation -Reason (Get-WinForgeText 'O reparo do Windows exige privilégios de Administrador.'))) {
            $proceed = $false
            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'requer Administrador')
        }
        elseif (-not $Embedded -and (Test-WinForgeServicingRebootPending)) {
            # Com uma atualização esperando o reinício, o DISM e o SFC recusariam o reparo depois de minutos. No Otimizar
            # (embutido), quem confere isso é o Otimizar.
            $proceed = $false
            $result = Request-WinForgeRepairRestart
        }
        elseif (-not $Embedded) {
            # Mensagem, e não texto solto: na janela ela fica no resumo, à vista durante a pergunta. Primeiro o DISM repara
            # a imagem do Windows (pela internet, no Windows Update); depois o SFC verifica os arquivos usando essa imagem.
            # Os arquivos pessoais não são tocados.
            Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Leva de 20 a 60 minutos (mais num HD). Dá para usar o PC, mas não o desligue.')

            # Na bateria, o mesmo cuidado do Otimizar: a carga pode acabar no meio do reparo, e a pergunta começa no Não.
            $defaultKey = Show-WinForgeBatteryNotice -Message (Get-WinForgeText 'Ligue o carregador: o reparo pode levar até uma hora.')
            Write-Host ""

            if (-not (Confirm-WinForgeAction (Get-WinForgeText 'Iniciar o reparo agora?') -DefaultKey $defaultKey -YesLabel (Get-WinForgeText 'Reparar') -NoLabel (Get-WinForgeText 'Cancelar'))) {
                $proceed = $false
                Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Operação cancelada.')
                $result = New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'cancelado pelo usuário')
            }
        }

        if ($proceed) {
            # DISM e SFC juntos levam de minutos a mais de uma hora: o PC não pode dormir entre as etapas (o pedido é
            # fechado no finally, no fim da função).
            $keepAwake = Set-WinForgeKeepAwake -Enabled $true

            $dism = Invoke-WinForgeTimedRepairStep -Tool Dism
            $sfc = Invoke-WinForgeTimedRepairStep -Tool Sfc
            $rows = @($dism, $sfc)

            Write-WinForgeSection -Title (Get-WinForgeText 'Resumo do reparo')
            Write-WinForgeResultTable -Results $rows

            # O pedido de reinício de uma das ferramentas vale para o reparo inteiro.
            $pending = @($rows | Where-Object { Test-WinForgeResultFlag -Result $_ -Name "RebootRequired" }).Count -gt 0

            # Quando DISM e SFC rodaram e os arquivos continuam corrompidos, o próximo passo é voltar o Windows a um ponto
            # anterior ou reinstalá-lo. Não quando o caminho é outro: reiniciar (há algo pendente), a internet ou uma
            # política (o DISM já disse o que fazer), um serviço desativado. Reparo > Restauração do Sistema volta a um
            # ponto de restauração; em Reparo > Recuperação, o Windows 11 pode reinstalar o Windows pelo Windows Update
            # mantendo programas e arquivos ("Restaurar o PC" remove os programas).
            if (-not $Embedded -and -not $pending -and (Test-WinForgeResultFlag -Result $sfc -Name "Unrepaired")) {
                Write-Host ""
                Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Se o problema continuar: Reparo > Restauração do Sistema ou Reparo > Recuperação.')
            }

            $data = @{}
            if ($pending) { $data["RebootRequired"] = $true }

            # Cada etapa com o nome curto da ferramenta, para a faixa.
            $steps = @(@{ Name = "DISM"; Result = $dism }, @{ Name = "SFC"; Result = $sfc })
            $failed = @($steps | Where-Object { $_.Result.Kind -eq "Failed" })
            $warned = @($steps | Where-Object { $_.Result.Kind -eq "Warning" })

            if ($failed.Count -gt 0) {
                $texts = @($failed | ForEach-Object { Get-WinForgeRepairFailureText -Name $_.Name -Result $_.Result })
                $result = New-WinForgeResult -Kind Failed -Detail ($texts -join "; ") -Data $data
            }
            elseif ($warned.Count -gt 0) {
                $detail = (Get-WinForgeText 'uma das etapas terminou com ressalvas')

                if (Test-WinForgeResultFlag -Result $sfc -Name "Unrepaired") {
                    $detail = (Get-WinForgeText 'o SFC ainda encontra arquivos corrompidos que não conseguiu reparar')
                }
                elseif (Test-WinForgeResultFlag -Result $sfc -Name "RebootRequired") {
                    # O SFC não chegou a verificar: há um reparo pendente, e só depois do reinício ele roda de verdade.
                    $detail = (Get-WinForgeText 'há um reparo do Windows pendente; depois de reiniciar, repita o reparo')
                }
                elseif ($pending) {
                    $detail = (Get-WinForgeText 'o reparo termina na próxima reinicialização')
                }

                $result = New-WinForgeResult -Kind Warning -Detail $detail -Data $data
            }
            else {
                # O que o SFC concluiu é o que vale para a pessoa ("nenhum arquivo corrompido foi encontrado"), junto com o
                # reparo da imagem, quando o DISM disse que houve um.
                $detail = [string]$sfc.Detail

                if (Test-WinForgeResultFlag -Result $dism -Name "ImageRepaired") {
                    $detail = (@((Get-WinForgeText 'o DISM reparou a imagem do Windows'), $detail) | Where-Object { $_ }) -join "; "
                }

                $result = New-WinForgeResult -Kind Ok -Detail $detail -Data $data
            }

            if (-not $Embedded) {
                [void](Set-WinForgeRepairView -Result $result -Sfc $sfc -Dism $dism -Pending:$pending)
            }
        }
    }
    catch {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Ocorreu um erro durante o reparo: {0}' "$($_.Exception.Message)")
        $result = New-WinForgeResult -Kind Failed -Detail $_.Exception.Message
    }
    finally {
        if ($keepAwake) { [void](Set-WinForgeKeepAwake -Enabled $false) }
    }

    $result.Etapa = $title
    Exit-WinForgeAction -Embedded:$Embedded -Result $result

    if ($PassThru) {
        return $result
    }
}


# ---------------------------------------------------------------------------
# Unidades
# ---------------------------------------------------------------------------

function Get-WinForgeChkdskDrives {
    <#
    As unidades que o CHKDSK verifica com o Windows aberto (/scan): discos fixos do PC formatados em NTFS. Pendrives,
    cartões e unidades FAT32, exFAT ou ReFS ficam de fora (o /scan é só do NTFS), assim como uma unidade trancada pelo
    BitLocker, que não tem sistema de arquivos legível. A do Windows vem primeiro. Cada uma: Drive, Label, Free, Size,
    System e External (um HD ou SSD externo, pela USB: o Windows o vê como disco fixo, mas o reparo agendado só roda com
    ele conectado). Sem leitura do Windows, só a do sistema.
    A unidade do Windows é a que ele mesmo informa (Get-WinForgeSystemDrive), e não a variável SystemDrive: uma variável
    da conta (HKCU\Environment) a troca, também no WinForge elevado, e levaria o CHKDSK, o reparo agendado e Otimizar a
    unidade para outro disco, dito "a do Windows".
    #>
    $system = Get-WinForgeSystemDrive
    $drives = @()

    try {
        foreach ($disk in @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType = 3" -OperationTimeoutSec 15 -ErrorAction Stop)) {
            $letter = ([string](Get-WinForgeJsonValue -Object $disk -Name "DeviceID" -Default "")).ToUpperInvariant()
            $fileSystem = [string](Get-WinForgeJsonValue -Object $disk -Name "FileSystem" -Default "")
            $size = [double](Get-WinForgeJsonValue -Object $disk -Name "Size" -Default 0)

            if ($letter -notmatch '^[A-Z]:$' -or $fileSystem -ne "NTFS" -or $size -le 0) { continue }

            $drives += [PSCustomObject]@{
                Drive    = $letter
                Label    = ([string](Get-WinForgeJsonValue -Object $disk -Name "VolumeName" -Default "")).Trim()
                Free     = [double](Get-WinForgeJsonValue -Object $disk -Name "FreeSpace" -Default 0)
                Size     = $size
                System   = ($letter -eq $system)
                External = $false
            }
        }
    }
    catch {
        $drives = @()
    }

    # O barramento só importa com outra unidade além da do Windows, e vem de uma leitura só, para todas.
    if (@($drives | Where-Object { -not $_.System }).Count -gt 0) {
        $external = @(Get-WinForgeExternalDriveLetters)
        foreach ($drive in $drives) { if (-not $drive.System -and $external -contains $drive.Drive) { $drive.External = $true } }
    }

    if (@($drives | Where-Object { $_.System }).Count -eq 0) {
        $drives = @([PSCustomObject]@{ Drive = $system; Label = ""; Free = [double]0; Size = [double]0; System = $true; External = $false }) + $drives
    }

    return @($drives | Sort-Object -Property @{ Expression = { -not $_.System } }, Drive)
}


function Get-WinForgeExternalDriveLetters {
    <#
    As unidades ("E:") que ficam num disco ligado pela USB (ou outro barramento externo: FireWire, cartão SD ou MMC), de
    uma leitura das partições e uma dos discos. Antes eram duas leituras por unidade: com três discos além do do
    Windows, seis esperas pelo serviço de armazenamento, cada uma de até um minuto. Sem leitura do Windows, nenhuma.
    Com prazo (Invoke-WinForgeCimCommand): um disco morrendo ou uma controladora travada deixavam a lista esperando sem
    fim. As letras de cada disco vêm de Get-WinForgePartitionLetters, a mesma leitura de Discos e espaço livre e da Saúde
    dos discos; sem nenhuma unidade com letra, os discos nem são lidos.
    #>
    try {
        $partitions = @(Get-WinForgePartitionLetters)
        if ($partitions.Count -eq 0) { return @() }

        $buses = @{}

        foreach ($disk in @(Invoke-WinForgeCimCommand -Name "Get-Disk")) {
            if ($null -eq $disk) { continue }
            $buses[[string](Get-WinForgeJsonValue -Object $disk -Name "Number" -Default "")] = [string](Get-WinForgeJsonValue -Object $disk -Name "BusType" -Default "")
        }

        return @($partitions | Where-Object { $buses[$_.Disk] -in @("USB", "1394", "SD", "MMC") } | ForEach-Object { $_.Drive })
    }
    catch {
        return @()
    }
}


function Select-WinForgeChkdskDrive {
    # A unidade a verificar: com uma só, ela mesma, sem pergunta; com mais, a pessoa escolhe (a do Windows em destaque).
    # "" = cancelou.
    param ([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Drives)

    if ($Drives.Count -eq 0) { return (Get-WinForgeSystemDrive) }
    if ($Drives.Count -eq 1) { return [string]$Drives[0].Drive }

    $options = @(
        foreach ($drive in $Drives) {
            $what = $(if ($drive.System) { (Get-WinForgeText 'a do Windows') } elseif ($drive.External) { (Get-WinForgeText 'disco externo (USB){0}' "$(if ($drive.Label) { ', ' + $drive.Label })") } elseif ($drive.Label) { $drive.Label } else { (Get-WinForgeText 'disco do PC') })
            $space = $(if ($drive.Size -gt 0) { (Get-WinForgeText ' · {0} livres de {1}' "$(Format-WinForgeBytes -Bytes $drive.Free)" "$(Format-WinForgeBytes -Bytes $drive.Size)") } else { "" })
            @{ Key = $drive.Drive.Substring(0, 1); Label = (Get-WinForgeText 'Unidade {0}' "$($drive.Drive)"); Description = "$what$space"; Accent = [bool]$drive.System }
        }
    )
    $options += @{ Key = "0"; Label = (Get-WinForgeText 'Cancelar'); Exit = $true }

    $answer = [string](Read-WinForgeChoice -Message (Get-WinForgeText 'Qual unidade verificar?') -Options $options -DefaultKey ($Drives[0].Drive.Substring(0, 1)) -ShowMenu)
    $match = @($Drives | Where-Object { $_.Drive.Substring(0, 1) -ieq $answer }) | Select-Object -First 1

    return $(if ($null -ne $match) { [string]$match.Drive } else { "" })
}


# ---------------------------------------------------------------------------
# CHKDSK
# ---------------------------------------------------------------------------

function Test-WinForgeChkdskRepairPending {
    return [bool]$script:WinForgeChkdskRepairPending
}


function Set-WinForgeChkdskStartupRepair {
    <#
    Agenda o reparo do CHKDSK para a próxima inicialização e devolve $true. Primeiro o chkntfs /C garante que a
    unidade não está fora da verificação de inicialização; por último o fsutil marca a unidade como "suja", o que faz o
    Windows rodar o reparo. A marcação não se desfaz: se o chkntfs falhar, nada foi mudado.
    #>
    param (
        [string]$Drive = (Get-WinForgeSystemDrive)
    )

    foreach ($command in @("chkntfs.exe", "fsutil.exe")) {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
            throw (Get-WinForgeText 'comando não encontrado: {0}' "$command")
        }
    }

    $schedule = Invoke-WinForgeCapture -FilePath "chkntfs.exe" -Arguments @("/C", $Drive)

    if ($schedule.ExitCode -ne 0) {
        throw (Get-WinForgeText 'o chkntfs não aceitou o agendamento (código {0})' "$(Format-WinForgeExitCode -ExitCode $schedule.ExitCode)")
    }

    $mark = Invoke-WinForgeCapture -FilePath "fsutil.exe" -Arguments @("dirty", "set", $Drive)

    if ($mark.ExitCode -ne 0) {
        throw (Get-WinForgeText 'o fsutil não marcou a unidade {0} para reparo (código {1})' "$Drive" "$(Format-WinForgeExitCode -ExitCode $mark.ExitCode)")
    }

    $script:WinForgeChkdskRepairPending = $false
    return $true
}


function Invoke-WinForgeScheduleChkdskRepair {
    # Pergunta já feita pelo chamador; aqui só agenda, conta o que aconteceu e anota no Histórico de mudanças, também
    # quando quem agenda é o fim do Otimizar, e não esta tela. A marcação não se desfaz: a linha vem sem desfazer.
    param ([string]$Drive = (Get-WinForgeSystemDrive))

    try {
        [void](Set-WinForgeChkdskStartupRepair -Drive $Drive)
        # Com a Inicialização Rápida, "Desligar" e ligar pode pular a verificação de inicialização; "Reiniciar", não.
        Write-WinForgeStatus -Type Success -Message (Get-WinForgeText 'Reparo da unidade {0} agendado: use Reiniciar (não Desligar) e não desligue o PC até o Windows abrir.' "$Drive")
        [void](Add-WinForgeChange -Action (Get-WinForgeText 'Verificar o sistema de arquivos (CHKDSK)') -Text (Get-WinForgeText 'reparo da unidade {0} agendado para a próxima inicialização' "$Drive"))
        return $true
    }
    catch {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Não foi possível agendar o reparo: {0}.' "$($_.Exception.Message)")
        return $false
    }
}


function Start-WinForgeChkdsk {
    <#
    Verificação online do sistema de arquivos (chkdsk /scan). Se o Windows indicar que o reparo precisa ser feito
    na inicialização, pergunta se deve agendá-lo; com -DeferRepairPrompt a pergunta fica para o final da Manutenção.
    Sozinha, com mais de um disco NTFS no PC, a pessoa escolhe a unidade (Select-WinForgeChkdskDrive), e a escolha vale
    como a confirmação; dentro da Manutenção, é sempre a do Windows.
    #>
    param (
        [switch]$DeferRepairPrompt,
        [switch]$Embedded,
        [switch]$PassThru
    )

    $script:WinForgeChkdskRepairPending = $false
    $title = (Get-WinForgeText 'Verificar o sistema de arquivos (CHKDSK)')

    Enter-WinForgeAction -Title $title -Embedded:$Embedded

    $result = $null

    try {
        if (-not (Test-WinForgeElevation -Reason (Get-WinForgeText 'O CHKDSK exige privilégios de Administrador.'))) {
            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'requer Administrador')
        }
        elseif (-not (Get-Command "chkdsk.exe" -ErrorAction SilentlyContinue)) {
            Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Comando não encontrado: chkdsk.exe')
            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'comando não encontrado')
        }
        else {
            $drives = @()
            $drive = Get-WinForgeSystemDrive

            if (-not $Embedded) {
                Write-Progress -Activity $title -Status (Get-WinForgeText 'lendo os discos do PC')
                try { $drives = @(Get-WinForgeChkdskDrives) } finally { Write-Progress -Activity $title -Completed }
                if ($drives.Count -gt 1) { $drive = Select-WinForgeChkdskDrive -Drives $drives }
            }

            $arguments = @($drive, "/scan")

            if ($drive) {
                Write-WinForgeKeyValue -Label (Get-WinForgeText 'Unidade') -Value $drive
                Write-WinForgeKeyValue -Label (Get-WinForgeText 'Modo') -Value (Get-WinForgeText 'Verificação online (não exige reiniciar)')
                if (-not $Embedded) { Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Leva poucos minutos num SSD, mais num HD.') }
                Write-WinForgeCommand -Command "chkdsk.exe $($arguments -join ' ')"
                Write-Host ""
            }

            # Com a lista de unidades, a escolha já foi a confirmação; com uma unidade só, a pergunta de sempre.
            if (-not $drive -or (-not $Embedded -and $drives.Count -le 1 -and -not (Confirm-WinForgeAction (Get-WinForgeText 'Iniciar a verificação agora?') -DefaultKey S -YesLabel (Get-WinForgeText 'Verificar') -NoLabel (Get-WinForgeText 'Cancelar')))) {
                Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Operação cancelada.')
                $result = New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'cancelado pelo usuário')
            }
            else {
                Write-Progress -Activity $title -Status (Get-WinForgeText 'verificando a unidade {0}; não feche o WinForge até terminar' "$drive")

                # A verificação pode levar muitos minutos num HDD: o PC não pode dormir no meio.
                $keepAwake = $false

                try {
                    $keepAwake = Set-WinForgeKeepAwake -Enabled $true
                    $run = Invoke-WinForgeCapture -FilePath "chkdsk.exe" -Arguments $arguments -Echo
                }
                finally {
                    if ($keepAwake) { [void](Set-WinForgeKeepAwake -Enabled $false) }
                    Write-Progress -Activity $title -Completed
                }

                Write-Host ""

                $code = $run.ExitCode
                $codeText = Format-WinForgeExitCode -ExitCode $code

                # Código negativo não é um código do CHKDSK: o programa foi interrompido (falha do próprio processo).
                # A frase do resultado só sai depois de ver se há reparo offline: um código 0 com o pedido de /spotfix
                # no texto não é "nenhum erro".
                $repairRequired = ($code -ge 0) -and (Test-WinForgeChkdskRepairRequired -ExitCode $code -OutputText $run.Text)

                if ($code -lt 0) {
                    Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'O CHKDSK foi interrompido antes de terminar (código {0}).' "$codeText")
                    $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o CHKDSK foi interrompido (código {0})' "$codeText")
                }
                elseif (-not $repairRequired) {
                    if ($code -eq 0) {
                        Write-WinForgeStatus -Type Success -Message (Get-WinForgeText 'Nenhum erro foi encontrado na unidade {0}.' "$drive")
                        $result = New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'nenhum erro foi encontrado na unidade {0}' "$drive")
                        if (-not $Embedded) { [void](Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'Nenhum erro na unidade {0}' "$drive") -Note (Get-WinForgeText 'A verificação online terminou sem encontrar problemas.')) }
                    }
                    elseif ($code -eq 1) {
                        Write-WinForgeStatus -Type Success -Message (Get-WinForgeText 'Erros foram encontrados e corrigidos na unidade {0}.' "$drive")
                        $result = New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'erros foram encontrados e corrigidos na unidade {0}' "$drive")
                        [void](Add-WinForgeChange -Action $title -Text $result.Detail)
                        if (-not $Embedded) { [void](Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'Erros corrigidos na unidade {0}' "$drive") -Note (Get-WinForgeText 'O CHKDSK encontrou e corrigiu erros com o Windows aberto.')) }
                    }
                    else {
                        # Código 2: uma limpeza interna do disco, feita ou deixada para um reparo com /f (a documentação da
                        # Microsoft). Não é erro: ressalva aqui deixaria a etapa do Otimizar amarela todo mês por nada.
                        Write-WinForgeStatus -Type Success -Message (Get-WinForgeText 'Nenhum erro foi encontrado na unidade {0}.' "$drive")
                        $result = New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'nenhum erro foi encontrado na unidade {0}' "$drive")
                        if (-not $Embedded) { [void](Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'Nenhum erro na unidade {0}' "$drive") -Note (Get-WinForgeText 'O CHKDSK só apontou uma limpeza interna do disco, que não pede reparo.')) }
                    }
                }
                else {
                    if ($code -eq 3) {
                        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'O CHKDSK não conseguiu verificar ou corrigir tudo com o Windows em uso (código 3).')
                    }
                    elseif ($code -gt 3) {
                        # Fora da tabela da Microsoft (0 a 3): na dúvida, o reparo offline é oferecido como no código 3.
                        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'O CHKDSK terminou com um código desconhecido ({0}); por segurança, o reparo offline é oferecido.' "$codeText")
                    }
                    else {
                        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'A verificação encontrou problemas que só o reparo offline corrige.')
                    }

                    # Mensagens, e não texto solto: na janela elas ficam no resumo, à vista durante a pergunta. Erro no disco
                    # pode ser o disco falhando: antes de mexer nele, a cópia dos arquivos.
                    Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'O reparo roda ao reiniciar, antes de o Windows abrir, e pode levar horas: não desligue o PC até o Windows abrir.')

                    if (-not $DeferRepairPrompt) {
                        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Erros no disco podem ser sinal de que ele está falhando: antes de agendar, copie seus arquivos importantes e veja Diagnóstico > Saúde dos discos.')

                        # O reparo roda antes de o Windows abrir, longe de qualquer aviso de bateria fraca. A pergunta já
                        # começa no Não.
                        [void](Show-WinForgeBatteryNotice -Message (Get-WinForgeText 'Ligue o carregador antes de reiniciar: o reparo do disco pode levar horas.'))
                    }

                    Write-Host ""

                    if ($DeferRepairPrompt) {
                        # No Otimizar a decisão é pedida ao final, sem interromper as etapas.
                        $script:WinForgeChkdskRepairPending = $true
                        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'O agendamento do reparo vem no fim do Otimizar.')
                        $result = New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'reparo offline pendente')
                    }
                    elseif (Confirm-WinForgeAction (Get-WinForgeText 'Agendar o reparo para a próxima reinicialização?') -DefaultKey N -YesLabel (Get-WinForgeText 'Agendar') -NoLabel (Get-WinForgeText 'Agora não')) {
                        if (Invoke-WinForgeScheduleChkdskRepair -Drive $drive) {
                            $external = (@($drives | Where-Object { $_.Drive -eq $drive -and $_.External }).Count -gt 0)

                            if ($external) {
                                Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'A unidade {0} é um disco externo: deixe-o conectado ao reiniciar, ou o reparo não roda.' "$drive")
                            }

                            # A linha do Histórico de mudanças vem de Invoke-WinForgeScheduleChkdskRepair.
                            $result = New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'reparo da unidade {0} agendado para a próxima inicialização' "$drive") -Data @{ RebootRequired = $true }
                            [void](Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'Reparo da unidade {0} agendado' "$drive") `
                                    -Note (Get-WinForgeText 'Ele roda ao reiniciar, antes de o Windows abrir: use Reiniciar, e não Desligar.{0}' "$(if ($external) { (Get-WinForgeText ' Deixe o disco externo conectado.') })"))

                            # O reinício ali mesmo, com Não como padrão. Um problema ao pedir não muda o agendamento.
                            try {
                                [void](Request-WinForgeRestart -Reason (Get-WinForgeText 'Reiniciar agora já faz o reparo da unidade {0}.' "$drive") `
                                        -Comment (Get-WinForgeText 'Reinicialização solicitada pelo WinForge para o reparo do disco (CHKDSK).') `
                                        -DeclinedMessage (Get-WinForgeText 'Reinicialização não iniciada. O reparo roda quando você reiniciar o PC (use Reiniciar, não Desligar).'))
                            }
                            catch {
                                Write-Verbose "Oferta de reinício depois do CHKDSK: $($_.Exception.Message)"
                            }
                        }
                        else {
                            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'não foi possível agendar o reparo')
                            [void](Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'A unidade {0} precisa de reparo' "$drive") `
                                    -Note (Get-WinForgeText 'O Windows não aceitou o agendamento do reparo. Antes de tentar de novo, copie seus arquivos importantes.') `
                                    -Next "diagnostics.disk-health" -NextLabel (Get-WinForgeText 'Ver a saúde dos discos'))
                        }
                    }
                    else {
                        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Reparo não agendado; para agendar depois, rode esta verificação de novo.')
                        $result = New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'reparo offline não agendado')
                        [void](Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'A unidade {0} precisa de reparo' "$drive") `
                                -Note (Get-WinForgeText 'O reparo não foi agendado; para agendar, rode a verificação de novo. Antes, copie seus arquivos importantes.') `
                                -Next "diagnostics.disk-health" -NextLabel (Get-WinForgeText 'Ver a saúde dos discos'))
                    }
                }
            }
        }
    }
    catch {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Erro ao executar o CHKDSK: {0}' "$($_.Exception.Message)")
        $result = New-WinForgeResult -Kind Failed -Detail $_.Exception.Message
    }

    $result.Etapa = $title
    Exit-WinForgeAction -Embedded:$Embedded -Result $result

    if ($PassThru) {
        return $result
    }
}


# ---------------------------------------------------------------------------
# Otimização da unidade
# ---------------------------------------------------------------------------

function Get-WinForgeDriveMediaText {
    # O tipo do disco de uma unidade ("SSD", "NVMe", "HDD"...), como o Diagnóstico mostra; "" quando não se sabe.
    param ([Parameter(Mandatory)][string]$Drive)

    try {
        $disk = @(Get-WinForgeDiskSummary | Where-Object { [string]$_.Unidade -ieq $Drive }) | Select-Object -First 1
        if ($null -ne $disk -and [string]$disk.Tipo -ne (Get-WinForgeText 'Não disponível')) { return [string]$disk.Tipo }
    }
    catch {
        Write-Verbose "Tipo do disco de ${Drive}: $($_.Exception.Message)"
    }

    return ""
}


function Start-WinForgeDriveOptimization {
    param (
        [switch]$Embedded,
        [switch]$PassThru
    )

    $drive = Get-WinForgeSystemDrive

    # Ler o tipo do disco pode levar alguns segundos na primeira consulta: dentro da Manutenção, onde a explicação nem
    # aparece em destaque, fica de fora.
    $media = ""

    if (-not $Embedded) {
        Write-Progress -Activity (Get-WinForgeText 'Otimizar a unidade do sistema') -Status (Get-WinForgeText 'lendo o tipo do disco')
        try { $media = Get-WinForgeDriveMediaText -Drive $drive } finally { Write-Progress -Activity (Get-WinForgeText 'Otimizar a unidade do sistema') -Completed }
    }

    # /O delega ao Windows a escolha correta: retrim/otimização para SSD e desfragmentação para HDD (num SSD, o Windows
    # só desfragmenta raramente, quando vê necessidade). Sabendo o tipo do disco, a tela diz o que vai acontecer e quanto
    # demora, numa linha; sem saber, as duas possibilidades.
    $description = $(
        if ($media -in @("SSD", "NVMe")) { (Get-WinForgeText 'Na unidade {0} (um SSD), o Windows manda o TRIM, que mantém o SSD rápido. Costuma levar segundos.' "$drive") }
        elseif ($media -eq "HDD") { (Get-WinForgeText 'Na unidade {0} (um HD), o Windows desfragmenta o disco. Pode levar de minutos a horas.' "$drive") }
        else { (Get-WinForgeText 'Na unidade {0}, o Windows faz o TRIM num SSD (segundos) ou desfragmenta num HD (pode demorar).' "$drive") }
    )

    # A faixa: o que o Windows fez, conforme o tipo do disco.
    $optimizedTitle = (Get-WinForgeText 'Unidade {0} otimizada' "$drive")
    $optimizedNote = $(
        if ($media -in @("SSD", "NVMe")) { (Get-WinForgeText 'O Windows fez o TRIM, que mantém o SSD rápido.') }
        elseif ($media -eq "HDD") { (Get-WinForgeText 'O Windows desfragmentou o disco.') }
        else { (Get-WinForgeText 'O Windows fez a otimização certa para o tipo do disco.') }
    )
    $failedTitle = (Get-WinForgeText 'A unidade {0} não foi otimizada' "$drive")

    # O TRIM de um SSD leva segundos; desfragmentar um HD, horas. Sem saber o tipo, vale o cuidado do HD.
    $batteryNotice = $(if ($media -notin @("SSD", "NVMe")) { (Get-WinForgeText 'Ligue o carregador: desfragmentar um HD pode levar horas.') } else { "" })
    $view = {
        param ($Result)
        if ($Result.Kind -eq "Ok") { Set-WinForgeResultView -Result $Result -Headline $optimizedTitle -Note $optimizedNote }
        elseif ($Result.Kind -eq "Failed" -and [string]$Result.Detail -match '(0x[0-9A-F]{8}|-?\d+)\s*$') {
            Set-WinForgeResultView -Result $Result -Headline $failedTitle -Note (Get-WinForgeText 'O Windows terminou a otimização com o código {0}.' "$($Matches[1])")
        }
    }

    Invoke-WinForgeTool `
        -Title (Get-WinForgeText 'Otimizar a unidade do sistema') `
        -FilePath "defrag.exe" `
        -Arguments @($drive, "/O", "/U", "/V") `
        -Description @($description) `
        -Question (Get-WinForgeText 'Otimizar a unidade {0} agora?' "$drive") -YesLabel (Get-WinForgeText 'Otimizar') -NoLabel (Get-WinForgeText 'Cancelar') `
        -SuccessDetail (Get-WinForgeText 'a unidade {0} foi otimizada' "$drive") `
        -BatteryNotice $batteryNotice `
        -ResultView $view `
        -Embedded:$Embedded -PassThru:$PassThru
}


# ---------------------------------------------------------------------------
# Dispositivos e drivers
# ---------------------------------------------------------------------------

function Invoke-WinForgeDeviceScan {
    param (
        [switch]$Embedded,
        [switch]$PassThru
    )

    # Depois da busca, o que ainda está com problema: a busca terminar bem não quer dizer que o dispositivo que levou a
    # pessoa até aqui (a câmera, o som) voltou a funcionar.
    # Os valores chegam pela posição (o código, o texto, a hora do começo e o -Embedded): este só usa o primeiro e o último.
    $parser = {
        param ($ExitCode, $Text, $StartedAt, $Embedded)

        $result = Get-WinForgeExitCodeResult -ExitCode $ExitCode

        if ($result.Kind -eq "Ok") {
            $remaining = Get-WinForgeDeviceScanRemaining -NotesOnly:([bool]$Embedded)
            if ($null -ne $remaining) { $result = $remaining }
        }

        $result
    }

    # A faixa: quantos dispositivos continuam com problema (com o primeiro pelo nome e o botão para a tela deles), nenhum,
    # ou só que a busca terminou, quando o Windows não deixou ler os dispositivos.
    $view = {
        param ($Result)

        $remaining = Get-WinForgeResultData -Result $Result -Name "Remaining"
        $searched = (Get-WinForgeText 'O Windows procurou dispositivos novos e alterações de hardware.')

        if ($Result.Kind -eq "Warning" -and $null -ne $remaining -and [int]$remaining -gt 0) {
            Set-WinForgeResultView -Result $Result -Headline (Format-WinForgeCount -Count ([int]$remaining) -One (Get-WinForgeText 'dispositivo ainda com problema') -Many (Get-WinForgeText 'dispositivos ainda com problema')) `
                -Note "$([string](Get-WinForgeResultData -Result $Result -Name 'Problems'))." -Next "diagnostics.devices" -NextLabel (Get-WinForgeText 'Ver os dispositivos com problema')
        }
        elseif ($Result.Kind -eq "Ok" -and $null -ne $remaining -and [int]$remaining -eq 0) {
            Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Nenhum dispositivo com problema') -Note $searched
        }
        elseif ($Result.Kind -eq "Ok") {
            Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Busca concluída') -Note $searched
        }
        elseif ($Result.Kind -eq "Warning" -and (Test-WinForgeResultFlag -Result $Result -Name "RebootRequired")) {
            Set-WinForgeResultView -Result $Result -Headline (Get-WinForgeText 'Reinicie para terminar a instalação') -Note (Get-WinForgeText 'O Windows termina de instalar os drivers encontrados ao reiniciar.')
        }
    }

    # O pnputil só tem /scan-devices a partir do Windows 10 versão 2004 (build 19041); antes, ele só mostraria a ajuda.
    Invoke-WinForgeTool `
        -Title (Get-WinForgeText 'Detectar dispositivos e drivers') `
        -FilePath "pnputil.exe" `
        -Arguments @("/scan-devices") `
        -Description @((Get-WinForgeText 'Pede ao Windows que procure dispositivos novos e instale os drivers que já tiver.')) `
        -SuccessDetail (Get-WinForgeText 'o Windows procurou dispositivos novos e alterações de hardware') `
        -ResultParser $parser `
        -ResultView $view `
        -Question (Get-WinForgeText 'Procurar dispositivos agora?') -YesLabel (Get-WinForgeText 'Procurar') -NoLabel (Get-WinForgeText 'Cancelar') `
        -FinishingStatus (Get-WinForgeText 'esperando o Windows terminar de instalar os drivers encontrados (até 20 segundos)') `
        -MinimumBuild 19041 -MinimumVersion (Get-WinForgeText 'Windows 10 versão 2004') `
        -UnavailableHint (Get-WinForgeText 'Em Diagnóstico > Gerenciador de Dispositivos, menu Ação, use ''Verificar se há alterações de hardware'': faz o mesmo.') `
        -Embedded:$Embedded -PassThru:$PassThru
}


function Get-WinForgeDeviceScanRemaining {
    <#
    Os dispositivos que continuam com problema depois da busca (os desativados de propósito, códigos 22 e 29, não
    contam): uma ressalva com os nomes, ou Ok dizendo que não há nenhum; $null quando o Windows não deixou ler (aí a
    tela não afirma nada). Usa as mesmas regras de Diagnóstico > Dispositivos com problema. Antes de olhar, espera até
    $SettleSeconds o Windows terminar de instalar os drivers que a busca achou (o serviço de instalação de dispositivos
    fica ocupado enquanto isso): um dispositivo no meio da instalação aparece com problema por alguns segundos.
    -NotesOnly (dentro da Manutenção, todo mês): um problema que o WinForge não resolve, como um celular pareado sem
    driver, não deixa a etapa amarela todo mês; os nomes vão só nas observações.
    #>
    param (
        [switch]$NotesOnly,
        [int]$SettleSeconds = 20
    )

    $deadline = (Get-Date).AddSeconds($SettleSeconds)

    try {
        while ((Get-Date) -lt $deadline -and [string](Get-Service -Name "DeviceInstall" -ErrorAction Stop).Status -eq "Running") {
            Start-Sleep -Seconds 1
        }
    }
    catch {
        Write-Verbose "Serviço de instalação de dispositivos: $($_.Exception.Message)"
    }

    # Com prazo (Invoke-WinForgeCimCommand), como em Diagnóstico > Dispositivos com problema: sem resposta, a tela termina
    # sem afirmar nada.
    try {
        $devices = @(Invoke-WinForgeCimCommand -Name "Get-PnpDevice" -Parameters @{ PresentOnly = $true } | Where-Object { Test-WinForgePnpDeviceHasProblem -Device $_ })
    }
    catch {
        Write-Verbose "Dispositivos com problema: $($_.Exception.Message)"
        return $null
    }

    $real = @($devices | Where-Object { (Get-WinForgeDeviceProblemCode -Device $_) -notin @(22, 29) })

    # Remaining e Problems: quantos e quais, para a faixa da janela.
    if ($real.Count -eq 0) { return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'o Windows procurou dispositivos novos e alterações de hardware; nenhum dispositivo com problema') -Data @{ Remaining = 0 }) }

    # "Câmera integrada (Câmera): o driver não está instalado (código 28); ...", como no Diagnóstico.
    $shown = @($real | Select-Object -First 3 | ForEach-Object { "$(Get-WinForgeDeviceName -Device $_): $(Get-WinForgeDeviceProblemText -Device $_)" })
    $list = ($shown -join "; ")
    if ($real.Count -gt $shown.Count) { $list += (Get-WinForgeText '; e mais {0}' "$($real.Count - $shown.Count)") }

    $lead = if ($real.Count -eq 1) { (Get-WinForgeText 'Ainda aparece com problema') } else { (Get-WinForgeText 'Ainda aparecem com problema') }
    # O Windows pode ainda estar instalando um driver; o Diagnóstico diz o que fazer com cada dispositivo.
    $notes = @("${lead}: $list.", (Get-WinForgeText 'Confira de novo em alguns minutos em Diagnóstico > Dispositivos com problema.'))
    $data = @{ Notes = $notes; Remaining = $real.Count; Problems = $list }

    if (@($real | Where-Object { (Get-WinForgeDeviceProblemCode -Device $_) -eq 14 }).Count -gt 0) {
        $notes += (Get-WinForgeText 'Reinicie o PC para o Windows terminar de preparar um dispositivo.')
        $data = @{ Notes = $notes; RebootRequired = $true; Remaining = $real.Count; Problems = $list }
    }

    $countText = Format-WinForgeCount -Count $real.Count -One (Get-WinForgeText 'dispositivo ainda aparece') -Many (Get-WinForgeText 'dispositivos ainda aparecem')

    if ($NotesOnly) {
        return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'o Windows procurou dispositivos novos e alterações de hardware; {0} com problema' "$countText") -Data $data)
    }

    return (New-WinForgeResult -Kind Warning -Detail (Get-WinForgeText 'a busca terminou, mas {0} com problema' "$countText") -Data $data)
}


# ---------------------------------------------------------------------------
# Destravar a impressão
# ---------------------------------------------------------------------------

function Test-WinForgeSpoolFolderUsable {
    <#
    Se a pasta do registro (DefaultSpoolDirectory) serve como a fila de impressão: um caminho completo num disco do PC
    ("D:\Spool"), sem "." nem ".." no meio, que não seja a raiz de um disco (o Windows volta para a pasta padrão nesse
    caso), que não esteja na rede (o Spooler roda como o sistema, que não vê as unidades mapeadas da conta) e que exista.
    É dela que saem os documentos quando a pessoa escolhe apagar a fila, com o WinForge como Administrador.
    #>
    param ([AllowEmptyString()][string]$Path)

    if ($Path -notmatch '^[A-Za-z]:\\[^\\]') { return $false }
    if ($Path -match '\\\.{1,2}(\\|$)' -or $Path.IndexOf(':', 2) -ge 0 -or $Path -match '[*?"<>|]') { return $false }
    if (Test-WinForgeNetworkPath -Path $Path) { return $false }

    return (Test-Path -LiteralPath $Path -PathType Container)
}


function Get-WinForgeSpoolFolder {
    <#
    A pasta da fila de impressão. A padrão é Windows\System32\spool\PRINTERS; Propriedades do servidor de impressão >
    Avançado pode levá-la para outro disco, e o Windows guarda qual no registro (DefaultSpoolDirectory, onde a Microsoft
    manda conferir). Vale a do registro quando ela é uma pasta do PC de verdade (Test-WinForgeSpoolFolderUsable); senão,
    ou sem leitura, a padrão. Path: a pasta; Default: se é a padrão.
    #>
    $default = Join-Path (Get-WinForgeWindowsFolder) "System32\spool\PRINTERS"
    $path = $default

    try {
        $value = ([string](Get-ItemPropertyValue -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers" -Name "DefaultSpoolDirectory" -ErrorAction Stop)).Trim().TrimEnd("\")
        if ($value -and (Test-WinForgeSpoolFolderUsable -Path $value)) { $path = $value }
    }
    catch {
        Write-Verbose "Pasta da fila no registro: $($_.Exception.Message)"
    }

    return [PSCustomObject]@{
        Path    = $path
        Default = [string]::Equals($path.TrimEnd("\"), $default.TrimEnd("\"), [System.StringComparison]::OrdinalIgnoreCase)
    }
}


function Get-WinForgeSpoolFiles {
    <#
    Os arquivos da fila de impressão: os .SPL (o documento) e .SHD (os dados do trabalho) da pasta que a Microsoft manda
    esvaziar quando a fila trava (Get-WinForgeSpoolFolder; sem -Folder, ela mesma). Só esses dois tipos, e só no primeiro
    nível: o que mais estiver na pasta fica. Uma pasta que é atalho para outro lugar não é lida.
    #>
    param ([string]$Folder = "")

    if (-not $Folder) { $Folder = (Get-WinForgeSpoolFolder).Path }

    try {
        $item = Get-Item -LiteralPath $Folder -Force -ErrorAction Stop
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { return @() }

        return @(Get-ChildItem -LiteralPath $Folder -File -Force -ErrorAction Stop | Where-Object { $_.Extension -in @(".spl", ".shd") })
    }
    catch {
        return @()
    }
}


function Wait-WinForgeServiceSettled {
    <#
    Espera um serviço sair de um estado de passagem ("Iniciando", "Parando") até TimeoutSeconds e devolve o estado com que
    ele ficou (Get-WinForgeServiceState; $null quando o Windows parou de responder). Nesses estados o Windows não aceita o
    pedido de parar; um Spooler de Impressão preso em "Iniciando" (um driver de impressora com defeito) fica assim até
    o PC reiniciar.
    #>
    param (
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$State,
        [int]$TimeoutSeconds = 30
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    while ($null -ne $State -and -not [bool]$State.Missing -and [string]$State.Status -like "*Pending" -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
        $State = Get-WinForgeServiceState -Name $Name
    }

    return $State
}


function Reset-WinForgePrintQueue {
    <#
    Destravar a impressão: o que a Microsoft indica quando um documento fica preso na fila. Reinicia o serviço Spooler de
    Impressão e, se a pessoa escolher, apaga antes os documentos que esperam para imprimir (com o serviço parado, como a
    Microsoft manda). Os serviços que dependem do Spooler e estavam ligados voltam a ligar. Um Spooler desativado fica como
    está: alguém o desativou, e ligá-lo é decisão de quem o desativou. Os passos ficam em Invoke-WinForgePrintQueueReset.
    #>
    $title = (Get-WinForgeText 'Destravar a impressão')

    Enter-WinForgeAction -Title $title

    try {
        $final = Invoke-WinForgePrintQueueReset -Title $title
    }
    catch {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Não foi possível destravar a impressão: {0}.' "$($_.Exception.Message.TrimEnd('.'))")
        $final = New-WinForgeResult -Kind Failed -Detail $_.Exception.Message.TrimEnd('.') -Title $title
    }

    Exit-WinForgeAction -Result $final
}


function Invoke-WinForgePrintQueueReset {
    <#
    Os passos de Destravar a impressão (Reset-WinForgePrintQueue), do Administrador à faixa: devolve o WinForge.Result,
    com a faixa quando há uma. Um Spooler ligando ou parando é esperado até 30 segundos (Wait-WinForgeServiceSettled);
    preso, a tela diz isso e pede para reiniciar o PC, sem tentar pará-lo.
    #>
    param ([Parameter(Mandatory)][string]$Title)

    if (-not (Test-WinForgeElevation -Reason (Get-WinForgeText 'Destravar a impressão exige privilégios de Administrador.'))) {
        return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'requer Administrador') -Title $Title)
    }

    $state = Get-WinForgeServiceState -Name "Spooler"

    if ($null -eq $state -or [bool]$state.Missing) {
        $text = $(if ($null -eq $state) { (Get-WinForgeText 'o Windows não respondeu sobre o serviço Spooler de Impressão') } else { (Get-WinForgeText 'o serviço Spooler de Impressão não existe neste Windows') })
        Write-WinForgeStatus -Type Error -Message "$(ConvertTo-WinForgeHeadline -Text $text)."
        return (New-WinForgeResult -Kind Failed -Detail $text -Title $Title)
    }

    if ($state.StartType -eq "Disabled") {
        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'O serviço Spooler de Impressão está desativado: sem ele, o Windows não imprime.')
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'O WinForge não liga um serviço desativado. Se você não o desativou, veja qual programa fez isso.')
        $result = New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'o Spooler de Impressão está desativado') -Title $Title
        return (Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'O Spooler de Impressão está desativado') -Note (Get-WinForgeText 'Sem ele, o Windows não imprime. O WinForge não liga um serviço desativado.'))
    }

    # Ligando ou parando, o Windows não aceita o pedido de parar. Costuma passar em segundos; preso (um driver de impressora
    # com defeito), só reiniciar o PC resolve, e tentar parar e ligar só faria a tela esperar mais um minuto.
    if ([string]$state.Status -like "*Pending") {
        $wait = 30
        $passing = [string]$state.Status

        Write-Progress -Activity $Title -Status (Get-WinForgeText 'esperando o Spooler de Impressão')
        try { $state = Wait-WinForgeServiceSettled -Name "Spooler" -State $state -TimeoutSeconds $wait } finally { Write-Progress -Activity $Title -Completed }

        if ($null -eq $state -or [bool]$state.Missing -or [string]$state.Status -like "*Pending") {
            $how = $(if ($passing -eq "StopPending") { (Get-WinForgeText 'continua parando depois de {0} segundos' "$wait") } else { (Get-WinForgeText 'continua ligando depois de {0} segundos' "$wait") })
            Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'O Spooler de Impressão está travado: {0}.' "$how")
            Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Reinicie o PC e tente imprimir de novo.')
            $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o Spooler de Impressão está travado') -Title $Title -Data @{ RebootRequired = $true }
            return (Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'A impressão não foi destravada') -Note (Get-WinForgeText 'O Spooler de Impressão está travado. Reinicie o PC e tente imprimir de novo.'))
        }
    }

    $queue = Get-WinForgeSpoolFolder
    $files = @(Get-WinForgeSpoolFiles -Folder $queue.Path)
    $documents = @($files | ForEach-Object { $_.BaseName } | Select-Object -Unique).Count

    # Ligado, o que destrava é reiniciá-lo; parado (ele cai sozinho quando um driver de impressora falha), ligá-lo. As frases
    # dizem um ou outro do começo à faixa.
    $wasRunning = ($state.Status -eq "Running")
    $say = $(
        if ($wasRunning) {
            @{
                State    = (Get-WinForgeText 'Ligado')
                Level    = "Normal"
                Question = (Get-WinForgeText 'Reiniciar o Spooler de Impressão agora?')
                Yes      = (Get-WinForgeText 'Reiniciar')
                Enter    = (Get-WinForgeText 'Opção (ENTER = só reiniciar)')
                Only     = (Get-WinForgeText 'Reiniciar o Spooler')
                Clear    = (Get-WinForgeText 'Apagar a fila e reiniciar')
                Done     = (Get-WinForgeText 'Spooler de Impressão reiniciado')
                Emptied  = { param ($Documents) Get-WinForgeText 'fila esvaziada ({0}) e Spooler de Impressão reiniciado' "$Documents" }
                Partly   = { param ($Kept) Get-WinForgeText 'O Spooler de Impressão foi reiniciado, mas {0}.' "$Kept" }
            }
        }
        else {
            @{
                State    = (Get-WinForgeText 'Parado')
                Level    = "Warn"
                Question = (Get-WinForgeText 'Ligar o Spooler de Impressão agora?')
                Yes      = (Get-WinForgeText 'Ligar')
                Enter    = (Get-WinForgeText 'Opção (ENTER = só ligar)')
                Only     = (Get-WinForgeText 'Ligar o Spooler')
                Clear    = (Get-WinForgeText 'Apagar a fila e ligar')
                Done     = (Get-WinForgeText 'Spooler de Impressão ligado')
                Emptied  = { param ($Documents) Get-WinForgeText 'fila esvaziada ({0}) e Spooler de Impressão ligado' "$Documents" }
                Partly   = { param ($Kept) Get-WinForgeText 'O Spooler de Impressão foi ligado, mas {0}.' "$Kept" }
            }
        }
    )

    Write-WinForgeKeyValue -Label (Get-WinForgeText 'Spooler de Impressão') -Value $say.State -Level $say.Level
    Write-WinForgeKeyValue -Label (Get-WinForgeText 'Documentos na fila') -Value $documents

    # A pasta só aparece quando não é a padrão: é dela que os documentos saem.
    if (-not $queue.Default) { Write-WinForgeKeyValue -Label (Get-WinForgeText 'Pasta da fila') -Value $queue.Path }

    Write-Host ""

    # Primeiro o que a Microsoft indica antes de apagar: reiniciar o serviço, com os documentos ficando na fila. O padrão
    # (ENTER e o botão em destaque) é o que não apaga nada. Sem resposta, nada é feito.
    $clear = $false

    if ($documents -gt 0) {
        try {
            $choice = Read-WinForgeChoice -Message (Get-WinForgeText 'Como destravar?') -DefaultKey "R" -ShowMenu -TextPrompt $say.Enter -Options @(
                @{ Key = "R"; Label = $say.Only; Description = (Get-WinForgeText 'os documentos continuam na fila'); Accent = $true },
                @{ Key = "A"; Label = $say.Clear; Description = (Format-WinForgeCount -Count $documents -One (Get-WinForgeText 'documento não será impresso') -Many (Get-WinForgeText 'documentos não serão impressos')); Danger = $true },
                @{ Key = "N"; Label = (Get-WinForgeText 'Cancelar'); Exit = $true }
            )
        }
        catch {
            $choice = "N"
        }

        $go = ($choice -ne "N")
        $clear = ($choice -eq "A")
    }
    else {
        $go = Confirm-WinForgeAction -Message $say.Question -DefaultKey "S" -YesLabel $say.Yes -NoLabel (Get-WinForgeText 'Cancelar')
    }

    if (-not $go) {
        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Operação cancelada.')
        return (New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'cancelado pelo usuário') -Title $Title)
    }

    $stopped = $false
    $removed = @()
    $kept = 0
    $startProblem = ""

    try {
        Write-Progress -Activity $Title -Status (Get-WinForgeText 'parando o Spooler de Impressão')
        $stopped = Stop-WinForgeService -Name "Spooler"

        # Os arquivos só saem com o serviço parado: com ele ligado, estão em uso e o Windows os recria.
        if ($stopped -and $clear) {
            Write-Progress -Activity $Title -Status (Get-WinForgeText 'esvaziando a fila de impressão')

            foreach ($file in @(Get-WinForgeSpoolFiles -Folder $queue.Path)) {
                try { Remove-WinForgeItem -Path $file.FullName; $removed += $file.BaseName } catch { $kept++ }
            }
        }
    }
    finally {
        Write-Progress -Activity $Title -Status (Get-WinForgeText 'ligando o Spooler de Impressão')

        try { Start-WinForgeService -Name "Spooler" } catch { $startProblem = ([string]$_.Exception.Message).Trim().TrimEnd('.') }

        # Quem depende do Spooler parou junto (Stop-Service -Force): o que estava ligado volta a ligar.
        foreach ($dependent in @($state.Dependents)) {
            try { Start-WinForgeService -Name $dependent } catch { Write-Verbose "Ligar ${dependent}: $($_.Exception.Message)" }
        }

        Write-Progress -Activity $Title -Completed
    }

    $running = $false
    try { $running = ([string](Get-Service -Name "Spooler" -ErrorAction Stop).Status -eq "Running") } catch { $running = $false }

    if (-not $stopped) {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'O Spooler de Impressão não parou em 30 segundos; a fila ficou como estava.')
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Reinicie o PC e tente imprimir de novo.')
        $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o Spooler de Impressão não parou em 30 segundos') -Title $Title
        return (Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'A impressão não foi destravada') -Note (Get-WinForgeText 'O Spooler de Impressão não parou. Reinicie o PC e tente imprimir de novo.'))
    }

    if (-not $running) {
        Write-WinForgeStatus -Type Error -Message $(if ($startProblem) { (Get-WinForgeText 'O Spooler de Impressão não ligou de novo: {0}.' "$startProblem") } else { (Get-WinForgeText 'O Spooler de Impressão não ligou de novo.') })
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Reinicie o PC para o Windows ligá-lo.')
        $result = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'o Spooler de Impressão não ligou de novo; reinicie o PC') -Title $Title -Data @{ RebootRequired = $true }
        return (Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'O Spooler de Impressão não ligou') -Note (Get-WinForgeText 'Reinicie o PC para o Windows ligá-lo.'))
    }

    $gone = @($removed | Select-Object -Unique).Count
    $done = $(if ($gone -gt 0) { & $say.Emptied (Format-WinForgeCount -Count $gone -One (Get-WinForgeText 'documento') -Many (Get-WinForgeText 'documentos')) } else { $say.Done })
    [void](Add-WinForgeChange -Action $Title -Text $done)

    if ($kept -gt 0) {
        $keptText = Format-WinForgeCount -Count $kept -One (Get-WinForgeText 'arquivo da fila não saiu') -Many (Get-WinForgeText 'arquivos da fila não saíram')
        Write-WinForgeStatus -Type Warning -Message (& $say.Partly $keptText)
        $result = New-WinForgeResult -Kind Warning -Detail "$done; $keptText" -Title $Title
        return (Set-WinForgeResultView -Result $result -Headline (Get-WinForgeText 'A fila foi esvaziada só em parte') -Note (Get-WinForgeText 'Reinicie o PC e use esta ação de novo.'))
    }

    Write-WinForgeStatus -Type Success -Message "$(ConvertTo-WinForgeHeadline -Text $done)."

    # Reiniciar sem apagar: se o documento continuar preso, o passo seguinte da Microsoft é esvaziar a fila.
    $note = $(if ($documents -gt 0 -and -not $clear) { (Get-WinForgeText 'Tente imprimir de novo. Se continuar travada, use esta ação de novo e apague a fila.') } else { (Get-WinForgeText 'Tente imprimir de novo.') })
    $result = New-WinForgeResult -Kind Ok -Detail $done -Title $Title

    return (Set-WinForgeResultView -Result $result -Headline $(if ($gone -gt 0) { (Get-WinForgeText 'Fila de impressão esvaziada') } else { $say.Done }) -Note $note)
}


Export-ModuleMember -Function *
