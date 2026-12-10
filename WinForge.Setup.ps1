# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

#requires -Version 5.1

<#
.SYNOPSIS
    Instala, atualiza ou desinstala o WinForge.

.DESCRIPTION
    Aberto pelo WinForge-Setup.cmd, na pasta extraída do zip: instala o WinForge em Arquivos de Programas, com o atalho no
    Menu Iniciar e a entrada em Aplicativos instalados (de onde ele se desinstala). Com o WinForge já instalado, atualiza
    a mesma pasta, guardando os arquivos anteriores para voltar ao que era se algo falhar. Aberto da pasta instalada,
    oferece desinstalar. Tudo numa janela (modules\SetupWindow.psm1 e gui\SetupWindow.xaml); sem ela, no console.

.PARAMETER Uninstall
    Desinstala o WinForge (é o que Configurações > Aplicativos roda).

.PARAMETER Update
    Uso interno (Sobre o WinForge > Verificar nova versão): espera o WinForge fechar (-WaitProcessId, números separados
    por vírgula), troca os arquivos da pasta -Target pelos desta pasta e abre o WinForge de novo (-Reopen Gui ou
    Console). Sem perguntas: só uma janela pequena com o andamento, enquanto o WinForge está fechado; o resultado fica
    para o WinForge mostrar ao abrir.

.PARAMETER Target
    A pasta do WinForge. Ao instalar, o padrão é a pasta já instalada ou, sem ela, Arquivos de Programas\WinForge.

.PARAMETER StageUpdate
    Uso interno (Verificar nova versão, com o WinForge instalado aberto sem Administrador): rodado como Administrador a
    partir da pasta instalada, lê o zip -ZipPath, confere o -Sha256, extrai numa pasta que só o Administrador altera e
    abre o WinForge.Setup.ps1 da versão nova com -Update. -Version é a versão publicada, para a mensagem se algo falhar.

.PARAMETER NoWindow
    Sem a janela: instala, atualiza ou desinstala no console, com as perguntas de sim ou não. É também o caminho quando a
    janela não abre (sem o WPF, por exemplo).
#>
[CmdletBinding()]
param (
    [switch]$Uninstall,

    [switch]$Update,

    [string]$Target = "",

    [string]$WaitProcessId = "",

    [ValidateSet("", "Gui", "Console")]
    [string]$Reopen = "",

    [switch]$Relaunched,

    [switch]$FromTemp,

    [switch]$StageUpdate,

    [string]$ZipPath = "",

    [string]$Sha256 = "",

    [string]$PackageRoot = "WinForge",

    [string]$Version = "",

    [switch]$NoWindow
)

$ErrorActionPreference = "Continue"

# --- Atualização sem os módulos -------------------------------------------------------------------------
function Invoke-WinForgeSetupUpdateFallback {
    <#
    O modo -Update quando os módulos da versão nova não carregam (um arquivo bloqueado pelo antivírus, por exemplo) ou
    quando a troca nem chega a começar (Cause = Error, um erro inesperado): nada foi trocado. Espera o WinForge fechar,
    grava o resultado que ele mostra ao abrir (sem os textos traduzidos, a frase vem daqui, na língua escolhida no
    WinForge ou na do Windows) e abre de novo a cópia de sempre, na mesma versão.
    #>
    param ([ValidateSet("Load", "Error")][string]$Cause = "Load")

    $ids = @("$WaitProcessId" -split ',' | ForEach-Object { $number = 0; if ([int]::TryParse(([string]$_).Trim(), [ref]$number) -and $number -gt 0) { $number } })
    $deadline = (Get-Date).AddSeconds(120)

    while ((Get-Date) -lt $deadline -and @($ids | Where-Object { $null -ne (Get-Process -Id $_ -ErrorAction SilentlyContinue) }).Count -gt 0) {
        Start-Sleep -Milliseconds 500
    }

    $readBuild = {
        param ([string]$Folder)

        try {
            $match = [regex]::Match([System.IO.File]::ReadAllText((Join-Path (Join-Path $Folder "modules") "Core.psm1")), '\$script:WinForgeBuild\s*=\s*"([0-9.]+)"')
            if ($match.Success) { return $match.Groups[1].Value }
        }
        catch {
            Write-Verbose "Versão: $($_.Exception.Message)"
        }

        return ""
    }

    $data = Join-Path $env:LOCALAPPDATA "WinForge"

    try {
        $language = ""

        try {
            $settings = [System.IO.File]::ReadAllText((Join-Path $data "settings.json")) | ConvertFrom-Json
            $language = [string]$settings.Language
        }
        catch {
            $language = ""
        }

        if ($language -notin @("pt", "en", "es")) { $language = [string][System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName }

        $reason = switch ($language) {
            "pt" { if ($Cause -eq "Error") { "o instalador da versão nova parou com um erro inesperado" } else { "o instalador da versão nova não conseguiu carregar os arquivos dele" } }
            "es" { if ($Cause -eq "Error") { "el instalador de la versión nueva se detuvo por un error inesperado" } else { "el instalador de la versión nueva no pudo cargar sus archivos" } }
            default { if ($Cause -eq "Error") { "the new version's installer stopped with an unexpected error" } else { "the new version's installer could not load its files" } }
        }

        $folder = Join-Path $data "update"
        if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop) }

        # Na preparação (-StageUpdate), este instalador é o da versão de agora: a versão nova é a publicada.
        $to = $(if ($StageUpdate) { $Version } else { & $readBuild $PSScriptRoot })
        $document = [ordered]@{ From = (& $readBuild $Target); To = $to; Ok = $false; Error = $reason; RollbackFailed = $false; BackupFolder = ""; At = (Get-Date).ToString("o", [System.Globalization.CultureInfo]::InvariantCulture) }
        [System.IO.File]::WriteAllText((Join-Path $folder "result.json"), (ConvertTo-Json -InputObject $document), (New-Object System.Text.UTF8Encoding($true)))
    }
    catch {
        Write-Verbose "Resultado: $($_.Exception.Message)"
    }

    try {
        if ($Reopen -eq "Console" -and (Test-Path -LiteralPath (Join-Path $Target "WinForge-Console.cmd") -PathType Leaf)) {
            Start-Process -FilePath (Join-Path $Target "WinForge-Console.cmd") -WorkingDirectory $Target -ErrorAction Stop
        }
        elseif ($Reopen -eq "Gui" -and (Test-Path -LiteralPath (Join-Path $Target "WinForge.Gui.ps1") -PathType Leaf)) {
            $gui = Join-Path $Target "WinForge.Gui.ps1"
            Start-Process -FilePath (Join-Path $PSHOME "powershell.exe") -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$gui`" -Page app" -WindowStyle Hidden -WorkingDirectory $Target -ErrorAction Stop
        }
    }
    catch {
        Write-Verbose "Abrir o WinForge: $($_.Exception.Message)"
    }
}


# --- Módulos -------------------------------------------------------------------------------------------
$moduleRoot = Join-Path $PSScriptRoot "modules"

try {
    $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot "Modules.psd1") -ErrorAction Stop

    foreach ($name in @($manifest.Common)) {
        $modulePath = Join-Path $moduleRoot "$name.psm1"

        try {
            Import-Module -Name $modulePath -Force -DisableNameChecking -Global -ErrorAction Stop
        }
        catch {
            # Caminhos com colchetes são lidos como curinga pelo Import-Module; escapar resolve.
            Import-Module -Name ([System.Management.Automation.WildcardPattern]::Escape($modulePath)) -Force -DisableNameChecking -Global -ErrorAction Stop
        }
    }
}
catch {
    # Na atualização e na preparação dela, sem janela: o WinForge de antes abre de novo, com o motivo.
    if ($Update -or $StageUpdate) {
        Invoke-WinForgeSetupUpdateFallback
        exit 1
    }

    # Ainda sem os textos traduzidos: o aviso sai nos três idiomas do WinForge.
    Write-Host ""
    Write-Host "  Faltam arquivos do WinForge nesta pasta. Extraia o WinForge.zip inteiro (Extrair tudo) e abra o"
    Write-Host "  WinForge-Setup.cmd da pasta nova."
    Write-Host ""
    Write-Host "  Some WinForge files are missing from this folder. Extract the whole WinForge.zip (Extract all) and"
    Write-Host "  open WinForge-Setup.cmd from the new folder."
    Write-Host ""
    Write-Host "  Faltan archivos de WinForge en esta carpeta. Extrae todo el WinForge.zip (Extraer todo) y abre"
    Write-Host "  WinForge-Setup.cmd en la carpeta nueva."
    Write-Host ""
    [void](Read-Host "  Enter")

    exit 1
}

Set-WinForgeConsoleEncoding

# A janela do instalador (o grupo Setup de modules\Modules.psd1). Opcional: sem ela, o console.
$script:WindowModules = $false

if (-not $NoWindow) {
    try {
        foreach ($name in @($manifest.Setup)) {
            $modulePath = Join-Path $moduleRoot "$name.psm1"

            try {
                Import-Module -Name $modulePath -Force -DisableNameChecking -Global -ErrorAction Stop
            }
            catch {
                Import-Module -Name ([System.Management.Automation.WildcardPattern]::Escape($modulePath)) -Force -DisableNameChecking -Global -ErrorAction Stop
            }
        }

        $script:WindowModules = (@($manifest.Setup).Count -gt 0)
    }
    catch {
        Write-Verbose "Janela do instalador: $($_.Exception.Message)"
    }
}


# --- Preparar a atualização (como Administrador, pelo WinForge.Setup.ps1 já instalado) -------------------
if ($StageUpdate) {
    [void](Start-WinForgeLogging)

    $installed = Get-WinForgeFullPath -Path $PSScriptRoot

    try {
        if (-not (Test-WinForgeAdministrator)) { throw (Get-WinForgeText 'preparar a versão nova pede o Administrador') }

        # Este processo é de Administrador: o que vai para a linha de comando da versão nova é conferido antes. A pasta
        # atualizada é sempre a deste instalador.
        if ($WaitProcessId -notmatch '^[0-9]+(,[0-9]+)*$' -or $Sha256 -notmatch '^[0-9a-fA-F]{64}$' -or
            $Version -notmatch '^([0-9]+(\.[0-9]+){0,3})?$' -or [string]::IsNullOrWhiteSpace($ZipPath) -or
            $Reopen -notin @("Gui", "Console") -or -not (Test-WinForgeSamePath -Path $Target -Other $installed)) {
            throw (Get-WinForgeText 'os dados da atualização vieram incompletos')
        }

        $staged = New-WinForgeProtectedUpdateSource -ZipPath $ZipPath -Sha256 $Sha256 -CurrentRoot $installed -PackageRoot $PackageRoot

        try {
            $setup = Join-Path $staged "WinForge.Setup.ps1"

            if (-not (Test-Path -LiteralPath $setup -PathType Leaf)) { throw (Get-WinForgeText 'a versão nova não tem o instalador (WinForge.Setup.ps1)') }

            $arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $(ConvertTo-WinForgeCommandLineArgument -Value $setup) -Update -Target $(ConvertTo-WinForgeCommandLineArgument -Value $installed) -WaitProcessId $WaitProcessId -Reopen $Reopen"
            Start-Process -FilePath (Get-WinForgePowerShellPath) -ArgumentList $arguments -WindowStyle Hidden -WorkingDirectory (Get-WinForgeProgramFilesFolders).Native -ErrorAction Stop
        }
        catch {
            # Nada começou: a pasta preparada sai na hora.
            Remove-WinForgeProtectedUpdateFolders
            throw
        }
    }
    catch {
        # Nada foi trocado: espera o WinForge fechar, grava o motivo para ele mostrar ao abrir e abre de novo a versão de
        # agora. Se nem isso der, o caminho de sempre.
        $reason = ([string]$_.Exception.Message).TrimEnd('.')
        Write-Verbose "Preparar a atualização: $reason"

        try {
            $ids = @($WaitProcessId -split ',' | ForEach-Object { $number = 0; if ([int]::TryParse(([string]$_).Trim(), [ref]$number) -and $number -gt 0) { $number } })
            [void](Wait-WinForgeProcessExit -ProcessId $ids)
            Save-WinForgeUpdateResult -From (Get-WinForgePackageBuild -Root $installed) -To $Version -Ok $false -ErrorText $reason
            if ($Reopen) { Open-WinForgeCopy -Root $installed -Kind $Reopen -Page "app" }
        }
        catch {
            Write-Verbose "Resultado: $($_.Exception.Message)"
            Stop-WinForgeLogging
            Invoke-WinForgeSetupUpdateFallback -Cause Error
            exit 1
        }

        Stop-WinForgeLogging
        exit 1
    }

    Stop-WinForgeLogging
    exit 0
}


# --- A janela -------------------------------------------------------------------------------------------
$script:Ui = $null

function Get-WinForgeSetupWindowFile {
    # O arquivo da janela (gui\SetupWindow.xaml) e o ícone (assets\WinForge.ico) desta pasta.
    param ([ValidateSet("Xaml", "Icon")][string]$Kind = "Xaml")

    if ($Kind -eq "Icon") { return (Join-Path (Join-Path $PSScriptRoot "assets") "WinForge.ico") }

    return (Join-Path (Join-Path $PSScriptRoot "gui") "SetupWindow.xaml")
}


function Open-WinForgeSetupWindow {
    <#
    Abre a janela do instalador com a primeira tela e devolve se abriu. Screen: o bloco que monta a tela (as telas são
    do módulo da janela, que pode não estar carregado). Sem a janela (-NoWindow, sem os módulos dela, sem o WPF), $false:
    o instalador segue no console.
    #>
    param ([Parameter(Mandatory)][scriptblock]$Screen)

    if (-not $script:WindowModules) { return $false }

    $script:Ui = Start-WinForgeSetupWindow -XamlPath (Get-WinForgeSetupWindowFile -Kind Xaml) -IconPath (Get-WinForgeSetupWindowFile -Kind Icon) -Screen (& $Screen)

    # O motivo vai sempre para o log da sessão: aberta escondida, esta execução passa para o console, e sem ele não
    # daria para saber por que a janela não abriu.
    if ($null -eq $script:Ui) { Write-Verbose "Janela do instalador: $(Get-WinForgeSetupWindowFailure)" -Verbose }

    return ($null -ne $script:Ui)
}


function Close-WinForgeSetupUi {
    if ($null -ne $script:Ui) {
        Close-WinForgeSetupWindow -Session $script:Ui
        $script:Ui = $null
    }
}


function Get-WinForgeSetupArguments {
    <#
    A linha de comando para abrir este instalador de novo (como Administrador, a cópia que desinstala, ou no console
    quando a janela não abriu). Hidden: o console fica escondido, porque a janela mostra tudo; sem a janela (-NoWindow, ou
    sem os módulos dela), a nova execução já vai direto para o console.
    #>
    param (
        [string]$Script = $PSCommandPath,
        [switch]$Uninstall,
        [string]$Root = "",
        [switch]$FromTemp,
        [switch]$Hidden
    )

    $arguments = "-NoProfile -ExecutionPolicy Bypass$(if ($Hidden) { ' -WindowStyle Hidden' }) -File $(ConvertTo-WinForgeCommandLineArgument -Value $Script)"
    if ($Uninstall) { $arguments += " -Uninstall" }
    if ($Root) { $arguments += " -Target $(ConvertTo-WinForgeCommandLineArgument -Value $Root)" }
    if ($FromTemp) { $arguments += " -FromTemp" }
    $arguments += " -Relaunched"
    if (-not $Hidden) { $arguments += " -NoWindow" }

    return $arguments
}


function Start-WinForgeSetupConsoleCopy {
    # Esta execução foi aberta com o console escondido, para a janela, e a janela não abriu: o mesmo pedido, de novo, num
    # console visível, com a mesma permissão desta (sem outro aviso do Windows).
    param ([string]$Root = "")

    Start-Process -FilePath (Get-WinForgePowerShellPath) -ArgumentList (Get-WinForgeSetupArguments -Uninstall:$Uninstall -Root $Root -FromTemp:$FromTemp) -WorkingDirectory $PSScriptRoot -ErrorAction Stop
}


# --- Atualização com um clique (sem perguntas) -----------------------------------------------------------
if ($Update) {
    [void](Start-WinForgeLogging)

    $ids = @($WaitProcessId -split ',' | ForEach-Object { $number = 0; if ([int]::TryParse(([string]$_).Trim(), [ref]$number)) { $number } })
    $ok = $false

    # Uma janela pequena com o andamento, enquanto o WinForge está fechado. Sem perguntas e sem esperar por ela: se não
    # abrir, a troca segue igual.
    $progress = $null

    if ($script:WindowModules) {
        try {
            $progress = Start-WinForgeSetupWindow -XamlPath (Get-WinForgeSetupWindowFile -Kind Xaml) -IconPath (Get-WinForgeSetupWindowFile -Kind Icon) -WaitSeconds 0 -Compact `
                -Screen (Get-WinForgeSetupUpdatingScreen -To (Get-WinForgePackageBuild -Root $PSScriptRoot))
        }
        catch {
            Write-Verbose "Janela da atualização: $($_.Exception.Message)"
            $progress = $null
        }
    }

    try {
        $ok = Install-WinForgeUpdatePackage -Source $PSScriptRoot -Target $Target -WaitProcessId $ids -Reopen $Reopen
    }
    catch {
        # A troca trata os próprios erros e sempre abre o WinForge de novo; um erro que chega aqui veio antes dela começar.
        # Sem isto, o WinForge que fechou para a atualização não voltava a abrir.
        Write-Verbose "Atualização: $($_.Exception.Message)"
        if ($null -ne $progress) { Close-WinForgeSetupWindow -Session $progress }
        Stop-WinForgeLogging
        Invoke-WinForgeSetupUpdateFallback -Cause Error
        exit 1
    }

    if ($null -ne $progress) { Close-WinForgeSetupWindow -Session $progress }
    Stop-WinForgeLogging
    exit $(if ($ok) { 0 } else { 1 })
}


# --- Administrador -------------------------------------------------------------------------------------
function Wait-WinForgeSetupKey {
    Write-Host ""
    Wait-WinForgeKey -Message (Get-WinForgeText 'Pressione qualquer tecla para fechar...')
}

if (-not (Test-WinForgeAdministrator)) {
    # O mesmo pedido, como Administrador (o aviso do Windows). Com a janela, o console da nova execução fica escondido.
    $arguments = Get-WinForgeSetupArguments -Uninstall:$Uninstall -Root $Target -Hidden:$script:WindowModules
    $refused = $(if ($Uninstall) { (Get-WinForgeText 'Desinstalar o WinForge pede a permissão de Administrador, e o pedido do Windows foi recusado.') } else { (Get-WinForgeText 'Instalar o WinForge pede a permissão de Administrador, e o pedido do Windows foi recusado.') })

    $screen = {
        $refusedScreen = Get-WinForgeSetupElevationScreen -Uninstall:$Uninstall -Build (Get-WinForgePackageBuild -Root $PSScriptRoot)

        # Já aberto como Administrador e ainda sem ele: pedir de novo não adianta.
        if ($Relaunched) {
            $refusedScreen.Primary = $null
            $refusedScreen.DefaultButton = "Close"
        }

        $refusedScreen
    }

    while ($true) {
        if (-not $Relaunched) {
            try {
                Start-Process -FilePath (Get-WinForgePowerShellPath) -ArgumentList $arguments -Verb RunAs -WindowStyle $(if ($script:WindowModules) { "Hidden" } else { "Normal" }) -ErrorAction Stop
                Close-WinForgeSetupUi
                exit 0
            }
            catch {
                Write-Verbose "Administrador: $($_.Exception.Message)"
            }
        }

        # Recusado: com a janela, dá para pedir de novo; no console, o aviso de sempre.
        if ($null -ne $script:Ui) { Show-WinForgeSetupScreen -Session $script:Ui -Screen (& $screen) }
        elseif (-not (Open-WinForgeSetupWindow -Screen $screen)) {
            # Aberta escondida, para a janela: o aviso vai para um console visível (sem a janela, ninguém o veria).
            if ($Relaunched -and -not $NoWindow) {
                try { Start-WinForgeSetupConsoleCopy -Root $Target } catch { Write-Verbose "Console: $($_.Exception.Message)" }
                exit 1
            }

            Write-Host ""
            Write-WinForgeStatus -Type Error -Message $refused
            Wait-WinForgeSetupKey
            exit 1
        }

        $reply = Wait-WinForgeSetupAnswer -Session $script:Ui

        if ($reply.Answer -ne "primary" -or $Relaunched) {
            Close-WinForgeSetupUi
            exit 1
        }
    }
}

[void](Start-WinForgeLogging)

try { $Host.UI.RawUI.WindowTitle = "WinForge" } catch { Write-Verbose "Título da janela: $($_.Exception.Message)" }


function Wait-WinForgeSetupCopiesClosed {
    # Antes de mexer nos arquivos, a janela e o menu desta pasta precisam estar fechados (o monitor o Setup fecha sozinho).
    # Com a janela do instalador, a tela espera e segue sozinha quando eles fecham; no console, pergunta se já fechou.
    param (
        [Parameter(Mandatory)][string]$Root,
        [string]$Title = "",
        [string]$Build = ""
    )

    $folder = $Root
    $isClosed = { @(Get-WinForgeRunningCopies -Root $folder | Where-Object { $_.Kind -ne "Agent" }).Count -eq 0 }.GetNewClosure()

    if (& $isClosed) { return $true }

    if ($null -ne $script:Ui) {
        Show-WinForgeSetupScreen -Session $script:Ui -Screen (Get-WinForgeSetupWaitScreen -Title $Title -Build $Build)
        return ((Wait-WinForgeSetupAnswer -Session $script:Ui -Poll $isClosed -PollSeconds 1).Answer -eq "poll")
    }

    while ($true) {
        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'O WinForge está aberto. Feche a janela (ou o menu) do WinForge para continuar.')

        if (-not (Confirm-WinForgeAction -Message (Get-WinForgeText 'Já fechou?') -DefaultKey S)) { return $false }
        if (& $isClosed) { return $true }
    }
}


function Get-WinForgeSetupDataFolder {
    # A pasta de dados que a desinstalação apaga com -RemoveData (Uninstall-WinForge).
    $data = "%LOCALAPPDATA%\WinForge"
    try { $data = Join-Path (Get-WinForgeLocalAppDataPath) "WinForge" } catch { Write-Verbose "Pasta de dados: $($_.Exception.Message)" }
    return $data
}


function Open-WinForgeInstalled {
    # Abre o WinForge instalado. Pelo Explorador, ele abre na sessão da pessoa (e pede o Administrador ele mesmo), e não
    # herda a elevação deste instalador, que pode ser de outra conta. O da pasta do Windows, pelo caminho completo: só o
    # nome seria procurado também na pasta de trabalho deste processo elevado.
    param ([Parameter(Mandatory)][string]$Root)

    try { Start-Process -FilePath (Join-Path (Get-WinForgeWindowsFolder) "explorer.exe") -ArgumentList "`"$(Join-Path $Root 'WinForge.cmd')`"" -ErrorAction Stop } catch { Open-WinForgeCopy -Root $Root -Kind Gui }
}


function Invoke-WinForgeSetupUninstall {
    # Desinstala o WinForge da pasta Root: na janela (a pergunta já está nela) ou no console.
    param ([Parameter(Mandatory)][string]$Root)

    $build = $(if (Test-WinForgePackageFolder -Root $Root) { Get-WinForgePackageBuild -Root $Root } else { "" })
    $data = Get-WinForgeSetupDataFolder

    if ($null -ne $script:Ui) {
        # A janela já mostra "nada para desinstalar" (Execução, abaixo).
        if (-not (Test-WinForgePackageFolder -Root $Root)) {
            [void](Wait-WinForgeSetupAnswer -Session $script:Ui)
            return 1
        }

        $reply = Wait-WinForgeSetupAnswer -Session $script:Ui
        if ($reply.Answer -ne "primary") { return 0 }

        $removeData = [bool]$reply.Options["RemoveData"]
        if (-not (Wait-WinForgeSetupCopiesClosed -Root $Root -Title (Get-WinForgeText 'Desinstalar o WinForge') -Build $build)) { return 0 }

        Show-WinForgeSetupScreen -Session $script:Ui -Screen (Get-WinForgeSetupUninstallingScreen -Build $build)
        $outcome = Uninstall-WinForge -Root $Root -RemoveData:$removeData

        Show-WinForgeSetupScreen -Session $script:Ui -Screen (Get-WinForgeSetupUninstallResultScreen -Outcome $outcome -Build $build)
        [void](Wait-WinForgeSetupAnswer -Session $script:Ui)
        return $(if ($outcome.Ok) { 0 } else { 1 })
    }

    Show-WinForgeHeader (Get-WinForgeText 'Desinstalar o WinForge')

    if (-not (Test-WinForgePackageFolder -Root $Root)) {
        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Não há um WinForge nesta pasta: {0}' "$Root")
        return 1
    }

    Write-WinForgeKeyValue -Label (Get-WinForgeText 'Pasta') -Value $Root
    Write-WinForgeKeyValue -Label (Get-WinForgeText 'Versão') -Value "$build"
    Write-Host ""
    Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Os ajustes do Windows que o WinForge aplicou continuam. Para voltar ao que era antes, use Ajustes do Windows > Desfazer ajustes do WinForge antes de desinstalar.')
    Write-Host ""

    if (-not (Confirm-WinForgeAction -Message (Get-WinForgeText 'Desinstalar o WinForge?') -DefaultKey N)) {
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Nada foi desinstalado.')
        return 0
    }

    $removeData = Confirm-WinForgeAction -Message (Get-WinForgeText 'Apagar também os dados do WinForge (históricos, relatórios, logs e backups em {0})?' "$data") -DefaultKey N

    if (-not (Wait-WinForgeSetupCopiesClosed -Root $Root)) {
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Nada foi desinstalado.')
        return 0
    }

    Write-WinForgeStatus -Type Running -Message (Get-WinForgeText 'Desinstalando...')
    $outcome = Uninstall-WinForge -Root $Root -RemoveData:$removeData
    Write-Host ""

    foreach ($step in @($outcome.Steps)) { Write-WinForgeStatus -Type Success -Message $step }
    foreach ($problem in @($outcome.Problems)) { Write-WinForgeStatus -Type Warning -Message $problem }

    Write-Host ""

    if ($outcome.Ok) {
        Write-WinForgeStatus -Type Success -Message (Get-WinForgeText 'WinForge desinstalado.')
        return 0
    }

    Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'O WinForge foi desinstalado em parte; o que ficou está acima.')
    return 1
}


function Invoke-WinForgeSetupInstall {
    <#
    Instala ou atualiza o WinForge da pasta Source em Root: na janela (a pergunta já está nela) ou no console. Devolve o
    código de saída; -1 quando o WinForge foi aberto no fim (o instalador fecha sem esperar).
    #>
    param (
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Root
    )

    $build = Get-WinForgePackageBuild -Root $Source
    $current = $(if (Test-WinForgePackageFolder -Root $Root) { Get-WinForgePackageBuild -Root $Root } else { "" })
    $mode = Get-WinForgeSetupInstallMode -Build $build -Current $current
    $offerDesktop = (-not $current) -and @(Get-WinForgeCommonShortcutPaths | Where-Object { $_.Id -eq "Desktop" -and -not (Test-Path -LiteralPath $_.Path -PathType Leaf) }).Count -gt 0

    if ($null -ne $script:Ui) {
        $reply = Wait-WinForgeSetupAnswer -Session $script:Ui
        if ($reply.Answer -ne "primary") { return 0 }

        $desktop = $offerDesktop -and [bool]$reply.Options["Desktop"]
        $title = [string](Get-WinForgeSetupConfirmScreen -Mode $mode -Build $build -Current $current -Root $Root).Title

        if (-not (Wait-WinForgeSetupCopiesClosed -Root $Root -Title $title -Build $build)) { return 0 }

        Show-WinForgeSetupScreen -Session $script:Ui -Screen (Get-WinForgeSetupProgressScreen -Mode $mode -Build $build -Steps (Get-WinForgeSetupInstallSteps -Done 0))

        $ui = $script:Ui
        $onStep = {
            param ([int]$Index, [hashtable]$Warnings, [hashtable]$Notes)
            Show-WinForgeSetupScreen -Session $ui -Screen (Get-WinForgeSetupProgressScreen -Mode $mode -Build $build -Steps (Get-WinForgeSetupInstallSteps -Done $Index -Problems $Warnings -Notes $Notes))
        }.GetNewClosure()

        $outcome = Install-WinForgePackage -Source $Source -Root $Root -Build $build -Current $current -DesktopShortcut:$desktop -OnStep $onStep
        $steps = $(if ($outcome.Ok) { Get-WinForgeSetupInstallSteps -Done 4 -Problems $outcome.Warnings -Notes $outcome.Notes } else { Get-WinForgeSetupInstallSteps -Done $outcome.Failed -Failed $outcome.Failed })

        Show-WinForgeSetupScreen -Session $script:Ui -Screen (Get-WinForgeSetupInstallResultScreen -Mode $mode -Outcome $outcome -Build $build -Current $current -Root $Root -Source $Source -Steps $steps)
        $reply = Wait-WinForgeSetupAnswer -Session $script:Ui

        if (-not $outcome.Ok) { return 1 }

        if ($reply.Answer -eq "primary" -and [bool]$reply.Options["OpenNow"]) {
            Open-WinForgeInstalled -Root $Root
            return -1
        }

        return 0
    }

    Show-WinForgeHeader (Get-WinForgeText 'Instalar o WinForge')

    Write-WinForgeKeyValue -Label (Get-WinForgeText 'Versão') -Value "$build"
    Write-WinForgeKeyValue -Label (Get-WinForgeText 'Pasta') -Value $Root
    if ($current) { Write-WinForgeKeyValue -Label (Get-WinForgeText 'Instalada agora') -Value "$current" }
    Write-Host ""

    if ($mode -eq "Downgrade") {
        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'A pasta já tem uma versão mais nova ({0}).' "$current")
        $go = Confirm-WinForgeAction -Message (Get-WinForgeText 'Instalar a versão {0} por cima mesmo assim?' "$build") -DefaultKey N
    }
    elseif ($current) {
        $go = Confirm-WinForgeAction -Message (Get-WinForgeText 'Atualizar o WinForge para a versão {0}?' "$build") -DefaultKey S
    }
    else {
        $go = Confirm-WinForgeAction -Message (Get-WinForgeText 'Instalar o WinForge?') -DefaultKey S
    }

    if (-not $go) {
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Nada foi instalado.')
        return 0
    }

    $desktop = $offerDesktop -and (Confirm-WinForgeAction -Message (Get-WinForgeText 'Criar também um atalho na Área de Trabalho?') -DefaultKey S)

    if (-not (Wait-WinForgeSetupCopiesClosed -Root $Root)) {
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Nada foi instalado.')
        return 0
    }

    Write-WinForgeStatus -Type Running -Message (Get-WinForgeText 'Copiando os arquivos...')
    $outcome = Install-WinForgePackage -Source $Source -Root $Root -Build $build -Current $current -DesktopShortcut:$desktop

    if (-not $outcome.Ok) {
        Write-WinForgeStatus -Type Error -Message ([string]$outcome.ErrorText)
        return 1
    }

    foreach ($index in @($outcome.Notes.Keys | Sort-Object)) { foreach ($line in ([string]$outcome.Notes[$index] -split "`n")) { Write-WinForgeStatus -Type Success -Message $line } }
    foreach ($index in @($outcome.Warnings.Keys | Sort-Object)) { foreach ($line in ([string]$outcome.Warnings[$index] -split "`n")) { Write-WinForgeStatus -Type Warning -Message $line } }

    Write-Host ""
    Write-WinForgeStatus -Type Success -Message $(if ($current) { (Get-WinForgeText 'WinForge atualizado para a versão {0}.' "$build") } else { (Get-WinForgeText 'WinForge instalado em {0}.' "$Root") })
    Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Ele está no Menu Iniciar e em Configurações > Aplicativos, de onde também se desinstala.')

    if (-not (Test-WinForgePathInside -Path $Source -Folder $Root)) {
        Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'A pasta extraída do zip já pode ser apagada: {0}' "$Source")
    }

    Write-Host ""

    if (Confirm-WinForgeAction -Message (Get-WinForgeText 'Abrir o WinForge agora?') -DefaultKey S) {
        Open-WinForgeInstalled -Root $Root
        return -1
    }

    return 0
}


# --- Execução ------------------------------------------------------------------------------------------
$exitCode = 0
$source = Get-WinForgeFullPath -Path $PSScriptRoot

# Aberta escondida (para a janela), esta execução passa para o console se a janela não abrir.
$hiddenRun = ($Relaunched -and -not $NoWindow)

try {
    $registration = Get-WinForgeInstallRegistration

    if ($Uninstall) {
        $root = $(if ($Target) { Get-WinForgeFullPath -Path $Target } elseif ($null -ne $registration) { $registration.Location } else { $source })

        # O Setup da pasta instalada não apaga a própria pasta enquanto roda dela: uma cópia numa pasta temporária continua.
        # A cópia roda como Administrador sem o aviso do Windows: fica numa pasta que só os Administradores abrem
        # (New-WinForgePrivateFolder), e não na Temp da conta, onde qualquer programa dela trocaria os arquivos antes.
        if (-not $FromTemp -and (Test-WinForgePathInside -Path $source -Folder $root)) {
            $temp = New-WinForgePrivateFolder -Prefix "WinForge-uninstall"

            foreach ($relative in @(Get-WinForgePackageFiles -Root $source)) { Copy-WinForgeFile -From (Join-Path $source $relative) -To (Join-Path $temp $relative) }

            $arguments = Get-WinForgeSetupArguments -Script (Join-Path $temp 'WinForge.Setup.ps1') -Uninstall -Root $root -FromTemp -Hidden:$script:WindowModules
            Start-Process -FilePath (Get-WinForgePowerShellPath) -ArgumentList $arguments -WorkingDirectory $temp -WindowStyle $(if ($script:WindowModules) { "Hidden" } else { "Normal" }) -ErrorAction Stop
            Stop-WinForgeLogging
            exit 0
        }

        $present = Test-WinForgePackageFolder -Root $root
        $build = $(if ($present) { Get-WinForgePackageBuild -Root $root } else { "" })
        $screen = $(if ($present) { { Get-WinForgeSetupUninstallScreen -Root $root -Build $build -DataFolder (Get-WinForgeSetupDataFolder) } } else { { Get-WinForgeSetupNotInstalledScreen -Root $root } })

        if (-not (Open-WinForgeSetupWindow -Screen $screen) -and $hiddenRun) {
            Start-WinForgeSetupConsoleCopy -Root $root
            Stop-WinForgeLogging
            exit 0
        }

        $exitCode = Invoke-WinForgeSetupUninstall -Root $root
    }
    else {
        $root = $(if ($Target) { Get-WinForgeFullPath -Path $Target } elseif ($null -ne $registration -and (Test-WinForgePackageFolder -Root $registration.Location)) { $registration.Location } else { Join-Path (Get-WinForgeProgramFilesFolders).Native "WinForge" })
        $build = Get-WinForgePackageBuild -Root $source

        if (Test-WinForgeSamePath -Path $source -Other $root) {
            # Aberto da pasta instalada: não há o que copiar; a única coisa a fazer daqui é desinstalar.
            $uninstallHere = $false

            if (Open-WinForgeSetupWindow -Screen { Get-WinForgeSetupInstalledHereScreen -Root $root -Build $build }) {
                $uninstallHere = ((Wait-WinForgeSetupAnswer -Session $script:Ui).Answer -eq "primary")
            }
            elseif ($hiddenRun) {
                Start-WinForgeSetupConsoleCopy -Root $Target
                Stop-WinForgeLogging
                exit 0
            }
            else {
                Show-WinForgeHeader "WinForge"
                Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'O WinForge já está instalado nesta pasta. Para atualizar, use Sobre o WinForge > Verificar nova versão.')
                Write-Host ""
                $uninstallHere = Confirm-WinForgeAction -Message (Get-WinForgeText 'Desinstalar o WinForge?') -DefaultKey N
            }

            if ($uninstallHere) {
                Start-Process -FilePath (Get-WinForgePowerShellPath) -ArgumentList (Get-WinForgeSetupArguments -Uninstall -Hidden:($null -ne $script:Ui)) -WindowStyle $(if ($null -ne $script:Ui) { "Hidden" } else { "Normal" }) -ErrorAction Stop
                Close-WinForgeSetupUi
                Stop-WinForgeLogging
                exit 0
            }
        }
        else {
            $current = $(if (Test-WinForgePackageFolder -Root $root) { Get-WinForgePackageBuild -Root $root } else { "" })
            $mode = Get-WinForgeSetupInstallMode -Build $build -Current $current
            $offerDesktop = (-not $current) -and @(Get-WinForgeCommonShortcutPaths | Where-Object { $_.Id -eq "Desktop" -and -not (Test-Path -LiteralPath $_.Path -PathType Leaf) }).Count -gt 0

            if (-not (Open-WinForgeSetupWindow -Screen { Get-WinForgeSetupConfirmScreen -Mode $mode -Build $build -Current $current -Root $root -OfferDesktop $offerDesktop }) -and $hiddenRun) {
                Start-WinForgeSetupConsoleCopy -Root $Target
                Stop-WinForgeLogging
                exit 0
            }

            $exitCode = Invoke-WinForgeSetupInstall -Source $source -Root $root
        }
    }
}
catch {
    $exitCode = 1
    $message = Get-WinForgeText 'O instalador encontrou um erro: {0}' "$(ConvertTo-WinForgeReadableError -Text $_.Exception.Message)"

    if ($null -ne $script:Ui -and (Test-WinForgeSetupWindowOpen -Session $script:Ui)) {
        Show-WinForgeSetupScreen -Session $script:Ui -Screen (Get-WinForgeSetupErrorScreen -Text (ConvertTo-WinForgeReadableError -Text $_.Exception.Message))
        [void](Wait-WinForgeSetupAnswer -Session $script:Ui)
    }
    else {
        Write-Host ""
        Write-WinForgeStatus -Type Error -Message $message
    }
}

$windowed = ($null -ne $script:Ui)
Close-WinForgeSetupUi
Stop-WinForgeLogging

# A cópia que desinstalou (C:\Windows\Temp\WinForge-uninstall-...) sai depois que esta janela fechar, com a tecla ou
# no X. Só ela: Start-WinForgeUninstallCopyCleanup confere a pasta antes.
if ($FromTemp) { [void](Start-WinForgeUninstallCopyCleanup -Path $source) }

# -1: o WinForge foi aberto (ou o instalador fechou pela pergunta); a janela do instalador fecha sem esperar. Com a janela,
# o botão dela já fechou tudo.
if ($exitCode -ne -1 -and -not $windowed) { Wait-WinForgeSetupKey }

exit $(if ($exitCode -eq -1) { 0 } else { $exitCode })
