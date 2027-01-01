# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

#requires -Version 5.1

<#
.SYNOPSIS
    WinForge com janela (WPF): as ações rodam dentro da própria janela, sem abrir terminal.

.DESCRIPTION
    Este script abre a janela: o Administrador, os módulos, os elementos e o estado, os temporizadores e os eventos. As
    funções dela ficam nas partes gui\MainWindow.<nome>.ps1, por assunto.

    A barra lateral e os cartões vêm da tabela de navegação (modules\Navigation.psm1), a mesma que monta os menus
    do WinForge.Console.ps1. Cada ação roda num runspace separado com um host próprio (modules\GuiHost.psm1):
    a saída aparece no painel e as perguntas viram botões, listas de marcação ou caixa de texto.

    Abra pelo WinForge.cmd. A janela abre sempre como Administrador e em modo STA (exigido pelo WPF): sem um deles, o
    script se reabre pedindo a permissão ao Windows. Se a pessoa recusa o aviso do Windows, a janela abre assim mesmo,
    sem Administrador, e se reabre elevada, na mesma página, quando uma ação exige.

.PARAMETER Relaunched
    Uso interno: indica que esta é a segunda execução. Ela não pede a elevação de novo, o que evita um laço caso a
    elevação ou o STA falhem.

.PARAMETER Handover
    Uso interno: a execução anterior ainda segura a trava da janela e fecha logo depois de abrir esta (a janela que
    pediu o Administrador para uma ação); esta espera por ela em vez de lhe passar o pedido.

.PARAMETER Page
    Uso interno: a página que a janela abre. A segunda execução (elevada) reabre na página em que a pessoa estava.

.PARAMETER Action
    Uso interno: o item da navegação (por exemplo maintenance.checkup) que a janela roda assim que abre. O monitor na
    bandeja usa para Acelerar agora, Limpeza rápida e Verificar o PC.
#>
[CmdletBinding()]
param (
    [switch]$Relaunched,

    [switch]$Handover,

    [string]$Page = "home",

    [string]$Action = ""
)

$ErrorActionPreference = "Continue"

# Os módulos do Windows (Defender, BitLocker, Appx, rede) carregam pelo nome, e o PowerShell os procuraria primeiro na
# pasta Documentos da conta, onde qualquer programa dela grava: um módulo falso ali rodaria como Administrador. Só valem
# as pastas de Arquivos de Programas e do Windows, que só um Administrador muda. É também o que os acha quando o WinForge
# foi aberto do PowerShell 7, que passa adiante o caminho dos módulos dele. Antes de qualquer outro comando, porque até o
# Get-Process vem de um módulo. E os programas do Windows (dism, chkdsk, powercfg) saem sempre da System32, mesmo que
# outra pasta venha antes dela no PATH.
$env:PSModulePath = [IO.Path]::Combine([Environment]::GetFolderPath('ProgramFiles'), 'WindowsPowerShell', 'Modules') + [IO.Path]::PathSeparator + [IO.Path]::Combine($PSHOME, 'Modules')
if ([Environment]::SystemDirectory) { $env:PATH = [Environment]::SystemDirectory + [IO.Path]::PathSeparator + $env:PATH }

# Num Windows em turco ou em azerbaijano, "WINDOWS" não é "windows" para o -match e o -like (lá, o "I" é a maiúscula de
# outra letra), e o WinForge deixaria de reconhecer programas e peças pelo nome. Só nessas regiões, o processo passa para
# as regras neutras de texto, também nas threads novas. Nada muda na tela: as datas e os números já não vêm da região.
if ('I'.ToLower() -cne 'i') {
    [System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
    [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
}

# A que altura cada parte da abertura terminou, em segundos desde o começo do processo: vai para logs\abertura.log.
$processStart = (Get-Process -Id $PID).StartTime
$openMarks = [ordered]@{ start = ((Get-Date) - $processStart).TotalSeconds }

function Get-WinForgeStartupText {
    # As mensagens de antes dos módulos (ou de quando eles não carregaram). Com o Core carregado, valem Get-WinForgeText e
    # o idioma do WinForge; sem ele, estas poucas mensagens trazem a tradução aqui mesmo, pelo idioma do Windows. A mesma
    # função está no WinForge.Console.ps1, de propósito: as duas rodam quando um arquivo do WinForge pode estar faltando, e
    # um arquivo à parte para elas poderia faltar junto.
    param ([string]$Text)

    $command = Get-Command -Name Get-WinForgeText -CommandType Function -ErrorAction SilentlyContinue

    if ($null -ne $command) { return (& $command $Text @args) }

    $table = @{
        "Não foi possível abrir a janela do WinForge. Abra o WinForge de novo." = @("The WinForge window could not be opened. Open WinForge again.", "No se pudo abrir la ventana de WinForge. Abre WinForge de nuevo.")
        "O WinForge está sendo atualizado agora. Espere terminar; se ele não abrir sozinho, abra de novo." = @("WinForge is being updated right now. Wait for it to finish; if it does not open by itself, open it again.", "WinForge se está actualizando ahora. Espera a que termine; si no se abre solo, ábrelo de nuevo.")
        "Uma atualização do WinForge parou no meio. Abra o WinForge de novo e aceite o aviso do Windows para terminá-la." = @("A WinForge update stopped halfway. Open WinForge again and accept the Windows prompt to finish it.", "Una actualización de WinForge se detuvo a la mitad. Abre WinForge de nuevo y acepta el aviso de Windows para terminarla.")
        "Uma atualização do WinForge parou no meio, e alguns arquivos podem ser de versões diferentes. Baixe o WinForge de novo e abra o WinForge-Setup.cmd da pasta nova." = @("A WinForge update stopped halfway, and some files may be from different versions. Download WinForge again and open WinForge-Setup.cmd from the new folder.", "Una actualización de WinForge se detuvo a la mitad, y algunos archivos pueden ser de versiones distintas. Descarga WinForge de nuevo y abre WinForge-Setup.cmd en la carpeta nueva.")
        "Módulo obrigatório não encontrado: {0}" = @("Required module not found: {0}", "No se encontró un módulo necesario: {0}")
        "Arquivo da janela não encontrado: {0}" = @("Window file not found: {0}", "No se encontró el archivo de la ventana: {0}")
        "Extraia de novo o WinForge.zip inteiro (Extrair tudo), numa pasta sem colchetes no nome, e abra o WinForge da pasta extraída." = @("Extract the whole WinForge.zip again (Extract all) to a folder without brackets in its name, and open WinForge from the extracted folder.", "Vuelve a extraer todo WinForge.zip (Extraer todo) en una carpeta sin corchetes en el nombre y abre WinForge desde la carpeta extraída.")
        "O WinForge não abriu porque falta um arquivo dele: {0}.`n`n{1} Se o arquivo sumir outra vez, veja se o antivírus o pôs em quarentena." = @("WinForge did not open because one of its files is missing: {0}.`n`n{1} If the file disappears again, check whether the antivirus quarantined it.", "WinForge no se abrió porque falta uno de sus archivos: {0}.`n`n{1} Si el archivo vuelve a desaparecer, revisa si el antivirus lo puso en cuarentena.")
        "O WinForge não abriu.`n`n{0} Se continuar, mande este detalhe ao suporte:`n`n{1}" = @("WinForge did not open.`n`n{0} If it keeps happening, send this detail to support:`n`n{1}", "WinForge no se abrió.`n`n{0} Si sigue pasando, envía este detalle al soporte:`n`n{1}")
        "Ação desconhecida: '{0}'. Use -Action Menu, Report, Shortcut, ScheduledMaintenance ou Check." = @("Unknown action: '{0}'. Use -Action Menu, Report, Shortcut, ScheduledMaintenance or Check.", "Acción desconocida: '{0}'. Usa -Action Menu, Report, Shortcut, ScheduledMaintenance o Check.")
        "O -Json só vale com -Action Check (a verificação rápida)." = @("-Json only works with -Action Check (the quick check).", "-Json solo funciona con -Action Check (la verificación rápida).")
        "A pasta de -ReportDirectory não vale: {0}. Tire a barra do fim: -ReportDirectory `"D:\Relatorios`"." = @("The -ReportDirectory folder is not valid: {0}. Remove the backslash at the end: -ReportDirectory `"D:\Reports`".", "La carpeta de -ReportDirectory no es válida: {0}. Quita la barra del final: -ReportDirectory `"D:\Informes`".")
        "Idioma desconhecido: '{0}'. Use -Language pt, en ou es." = @("Unknown language: '{0}'. Use -Language pt, en or es.", "Idioma desconocido: '{0}'. Usa -Language pt, en o es.")
        "Arquivo de módulos não encontrado: {0}" = @("Module list not found: {0}", "No se encontró la lista de módulos: {0}")
        "Extraia o WinForge por completo antes de executar." = @("Extract all of WinForge before running it.", "Extrae WinForge por completo antes de ejecutarlo.")
        "Não foi possível carregar o WinForge: {0}" = @("WinForge could not be loaded: {0}", "No se pudo cargar WinForge: {0}")
    }

    $language = ""

    try { $language = [string][System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName } catch { $language = "" }

    if ($env:WINFORGE_LANG) { $language = ([string]$env:WINFORGE_LANG).Trim().ToLowerInvariant() }

    if ($language -ne "pt" -and $table.ContainsKey($Text)) { $Text = $table[$Text][$(if ($language -eq "es") { 1 } else { 0 })] }

    if ($args.Count -gt 0) { return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $Text, [object[]]$args) }

    return $Text
}

function Show-GuiStartupMessage {
    # Usado antes de a janela existir (falhas de elevação e de carga). Sem console visível, é a única forma de avisar.
    param (
        [Parameter(Mandatory)][string]$Text,
        [string]$Icon = "Error"
    )

    try {
        Add-Type -AssemblyName PresentationFramework
        [void][System.Windows.MessageBox]::Show($Text, "WinForge", "OK", $Icon)
    }
    catch {
        Write-Host $Text
    }
}

# --- Administrador e STA (o WPF exige STA) -------------------------------------------------------------
# A janela abre sempre como Administrador. Sem ele, o script se reabre pedindo a permissão (o aviso do Windows). Se a
# pessoa recusa, a janela abre assim mesmo, sem Administrador: Diagnóstico e as telas de leitura funcionam, e cada ação
# que altera o sistema oferece reabrir elevada (Request-GuiAdministrator). A segunda execução (-Relaunched) não pede de
# novo, para não entrar em laço se o Windows não elevar.
function Get-GuiLaunchScriptPath {
    # O caminho deste script para a execução elevada. Uma unidade de rede mapeada (Z:) só existe na sessão sem elevação:
    # a execução elevada não a enxerga e terminaria sem janela, então o caminho vai como \\servidor\pasta. É a conta do
    # ConvertTo-WinForgeUncPath, do Core, que aqui ainda não carregou.
    $path = $PSCommandPath

    try {
        if ($path -match '^([A-Za-z]):\\') {
            $root = [string](Get-PSDrive -Name $Matches[1] -PSProvider FileSystem -ErrorAction Stop).DisplayRoot
            if ($root -match '^\\\\[^\\]') { return ($root.TrimEnd('\') + $path.Substring(2)) }
        }
    }
    catch {
        Write-Verbose "Unidade da rede: vale o caminho como veio: $($_.Exception.Message)"
    }

    return $path
}

function Get-GuiNativePowerShell {
    # O PowerShell de 64 bits, quando esta execução roda em 32 bits num Windows de 64 bits (o atalho aberto por um programa
    # de 32 bits): pela Sysnative, que só existe para os processos de 32 bits. Fora desse caso, "". É a conta do
    # Get-WinForgeNativePowerShellPath, do Core, que aqui ainda não carregou.
    if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::Is64BitProcess) { return "" }

    $native = [System.IO.Path]::Combine([Environment]::GetFolderPath("Windows"), "Sysnative", "WindowsPowerShell", "v1.0", "powershell.exe")
    if (Test-Path -LiteralPath $native -PathType Leaf) { return $native }

    return ""
}

function Start-GuiRelaunch {
    # Abre este script de novo, em STA e sem console, e devolve $true se o Windows abriu a nova execução. -Elevated pede o
    # Administrador (o aviso do Windows; recusado, devolve $false). -Handover: a nova execução espera esta fechar.
    # -Native: no PowerShell de 64 bits (Get-GuiNativePowerShell), sem pedir nada e sem -Relaunched: a nova execução faz a
    # partida de sempre (o Administrador, o STA), já em 64 bits. O pedido do Administrador sai dela, e não deste processo
    # de 32 bits, que só enxerga a Sysnative.
    param (
        [string]$Page = "",
        [string]$Action = "",
        [switch]$Elevated,
        [switch]$Handover,
        [switch]$Native
    )

    $launchArgs = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$(Get-GuiLaunchScriptPath)`"$(if (-not $Native) { ' -Relaunched' })"
    if ($Handover) { $launchArgs += " -Handover" }
    if ($Page -match '^[a-z]+$') { $launchArgs += " -Page $Page" }
    if ($Action -match '^[a-z0-9][a-z0-9.-]*$') { $launchArgs += " -Action $Action" }

    try {
        $hostExe = $(if ($Native) { Get-GuiNativePowerShell } else { (Get-Process -Id $PID).Path })

        if ($Elevated) {
            Start-Process -FilePath $hostExe -ArgumentList $launchArgs -Verb RunAs -WindowStyle Hidden -ErrorAction Stop
        }
        else {
            Start-Process -FilePath $hostExe -ArgumentList $launchArgs -WindowStyle Hidden -ErrorAction Stop
        }

        return $true
    }
    catch {
        return $false
    }
}

# Uma atualização que parou no meio da troca dos arquivos (o PC desligou): o instalador da versão nova a termina e abre o
# WinForge de novo. Antes de tudo, porque a pasta tem arquivos das duas versões.
if ([System.IO.File]::Exists([System.IO.Path]::Combine($PSScriptRoot, "WinForge.troca.json"))) {
    $resume = $null
    try { $resume = & ([System.IO.Path]::Combine($PSScriptRoot, "WinForge.Resume.ps1")) -Reopen Gui } catch { Write-Verbose "Troca dos arquivos: $($_.Exception.Message)" }

    if ($null -ne $resume) {
        if ($resume.Text) { Show-GuiStartupMessage -Text $resume.Text -Icon $(if ($resume.State -eq "Busy") { "Information" } else { "Warning" }) }
        if ($resume.State -ne "Continue") { exit 0 }
    }
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal $identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$isSta = ([Threading.Thread]::CurrentThread.ApartmentState -eq "STA")

# Com uma janela do WinForge já aberta (a trava de Enter-WinForgeWindowLock, de mesmo nome), esta abertura só passa o
# pedido para ela, mais abaixo: sem o aviso do Windows e sem outra reabertura. Existir sem dar acesso (a trava de uma
# janela elevada, vista daqui sem elevação) também é estar aberta.
$windowOpen = $false

try {
    $existing = [System.Threading.Mutex]::OpenExisting("Local\WinForge.Window.$($identity.User.Value)")
    $existing.Dispose()
    $windowOpen = $true
}
catch [System.UnauthorizedAccessException] {
    $windowOpen = $true
}
catch {
    # Nenhuma janela aberta.
}

# Aberta num PowerShell de 32 bits (Get-GuiNativePowerShell), a janela abre de novo no de 64 bits, sem pedir nada: o de
# 32 bits lê outra parte do registro e das pastas do sistema, e os ajustes e a instalação iriam para o lugar errado. Sem
# conseguir, segue como antes.
if (-not $windowOpen -and -not $Relaunched -and (Get-GuiNativePowerShell) -and (Start-GuiRelaunch -Page $Page -Action $Action -Native)) { exit }

if (-not $windowOpen -and ((-not $isAdmin -and -not $Relaunched) -or -not $isSta)) {
    if ($Relaunched) {
        Show-GuiStartupMessage -Text (Get-WinForgeStartupText 'Não foi possível abrir a janela do WinForge. Abra o WinForge de novo.')
        exit 1
    }

    if (-not $isAdmin -and (Start-GuiRelaunch -Page $Page -Action $Action -Elevated)) { exit }

    # Aviso do Windows recusado (ou elevação bloqueada): segue sem Administrador, em STA.
    if (-not $isSta) {
        if (Start-GuiRelaunch -Page $Page -Action $Action) { exit }

        Show-GuiStartupMessage -Text (Get-WinForgeStartupText 'Não foi possível abrir a janela do WinForge. Abra o WinForge de novo.')
        exit 1
    }
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# As dicas (ToolTip) ficam abertas enquanto o mouse está sobre o controle: o padrão do WPF as fecha em 5 segundos, antes de
# dar tempo de ler a descrição inteira de um cartão.
try {
    [System.Windows.Controls.ToolTipService]::ShowDurationProperty.OverrideMetadata([System.Windows.FrameworkElement], (New-Object System.Windows.FrameworkPropertyMetadata ([int]::MaxValue)))
}
catch {
    Write-Verbose "Dicas: $($_.Exception.Message)"
}

# --- Módulos (lista em modules\Modules.psd1) -----------------------------------------------------------
$moduleRoot = Join-Path $PSScriptRoot "modules"
$guiRoot = Join-Path $PSScriptRoot "gui"
$xamlPath = Join-Path $guiRoot "MainWindow.xaml"
$script:MissingFile = ""

try {
    $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot "Modules.psd1") -ErrorAction Stop
    $script:ActionModules = @($manifest.Common)

    foreach ($name in ($script:ActionModules + @($manifest.Gui))) {
        $modulePath = Join-Path $moduleRoot "$name.psm1"

        if (-not (Test-Path -LiteralPath $modulePath)) {
            $script:MissingFile = "modules\$name.psm1"
            throw (Get-WinForgeStartupText 'Módulo obrigatório não encontrado: {0}' "$modulePath")
        }

        try {
            Import-Module -Name $modulePath -Force -DisableNameChecking -Global -ErrorAction Stop
        }
        catch {
            # Caminhos com colchetes são lidos como curinga pelo Import-Module; escapar resolve.
            Import-Module -Name ([System.Management.Automation.WildcardPattern]::Escape($modulePath)) -Force -DisableNameChecking -Global -ErrorAction Stop
        }
    }

    $openMarks["modules"] = ((Get-Date) - $processStart).TotalSeconds

    # Uma janela só: se já há uma aberta, o pedido (e a ação, se veio do monitor) vai para ela, e esta abertura termina.
    # A reabertura pedida por uma janela aberta (-Handover) espera por ela, que fecha logo depois de abrir esta.
    if (-not (Enter-WinForgeWindowLock -WaitMilliseconds $(if ($Handover) { 15000 } else { 0 }))) {
        if (Send-WinForgeWindowRequest -Action $Action) { exit 0 }
    }
    elseif ($windowOpen -and ((-not $isAdmin -and -not $Relaunched) -or -not $isSta)) {
        # A janela que estava aberta fechou enquanto esta carregava: faz o que a partida faria (pedir o Administrador e,
        # recusado, reabrir em STA). A nova execução espera esta terminar para ficar com a trava.
        if (-not $isAdmin -and -not $Relaunched -and (Start-GuiRelaunch -Page $Page -Action $Action -Elevated -Handover)) { exit 0 }
        if (-not $isSta -and (Start-GuiRelaunch -Page $Page -Action $Action -Handover)) { exit 0 }
    }

    # As funções da janela, por assunto (gui\MainWindow.<nome>.ps1; a lista está em Modules.psd1). Carregadas com o ponto,
    # elas usam as variáveis deste script, como se estivessem escritas aqui.
    foreach ($name in @($manifest.Window)) {
        $partPath = Join-Path $guiRoot "MainWindow.$name.ps1"

        if (-not (Test-Path -LiteralPath $partPath)) {
            $script:MissingFile = "gui\MainWindow.$name.ps1"
            throw (Get-WinForgeStartupText 'Arquivo da janela não encontrado: {0}' "$partPath")
        }

        try {
            . $partPath
        }
        catch [System.Management.Automation.CommandNotFoundException] {
            # Um caminho com colchetes, como nos módulos.
            . ([System.Management.Automation.WildcardPattern]::Escape($partPath))
        }
    }

    if (-not (Test-Path -LiteralPath $xamlPath)) {
        $script:MissingFile = "gui\MainWindow.xaml"
        throw (Get-WinForgeStartupText 'Arquivo da janela não encontrado: {0}' "$xamlPath")
    }

    # Os textos fixos da janela vêm traduzidos antes de ela ser montada. Com os efeitos de animação do Windows desligados,
    # as transições dos botões e da chave passam a durar zero (Convert-WinForgeXamlMotion).
    $animate = $true
    try { $animate = [bool][System.Windows.SystemParameters]::ClientAreaAnimation } catch { $animate = $true }
    $xamlText = Convert-WinForgeXamlMotion -Xaml (Get-Content -LiteralPath $xamlPath -Raw -Encoding UTF8) -Animate $animate
    [xml]$xaml = Convert-WinForgeXamlText -Xaml $xamlText
    $window = [System.Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    $openMarks["window"] = ((Get-Date) - $processStart).TotalSeconds
}
catch {
    # Quase sempre é um arquivo que faltou (zip extraído pela metade, antivírus) ou uma pasta com colchetes no nome.
    $extract = (Get-WinForgeStartupText 'Extraia de novo o WinForge.zip inteiro (Extrair tudo), numa pasta sem colchetes no nome, e abra o WinForge da pasta extraída.')

    if (-not [string]::IsNullOrEmpty([string]$script:MissingFile)) {
        Show-GuiStartupMessage -Text (Get-WinForgeStartupText "O WinForge não abriu porque falta um arquivo dele: {0}.`n`n{1} Se o arquivo sumir outra vez, veja se o antivírus o pôs em quarentena." "$($script:MissingFile)" "$extract")
    }
    else {
        Show-GuiStartupMessage -Text (Get-WinForgeStartupText "O WinForge não abriu.`n`n{0} Se continuar, mande este detalhe ao suporte:`n`n{1}" "$extract" "$($_.Exception.Message)")
    }

    exit 1
}

# O processo ganha o nome "WinForge" para a barra de tarefas, com o identificador desta pasta (Get-WinForgeAppId): sem
# isso a janela é agrupada com o PowerShell e mostra o ícone dele. É cosmético: uma falha não impede a janela.
try { [void](Initialize-WinForgeAppIdentity) } catch { Write-Verbose "Identidade na barra de tarefas: $($_.Exception.Message)" }

# --- Elementos da janela -------------------------------------------------------------------------------
# Com $script:, porque quem mais os usa são as partes da janela.
$script:navPanel = $window.FindName("NavPanel")
$script:contentPanel = $window.FindName("ContentPanel")
$script:pageScroll = $window.FindName("PageScroll")
$script:pageTitle = $window.FindName("PageTitle")
$script:pageSubtitle = $window.FindName("PageSubtitle")

# O resumo sob o título é lido pelo leitor de tela quando muda (na busca, quantos resultados há); a pergunta de uma ação e
# o desfecho dela são lidos na hora, interrompendo o que estiver sendo lido. .NET 4.7.1 ou mais novo.
try {
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($pageSubtitle, [System.Windows.Automation.AutomationLiveSetting]::Polite)
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($window.FindName("PromptLabel"), [System.Windows.Automation.AutomationLiveSetting]::Assertive)
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($window.FindName("RunStatus"), [System.Windows.Automation.AutomationLiveSetting]::Assertive)
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($window.FindName("ResultBannerTitle"), [System.Windows.Automation.AutomationLiveSetting]::Assertive)
    # A etapa nova do Otimizar é lida sem interromper o que estiver sendo lido.
    [System.Windows.Automation.AutomationProperties]::SetLiveSetting($window.FindName("RunStepText"), [System.Windows.Automation.AutomationLiveSetting]::Polite)
}
catch {
    Write-Verbose "Leitor de tela: $($_.Exception.Message)"
}
$script:pagesView = $window.FindName("PagesView")
$script:runView = $window.FindName("RunView")
$script:runTitle = $window.FindName("RunTitle")
$script:runHeader = $window.FindName("RunHeader")
$script:runHeaderButtons = $window.FindName("RunHeaderButtons")
$script:runStatus = $window.FindName("RunStatus")
$script:runDot = $window.FindName("RunDot")
$script:runStatusRow = $window.FindName("RunStatusRow")
$script:outputBox = $window.FindName("OutputBox")
$script:outputEmpty = $window.FindName("OutputEmpty")
$script:stopButton = $window.FindName("StopButton")
$script:copyButton = $window.FindName("CopyButton")
$script:backButton = $window.FindName("BackButton")
$script:footerNav = $window.FindName("FooterNav")
$script:progressPanel = $window.FindName("ProgressPanel")
$script:progressText = $window.FindName("ProgressText")
$script:runProgress = $window.FindName("RunProgress")
$script:promptBar = $window.FindName("PromptBar")
$script:promptLabel = $window.FindName("PromptLabel")
$script:promptTextRow = $window.FindName("PromptTextRow")
$script:promptInput = $window.FindName("PromptInput")
$script:promptButtons = $window.FindName("PromptButtons")
$script:promptBodyScroll = $window.FindName("PromptBodyScroll")
$script:promptListTools = $window.FindName("PromptListTools")
$script:promptListScroll = $window.FindName("PromptListScroll")
$script:promptList = $window.FindName("PromptList")
$script:promptFilterRow = $window.FindName("PromptFilterRow")
$script:promptFilter = $window.FindName("PromptFilter")
$script:promptFilterHint = $window.FindName("PromptFilterHint")
$script:promptFilterEmpty = $window.FindName("PromptFilterEmpty")
$script:promptOptionsScroll = $window.FindName("PromptOptionsScroll")
$script:promptOptions = $window.FindName("PromptOptions")
$script:searchBox = $window.FindName("SearchBox")
$script:searchHint = $window.FindName("SearchHint")
$script:searchKeys = $window.FindName("SearchKeys")
$script:searchClear = $window.FindName("SearchClear")
$script:runStrip = $window.FindName("RunStrip")
$script:runStripTitle = $window.FindName("RunStripTitle")
$script:runStripText = $window.FindName("RunStripText")
$script:runStripView = $window.FindName("RunStripView")
$script:runStripStop = $window.FindName("RunStripStop")
$script:runStripDismiss = $window.FindName("RunStripDismiss")
$script:runStripDot = $window.FindName("RunStripDot")
$script:runElapsed = $window.FindName("RunElapsed")
$script:resultBanner = $window.FindName("ResultBanner")
$script:resultIcon = $window.FindName("ResultIcon")
$script:resultBannerTitle = $window.FindName("ResultBannerTitle")
$script:resultBannerText = $window.FindName("ResultBannerText")
$script:resultAction = $window.FindName("ResultAction")
$script:resultBody = $window.FindName("ResultBody")
$script:rerunButton = $window.FindName("RerunButton")
$script:saveButton = $window.FindName("SaveButton")
$script:logButton = $window.FindName("LogButton")
$script:runHero = $window.FindName("RunHero")
$script:runStepText = $window.FindName("RunStepText")
$script:activityPanel = $window.FindName("ActivityPanel")
$script:activitySeparator = $window.FindName("ActivitySeparator")
$script:activityScroll = $window.FindName("ActivityScroll")
$script:runHeroScroll = $window.FindName("RunHeroScroll")
$script:runHeroBody = $window.FindName("RunHeroBody")
$script:activityList = $window.FindName("ActivityList")
$script:detailsCard = $window.FindName("DetailsCard")
$script:detailsToggle = $window.FindName("DetailsToggle")
$script:detailsChevron = $window.FindName("DetailsChevron")
$script:detailsPanel = $window.FindName("DetailsPanel")
$script:detailsActions = $window.FindName("DetailsActions")
$script:promptStep = $window.FindName("PromptStep")
$script:promptContext = $window.FindName("PromptContext")

# --- Estado --------------------------------------------------------------------------------------------
$script:GuiSession = $null
$script:Running = $false
$script:CurrentPage = "home"
$script:ShownPrompt = $null
$script:PromptFilterTexts = @{}

# A saída da ação que ainda não foi desenhada, e quanto desenhar por volta do relógio (Update-GuiRunView).
$script:OutputBacklog = New-Object System.Collections.Queue
$script:OutputBudgetMs = 60
$script:OutputMinItems = 40
$script:ProgressVersionShown = -1
$script:DeferredAction = $null
$script:HomeFacts = @{}
$script:HomeBanner = $null
$script:HomeHealth = $null
$script:HomeFactInfo = @{}
# A hora da leitura e o botão de ler de novo ficam logo abaixo da frase da nota de saúde, que é refeita a cada leitura: o
# texto e se o botão vale ficam aqui, e os controles da nota atual (HomeStampText e HomeRefreshButton) os mostram.
$script:HomeStamp = @{ Text = (Get-WinForgeText 'Lendo o PC...'); CanRefresh = $false; ReadAt = $null }
$script:HomeStampText = $null
$script:HomeRefreshButton = $null
# O botão de ler de novo tinha o foco do teclado quando foi desligado no começo da leitura (Set-GuiHomeStamp).
$script:HomeRefreshFocus = $false
# A frase grande da nota de saúde (o leitor de tela a lê quando a leitura termina).
$script:HomeHeadline = $null
$script:HomeRead = $null
$script:HomeSnapshot = $null
# A última leitura completa mostrada, mesmo vencida (HomeSnapshotSeconds) ou descartada por uma ação: voltar ao Início
# mostra os valores dela na hora, e a leitura nova os troca no lugar, em vez de os cartões voltarem à barra de espera.
$script:HomeLastSnapshot = $null
$script:HomeSnapshotSeconds = 30
# Sobe a cada vez que a leitura guardada é descartada (uma ação terminou, Atualizar): uma leitura que começou antes disso
# termina e aparece, mas não é guardada.
$script:HomeCacheVersion = 0
# As etapas do Início rodam num runspace à parte (New-WinForgeGuiReader), para a janela não parar enquanto o PC é lido.
# HomeReaderOwner é a etapa em andamento (a leitura que a pediu e o nome); HomeReaderWaiting, a leitura cuja próxima
# etapa espera o leitor ficar livre. Se o leitor não abrir, as etapas rodam aqui mesmo, na thread da janela.
$script:HomeReader = $null
$script:HomeReaderOwner = $null
$script:HomeReaderWaiting = $null
$script:HomeReaderBroken = $false
$script:HomeStepTimeoutSeconds = 45
# A compilação do host da janela em segundo plano (veja o WarmupTimer).
$script:WarmupReader = $null
$script:TweaksAdvancedOpen = $false
$script:TaskbarInfo = $null
$script:IsAdmin = $isAdmin
# Aparência: depois de trocar o tema, o foco do teclado volta para a opção escolhida (Set-GuiThemePreference).
$script:AppearanceRefocus = $false
$script:AppearanceFocusTarget = $null
# Idioma: a escolha guardada (Auto, pt, en ou es) e, como na Aparência, o foco que volta para a opção escolhida.
$script:LanguagePreference = "Auto"
$script:LanguageRefocus = $false
$script:LanguageFocusTarget = $null
$script:LastAction = $null
$script:RunUnseen = $false
$script:RunPage = "home"
$script:LastRunView = $null
$script:SearchActive = $false
$script:SearchBack = "home"
$script:SearchFirst = $null
$script:SearchFirstCard = $null
# Os cartões da busca na tela (SearchPanel) e a lista que eles mostram (SearchShownKey): mais uma letra que não muda a lista
# não refaz os cartões. Cada busca mostra no máximo SearchMaxCards cartões (montar um cartão leva alguns milissegundos).
$script:SearchPanel = $null
$script:SearchShownKey = ""
$script:SearchMaxCards = 30
# Sem resultado: a fileira das buscas sugeridas, onde a seta para baixo leva o foco (como leva ao primeiro resultado).
$script:SearchSuggestionsRow = $null
# SearchEnterOpens: o Enter abre o primeiro resultado (falso numa busca corrigida ou parcial com uma ação em primeiro, em
# que ele só seleciona). SearchEnterPending: o Enter foi apertado na caixa e age quando a tecla for solta.
$script:SearchEnterOpens = $false
$script:SearchEnterPending = $false
$script:FocusTweakId = ""
$script:FocusRow = $null
$script:TweaksScrollBack = $null
# Atualizar estado (o botão ou o F5) refaz a página de ajustes: TweaksRefreshFocus diz para onde o foco do teclado volta
# quando a lista fica pronta ("refresh" = o botão; senão, o Id da chave em que ele estava; "" = nenhum).
$script:TweaksRefreshButton = $null
$script:TweaksRefreshFocus = ""
# A chave de um ajuste muda na própria linha (Start-GuiAction -InPlace): InPlaceRun diz qual linha e de que página, até a
# ação terminar ou a tela de execução abrir. TweakRows guarda as partes de cada linha da página de ajustes desenhada (a
# linha, o estado, a chave e o ajuste lido), e TweaksOverview, a lista lida, de onde sai o resumo do alto.
$script:InPlaceRun = $null
$script:TweakRows = @{}

# A linha que mudou na própria página quando a página foi refeita logo em seguida (o Modo escuro troca o tema da janela):
# o foco do teclado e o aviso ao leitor de tela vão para a linha nova, quando a lista fica pronta (Update-GuiTweaksList).
$script:TweakRefocus = $null
$script:TweaksOverview = @()
$script:ForceClose = $false

# Quando a pessoa mandou fechar com uma ação rodando: a janela espera a ação terminar de parar e fecha sozinha.
$script:ClosingSince = $null
$script:StartPage = $Page
# A ação pedida na abertura: as do monitor na bandeja, ou qualquer uma na reabertura pedida pela própria janela
# (-Handover, quando uma ação precisou do Administrador). Outro programa desta conta não escolhe o que a janela roda.
$script:StartAction = $(if ($Action -match '^[a-z0-9][a-z0-9.-]*$' -and ($Handover -or $Action -in @(Get-WinForgeAgentActionIds))) { $Action } else { "" })

# --- Tema --------------------------------------------------------------------------------------------------
# Claro ou escuro, como o Windows (o padrão) ou como a pessoa escolheu em Sobre o WinForge > Aparência. As cores vêm de
# modules\GuiDesign.psm1; Set-GuiTheme (mais abaixo) aplica o tema escolhido antes de a janela aparecer.
$script:ThemeName = ""
$script:ThemePreference = "System"
$script:Theme = Get-WinForgePalette -Name "Light"
$script:LevelColors = Get-WinForgeLevelColors -Theme $script:Theme
# As cores do sistema com o contraste alto ligado (ThemeName = "Contrast"): mudam com o tema de contraste escolhido.
$script:ThemeSignature = ""
# O tamanho do texto escolhido no Windows (1 a 2,25) e a escala de tamanhos já multiplicada por ele (Set-GuiTypography).
$script:TextScale = 1.0
$script:Type = Get-WinForgeTypeRamp
# A entrelinha de cada tamanho da escala (Set-GuiTypography): New-GuiText a usa nos textos que montam.
$script:LineBySize = @{}
$script:FontApplied = $false
# A fonte dos títulos escolhida na abertura (Set-GuiTypography), que os títulos montados pelo script recebem direto.
$script:DisplayFontFamily = $null
$script:ColorMap = Get-WinForgeConsolePalette -Name "Light"
$script:IconCache = @{}
$script:NavParts = @{}
# As linhas menores embaixo de um nome da barra lateral (a versão, no rodapé): saem numa janela baixa (Sync-GuiNavNote).
$script:NavNotes = @()
$script:SelectedNav = ""
$script:DetailsOpen = $false
$script:PromptFitTimer = $null
# O lugar da tela de execução na janela em que as medidas dela foram feitas (Resize-GuiRunView).
$script:RunViewSlot = ""
$script:RunTitleSize = "TitleSize"
$script:PromptTight = $false
$script:DetailsByHand = $false
# Por letra maiúscula e minúscula: numa tabela comum, "Maintenance" valeria a largura de "maintenance", que é menor.
$script:WordWidths = New-Object 'System.Collections.Generic.Dictionary[string,double]' ([StringComparer]::Ordinal)
$script:ActivityEntries = New-Object System.Collections.ArrayList
$script:PendingSection = $null
$script:UncoveredLines = 0
$script:SummaryExpanded = $false
# Quem protege o PC, pela última leitura do Início (Active, Other, Off...): com outro antivírus, as ações do Defender
# (Verificar vírus e as outras) saem da página Segurança e da busca. Vem guardado da última vez que o WinForge abriu (lido
# antes da primeira página): sem isso, o botão apareceria por alguns segundos e sumiria quando a leitura terminasse. ""
# enquanto não se sabe.
$script:AntivirusMode = ""
# Se o PC tem bateria, pelo cartão Bateria do Início: $false (num PC de mesa) tira Saúde da bateria da página Diagnóstico
# e da busca. $null enquanto não se sabe: o cartão fica (o menu de texto chega nele de qualquer jeito).
$script:HasBattery = $null
# A largura do conteúdo das páginas (Update-GuiContentWidth): até 1236, e 12 de folga entre os cartões e à direita deles.
$script:PageMaxWidth = 1236.0
$script:CardGap = 12.0
# A etapa do Otimizar em andamento ("Etapa 3 de 22: ..."): depois da primeira, só uma etapa muda a frase em destaque (um
# título de seção no meio dela, como "Lixeira", não), e a barra mostra o andamento da execução inteira.
$script:RunStepSeen = $false
$script:RunStepIndex = 0
$script:RunStepTotal = 0
# Numa parte do fluxo que não é etapa (Write-WinForgePhase: as perguntas antes da parte automática, o fim do Otimizar),
# a última etapa já terminou: a barra fica com ela inteira, mesmo com a barra de progresso de uma ferramenta nessa parte.
$script:RunStepDone = $false
# O padrão de "Etapa N de M:" no idioma da tela (montado na primeira linha que chega).
$script:RunStepPattern = $null
# As linhas do resumo que, com uma pergunta na tela, foram para dentro do cartão dela (Set-GuiPromptContext).
$script:PromptContextHidden = New-Object System.Collections.ArrayList
# A última pergunta com os avisos dela: a mesma pergunta de novo troca os avisos (Hide-GuiRepeatedNote).
$script:PromptNotes = $null
# O tempo que a ação ficou esperando respostas, que não conta na duração dela, e desde quando a pergunta de agora está na tela.
$script:RunWaited = [TimeSpan]::Zero
$script:PromptShownAt = $null
# Quantas linhas o resumo tinha quando a altura dele foi calculada; -1 pede a conta de novo (Sync-GuiGrowingSummary).
$script:SummaryCount = -1
# O que estava marcado quando a lista apareceu: numa revisão (o que abre com o Windows, os ajustes), o botão conta as mudanças.
$script:PromptInitialKeys = @()
$script:PromptReview = $false

$script:BrushConverter = New-Object System.Windows.Media.BrushConverter
$script:BrushByHex = @{}

# --- Barra de título escura, ícone e barra de tarefas ------------------------------------------------------
$window.Add_SourceInitialized({
    Set-GuiTitleBarTheme -Target $window

    # "Fixar na barra de tarefas" passa a abrir o WinForge (com o ícone dele), e não o PowerShell. Cosmético.
    try { [void](Set-WinForgeWindowIdentity -Handle (New-Object System.Windows.Interop.WindowInteropHelper $window).Handle) } catch { Write-Verbose "Atalho da barra de tarefas: $($_.Exception.Message)" }
})
Set-GuiWindowIcon

try {
    $script:TaskbarInfo = New-Object System.Windows.Shell.TaskbarItemInfo
    $window.TaskbarItemInfo = $script:TaskbarInfo
}
catch {
    $script:TaskbarInfo = $null
}

# O tema entra antes de qualquer controle ser montado pelo script (cada um guarda a cor com que foi criado).
try { $script:ThemePreference = Get-WinForgeThemePreference } catch { $script:ThemePreference = "System" }
try { $script:LanguagePreference = Get-WinForgeLanguagePreference } catch { $script:LanguagePreference = "Auto" }
[void](Set-GuiTypography)
$startTheme = Get-GuiThemeState
Set-GuiTheme -Name $startTheme.Name -Colors $startTheme.Colors -Signature $startTheme.Signature

# --- Barra lateral: Início + páginas da tabela de navegação (as de rodapé ficam embaixo) -----------------------

# A lista principal em grupos (Get-WinForgeNavOrder); Ctrl+1 a Ctrl+9 (e Ctrl+0 para a décima) seguem a ordem da barra:
# Início e as páginas, de cima para baixo.
$mainNavPages = @(Get-WinForgeNavigation | Where-Object { $_.Placement -ne "Footer" })
$mainNavOrder = @(Get-WinForgeNavOrder -Pages @($mainNavPages | ForEach-Object { [string]$_.Id }))
$script:PageShortcuts = @("home") + @($mainNavOrder | ForEach-Object { [string]$_.Id })

Add-GuiNavButton -Id "home" -Title (Get-WinForgeText 'Início') -Shortcut (Get-WinForgePageShortcutKey -Index 0)

foreach ($entry in $mainNavOrder) {
    $navPage = @($mainNavPages | Where-Object { [string]$_.Id -eq [string]$entry.Id }) | Select-Object -First 1

    if ($entry.Heading) { Add-GuiNavHeading -Text ([string]$entry.Heading) }

    Add-GuiNavButton -Id $navPage.Id -Title $navPage.Title `
        -Shortcut (Get-WinForgePageShortcutKey -Index ([array]::IndexOf($script:PageShortcuts, [string]$navPage.Id)))
}

# No rodapé, o Sobre o WinForge com a versão e o Administrador embaixo do nome.
$adminNote = $(if ($isAdmin) { (Get-WinForgeText 'Administrador') } else { (Get-WinForgeText 'Sem Administrador') })
$adminHint = $(if ($isAdmin) { "" } else { (Get-WinForgeText 'O WinForge pede o Administrador de novo quando uma ação precisar.') })
foreach ($navPage in @(Get-WinForgeNavigation | Where-Object { $_.Placement -eq "Footer" })) {
    $isApp = ([string]$navPage.Id -eq "app")
    Add-GuiNavButton -Id $navPage.Id -Title $navPage.Title -Footer $true -Hint $(if ($isApp) { $adminHint } else { "" }) `
        -Note $(if ($isApp) { "$(Get-WinForgeText 'Versão {0}' "$(Get-WinForgeBuild)") · $adminNote" } else { "" })
}

# --- Temporizadores, botões do painel de execução e encerramento -----------------------------------------------
$script:Timer = New-Object System.Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(100)
$script:Timer.Add_Tick({
    Update-GuiRunView

    # A pessoa mandou fechar no meio da ação (Add_Closing): fecha assim que ela termina de parar. Com uma ação que não para
    # nem depois do prazo do Parar (Get-WinForgeStopLimit), fecha do mesmo jeito.
    if ($null -ne $script:ClosingSince -and (-not $script:Running -or ((Get-Date) - $script:ClosingSince).TotalSeconds -gt ((Get-WinForgeStopLimit) + 10))) {
        $script:ForceClose = $true
        $window.Close()
    }
})

$script:DeferredTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:DeferredTimer.Interval = [TimeSpan]::FromMilliseconds(40)
$script:DeferredTimer.Add_Tick({
    $script:DeferredTimer.Stop()
    $action = $script:DeferredAction
    $script:DeferredAction = $null

    if ($null -ne $action) {
        try { & $action } catch { Write-Verbose "Ação adiada da janela: $($_.Exception.Message)" }
    }
})

# A conta do tamanho da pergunta, refeita um instante depois de ela aparecer (Request-GuiPromptFit).
$script:PromptFitTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:PromptFitTimer.Interval = [TimeSpan]::FromMilliseconds(60)
$script:PromptFitTimer.Add_Tick({
    $script:PromptFitTimer.Stop()
    if ($promptBar.Visibility -eq "Visible") { Update-GuiPromptFit }
})

# A busca espera a pessoa parar de digitar um instante (a lista de cartões é refeita a cada busca); o Enter não espera.
$script:SearchTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:SearchTimer.Interval = [TimeSpan]::FromMilliseconds(140)
$script:SearchTimer.Add_Tick({ Update-GuiSearch })

$script:StopRequested = {
    $answer = Show-GuiMessage -Buttons YesNo -Icon Warning -Title (Get-WinForgeText "Parar `"{0}`"?" "$($runTitle.Text)") -Text (Get-WinForgeText 'O que já foi feito continua feito, mas a etapa atual fica incompleta. Reparos e instalações em andamento são interrompidos no meio.') `
        -YesText (Get-WinForgeText 'Parar') -NoText (Get-WinForgeText 'Continuar') -Danger

    if ($answer -eq "Yes" -and $script:Running -and $null -ne $script:GuiSession) {
        Set-GuiRunStatus -Text (Get-WinForgeText 'Interrompendo...') -DotColor $script:Theme.Warn
        Stop-WinForgeGuiCommand -Session $script:GuiSession
    }
}

$stopButton.Add_Click({ & $script:StopRequested })
$runStripStop.Add_Click({ & $script:StopRequested })

$runStripView.Add_Click({ Show-GuiRunView })

$runStripDismiss.Add_Click({
    $script:RunUnseen = $false
    Update-GuiRunStrip
})

$copyButton.Add_Click({
    try {
        [System.Windows.Clipboard]::SetText((Get-GuiOutputText))
        $copyButton.Content = (Get-WinForgeText 'Copiado')
    }
    catch {
        # O caso comum é outro programa segurando a área de transferência; o motivo do Windows vai como detalhe técnico.
        [void](Show-GuiMessage -Icon Warning -Title (Get-WinForgeText 'Não foi possível copiar') -Text (Get-WinForgeText "Outro programa pode estar usando a área de transferência. Tente de novo.`n`nDetalhe técnico: {0}" "$(ConvertTo-WinForgeReadableError -Text $_.Exception.Message)"))
    }
})

$saveButton.Add_Click({
    try {
        $dialog = New-Object Microsoft.Win32.SaveFileDialog
        $dialog.Title = (Get-WinForgeText 'Salvar a saída')
        $dialog.Filter = (Get-WinForgeText 'Texto (*.txt)|*.txt|Todos os arquivos (*.*)|*.*')
        $dialog.FileName = Get-WinForgeOutputFileName -Title $runTitle.Text
        $dialog.InitialDirectory = [Environment]::GetFolderPath("MyDocuments")

        if ($dialog.ShowDialog($window)) {
            # UTF-8 com BOM: o Bloco de Notas do Windows 10 antigo só reconhece os acentos assim.
            [System.IO.File]::WriteAllText($dialog.FileName, (Get-GuiOutputText), (New-Object System.Text.UTF8Encoding($true)))
            $saveButton.Content = (Get-WinForgeText 'Salvo')
        }
    }
    catch {
        [void](Show-GuiMessage -Icon Warning -Title (Get-WinForgeText 'Não foi possível salvar') -Text (Get-WinForgeText "Escolha outra pasta ou outro nome e tente de novo.`n`nDetalhe técnico: {0}" "$(ConvertTo-WinForgeReadableError -Text $_.Exception.Message)"))
    }
})

$logButton.Add_Click({
    # O log de cada sessão fica em %LOCALAPPDATA%\WinForge\logs; abre o mais recente (ou a pasta, se não houver).
    $opened = $false

    try {
        $latest = Get-WinForgeLatestLogFile

        if ($null -ne $latest) {
            # Pelo Explorador: o log abre no Bloco de Notas da sessão da pessoa, sem o Administrador da janela.
            Start-Process -FilePath (Get-WinForgeExplorerPath) -ArgumentList "`"$latest`"" -ErrorAction Stop
            $opened = $true
        }
    }
    catch {
        $opened = $false
    }

    if (-not $opened) { Open-GuiShortcut -Name "LogFolder" -Title (Get-WinForgeText 'Pasta de logs e relatórios') }
})

$rerunButton.Add_Click({
    $last = $script:LastAction

    if ($null -ne $last) {
        Start-GuiAction -Label $last.Label -Command $last.Command -RequiresAdmin ([bool]$last.RequiresAdmin) -FocusTweak ([string]$last.FocusTweak)
    }
})

$backButton.Add_Click({ Show-GuiRunBack })

$resultAction.Add_Click({ Invoke-GuiResultAction })

$detailsToggle.Add_Click({
        $script:DetailsByHand = ($promptBar.Visibility -eq "Visible")
        Set-GuiDetailsOpen -Open (-not $script:DetailsOpen)
    })

$pageScroll.Add_SizeChanged({ Update-GuiContentWidth })

$runView.Parent.Add_SizeChanged({
        Update-GuiRunViewWidth
        Sync-GuiNavNote
    })

# Os botões do alto mudam com o estado (Parar; Executar de novo e Voltar): a conta é refeita também quando o grupo muda de
# tamanho.
$runHeader.Add_SizeChanged({ Resize-GuiRunHeader })
$runHeaderButtons.Add_SizeChanged({ Resize-GuiRunHeader })
$resultBody.Add_SizeChanged({ Resize-GuiResultBody })
$resultAction.Add_SizeChanged({ Resize-GuiResultBody })

# Quando quem rola é o cartão inteiro, a roda do mouse em cima do resumo rola o cartão (o resumo a engoliria).
$activityScroll.Add_PreviewMouseWheel({
        if ($runHeroScroll.ScrollableHeight -gt 0) {
            $runHeroScroll.ScrollToVerticalOffset($runHeroScroll.VerticalOffset - (0.4 * $_.Delta))
            $_.Handled = $true
        }
    })
$pageScroll.Add_ScrollChanged({
    param ($sender, $eventArgs)
    if ($eventArgs.ViewportWidthChange -ne 0) { Update-GuiContentWidth }
})

# O resumo que é o conteúdo da tela acompanha a altura da janela; a pergunta continua inteira à vista. O evento da própria
# tela é o de voltar a aparecer depois que a janela mudou.
$runView.Parent.Add_SizeChanged({ Resize-GuiRunView })
$runView.Add_SizeChanged({ Resize-GuiRunView })

# Quando a pergunta inteira rola, a roda do mouse em cima da lista rola a pergunta (a lista a engoliria).
foreach ($inner in @($promptListScroll, $promptOptionsScroll)) {
    $inner.Add_PreviewMouseWheel({
            if ($promptBodyScroll.ScrollableHeight -gt 0) {
                $promptBodyScroll.ScrollToVerticalOffset($promptBodyScroll.VerticalOffset - (0.4 * $_.Delta))
                $_.Handled = $true
            }
        })
}

$promptFilter.Add_TextChanged({ Update-GuiPromptFilter })

# Do filtro, a seta para baixo vai ao primeiro item à vista da lista (como da busca para os cartões).
$promptFilter.Add_PreviewKeyDown({
    param ($sender, $eventArgs)

    if ($eventArgs.Key -ne "Down") { return }

    $first = @($promptList.Children | Where-Object { $_.Visibility -eq "Visible" }) | Select-Object -First 1

    if ($null -ne $first) {
        $eventArgs.Handled = $true
        [void]$first.Focus()
    }
})

# As dicas por cima das caixas de texto ("Buscar", "Filtrar a lista") começam exatamente onde o cursor pisca, em qualquer
# escala de tela: a posição vem do próprio campo, depois de desenhado.
$searchBox.Add_SizeChanged({ Update-GuiHintPosition -TextBox $searchBox -Hint $searchHint })
$promptFilter.Add_SizeChanged({ Update-GuiHintPosition -TextBox $promptFilter -Hint $promptFilterHint })

$promptInput.Add_KeyDown({
    param ($sender, $eventArgs)

    if ($eventArgs.Key -eq "Return") {
        $eventArgs.Handled = $true
        Submit-GuiPrompt -Answer $sender.Text
    }
})

# --- Busca e atalhos de teclado ----------------------------------------------------------------------------------
$searchBox.Add_TextChanged({
    $query = $searchBox.Text
    $searchHint.Visibility = $(if ([string]::IsNullOrEmpty($query)) { "Visible" } else { "Collapsed" })
    $searchKeys.Visibility = $searchHint.Visibility

    # Com texto, o botão de limpar toma o lugar da dica Ctrl K.
    $searchClear.Visibility = $(if ([string]::IsNullOrEmpty($query)) { "Collapsed" } else { "Visible" })
    $script:SearchTimer.Stop()

    if ([string]::IsNullOrWhiteSpace($query)) {
        # A caixa esvaziada (ou só com espaços) com a busca na tela volta à página de onde ela começou, na hora.
        if ($script:SearchActive) { Exit-GuiSearch }
        return
    }

    $script:SearchTimer.Start()
})

# O botão de limpar faz o que o Esc faz (volta à página de onde a busca começou, ou só esvazia a caixa) e devolve o foco à
# caixa, para buscar outra coisa.
$searchClear.Add_Click({
    Exit-GuiSearch
    [void]$searchBox.Focus()
})

# Enter e seta para baixo são tratados antes da própria caixa (PreviewKeyDown), que usaria a seta para mover o cursor.
$searchBox.Add_PreviewKeyDown({
    param ($sender, $eventArgs)

    if ($eventArgs.Key -eq "Return" -and -not [string]::IsNullOrWhiteSpace($searchBox.Text)) {
        $eventArgs.Handled = $true

        # Segurar o Enter repete a tecla: só a primeira vale.
        if ($eventArgs.IsRepeat) { return }

        # Com a tela de execução na frente (uma ação aberta pela busca), o Enter traz os resultados de volta; o seguinte abre.
        if ($runView.Visibility -eq "Visible") {
            Update-GuiSearch
            return
        }

        # O Enter vale para o primeiro resultado (o melhor), mesmo que a busca ainda esperasse o fim da digitação. Ele age
        # quando a tecla é solta: segurada, ela não repete a ação nem responde a um aviso que apareça depois.
        if ($script:SearchTimer.IsEnabled) { Update-GuiSearch }

        $script:SearchEnterPending = ($null -ne $script:SearchFirst)
        return
    }

    if ($eventArgs.Key -eq "Down" -and $runView.Visibility -ne "Visible") {
        # Seta para baixo leva o foco ao primeiro cartão (sem resultado, à primeira busca sugerida); dali as setas andam
        # pela lista.
        if ($script:SearchTimer.IsEnabled) { Update-GuiSearch }

        $target = $script:SearchFirstCard
        if ($null -eq $target -and $null -ne $script:SearchSuggestionsRow) { $target = @($script:SearchSuggestionsRow.Children)[0] }

        if ($null -ne $target) {
            $eventArgs.Handled = $true
            [void]$target.Focus()
        }
    }
})

$searchBox.Add_PreviewKeyUp({
    param ($sender, $eventArgs)

    if ($eventArgs.Key -ne "Return" -or -not $script:SearchEnterPending) { return }

    $script:SearchEnterPending = $false
    $eventArgs.Handled = $true

    if ($null -eq $script:SearchFirst) { return }

    # Numa busca corrigida ou parcial com uma ação em primeiro, o Enter só seleciona o cartão: nada roda por um palpite.
    if (-not $script:SearchEnterOpens) {
        if ($null -ne $script:SearchFirstCard) { [void]$script:SearchFirstCard.Focus() }
        return
    }

    Invoke-GuiNavItem -Item (Get-WinForgeSearchCardItem -Hit $script:SearchFirst)
})

# Seta para cima num cartão da primeira linha dos resultados (ou numa busca sugerida da primeira linha) volta para a caixa
# de busca, com o cursor no fim do texto.
$script:SearchCardsKeyDown = {
    param ($sender, $eventArgs)

    if ($eventArgs.Key -ne "Up") { return }

    try {
        $focused = [System.Windows.Input.Keyboard]::FocusedElement

        if ($null -eq $focused -or -not $sender.Children.Contains($focused)) { return }

        if ($focused.TranslatePoint((New-Object System.Windows.Point (0, 0)), $sender).Y -lt 1) {
            $eventArgs.Handled = $true
            [void]$searchBox.Focus()
            $searchBox.CaretIndex = $searchBox.Text.Length
        }
    }
    catch {
        Write-Verbose "Seta para cima nos resultados: $($_.Exception.Message)"
    }
}

$window.Add_PreviewKeyDown({
    param ($sender, $eventArgs)

    # Com Alt apertado (inclusive o AltGr), o WPF entrega Key = System: não casa com nenhum atalho, que exigem Ctrl sozinho.
    # Os valores de System.Windows.Input.ModifierKeys: Alt = 1, Control = 2, Shift = 4.
    $modifiers = Get-GuiModifierFlags
    $decision = Resolve-WinForgeKeyAction -Key ([string]$eventArgs.Key) `
        -Control (($modifiers -band 2) -ne 0) -Alt (($modifiers -band 1) -ne 0) -Shift (($modifiers -band 4) -ne 0) `
        -PageCount $script:PageShortcuts.Count -SearchActive $script:SearchActive `
        -SearchHasText ($searchBox.Text.Length -gt 0) -PagesVisible ($pagesView.Visibility -eq "Visible") `
        -RunViewVisible ($runView.Visibility -eq "Visible") -Running $script:Running -PromptShown ($null -ne $script:ShownPrompt) `
        -PromptFilterVisible ($promptFilterRow.Visibility -eq "Visible")

    switch ($decision.Action) {
        "FocusSearch" {
            $eventArgs.Handled = $true
            [void]$searchBox.Focus()
            $searchBox.SelectAll()
        }
        "FocusPromptFilter" {
            $eventArgs.Handled = $true
            [void]$promptFilter.Focus()
            $promptFilter.SelectAll()
        }
        "OpenPage" {
            $eventArgs.Handled = $true
            Show-GuiPage -Id $script:PageShortcuts[$decision.PageIndex]
        }
        "Refresh" {
            $eventArgs.Handled = $true

            # No Início, a leitura do sistema refaz só os cartões (e ignora o pedido se já está lendo). Nas páginas de ajustes,
            # o mesmo que Atualizar estado: a lista lida de novo, no mesmo ponto da página.
            $page = Get-GuiBasePage
            $navPage = Get-WinForgeNavPage -Id $page
            if ($page -eq "home") { Request-GuiHomeRefresh }
            elseif ($null -ne $navPage -and $navPage.Kind -eq "Tweaks") { Request-GuiTweaksRefresh -Page $page }
            else { Show-GuiPage -Id $page }
        }
        "LeaveSearch" {
            $eventArgs.Handled = $true
            Exit-GuiSearch
        }
        "ClearSearch" {
            $eventArgs.Handled = $true
            Clear-GuiSearch
        }
        "LeaveRun" {
            $eventArgs.Handled = $true
            Show-GuiRunBack
        }
    }
})

# Voltar à janela encerra o piscar e limpa a cor do resultado na barra de tarefas.
$window.Add_Activated({
    Set-GuiTaskbarFlash -On $false

    if (-not $script:Running) { Set-GuiTaskbarProgress -State None }

    # Quem troca o tema, o contraste alto ou o tamanho do texto do Windows nas Configurações volta para cá: a janela
    # acompanha (o tema, só no modo automático).
    try { [void](Update-GuiTheme) } catch { Write-Verbose "Tema: $($_.Exception.Message)" }
})

$window.Add_Closing({
    param ($sender, $eventArgs)

    if ($script:Running -and -not $script:ForceClose) {
        # Já mandou fechar: a ação ainda está terminando de parar.
        if ($null -ne $script:ClosingSince) {
            $eventArgs.Cancel = $true
            return
        }

        $answer = Show-GuiMessage -Buttons YesNo -Icon Warning -Title (Get-WinForgeText "`"{0}`" ainda está em andamento" "$($runTitle.Text)") `
            -Text (Get-WinForgeText 'Se você fechar o WinForge agora, a ação é interrompida: o que já foi feito continua feito, mas a etapa atual fica incompleta.') `
            -YesText (Get-WinForgeText 'Fechar mesmo assim') -NoText (Get-WinForgeText 'Continuar') -Danger

        if ($answer -ne "Yes") {
            $eventArgs.Cancel = $true
            return
        }

        # Parar pode levar: a ação anota o que mudou e religa o que desligou. A janela continua respondendo, diz que está
        # interrompendo e fecha sozinha no fim (o temporizador da execução); presa até lá, ela pareceria travada, e quem a
        # encerra pelo Gerenciador de Tarefas deixa esse fim pela metade.
        if ($script:Running) {
            $script:ClosingSince = Get-Date
            Show-GuiRunView
            Set-GuiRunStatus -Text (Get-WinForgeText 'Interrompendo...') -DotColor $script:Theme.Warn
            Stop-WinForgeGuiCommand -Session $script:GuiSession
            $eventArgs.Cancel = $true
            return
        }
    }

    Save-GuiWindowBounds
    $script:Timer.Stop()
    $script:DeferredTimer.Stop()
    $script:PromptFitTimer.Stop()
    $script:SearchTimer.Stop()
    $script:WarmupTimer.Stop()
    $script:SearchWarmTimer.Stop()
    $script:StartActionTimer.Stop()
    $script:RequestTimer.Stop()
    $script:HomeReaderTimer.Stop()
    $script:HomeStampTimer.Stop()
    $script:UpdateExitTimer.Stop()
    $script:UpdateResultTimer.Stop()
    Set-GuiTaskbarProgress -State None

    foreach ($reader in @($script:HomeReader, $script:WarmupReader)) {
        if ($null -ne $reader) { Close-WinForgeGuiReader -Reader $reader }
    }

    if ($null -ne $script:GuiSession) {
        Close-WinForgeGuiSession -Session $script:GuiSession
    }
})

$window.Dispatcher.Add_UnhandledException({
    param ($sender, $eventArgs)
    $eventArgs.Handled = $true
    # A caixa do Windows (-System): a mensagem da própria janela pode ter sido a falha.
    [void](Show-GuiMessage -System -Icon Error -Title (Get-WinForgeText 'Algo deu errado na janela do WinForge') -Text (Get-WinForgeText "Se uma ação estava rodando, confira o resultado dela antes de continuar. Se o problema se repetir, feche e abra o WinForge; o log fica em Sobre o WinForge > Pasta de logs e relatórios.`n`nDetalhe técnico: {0}" "$($eventArgs.Exception.Message)"))
})

# O executor das ações (e a compilação do host) é preparado logo depois de a janela aparecer, e não no primeiro
# clique: assim a primeira ação começa na hora e a abertura da janela não espera por isso.
$script:WarmupTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:WarmupTimer.Interval = [TimeSpan]::FromMilliseconds(700)
$script:WarmupTimer.Add_Tick({
    try {
        if ($null -eq $script:GuiSession) {
            # Primeiro o host da janela (código C#) é compilado num runspace à parte: o Add-Type leva até um segundo, que
            # travaria a janela recém-aberta. O tipo compilado vale para o processo inteiro; depois a sessão abre sem
            # compilar nada. Uma compilação que não termina em 60 segundos é deixada de lado e a sessão compila aqui.
            if ($null -eq $script:WarmupReader -and -not ('WinForge.GuiHost' -as [type])) {
                $script:WarmupReader = New-WinForgeGuiReader -ModuleRoot $moduleRoot -Modules @("GuiHost")
                [void](Start-WinForgeGuiRead -Reader $script:WarmupReader -Command "Initialize-WinForgeGuiHost")
                $script:WarmupTimer.Interval = [TimeSpan]::FromMilliseconds(150)
                return
            }

            if ($null -ne $script:WarmupReader) {
                $compiling = ($null -ne $script:WarmupReader.Ps -and $null -eq (Receive-WinForgeGuiRead -Reader $script:WarmupReader))
                if ($compiling -and ((Get-Date) - $script:WarmupReader.StartedAt).TotalSeconds -lt 60) { return }

                Close-WinForgeGuiReader -Reader $script:WarmupReader
                $script:WarmupReader = $null
            }

            $script:GuiSession = New-WinForgeGuiSession -ModuleRoot $moduleRoot -Modules $script:ActionModules
        }
    }
    catch {
        # Se falhar aqui, a falha aparece (com mensagem) no primeiro clique.
        $script:GuiSession = $null

        if ($null -ne $script:WarmupReader) {
            Close-WinForgeGuiReader -Reader $script:WarmupReader
            $script:WarmupReader = $null
        }
    }

    $script:WarmupTimer.Stop()
})

# O temporizador que recolhe as etapas do Início feitas em segundo plano.
$script:HomeReaderTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:HomeReaderTimer.Interval = [TimeSpan]::FromMilliseconds(120)
$script:HomeReaderTimer.Add_Tick({
    try { Update-GuiHomeReader } catch { $script:HomeReaderTimer.Stop(); Stop-GuiHomeRead }
})

# A hora da leitura do Início acompanha a virada do dia.
$script:HomeStampTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:HomeStampTimer.Interval = [TimeSpan]::FromMinutes(1)
$script:HomeStampTimer.Add_Tick({
    try { Update-GuiHomeStampAge } catch { Write-Verbose "Hora da leitura do Início: $($_.Exception.Message)" }
})

# O índice da busca (com o catálogo de ajustes), o vocabulário da correção de digitação e a grafia das palavras corrigidas
# são montados uma vez, em 0,1 a 0,6 s; montá-los aqui, um pouco depois de a janela aparecer (e do executor das ações, às
# 0,7 s), evita que a primeira tecla digitada na busca espere por eles.
$script:SearchWarmTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:SearchWarmTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$script:SearchWarmTimer.Add_Tick({
    # O índice pergunta se o PC é um notebook. Enquanto o leitor do Início busca essa resposta no Windows, espera por ela: lida
    # aqui, a janela ficaria parada até o WMI responder.
    $reading = ($null -ne $script:HomeReaderWaiting -or ($null -ne $script:HomeReaderOwner -and [string]$script:HomeReaderOwner.Name -eq "session"))
    if ($reading -and -not (Test-WinForgeSessionRead)) { return }

    $script:SearchWarmTimer.Stop()

    try {
        [void](Get-WinForgeSearchIndex)
        [void](Get-WinForgeSearchVocabulary)
        [void](Get-WinForgeSearchDisplayWord -Word "")
    }
    catch {
        Write-Verbose "Índice da busca: $($_.Exception.Message)"
    }
})

# A atualização com um clique (Complete-GuiRun): fecha a janela sem perguntar, para o instalador trocar os arquivos.
$script:UpdateExitTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:UpdateExitTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$script:UpdateExitTimer.Add_Tick({
    $script:UpdateExitTimer.Stop()
    $script:ForceClose = $true
    $window.Close()
})

# Depois de uma atualização, a mensagem de como ela terminou aparece com a janela já desenhada.
$script:UpdateResultTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:UpdateResultTimer.Interval = [TimeSpan]::FromMilliseconds(400)
$script:UpdateResultTimer.Add_Tick({
    $script:UpdateResultTimer.Stop()
    Show-GuiUpdateResult
})

# Aberta pelo monitor na bandeja com uma ação (-Action): ela roda logo depois que o executor fica pronto.
$script:StartActionTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:StartActionTimer.Interval = [TimeSpan]::FromMilliseconds(900)
$script:StartActionTimer.Add_Tick({
    $script:StartActionTimer.Stop()

    $item = Get-WinForgeNavItem -Id $script:StartAction
    $script:StartAction = ""

    if ($null -ne $item) { Invoke-GuiNavItem -Item $item }
})

# Pedidos de outra abertura do WinForge (Enter-WinForgeWindowLock): a janela vem para a frente e, se o pedido trouxe
# uma ação, ela roda (ou, com outra ação em andamento, a pessoa é avisada). De outra pasta, a janela diz isso.
$script:RequestTimer = New-Object System.Windows.Threading.DispatcherTimer
$script:RequestTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:RequestTimer.Add_Tick({
    try {
        Receive-GuiWindowRequest
    }
    catch {
        Write-Verbose "Pedido de outra abertura: $($_.Exception.Message)"
    }
})

$window.Add_ContentRendered({
    $script:WarmupTimer.Start()
    $script:SearchWarmTimer.Start()
    $script:RequestTimer.Start()
    $script:HomeStampTimer.Start()
    $script:UpdateResultTimer.Start()

    if ($script:StartAction) { $script:StartActionTimer.Start() }

    # Quanto a janela levou para aparecer desde o começo deste processo (logs\abertura.log).
    try { Add-WinForgeOpenTime -Kind "Gui" -Seconds ((Get-Date) - $processStart).TotalSeconds -Marks $openMarks } catch { Write-Verbose "Tempo de abertura: $($_.Exception.Message)" }
})

Restore-GuiWindowBounds
Limit-GuiWindowToWorkArea
Reset-GuiOutput
$script:AntivirusMode = Get-GuiSavedAntivirusMode
Show-GuiPage -Id $script:StartPage
$openMarks["page"] = ((Get-Date) - $processStart).TotalSeconds
[void]$window.ShowDialog()

# Fechada a janela, uma leitura presa no Windows não pode deixar o processo aberto escondido.
Stop-WinForgeStuckProcess
