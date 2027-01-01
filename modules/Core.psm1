# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# Núcleo: ambiente, sessão, registro, log, formatação e execução de programas nativos.
# Nada aqui desenha cabeçalhos ou faz perguntas; isso fica em Console.psm1.

$script:WinForgeBuild = "6.0.2"

# A trava dos arquivos de estado (Invoke-WinForgeStateLock): uma por sessão do Windows.
$script:WinForgeStateLockName = "Local\WinForge.State"

# O build do Windows, lido uma vez (Get-WinForgeWindowsBuild).
$script:WinForgeWindowsBuild = 0
$script:WinForgeSession = $null
$script:WinForgeLastMaintenance = $null
$script:WinForgeLogPath = $null
$script:WinForgeLoggingActive = $false
# Transcript (console) ou Gui (o host da janela grava o log); Start-WinForgeLogging escolhe.
$script:WinForgeLogMode = ""

# Se o PC usa o Modern Standby, lido uma vez (Test-WinForgeModernStandby); $null até a primeira leitura.
$script:WinForgeModernStandby = $null

# Limites de Get-WinForgeDiskSpaceLevel. Na unidade do Windows, o que conta é o espaço que ele precisa para se
# atualizar (de 6 a 11 GB numa atualização de versão, mais no Windows 11): abaixo de 10 GB livres é "Critical"; abaixo de
# 20 GB, "Low". Nas outras unidades, a proporção: abaixo de 5% livres é "Critical"; abaixo de 10%, "Low".
$script:WinForgeCriticalDiskBytes = 10GB
$script:WinForgeLowDiskBytes = 20GB
$script:WinForgeLowDiskPercent = 10


# ---------------------------------------------------------------------------
# Versão e pasta de dados
# ---------------------------------------------------------------------------

function Get-WinForgeBuild {
    return $script:WinForgeBuild
}


function Test-WinForgeGuiMode {
    # Verdadeiro dentro da janela: o executor das ações define $global:WinForgeGuiMode. A leitura não falha quando a
    # variável não existe (console), nem sob Set-StrictMode.
    $variable = Get-Variable -Name WinForgeGuiMode -Scope Global -ErrorAction SilentlyContinue

    return ($null -ne $variable -and [bool]$variable.Value)
}


function Request-WinForgeAppExit {
    <#
    Pede ao WinForge que feche quando a ação terminar (a atualização com um clique: o instalador espera este processo
    fechar para trocar os arquivos). Vale para o processo inteiro: a ação roda num runspace e a janela, em outro.
    #>
    param ([string]$Reason = "update")

    [AppDomain]::CurrentDomain.SetData("WinForge.ExitRequest", $Reason)
}


function Get-WinForgeAppExitRequest {
    # O motivo do pedido de fechar (Request-WinForgeAppExit), ou "" sem pedido.
    $value = [AppDomain]::CurrentDomain.GetData("WinForge.ExitRequest")

    return $(if ($null -eq $value) { "" } else { [string]$value })
}


function Get-WinForgeLocalAppDataPath {
    <#
    A pasta LocalAppData do usuário, sempre um caminho completo. Sem a variável LOCALAPPDATA (um acesso remoto que abre o
    PowerShell sem o ambiente do perfil, por exemplo), vale a pasta que o Windows informa para a conta; sem nenhuma das
    duas, lança erro: um "WinForge" relativo cairia na pasta atual, e apagar os dados apagaria outra coisa.
    #>
    $path = [string]$env:LOCALAPPDATA

    if ([string]::IsNullOrWhiteSpace($path) -or -not [System.IO.Path]::IsPathRooted($path)) {
        $path = [string][Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    }

    if ([string]::IsNullOrWhiteSpace($path) -or -not [System.IO.Path]::IsPathRooted($path)) {
        throw (Get-WinForgeText 'A pasta de dados do usuário (LocalAppData) não foi encontrada.')
    }

    return $path
}


function Get-WinForgeSystemDirectory {
    # A pasta System32 que o próprio Windows informa (GetSystemDirectory, pelo .NET): "C:\WINDOWS\system32". "" fora do
    # Windows.
    return [string][Environment]::SystemDirectory
}


function Get-WinForgeWindowsFolder {
    <#
    A pasta do Windows ("C:\Windows"), sem a barra do fim, a partir da System32 que o próprio Windows informa. As
    variáveis SystemRoot e windir não servem para o que o WinForge abre ou apaga como Administrador: uma variável da conta
    (HKCU\Environment, que qualquer programa da conta grava sem pedir Administrador) troca as duas, também no WinForge
    elevado, e levaria o programa aberto (o Diagnóstico de Memória) ou os arquivos apagados (a fila de impressão) para outra
    pasta. Só sem a resposta do Windows (fora dele), as variáveis; sem nenhuma, "C:\Windows".
    #>
    $system = ([string](Get-WinForgeSystemDirectory)).Trim().TrimEnd("\")

    if ($system -match '^[A-Za-z]:\\.+\\[^\\]+$') {
        return $system.Substring(0, $system.LastIndexOf([char]"\"))
    }

    foreach ($value in @($env:SystemRoot, $env:windir)) {
        if (-not [string]::IsNullOrWhiteSpace($value)) { return ([string]$value).TrimEnd("\") }
    }

    return "C:\Windows"
}


function Get-WinForgeProgramDataFolder {
    <#
    A pasta ProgramData do Windows ("C:\ProgramData"), na unidade do Windows que ele mesmo informa
    (Get-WinForgeSystemDirectory), e não pela variável ProgramData: como SystemRoot e windir (Get-WinForgeWindowsFolder),
    ela pode vir do perfil da conta (HKCU\Environment), que qualquer programa da conta grava sem pedir Administrador,
    também no WinForge elevado, e levaria o que ele lê como Administrador para uma pasta que esse programa controla. Só
    sem a resposta do Windows (fora dele), a variável; sem ela, "C:\ProgramData".
    #>
    $system = ([string](Get-WinForgeSystemDirectory)).Trim()

    if ($system -match '^([A-Za-z]:)\\') { return "$($Matches[1])\ProgramData" }

    if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) { return ([string]$env:ProgramData).TrimEnd("\") }

    return "C:\ProgramData"
}


function Get-WinForgeSystemDrive {
    <#
    A unidade do Windows ("C:"), pela System32 que o próprio Windows informa (Get-WinForgeSystemDirectory), e não pela
    variável SystemDrive: como as outras variáveis de pastas do Windows (Get-WinForgeWindowsFolder), ela pode vir do perfil
    da conta (HKCU\Environment), também no WinForge elevado. Só sem a resposta do Windows (fora dele), a variável; sem
    ela, "C:".
    #>
    $system = ([string](Get-WinForgeSystemDirectory)).Trim()

    if ($system -match '^([A-Za-z]:)\\') { return $Matches[1].ToUpperInvariant() }

    $drive = ([string]$env:SystemDrive).Trim()
    if ($drive -match '^[A-Za-z]:$') { return $drive.ToUpperInvariant() }

    return "C:"
}


function Get-WinForgeComputerName {
    <#
    O nome do PC que o Windows registra (Environment.MachineName, lido do registro do computador), e não a variável
    COMPUTERNAME: como as variáveis de pastas do Windows (Get-WinForgeSystemDrive), ela pode vir do perfil da conta
    (HKCU\Environment), também no WinForge elevado, e "o nome deste PC" em Sobre este PC e no relatório seria o que um
    programa da conta escolheu. Só sem a resposta do Windows (fora dele), a variável.
    #>
    if (-not [string]::IsNullOrWhiteSpace([string](Get-WinForgeSystemDirectory))) {
        try { return [string][Environment]::MachineName } catch { Write-Verbose "Nome do PC: $($_.Exception.Message)" }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:COMPUTERNAME)) { return [string]$env:COMPUTERNAME }

    return [string][Environment]::MachineName
}


function Get-WinForgeUserName {
    <#
    A conta com que o WinForge roda, como o Windows a conhece (Environment.UserName, a do processo), e não a variável
    USERNAME, que uma variável da conta troca como a COMPUTERNAME (Get-WinForgeComputerName). Elevado com outra conta, ou
    com a Proteção de Administrador, é essa conta. Só sem a resposta do Windows (fora dele), a variável.
    #>
    if (-not [string]::IsNullOrWhiteSpace([string](Get-WinForgeSystemDirectory))) {
        try { return [string][Environment]::UserName } catch { Write-Verbose "Nome da conta: $($_.Exception.Message)" }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:USERNAME)) { return [string]$env:USERNAME }

    return [string][Environment]::UserName
}


function Read-WinForgeMachineValue {
    <#
    Um valor de HKEY_LOCAL_MACHINE na vista de 64 bits do registro (a mesma no PowerShell de 32 bits), como está gravado:
    sem expandir as variáveis, que seriam as da conta. HKLM só aceita gravação de um Administrador, ao contrário das
    variáveis da conta (HKCU\Environment). $null sem o valor ou sem leitura (fora do Windows).
    #>
    param (
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    try {
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)

        try {
            $key = $base.OpenSubKey($Path)
            if ($null -eq $key) { return $null }

            try {
                return $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            }
            finally {
                $key.Dispose()
            }
        }
        finally {
            $base.Dispose()
        }
    }
    catch {
        return $null
    }
}


function Get-WinForgeProgramFilesFolders {
    <#
    As pastas Arquivos de Programas do Windows: Native ("C:\Program Files") e X86 ("C:\Program Files (x86)"; "" num
    Windows de 32 bits). Vêm de onde o próprio Windows as anota (ProgramFilesDir e "ProgramFilesDir (x86)", em
    HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion), e não das variáveis ProgramFiles e ProgramFiles(x86): como as outras
    variáveis de pastas do Windows (Get-WinForgeWindowsFolder), elas podem vir do perfil da conta, também no WinForge
    elevado, e levariam o atualizador que ele roda como Administrador para uma pasta que qualquer programa da conta
    controla. Um valor que não é um caminho completo numa unidade, ou cuja pasta não existe (o Join-Path de quem usa
    falharia numa unidade que sumiu), é ignorado; sem ele, a pasta de sempre na unidade do Windows (Get-WinForgeSystemDrive).
    #>
    $drive = Get-WinForgeSystemDrive
    $is64 = [Environment]::Is64BitOperatingSystem
    $folders = [ordered]@{ Native = "$drive\Program Files"; X86 = $(if ($is64) { "$drive\Program Files (x86)" } else { "" }) }
    $names = [ordered]@{ Native = "ProgramFilesDir"; X86 = "ProgramFilesDir (x86)" }

    foreach ($which in @($names.Keys)) {
        if ($which -eq "X86" -and -not $is64) { continue }

        $value = [string](Read-WinForgeMachineValue -Path "SOFTWARE\Microsoft\Windows\CurrentVersion" -Name $names[$which])
        $value = ($value -replace '(?i)%SystemDrive%', $drive).Trim().TrimEnd("\")

        if ($value -notmatch '^[A-Za-z]:\\[^%"<>|*?]+$' -or $value -match '(^|\\)\.\.(\\|$)') { continue }
        if (Test-Path -LiteralPath $value -PathType Container) { $folders[$which] = $value }
    }

    return [PSCustomObject]$folders
}


function Get-WinForgeRedirectedFolderVariables {
    <#
    As variáveis de pastas do Windows (SystemRoot, windir, SystemDrive, ProgramData, ProgramFiles, ProgramW6432 e
    ProgramFiles(x86)) que, neste processo, apontam para outro lugar que não a pasta que o próprio
    Windows informa (Get-WinForgeWindowsFolder, Get-WinForgeSystemDrive, Get-WinForgeProgramDataFolder,
    Get-WinForgeProgramFilesFolders). Um programa da conta troca essas variáveis no perfil (HKCU\Environment), também no
    WinForge elevado, e um caminho escrito com %SystemRoot% ou %ProgramFiles% (no registro, num atalho) passa a levar a
    outra pasta: o que funciona pareceria quebrado. Devolve os nomes, na ordem acima; uma variável que não existe não
    conta. Fora do Windows (sem a System32 que ele informa), nenhuma.
    #>
    if ([string]::IsNullOrWhiteSpace([string](Get-WinForgeSystemDirectory))) { return @() }

    $windows = Get-WinForgeWindowsFolder
    $programFiles = Get-WinForgeProgramFilesFolders
    $native = [string]$programFiles.Native
    $x86 = [string]$programFiles.X86
    $drive = Get-WinForgeSystemDrive

    # A ProgramData mudada de lugar pelo Administrador (ProfileList, em HKLM, que a conta não grava) leva a variável junto:
    # não é desvio. A Microsoft não dá suporte a essa mudança, mas ela existe, e a procura não para por causa dela.
    $programData = @(Get-WinForgeProgramDataFolder)
    $listed = ([string](Read-WinForgeMachineValue -Path "SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList" -Name "ProgramData") -replace '(?i)%SystemDrive%', $drive).Trim()
    if ($listed -match '^[A-Za-z]:\\[^%]+$') { $programData += $listed }

    # Cada variável e as pastas que ela pode ser. ProgramFiles é a de 32 bits num PowerShell de 32 bits (o Windows a
    # traduz). As CommonProgram* ficam de fora: o Windows as anota à parte (CommonFilesDir), e uma pasta Common Files
    # fora do lugar de sempre não é um problema que justifique parar a procura.
    $expected = [ordered]@{
        "SystemRoot"        = @($windows)
        "windir"            = @($windows)
        "SystemDrive"       = @($drive)
        "ProgramData"       = $programData
        "ProgramFiles"      = @($native, $x86)
        "ProgramW6432"      = @($native)
        "ProgramFiles(x86)" = @($x86)
    }

    return @(
        foreach ($name in @($expected.Keys)) {
            $value = ([string][Environment]::GetEnvironmentVariable($name)).Trim().TrimEnd("\")
            if ([string]::IsNullOrEmpty($value)) { continue }

            $known = @($expected[$name] | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).TrimEnd("\") })
            if (@($known | Where-Object { [string]::Equals($_, $value, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) { $name }
        }
    )
}


function Assert-WinForgeFolderVariablesTrusted {
    <#
    Para antes de uma procura que confere se arquivos existem por caminhos escritos com as variáveis de pastas do Windows
    (as referências quebradas do registro, os atalhos quebrados): com uma delas levada para outro lugar
    (Get-WinForgeRedirectedFolderVariables), o que funciona pareceria quebrado, e sairia. Lança erro com o motivo, como o
    PowerShell de 32 bits (Get-WinForgeRegistryViewMismatchText); quem chama mostra.
    #>
    $redirected = @(Get-WinForgeRedirectedFolderVariables)

    if ($redirected.Count -gt 0) {
        throw (Get-WinForgeText 'as variáveis de ambiente desta conta levam pastas do Windows para outro lugar ({0}), e a procura veria como quebrado o que funciona; confira as variáveis de usuário em Propriedades do Sistema > Variáveis de Ambiente' "$(Join-WinForgeList -Items $redirected)")
    }
}


function Get-WinForgeDataPath {
    # Local persistente para logs, backups de ajustes e relatórios (por usuário elevado).
    $root = Join-Path (Get-WinForgeLocalAppDataPath) "WinForge"

    if (-not (Test-Path -LiteralPath $root)) {
        [void](New-Item -Path $root -ItemType Directory -Force)
    }

    return $root
}


# ---------------------------------------------------------------------------
# Arquivos de estado (JSON na pasta de dados)
# ---------------------------------------------------------------------------
# A janela, a ação em andamento (outro runspace do mesmo processo), o monitor na bandeja e a tarefa agendada leem e
# gravam os mesmos arquivos. Três regras evitam perder dados:
#   - gravar é atômico: um arquivo temporário com nome único e a troca pelo Windows (File.Replace), que guarda a versão
#     anterior em ".bak"; nunca há um instante em que o arquivo não existe;
#   - ler distingue "não existe" de "não deu para ler": um arquivo estragado volta do ".bak" (e a cópia estragada fica
#     guardada ao lado); um arquivo preso por outro processo faz a gravação desistir, em vez de gravar quase nada por cima;
#   - quem lê, altera e grava faz isso dentro da trava (Invoke-WinForgeStateLock).

function Open-WinForgeNamedMutex {
    <#
    Um mutex com nome que a janela elevada e a não elevada do mesmo usuário (e o monitor, nunca elevado) compartilham.
    Quem cria dá acesso total ao usuário (a conta elevada e a comum têm o mesmo SID). Quem chega depois num processo de
    nível de integridade menor (o monitor, quando foi a janela elevada que criou o mutex) não pode pedir acesso total:
    o Windows recusa "escrever para cima". Esse abre só com Synchronize e Modify, o que basta para esperar e soltar.
    $null quando nada deu certo.
    #>
    param ([Parameter(Mandatory)][string]$Name)

    try {
        $security = New-Object System.Security.AccessControl.MutexSecurity
        $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
        $security.AddAccessRule((New-Object System.Security.AccessControl.MutexAccessRule($user, [System.Security.AccessControl.MutexRights]::FullControl, [System.Security.AccessControl.AccessControlType]::Allow)))
        $createdNew = $false
        return (New-Object System.Threading.Mutex($false, $Name, [ref]$createdNew, $security))
    }
    catch {
        # Existe e foi criado por um processo elevado (acesso total recusado), ou o sistema não tem essas permissões.
    }

    try {
        return [System.Threading.Mutex]::OpenExisting($Name, [System.Security.AccessControl.MutexRights]"Synchronize, Modify")
    }
    catch {
        # Não existe, ou a versão do .NET não tem esta forma de abrir.
    }

    try {
        return (New-Object System.Threading.Mutex($false, $Name))
    }
    catch {
        return $null
    }
}


function Invoke-WinForgeStateLock {
    # Roda o bloco com a trava dos arquivos de estado: um mutex com nome, da sessão do Windows, que a conta elevada e a
    # não elevada do mesmo usuário conseguem abrir. A trava é reentrante (uma função que já a tem pode chamar outra que
    # também a pede). Sem conseguir a trava em 5 segundos, segue sem ela: atrasar é aceitável, travar o WinForge não.
    # As variáveis daqui têm nomes próprios: o bloco enxerga as da função que o chamou e não deve confundi-las com estas.
    param (
        [Parameter(Mandatory)][scriptblock]$ScriptBlock
    )

    $stateLockMutex = $null
    $stateLockOwned = $false

    try {
        $stateLockMutex = Open-WinForgeNamedMutex -Name $script:WinForgeStateLockName

        if ($null -ne $stateLockMutex) {
            try { $stateLockOwned = $stateLockMutex.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $stateLockOwned = $true }
        }

        return (& $ScriptBlock)
    }
    finally {
        if ($stateLockOwned) { $stateLockMutex.ReleaseMutex() }
        if ($null -ne $stateLockMutex) { $stateLockMutex.Dispose() }
    }
}


function Read-WinForgeStateFile {
    <#
    Lê um arquivo de estado JSON. Devolve Status e Document:
      Missing    - não existe: comece do zero (a gravação atômica nunca deixa o arquivo sumir; se ele não está lá, nunca
                   foi gravado ou alguém o apagou de propósito, e a cópia anterior não volta);
      Ok         - lido;
      Recovered  - o arquivo estava estragado e a cópia anterior (.bak) foi lida; o estragado fica guardado como
                   ".corrompido-<data>";
      Unreadable - existe, mas não deu para ler (preso por outro programa, sem permissão): quem grava deve desistir.
    Um arquivo estragado sem cópia anterior também é guardado ao lado e conta como Missing.
    -Shape Object: o arquivo precisa ser um objeto JSON (como as preferências); um JSON válido de outro tipo (uma lista, um
    texto, um número) conta como estragado, e a cópia anterior também é conferida.
    #>
    param (
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet("Any", "Object")][string]$Shape = "Any"
    )

    $backup = "$Path.bak"

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [PSCustomObject]@{ Status = "Missing"; Document = $null }
    }

    $text = $null

    # Outro processo pode estar no meio da troca do arquivo: tenta de novo algumas vezes antes de desistir.
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        try {
            $text = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
            break
        }
        catch [System.IO.FileNotFoundException] {
            return (Read-WinForgeStateFile -Path $Path)
        }
        catch {
            if ($attempt -eq 4) { return [PSCustomObject]@{ Status = "Unreadable"; Document = $null } }
            Start-Sleep -Milliseconds (40 * $attempt)
        }
    }

    $document = ConvertFrom-WinForgeStateText -Text $text

    if ($null -ne $document -and (Test-WinForgeStateShape -Document $document -Shape $Shape)) { return [PSCustomObject]@{ Status = "Ok"; Document = $document } }

    # Estragado (truncado, vazio, outro formato): guarda a cópia para quem quiser recuperar à mão e tenta a anterior.
    try {
        $stamp = (Get-Date).ToString("yyyyMMddHHmmss", [System.Globalization.CultureInfo]::InvariantCulture)
        Move-Item -LiteralPath $Path -Destination "$Path.corrompido-$stamp" -Force -ErrorAction Stop
    }
    catch {
        return [PSCustomObject]@{ Status = "Unreadable"; Document = $null }
    }

    Remove-WinForgeOldCorruptCopies -Path $Path

    $fromBackup = ConvertFrom-WinForgeStateText -Path $backup

    if ($null -ne $fromBackup -and (Test-WinForgeStateShape -Document $fromBackup -Shape $Shape)) {
        # A cópia anterior volta para o lugar do arquivo: quem lê primeiro quase nunca é quem grava (a janela, o Início, a
        # página), e sem isso a leitura seguinte veria o arquivo como inexistente, e a gravação seguinte trocaria a cópia
        # boa por uma quase vazia (o histórico de mudanças perderia o desfazer de vez).
        try {
            [System.IO.File]::Copy($backup, $Path, $false)
        }
        catch {
            Write-Verbose "Não foi possível repor a cópia de $($Path): $($_.Exception.Message)"
        }

        return [PSCustomObject]@{ Status = "Recovered"; Document = $fromBackup }
    }

    return [PSCustomObject]@{ Status = "Missing"; Document = $null }
}


function Remove-WinForgeOldCorruptCopies {
    # Guarda só as três cópias estragadas mais recentes de um arquivo de estado (".corrompido-<data>"): elas existem para
    # quem quiser recuperar algo à mão, e um arquivo que estraga sempre não pode encher a pasta.
    param ([Parameter(Mandatory)][string]$Path)

    try {
        $folder = Split-Path -Path $Path -Parent
        $name = Split-Path -Path $Path -Leaf
        $copies = @(Get-ChildItem -LiteralPath $folder -Filter "$name.corrompido-*" -File -ErrorAction Stop | Sort-Object -Property Name -Descending)

        foreach ($old in @($copies | Select-Object -Skip 3)) {
            Remove-Item -LiteralPath $old.FullName -Force -ErrorAction SilentlyContinue
        }
    }
    catch {
        Write-Verbose "Cópias estragadas de $($Path): $($_.Exception.Message)"
    }
}


function Test-WinForgeStateShape {
    # Se o documento lido de um arquivo de estado tem a forma que o arquivo deve ter: Any (qualquer JSON com conteúdo) ou
    # Object (um objeto JSON). O ConvertFrom-Json devolve um PSCustomObject só para um objeto; uma lista, um texto e um
    # número vêm como Object[], String e os tipos de número.
    param (
        [AllowNull()]$Document,
        [ValidateSet("Any", "Object")][string]$Shape = "Any"
    )

    if ($Shape -eq "Object") { return ($null -ne $Document -and $Document.GetType().FullName -eq "System.Management.Automation.PSCustomObject") }

    return $true
}


function ConvertFrom-WinForgeStateText {
    # O JSON de um texto (ou de um arquivo, com -Path), ou $null se não for um JSON com conteúdo.
    param (
        [AllowNull()][string]$Text = $null,
        [string]$Path = ""
    )

    try {
        if ($Path) {
            if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
            $Text = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
        }

        if ([string]::IsNullOrWhiteSpace($Text)) { return $null }

        $document = $Text | ConvertFrom-Json -ErrorAction Stop

        # Uma lista JSON vazia é um conteúdo válido; $null não.
        if ($null -eq $document -and $Text.Trim() -ne "[]") { return $null }
        if ($Text.Trim() -eq "[]") { return , @() }

        return $document
    }
    catch {
        return $null
    }
}


function Write-WinForgeStateFile {
    # Grava o texto (UTF-8 com BOM, como o Set-Content do Windows PowerShell) de forma atômica: escreve um temporário com
    # nome único na mesma pasta e troca pelo arquivo, guardando o anterior em ".bak". Lança erro se não conseguir.
    param (
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text
    )

    $temporary = "$Path.$PID-$([guid]::NewGuid().ToString('N').Substring(0, 8)).tmp"

    try {
        [System.IO.File]::WriteAllText($temporary, $Text, (New-Object System.Text.UTF8Encoding($true)))

        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            [System.IO.File]::Replace($temporary, $Path, "$Path.bak", $true)
        }
        else {
            [System.IO.File]::Move($temporary, $Path)
        }
    }
    finally {
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
}


function Write-WinForgeStateJson {
    # Write-WinForgeStateFile de um objeto. Uma lista continua lista no JSON mesmo com um item só (-AsList).
    param (
        [Parameter(Mandatory)][string]$Path,
        [AllowNull()]$InputObject,
        [int]$Depth = 6,
        [switch]$AsList
    )

    $json = $(if ($AsList) { ConvertTo-Json -InputObject @($InputObject) -Depth $Depth } else { ConvertTo-Json -InputObject $InputObject -Depth $Depth })

    # Uma lista vazia vira "" no ConvertTo-Json do Windows PowerShell.
    if ($AsList -and [string]::IsNullOrWhiteSpace($json)) { $json = "[]" }

    Write-WinForgeStateFile -Path $Path -Text $json
}


# ---------------------------------------------------------------------------
# Preferências do WinForge (settings.json)
# ---------------------------------------------------------------------------

function Get-WinForgeSettingsPath {
    return (Join-Path (Get-WinForgeDataPath) "settings.json")
}


function Get-WinForgeSettings {
    # Todas as preferências como hashtable. Arquivo ausente ou ilegível = nenhuma preferência (um arquivo estragado volta
    # da cópia anterior, ver Read-WinForgeStateFile). Um JSON que não é um objeto (uma lista, um texto) também conta como
    # estragado: as propriedades da lista não viram preferências. -Status devolve também o estado da leitura, para quem
    # vai gravar.
    param ([switch]$Status)

    $settings = @{}
    $read = [PSCustomObject]@{ Status = "Unreadable"; Document = $null }

    try {
        $read = Read-WinForgeStateFile -Path (Get-WinForgeSettingsPath) -Shape Object

        if ($null -ne $read.Document) {
            foreach ($property in $read.Document.PSObject.Properties) {
                $settings[[string]$property.Name] = $property.Value
            }
        }
    }
    catch {
        $settings = @{}
    }

    if ($Status) { return [PSCustomObject]@{ Status = $read.Status; Settings = $settings } }

    return $settings
}


function Get-WinForgeSetting {
    param (
        [Parameter(Mandatory)][string]$Name,
        $Default = $null
    )

    $settings = Get-WinForgeSettings

    if ($settings.ContainsKey($Name) -and $null -ne $settings[$Name]) {
        return $settings[$Name]
    }

    return $Default
}


function Get-WinForgeLastCheckup {
    # Quando o Verificar o PC rodou pela última vez (a preferência LastCheckup, gravada no fim dele), ou $null. O Início e
    # o monitor contam essa data como um cuidado com o PC, assim como a última manutenção. -Strict: preferências que
    # existem, mas não puderam ser lidas, são um erro, e não "nunca verificou".
    param ([switch]$Strict)

    $read = Get-WinForgeSettings -Status

    if ($Strict -and [string]$read.Status -eq "Unreadable") { throw (Get-WinForgeText 'As preferências do WinForge existem, mas não puderam ser lidas.') }

    $value = $(if ($read.Settings.ContainsKey("LastCheckup") -and $null -ne $read.Settings["LastCheckup"]) { $read.Settings["LastCheckup"] } else { "" })

    if ($value -is [datetime]) { return $value }

    $when = [datetime]::MinValue

    if ([string]$value -and [datetime]::TryParse([string]$value, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$when)) {
        return $when
    }

    return $null
}


function Set-WinForgeSetting {
    # Grava uma preferência (valor simples, hashtable ou lista) sem perder as outras. Falha em silêncio: uma
    # preferência que não pôde ser salva nunca deve interromper uma ação.
    param (
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()]$Value
    )

    try {
        return [bool](Invoke-WinForgeStateLock -ScriptBlock {
                $current = Get-WinForgeSettings -Status

                # Sem conseguir ler o que já está gravado, gravar agora apagaria as outras preferências.
                if ($current.Status -eq "Unreadable") { return $false }

                $settings = $current.Settings
                $settings[$Name] = $Value

                $ordered = [ordered]@{}
                foreach ($key in ($settings.Keys | Sort-Object)) { $ordered[$key] = $settings[$key] }

                Write-WinForgeStateJson -Path (Get-WinForgeSettingsPath) -InputObject $ordered -Depth 5
                return $true
            })
    }
    catch {
        return $false
    }
}


# ---------------------------------------------------------------------------
# Idioma da interface: português, inglês ou espanhol
# ---------------------------------------------------------------------------

# Os idiomas da interface. O português é o do código: como no gettext, o texto em português é a chave das traduções,
# que ficam em lang\en.po e lang\es.po. Em português, nada é lido.
$script:WinForgeLanguages = @("pt", "en", "es")
$script:WinForgeLanguage = $null
$script:WinForgeLanguageResolving = $false
$script:WinForgeTextTable = $null
$script:WinForgeTextLoading = $false
# Uma entrada simples de um .po (Read-WinForgeTextCatalog): entre linhas vazias, os comentários (menos os "#,", em que vem o
# "fuzzy"), uma linha de msgid e uma de msgstr, sem barra invertida.
$script:WinForgePoSimpleEntry = [regex]'\n\r?\n(?:#(?!,)[^\n]*\n)*msgid "([^"\\\n]+)"\r?\nmsgstr "([^"\\\n]+)"(?=\r?\n\r?\n|\r?\n?\z)'


function Get-WinForgeSystemLanguage {
    # O idioma da interface pelo idioma de exibição do Windows: português, inglês ou espanhol; qualquer outro, inglês.
    $code = ""

    try { $code = [string][System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName } catch { $code = "" }

    if ($code -in $script:WinForgeLanguages) { return $code }

    return "en"
}


function Get-WinForgeLanguagePreference {
    # A escolha em Sobre o WinForge > Idioma: "Auto" (o do Windows), "pt", "en" ou "es".
    $value = ""

    try { $value = [string](Get-WinForgeSetting -Name "Language" -Default "Auto") } catch { $value = "" }

    if ($value -in $script:WinForgeLanguages) { return $value }

    return "Auto"
}


function Set-WinForgeLanguagePreference {
    # Grava a escolha do idioma. Vale na próxima vez que o WinForge abrir: as telas já montadas ficam como estão.
    param (
        [Parameter(Mandatory)][ValidateSet("Auto", "pt", "en", "es")][string]$Language
    )

    return (Set-WinForgeSetting -Name "Language" -Value $Language)
}


function Get-WinForgeLanguageFor {
    # O idioma que uma escolha do cartão Idioma dá: o próprio, ou o do Windows com "Auto".
    param ([AllowEmptyString()][string]$Preference = "Auto")

    if ($Preference -in $script:WinForgeLanguages) { return $Preference }

    return (Get-WinForgeSystemLanguage)
}


function Resolve-WinForgeLanguage {
    # Nesta ordem: WINFORGE_LANG (o -Language do menu de texto), a escolha em Sobre o WinForge e o idioma do Windows.
    $override = ([string]$env:WINFORGE_LANG).Trim().ToLowerInvariant()

    if ($override.Length -gt 2) { $override = $override.Substring(0, 2) }
    if ($override -in $script:WinForgeLanguages) { return $override }

    return (Get-WinForgeLanguageFor -Preference (Get-WinForgeLanguagePreference))
}


function Get-WinForgeLanguage {
    # O idioma em uso ("pt", "en" ou "es"). É resolvido uma vez por processo: a janela, as leituras do Início e as ações
    # rodam em runspaces diferentes do mesmo processo e precisam falar a mesma língua, mesmo que a escolha mude no meio.
    if ($null -ne $script:WinForgeLanguage) { return $script:WinForgeLanguage }

    $shared = [string][AppDomain]::CurrentDomain.GetData("WinForge.Language")

    if ($shared -in $script:WinForgeLanguages) {
        $script:WinForgeLanguage = $shared
        return $shared
    }

    # Ler as preferências pode escrever uma mensagem (e pedir o idioma de novo): enquanto isso, vale o do Windows.
    if ($script:WinForgeLanguageResolving) { return (Get-WinForgeSystemLanguage) }

    $script:WinForgeLanguageResolving = $true

    try {
        $language = Resolve-WinForgeLanguage
    }
    finally {
        $script:WinForgeLanguageResolving = $false
    }

    $script:WinForgeLanguage = $language
    [AppDomain]::CurrentDomain.SetData("WinForge.Language", $language)

    return $language
}


function Get-WinForgeLanguageFolder {
    # A pasta lang, ao lado de modules.
    return (Join-Path (Split-Path -Parent $PSScriptRoot) "lang")
}


function ConvertFrom-WinForgePoString {
    # O texto de uma linha de .po, sem as aspas e com \n, \t, \r, \" e \\ decodificados.
    param ([string]$Line)

    $first = $Line.IndexOf([char]'"')
    $last = $Line.LastIndexOf([char]'"')

    if ($first -lt 0 -or $last -le $first) { return "" }

    $text = $Line.Substring($first + 1, $last - $first - 1)

    if ($text.IndexOf([char]'\') -lt 0) { return $text }

    $builder = New-Object System.Text.StringBuilder
    $i = 0

    while ($i -lt $text.Length) {
        $ch = $text[$i]

        if ($ch -eq '\' -and ($i + 1) -lt $text.Length) {
            $next = $text[$i + 1]

            if ($next -ceq 'n') { [void]$builder.Append([char]10) }
            elseif ($next -ceq 't') { [void]$builder.Append([char]9) }
            elseif ($next -ceq 'r') { [void]$builder.Append([char]13) }
            else { [void]$builder.Append($next) }

            $i += 2
            continue
        }

        [void]$builder.Append($ch)
        $i++
    }

    return $builder.ToString()
}


function Read-WinForgeTextCatalog {
    <#
    Lê um arquivo .po (gettext) como um dicionário: o texto em português (msgid) e a tradução (msgstr). Ficam de fora o
    cabeçalho (msgid vazio), as traduções vazias e as marcadas como "fuzzy" (a conferir): nesses casos vale o português.
    Um texto com contexto (msgctxt) entra como contexto + caractere 4 + texto, a chave que Get-WinForgeContextText procura.
    O arquivo tem 25 mil linhas e é lido antes de a janela aparecer. Quase toda entrada tem a mesma forma, uma linha de msgid
    e uma de msgstr ($script:WinForgePoSimpleEntry): essas saem de uma expressão, no .NET, e só o resto é lido linha a linha.
    #>
    param ([Parameter(Mandatory)][string]$Path)

    $table = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::Ordinal)
    $content = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    $rest = New-Object System.Text.StringBuilder
    $from = 0

    foreach ($match in $script:WinForgePoSimpleEntry.Matches($content)) {
        # Entre duas entradas simples sobra só o fim da linha (1 caractere): não é preciso guardá-lo.
        if (($match.Index - $from) -gt 1) { [void]$rest.Append($content.Substring($from, $match.Index - $from)) }

        $table[$match.Groups[1].Value] = $match.Groups[2].Value
        $from = $match.Index + $match.Length
    }

    [void]$rest.Append($content.Substring($from))

    $lines = $rest.ToString().Split([char]10)
    $count = $lines.Length
    $context = $null
    $id = $null
    $text = $null
    $field = ""
    $fuzzy = $false

    # Uma linha vazia a mais, depois da última, fecha a última entrada.
    for ($n = 0; $n -le $count; $n++) {
        if ($n -lt $count) { $line = $lines[$n].Trim() } else { $line = "" }

        if ($line.Length -eq 0 -or ($field -eq "str" -and ($line.StartsWith("#", [StringComparison]::Ordinal) -or $line.StartsWith("msgctxt ", [StringComparison]::Ordinal) -or $line.StartsWith("msgid ", [StringComparison]::Ordinal)))) {
            if ($null -ne $id -and $null -ne $text -and $id.Length -gt 0 -and $text.Length -gt 0 -and -not $fuzzy) {
                if ($null -ne $context) { $id = $context + [char]4 + $id }

                $table[$id] = $text
            }

            $context = $null
            $id = $null
            $text = $null
            $field = ""
            $fuzzy = $false
        }

        if ($line.Length -eq 0) { continue }

        if ($line.StartsWith("#", [StringComparison]::Ordinal)) {
            if ($line.StartsWith("#,", [StringComparison]::Ordinal) -and $line.Contains("fuzzy")) { $fuzzy = $true }
            continue
        }

        # O mesmo que ConvertFrom-WinForgePoString devolve: o que está entre a primeira e a última aspa, decodificado.
        $first = $line.IndexOf([char]'"')
        $last = $line.LastIndexOf([char]'"')
        $value = ""
        if ($first -ge 0 -and $last -gt $first) { $value = $line.Substring($first + 1, $last - $first - 1) }
        if ($value.IndexOf([char]'\') -ge 0) { $value = ConvertFrom-WinForgePoString -Line $line }

        if ($line.StartsWith("msgctxt ", [StringComparison]::Ordinal)) { $context = $value; $field = "ctxt"; continue }
        if ($line.StartsWith("msgid ", [StringComparison]::Ordinal)) { $id = $value; $field = "id"; continue }
        if ($line.StartsWith("msgstr ", [StringComparison]::Ordinal)) { $text = $value; $field = "str"; continue }

        if ($first -eq 0) {
            if ($field -eq "ctxt") { $context += $value }
            elseif ($field -eq "id") { $id += $value }
            elseif ($field -eq "str") { $text += $value }
        }
    }

    return $table
}


function Get-WinForgeTextTable {
    # As traduções do idioma em uso: lidas uma vez por processo e divididas entre os runspaces. Em português, vazia.
    # $null enquanto a própria carga roda (uma mensagem escrita no meio dela sai em português).
    if ($null -ne $script:WinForgeTextTable) { return $script:WinForgeTextTable }
    if ($script:WinForgeTextLoading) { return $null }

    $script:WinForgeTextLoading = $true

    try {
        $language = Get-WinForgeLanguage
        $key = "WinForge.Text.$language"
        $table = [AppDomain]::CurrentDomain.GetData($key)

        if ($null -eq $table) {
            $table = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::Ordinal)

            if ($language -ne "pt") {
                $path = Join-Path (Get-WinForgeLanguageFolder) "$language.po"

                try {
                    $table = Read-WinForgeTextCatalog -Path $path
                }
                catch {
                    Write-Verbose "Tradução não lida ($path): $($_.Exception.Message)"
                }
            }

            [AppDomain]::CurrentDomain.SetData($key, $table)
        }

        $script:WinForgeTextTable = $table
        return $table
    }
    finally {
        $script:WinForgeTextLoading = $false
    }
}


function Get-WinForgeText {
    <#
    O texto da interface no idioma do WinForge. Como no gettext, o texto em português é a chave: em português ele volta
    como está; em inglês e espanhol, a tradução (sem tradução, o próprio português). Os argumentos preenchem {0}, {1}...
    e já chegam como texto ("$x", a mesma expansão que a string tinha antes). Uma tradução com marcadores errados não
    derruba a ação: vale o modelo em português.
    #>
    param ([AllowEmptyString()][AllowNull()][string]$Text)

    $value = $Text

    if ($Text.Length -gt 0) {
        $table = $script:WinForgeTextTable

        if ($null -eq $table) { $table = Get-WinForgeTextTable }

        if ($null -ne $table -and $table.Count -gt 0) {
            $translated = $null

            if ($table.TryGetValue($Text, [ref]$translated)) { $value = $translated }
        }
    }

    if ($args.Count -eq 0) { return $value }

    try {
        return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $value, [object[]]$args)
    }
    catch [System.FormatException] {
        return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $Text, [object[]]$args)
    }
}


function Get-WinForgeContextText {
    <#
    Como Get-WinForgeText, para o texto em português que muda conforme o uso em outro idioma (o "até" de uma data e o de
    um tamanho, por exemplo): o contexto separa as traduções, como o msgctxt do gettext. Sem tradução, o português.
    #>
    param (
        [string]$Context,
        [AllowEmptyString()][AllowNull()][string]$Text
    )

    $value = $Text

    if ($Text.Length -gt 0) {
        $table = $script:WinForgeTextTable

        if ($null -eq $table) { $table = Get-WinForgeTextTable }

        if ($null -ne $table -and $table.Count -gt 0) {
            $translated = $null

            if ($table.TryGetValue($Context + [char]4 + $Text, [ref]$translated)) { $value = $translated }
        }
    }

    if ($args.Count -eq 0) { return $value }

    try {
        return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $value, [object[]]$args)
    }
    catch [System.FormatException] {
        return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, $Text, [object[]]$args)
    }
}


function Test-WinForgeCanceledText {
    # Se o detalhe de um resultado diz que a pessoa cancelou ("cancelado pelo usuário", "operação cancelada"), em
    # qualquer um dos três idiomas: "cancelad" em português e espanhol, "canceled" em inglês.
    param ([AllowEmptyString()][AllowNull()][string]$Text)

    return ([string]$Text -match '(?i)cancelad|cancell?ed')
}


function Test-WinForgeRestartingText {
    # Se o detalhe de um resultado diz que o PC está reiniciando (o Otimizar com um reinício pendente), em qualquer um
    # dos três idiomas.
    param ([AllowEmptyString()][AllowNull()][string]$Text)

    return ([string]$Text -match '(?i)reiniciando|restarting')
}


function Get-WinForgeLanguageChoices {
    # As opções do cartão Idioma, cada idioma escrito nele mesmo (quem não lê o atual acha o seu).
    return @(
        [PSCustomObject]@{ Id = "Auto"; Label = (Get-WinForgeText 'Automático') }
        [PSCustomObject]@{ Id = "pt"; Label = "Português" }
        [PSCustomObject]@{ Id = "en"; Label = "English" }
        [PSCustomObject]@{ Id = "es"; Label = "Español" }
    )
}


function Convert-WinForgeXamlText {
    <#
    Traduz os textos fixos de um XAML (Text, Content, ToolTip, Header, Title e AutomationProperties.Name) antes de a
    janela ser montada. Os valores estão escapados para XML: são lidos sem o escape e voltam escapados.
    #>
    param ([Parameter(Mandatory)][string]$Xaml)

    if ((Get-WinForgeLanguage) -eq "pt") { return $Xaml }

    return [regex]::Replace($Xaml, '(?<attr>\b(?:Text|Content|ToolTip|Header|Title|AutomationProperties\.Name))="(?<value>[^"]*)"', {
            param ($match)

            $value = [System.Net.WebUtility]::HtmlDecode($match.Groups["value"].Value)

            if ($value.Length -eq 0 -or $value.StartsWith("{", [StringComparison]::Ordinal)) { return $match.Value }

            $translated = Get-WinForgeText $value
            $escaped = [System.Security.SecurityElement]::Escape($translated)

            return "$($match.Groups['attr'].Value)=`"$escaped`""
        })
}


# ---------------------------------------------------------------------------
# Privilégios e sessão
# ---------------------------------------------------------------------------

function Test-WinForgeAdministrator {
    # Se não for possível verificar (sistema que não é Windows, identidade indisponível), vale "não é administrador":
    # é o lado seguro, e as ações que exigem elevação recusam em vez de falhar no meio.
    try {
        $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)

        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}


function Get-WinForgeCurrentUserSid {
    # O SID da conta deste processo (S-1-5-21-...), ou "" quando não foi possível ler.
    $identity = $null

    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        return [string]$identity.User.Value
    }
    catch {
        return ""
    }
    finally {
        if ($null -ne $identity) { $identity.Dispose() }
    }
}


function Get-WinForgeTokenElevationType {
    <#
    O tipo de elevação deste processo (TokenElevationType, do GetTokenInformation): "Full" quando ele está elevado e a
    conta tem também uma versão sem Administrador (o UAC ligado, com uma conta de Administrador comum); "Limited" quando
    é essa versão sem Administrador; "Default" quando não há as duas (o UAC desligado, o Administrador embutido do
    Windows, ou uma conta sem Administrador). "" quando não foi possível ler.
    #>
    $identity = $null

    try {
        if (-not ("WinForge.TokenNative" -as [type])) {
            Add-Type -Namespace WinForge -Name TokenNative -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("advapi32.dll", SetLastError = true)]
public static extern bool GetTokenInformation(System.IntPtr token, int informationClass, out int information, int length, out int returnLength);
'@ -ErrorAction Stop
        }

        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $type = 0
        $length = 0

        # 18 = TokenElevationType; a resposta é um TOKEN_ELEVATION_TYPE (1, 2 ou 3), de 4 bytes.
        if (-not [WinForge.TokenNative]::GetTokenInformation($identity.Token, 18, [ref]$type, 4, [ref]$length)) { return "" }

        switch ($type) {
            1 { return "Default" }
            2 { return "Full" }
            3 { return "Limited" }
        }

        return ""
    }
    catch {
        return ""
    }
    finally {
        if ($null -ne $identity) { $identity.Dispose() }
    }
}


function Test-WinForgeModernStandby {
    <#
    Se o PC usa o Modern Standby (o modelo de espera "S0 low power idle", da maioria dos notebooks recentes): o campo AoAc
    de SYSTEM_POWER_CAPABILITIES, do GetPwrCapabilities. Nesses PCs, a Microsoft só permite o plano Equilibrado (ou os
    derivados dele). A leitura é guardada para a sessão; sem conseguir ler (outro sistema, a chamada falhou), $false: nada
    fica escondido por causa de uma leitura que não aconteceu.
    #>
    if ($null -ne $script:WinForgeModernStandby) { return [bool]$script:WinForgeModernStandby }

    $result = $false

    try {
        if (-not ("WinForge.PowerCapabilitiesNative" -as [type])) {
            Add-Type -Namespace WinForge -Name PowerCapabilitiesNative -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("powrprof.dll", SetLastError = true)]
[return: System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.U1)]
public static extern bool GetPwrCapabilities([System.Runtime.InteropServices.Out] byte[] capabilities);
'@ -ErrorAction Stop
        }

        # A estrutura tem 76 bytes; o buffer sobra. Os 20 campos antes do AoAc têm um byte cada (BOOLEAN e BYTE), então ele é
        # o byte 20.
        $buffer = New-Object byte[] 128

        if ([WinForge.PowerCapabilitiesNative]::GetPwrCapabilities($buffer)) { $result = ($buffer[20] -ne 0) }
    }
    catch {
        Write-Verbose "Modern Standby: $($_.Exception.Message)"
    }

    $script:WinForgeModernStandby = $result
    return $result
}


function ConvertTo-WinForgeCommandLineArgument {
    # Protege um valor para a linha de comando do Windows (regras do CommandLineToArgvW). Sem isso, um caminho que
    # termina em barra invertida ("C:\Relatorios\") faz a barra escapar a aspa final e engole os argumentos seguintes.
    param (
        [AllowEmptyString()]
        [string]$Value
    )

    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') {
        return $Value
    }

    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')

    return '"' + $escaped + '"'
}


function Test-WinForgeTypedPath {
    # Se existe um caminho que a pessoa digitou. Com uma letra que o Windows não aceita (", <, > ou |), ele não existe: o
    # Test-Path do Windows PowerShell 5.1 diria isso com um erro cru, em inglês, ao lado da mensagem da tela.
    param (
        [AllowEmptyString()][string]$Path,
        [ValidateSet("Any", "Container", "Leaf")][string]$PathType = "Any"
    )

    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -match '["<>|\x00-\x1F]') { return $false }

    return (Test-Path -LiteralPath $Path -PathType $PathType)
}


function Test-WinForgeFullPath {
    # Se um texto que veio do registro é um caminho completo ("C:\pasta" ou "\\servidor\pasta"). Um nome solto ("abc"),
    # "C:pasta", "\pasta", uma variável que não existe ou uma letra que o Windows não aceita não são: a pasta seria
    # procurada, ou criada, dentro da pasta atual.
    param ([AllowEmptyString()][string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -match '["<>|\x00-\x1F]' -or $Path -match '^(?:[A-Za-z]:(?![\\/])|\\(?!\\))') { return $false }

    return [System.IO.Path]::IsPathRooted($Path)
}


function ConvertTo-WinForgeUncPath {
    <#
    Um caminho numa unidade de rede mapeada (Z:\pasta) como \\servidor\pasta: a unidade mapeada só existe na sessão sem
    elevação, e a execução aberta como Administrador (o aviso do Windows) não a enxerga. Qualquer outro caminho, ou uma
    unidade que não se lê, volta como veio. A janela faz a mesma conta antes de carregar os módulos
    (Get-GuiLaunchScriptPath, no WinForge.Gui.ps1).
    #>
    param ([AllowEmptyString()][string]$Path)

    if ($Path -match '^([A-Za-z]):\\') {
        $drive = $Matches[1]

        try {
            $display = [string](Get-PSDrive -Name $drive -PSProvider FileSystem -ErrorAction Stop).DisplayRoot
            if ($display -match '^\\\\[^\\]') { return ($display.TrimEnd('\') + $Path.Substring(2)) }
        }
        catch {
            Write-Verbose "Unidade ${drive}: sem a unidade, vale o caminho como veio ($($_.Exception.Message))"
        }
    }

    return $Path
}


function Get-WinForgeNativePowerShellPath {
    <#
    O Windows PowerShell de 64 bits, quando este processo roda em 32 bits num Windows de 64 bits: aberto por um programa de
    32 bits (um desinstalador de outro fabricante, um atalho aberto por ele), o Windows dá o PowerShell de 32 bits, que lê
    a parte de 32 bits do registro e das pastas do sistema. O caminho é pela Sysnative, que só existe para os processos de
    32 bits e leva à System32 de verdade. Fora desse caso, ou sem o arquivo, "". A janela faz a mesma conta antes de
    carregar os módulos (Get-GuiNativePowerShell, no WinForge.Gui.ps1).
    #>
    if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::Is64BitProcess) { return "" }

    $native = [System.IO.Path]::Combine((Get-WinForgeWindowsFolder), "Sysnative", "WindowsPowerShell", "v1.0", "powershell.exe")
    if (Test-Path -LiteralPath $native -PathType Leaf) { return $native }

    return ""
}


function Restart-WinForgeAsAdministrator {
    # Relança o script do console como Administrador (UAC) e encerra esta instância. Numa unidade de rede mapeada, pelo
    # caminho \\servidor\pasta (ConvertTo-WinForgeUncPath): a execução elevada não enxerga a letra da unidade.
    param (
        [Parameter(Mandatory)]
        [string]$ScriptPath,

        [string[]]$ExtraArguments = @()
    )

    if (Test-WinForgeAdministrator) {
        return
    }

    # Sem o cabeçalho (ele limparia a tela de quem digitou o comando num terminal) e sem o "Sem privilégios" vermelho:
    # só o que vai acontecer e o que fazer.
    # Aberto pelo WinForge-Console.cmd, quem pausa no fim é o .cmd (uma pausa só). A janela nova, elevada, não tem o
    # .cmd em volta: a marca sai do ambiente antes de abri-la, para ela mesma pausar.
    $fromCmd = ($env:WINFORGE_FROM_CMD -eq "1")
    Remove-Item -Path Env:WINFORGE_FROM_CMD -ErrorAction SilentlyContinue

    Write-Host ""
    Write-Host (Get-WinForgeText '  O WinForge precisa da permissão de Administrador para cuidar do PC.') -ForegroundColor Yellow
    Write-Host (Get-WinForgeText '  Clique em Sim no aviso do Windows: o WinForge continua numa janela nova.') -ForegroundColor Cyan
    Write-Host ""

    # Um instante para a frase ser lida; ela continua à vista atrás do aviso.
    Start-Sleep -Seconds 1

    if (-not (Test-Path -LiteralPath $ScriptPath)) {
        Write-Host (Get-WinForgeText '  Não foi possível identificar o caminho do script principal.') -ForegroundColor Red
        Write-Host (Get-WinForgeText '  Execute o WinForge a partir de um arquivo .ps1 salvo.') -ForegroundColor Yellow
        Write-Host ""
        if (-not $fromCmd) { Wait-WinForgeKey }
        exit 1
    }

    # Reabre com o mesmo PowerShell que está em uso (Windows PowerShell 5.1 ou PowerShell 7).
    $hostExecutable = (Get-Process -Id $PID).Path

    if ([string]::IsNullOrWhiteSpace($hostExecutable)) {
        $hostExecutable = "powershell.exe"
    }

    $argumentText = "-NoProfile -ExecutionPolicy Bypass -File $(ConvertTo-WinForgeCommandLineArgument -Value (ConvertTo-WinForgeUncPath -Path $ScriptPath))"

    if (@($ExtraArguments).Count -gt 0) {
        $argumentText += " " + (@($ExtraArguments) -join " ")
    }

    try {
        Start-Process -FilePath $hostExecutable -ArgumentList $argumentText -Verb RunAs
    }
    catch {
        # UAC recusado ou bloqueado por política: não há o que fazer além de avisar. O código de saída diz que nada foi
        # feito (um script que chamou o WinForge-Console.cmd não deve achar que o relatório saiu).
        Write-Host (Get-WinForgeText '  Sem a permissão de Administrador, o WinForge não pode continuar no terminal.') -ForegroundColor Red
        Write-Host (Get-WinForgeText '  Abra o WinForge-Console.cmd de novo e clique em Sim no aviso do Windows.') -ForegroundColor Yellow
        Write-Host ""
        if (-not $fromCmd) { Wait-WinForgeKey }
        exit 1
    }

    exit 0
}


function Get-WinForgeSessionShellUser {
    <#
    A conta dona do Explorador (explorer.exe) nesta sessão do Windows, como "DOMINIO\conta"; "" sem leitura (o Explorador
    não está aberto, a consulta falhou). É quem está usando o PC nesta sessão, também por Área de Trabalho Remota: o
    Win32_ComputerSystem.UserName diz só quem está no console (na frente do monitor), outra pessoa ou ninguém.
    #>
    try {
        $sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
        $shell = @(Read-WinForgeCim -ClassName Win32_Process -Filter "Name = 'explorer.exe' AND SessionId = $sessionId") | Select-Object -First 1

        if ($null -eq $shell) { return "" }

        $owner = Invoke-CimMethod -InputObject $shell -MethodName GetOwner -OperationTimeoutSec 15 -ErrorAction Stop
        $user = [string](Get-WinForgeJsonValue -Object $owner -Name "User" -Default "")
        $domain = [string](Get-WinForgeJsonValue -Object $owner -Name "Domain" -Default "")

        if ([int](Get-WinForgeJsonValue -Object $owner -Name "ReturnValue" -Default 1) -ne 0 -or [string]::IsNullOrWhiteSpace($user)) { return "" }

        return $(if ([string]::IsNullOrWhiteSpace($domain)) { $user.Trim() } else { "$($domain.Trim())\$($user.Trim())" })
    }
    catch {
        return ""
    }
}


function Get-WinForgeInteractiveUser {
    # Quem está usando o PC: o dono do Explorador desta sessão (vale também na Área de Trabalho Remota) e, sem ele, quem
    # está no console. "" sem leitura.
    $shellUser = Get-WinForgeSessionShellUser

    if (-not [string]::IsNullOrWhiteSpace($shellUser)) { return $shellUser }

    try {
        $interactiveUser = (Read-WinForgeCim -ClassName Win32_ComputerSystem).UserName

        if (-not [string]::IsNullOrWhiteSpace($interactiveUser)) {
            return $interactiveUser.Trim()
        }
    }
    catch {
        Write-Verbose "Conta de quem usa o PC: $($_.Exception.Message)"
    }

    return ""
}


function Test-WinForgeUserContextMismatch {
    # Verdadeiro quando o WinForge foi elevado com outra conta que não a do usuário logado.
    # Nesse caso, HKCU, %LOCALAPPDATA% e Downloads pertencem ao administrador, não ao usuário interativo.
    $interactiveUser = Get-WinForgeInteractiveUser

    if ([string]::IsNullOrWhiteSpace($interactiveUser)) {
        return $false
    }

    try {
        $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        return -not $currentUser.Equals($interactiveUser, [System.StringComparison]::OrdinalIgnoreCase)
    }
    catch {
        return $false
    }
}


function Get-WinForgeAccountSid {
    # O SID de uma conta ("PC\ana" -> "S-1-5-21-..."), ou "" quando o Windows não responde.
    param ([AllowEmptyString()][string]$Account)

    if ([string]::IsNullOrWhiteSpace($Account)) { return "" }

    try {
        return [string](New-Object System.Security.Principal.NTAccount($Account)).Translate([System.Security.Principal.SecurityIdentifier]).Value
    }
    catch {
        return ""
    }
}


function Read-WinForgeUserHiveValue {
    <#
    Um valor do registro de outra conta com a sessão aberta (HKEY_USERS\<SID>\<Path>), como está gravado: sem expandir as
    variáveis, que seriam as da conta do WinForge (o %USERPROFILE% de "%USERPROFILE%\Downloads" viraria a pasta dela, e
    não a de quem usa o PC). $null sem o valor ou sem leitura.
    #>
    param (
        [Parameter(Mandatory)][string]$Sid,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    try {
        $key = [Microsoft.Win32.Registry]::Users.OpenSubKey("$Sid\$Path")
        if ($null -eq $key) { return $null }

        try {
            return $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
        finally {
            $key.Dispose()
        }
    }
    catch {
        return $null
    }
}


function Get-WinForgeInteractiveUserProfile {
    <#
    Com o WinForge elevado pela conta de outro Administrador (Test-WinForgeUserContextMismatch), a conta de quem está
    usando o PC: Sid e Path (a pasta do perfil dela, que o Windows anota em ProfileList; vazio sem leitura). É o que leva
    às pastas e ao registro dessa pessoa (HKEY_USERS\<Sid>, Read-WinForgeUserHiveValue), e não aos da conta do WinForge.
    $null sem o SID (quem usa o PC não pôde ser lido).
    #>
    $sid = Get-WinForgeAccountSid -Account (Get-WinForgeInteractiveUser)

    if (-not $sid) { return $null }

    $path = ([string](Get-WinForgeRegistryValueOrNull -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid" -Name "ProfileImagePath")).Trim().TrimEnd("\")

    return [PSCustomObject]@{ Sid = $sid; Path = $path }
}


function Get-WinForgeInteractiveUserFolder {
    <#
    Com o WinForge elevado pela conta de outro Administrador (Test-WinForgeUserContextMismatch), uma pasta pessoal de quem
    está usando o PC: Downloads, Desktop (a Área de Trabalho) ou Documents (Documentos). Ela vem do registro da conta
    dessa pessoa (User Shell Folders, com o %USERPROFILE% trocado pela pasta do perfil dela:
    Get-WinForgeInteractiveUserProfile), e não das pastas da conta do WinForge, que são de outra pessoa. "" sem leitura (a
    conta precisa estar com a sessão aberta) ou quando a pasta não existe.
    #>
    param (
        [Parameter(Mandatory)]
        [ValidateSet("Downloads", "Desktop", "Documents")]
        [string]$Name
    )

    # Documentos é "Personal" no registro, como nas versões antigas do Windows.
    $valueName = switch ($Name) { "Downloads" { "{374DE290-123F-4565-9164-39C4925E467B}" } "Documents" { "Personal" } default { "Desktop" } }
    $person = Get-WinForgeInteractiveUserProfile

    if ($null -eq $person) { return "" }

    $sid = [string]$person.Sid
    $profilePath = [string]$person.Path
    $folder = ([string](Read-WinForgeUserHiveValue -Sid $sid -Path "Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -Name $valueName)).Trim()

    if ($folder -match '(?i)%USERPROFILE%') {
        $folder = $(if ($profilePath) { [regex]::Replace($folder, '(?i)%USERPROFILE%', $profilePath.Replace('$', '$$')) } else { "" })
    }

    # Outra variável no caminho (rara): a versão já expandida que o Explorador dela mantém.
    if ($folder.Contains("%")) {
        $folder = ([string](Read-WinForgeUserHiveValue -Sid $sid -Path "Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders" -Name $valueName)).Trim()
        if ($folder.Contains("%")) { $folder = "" }
    }

    # Um valor estragado por outro programa ("abc") vale como sem valor.
    if (-not (Test-WinForgeFullPath -Path $folder) -and $profilePath) { $folder = "$profilePath\$Name" }
    if (-not (Test-WinForgeFullPath -Path $folder)) { return "" }

    try {
        if (Test-Path -LiteralPath $folder -PathType Container) { return $folder }
    }
    catch {
        Write-Verbose "Pasta de quem usa o PC: $($_.Exception.Message)"
    }

    return ""
}


function Test-WinForgeLaptop {
    # O chassi decide primeiro (SMBIOS ChassisTypes): portátil é notebook; gabinete de mesa não é, mesmo com "bateria" (um
    # nobreak USB aparece como bateria no Windows). Só com o chassi desconhecido a bateria desempata.
    $portableTypes = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
    $desktopTypes = @(3, 4, 5, 6, 7, 13, 15, 16, 17, 23, 24, 25, 28, 29, 34, 35, 36)

    try {
        $chassis = @((Read-WinForgeCim -ClassName Win32_SystemEnclosure).ChassisTypes | Where-Object { $null -ne $_ } | ForEach-Object { [int]$_ })

        if (@($chassis | Where-Object { $portableTypes -contains $_ }).Count -gt 0) { return $true }
        if (@($chassis | Where-Object { $desktopTypes -contains $_ }).Count -gt 0) { return $false }
    }
    catch {
        Write-Verbose "Tipo do gabinete (segue para a bateria): $($_.Exception.Message)"
    }

    try {
        return (@(Read-WinForgeCim -ClassName Win32_Battery).Count -gt 0)
    }
    catch {
        # Sem informação: assume desktop.
        return $false
    }
}


function Test-WinForgeOnBattery {
    # $true quando o notebook está funcionando na bateria (BatteryStatus 1 = descarregando, 4 = baixa, 5 = crítica).
    # Desktop, tomada conectada e falha na consulta dão $false: na dúvida, o WinForge não atrapalha o usuário.
    try {
        $batteries = @(Read-WinForgeCim -ClassName Win32_Battery)
        return (@($batteries | Where-Object { [int]$_.BatteryStatus -in 1, 4, 5 }).Count -gt 0)
    }
    catch {
        return $false
    }
}


function Test-WinForgeMeteredConnection {
    <#
    $true quando a conexão com a internet é limitada (o Windows a trata como plano de dados: celular roteado, chip,
    rede marcada como limitada nas Configurações), ou quando o plano está perto do limite, acabou ou em roaming. O próprio
    Windows não baixa atualizações sozinho numa conexão assim; quem baixa pelo WinForge fica sabendo antes. Sem a
    informação (Windows sem a API, consulta que falhou), $false: na dúvida, o WinForge não atrapalha.
    #>
    try {
        $network = [Windows.Networking.Connectivity.NetworkInformation, Windows.Networking.Connectivity, ContentType=WindowsRuntime]
        $connection = $network::GetInternetConnectionProfile()

        if ($null -eq $connection) { return $false }

        $cost = $connection.GetConnectionCost()

        return ([string]$cost.NetworkCostType -in @("Fixed", "Variable") -or [bool]$cost.ApproachingDataLimit -or [bool]$cost.OverDataLimit -or [bool]$cost.Roaming)
    }
    catch {
        return $false
    }
}


function Get-WinForgeSystemDriveFreeBytes {
    # Espaço livre na unidade do Windows, em bytes; -1 quando não for possível saber.
    try {
        $root = [IO.Path]::GetPathRoot($env:SystemRoot)
        return [int64](New-Object System.IO.DriveInfo $root).AvailableFreeSpace
    }
    catch {
        return -1
    }
}


function Get-WinForgeSystemDriveSpace {
    # Espaço livre e total da unidade do Windows, em bytes; $null quando não for possível ler.
    try {
        $root = [IO.Path]::GetPathRoot($env:SystemRoot)

        if ([string]::IsNullOrWhiteSpace($root)) {
            return $null
        }

        $drive = New-Object System.IO.DriveInfo $root

        return [PSCustomObject]@{
            FreeBytes  = [int64]$drive.AvailableFreeSpace
            TotalBytes = [int64]$drive.TotalSize
        }
    }
    catch {
        return $null
    }
}


function Get-WinForgeDiskSpaceLevel {
    <#
    Classifica o espaço livre de uma unidade com uma regra só, usada pela tela inicial, pela lista de discos e pela
    checagem da Manutenção. Na unidade do Windows, em gigabytes, e não em proporção: "Critical" = menos de 10 GB livres
    (pouco para uma atualização de versão do Windows) e "Low" = menos de 20 GB. Uma proporção acusaria um disco de 2 TB
    com 150 GB livres e deixaria passar um de 64 GB com 7 GB. Numa unidade que não é a do sistema (-System $false), os
    gigabytes não valem (um pen drive de 8 GB com 4 GB livres não está em perigo): "Critical" é menos de 5% livres e
    "Low", menos de 10%. "Ok" nos demais casos; sem dados válidos (valor negativo ou nulo), "Unknown".
    #>
    param (
        [object]$FreeBytes,
        [object]$TotalBytes,
        [bool]$System = $true
    )

    # Um valor que não é número deixa o padrão (livre desconhecido = -1, total desconhecido = 0): TryParse zera a saída
    # quando falha, e "0 bytes livres" seria lido como disco crítico.
    $free = [double]-1
    $total = [double]0
    $parsed = [double]0
    $style = [System.Globalization.NumberStyles]::Float
    $culture = [System.Globalization.CultureInfo]::InvariantCulture

    if ($null -ne $FreeBytes -and [double]::TryParse(([string]$FreeBytes), $style, $culture, [ref]$parsed)) { $free = $parsed }
    if ($null -ne $TotalBytes -and [double]::TryParse(([string]$TotalBytes), $style, $culture, [ref]$parsed)) { $total = $parsed }

    if ($free -lt 0) { return "Unknown" }

    if ($System) {
        if ($free -lt $script:WinForgeCriticalDiskBytes) { return "Critical" }
        if ($free -lt $script:WinForgeLowDiskBytes) { return "Low" }
        return "Ok"
    }

    if ($total -le 0) { return "Unknown" }
    if ((($free * 100) / $total) -lt 5) { return "Critical" }
    if ((($free * 100) / $total) -lt $script:WinForgeLowDiskPercent) { return "Low" }

    return "Ok"
}


function Get-WinForgeRegistryWindowsBuild {
    # A build pelo Registro (CurrentBuildNumber), sem o WMI; 0 sem leitura.
    $value = Get-WinForgeRegistryValueOrNull -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "CurrentBuildNumber"
    $parsed = 0

    if ($null -ne $value -and [int]::TryParse(([string]$value).Trim(), [ref]$parsed) -and $parsed -gt 0) { return $parsed }

    return 0
}


function Get-WinForgeWindowsBuild {
    # O build não muda com o WinForge aberto: a primeira leitura fica guardada (a lista de ajustes pergunta uma vez por
    # ajuste, e cada pergunta era uma consulta ao Windows). Vem do Registro (CurrentBuildNumber, o mesmo número que o WMI
    # dá), que responde na hora: a janela monta o índice da busca e a lista de ajustes na thread dela, e o WMI levaria até
    # 15 s com o serviço parado ou com defeito, com a janela parada. Sem o Registro, o WMI; sem os dois, o .NET.
    if ($script:WinForgeWindowsBuild -gt 0) { return $script:WinForgeWindowsBuild }

    $build = Get-WinForgeRegistryWindowsBuild

    if ($build -le 0) {
        try {
            $operatingSystem = Read-WinForgeCim -ClassName Win32_OperatingSystem
            $build = [int]$operatingSystem.BuildNumber
        }
        catch {
            $build = 0
        }
    }

    if ($build -le 0) { $build = [int][Environment]::OSVersion.Version.Build }
    if ($build -gt 0) { $script:WinForgeWindowsBuild = $build }

    return $build
}


function Test-WinForgeWindows11 {
    return (Get-WinForgeWindowsBuild) -ge 22000
}


function Get-WinForgeWindowsName {
    # "Microsoft Windows 11 Pro" vira "Windows 11 Pro". Em alguns PCs atualizados do 10 para o 11 o nome ainda diz
    # "Windows 10"; a build decide. A tela inicial, o Diagnóstico e o relatório mostram este mesmo nome.
    param (
        [AllowEmptyString()][string]$Caption = "",
        [int]$Build = 0
    )

    $name = ([string]$Caption -replace '^\s*Microsoft\s+', '').Trim()

    if ($Build -ge 22000) { $name = $name -replace '\bWindows 10\b', 'Windows 11' }

    return $name
}


function Get-WinForgeWindowsDisplayVersion {
    # A versão de mercado (24H2, 23H2...): DisplayVersion desde o 20H2; antes, ReleaseId (2004, 1909...). "" sem leitura.
    try {
        $current = Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction Stop

        return [string](Get-WinForgeJsonValue -Object $current -Name "DisplayVersion" -Default (Get-WinForgeJsonValue -Object $current -Name "ReleaseId" -Default ""))
    }
    catch {
        return ""
    }
}


function Test-WinForgeSessionRead {
    # Se Get-WinForgeSessionInfo já tem a resposta, deste runspace ou de outro do mesmo processo: aí ela sai na hora.
    return ($null -ne $script:WinForgeSession -or $null -ne [AppDomain]::CurrentDomain.GetData("WinForge.Session"))
}


function Test-WinForgeAdministratorProtection {
    <#
    Se este WinForge está aberto pela Proteção de Administrador do Windows 11 (TypeOfAdminApprovalMode = 2): em vez de
    elevar a conta de quem usa o PC, o Windows abre o que pede Administrador com uma conta escondida que ele cria para isso
    (ADMIN_ e o nome), com o perfil e o registro dela. Só a política ligada não basta: a sessão pode ser de outro
    Administrador de verdade.
    #>
    param ([string]$User = "")

    if (($User -split '\\')[-1] -notlike "ADMIN_*") { return $false }

    return ([string](Get-WinForgeRegistryValueOrNull -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name "TypeOfAdminApprovalMode") -eq "2")
}


function Get-WinForgeSessionInfo {
    # Quem usa o PC e o Windows aberto (Administrador, conta, notebook, versão e build), lidos uma vez por processo e
    # divididos entre os runspaces dele, como o idioma. São até seis consultas ao WMI: o leitor do Início as faz em segundo
    # plano, e o fio da janela (os Ajustes do Windows, a busca, um atalho) encontra a resposta pronta.
    if ($null -ne $script:WinForgeSession) {
        return $script:WinForgeSession
    }

    $shared = [AppDomain]::CurrentDomain.GetData("WinForge.Session")

    if ($null -ne $shared) {
        $script:WinForgeSession = $shared
        return $shared
    }

    $build = 0
    $windowsLabel = "Windows"
    $caption = ""

    try {
        $os = Read-WinForgeCim -ClassName Win32_OperatingSystem
        $build = [int]$os.BuildNumber
        $windowsLabel = if ($build -ge 22000) { "Windows 11" } else { "Windows 10" }
        $caption = Get-WinForgeWindowsName -Caption ([string](Get-WinForgeJsonValue -Object $os -Name "Caption" -Default "")) -Build $build
    }
    catch {
        # Sem o WMI (o serviço parado ou com defeito), a build ainda vem do Registro: sem ela, o Início não saberia o
        # suporte do Windows. O nome completo fica de fora.
        $build = Get-WinForgeRegistryWindowsBuild
        if ($build -gt 0) { $windowsLabel = $(if ($build -ge 22000) { "Windows 11" } else { "Windows 10" }) }
    }

    # Sem a versão, o cartão mostra só o nome e a build.
    $version = Get-WinForgeWindowsDisplayVersion

    try {
        $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $mismatch = Test-WinForgeUserContextMismatch

        $script:WinForgeSession = [PSCustomObject]@{
            IsAdmin         = Test-WinForgeAdministrator
            User            = $user
            UserMismatch    = $mismatch
            AdminProtection = ($mismatch -and (Test-WinForgeAdministratorProtection -User $user))
            IsLaptop        = Test-WinForgeLaptop
            WindowsLabel    = $windowsLabel
            WindowsBuild    = $build
            WindowsName     = $caption
            WindowsVersion  = $version
        }

        [AppDomain]::CurrentDomain.SetData("WinForge.Session", $script:WinForgeSession)
    }
    catch {
        # As informações de sessão são auxiliares; nunca devem impedir a exibição de uma tela.
        $script:WinForgeSession = [PSCustomObject]@{
            IsAdmin         = $false
            User            = $env:USERNAME
            UserMismatch    = $false
            AdminProtection = $false
            IsLaptop        = $false
            WindowsLabel    = $windowsLabel
            WindowsBuild    = $build
            WindowsName     = $caption
            WindowsVersion  = $version
        }
    }

    return $script:WinForgeSession
}


# ---------------------------------------------------------------------------
# Ambiente e log
# ---------------------------------------------------------------------------

function Set-WinForgeConsoleEncoding {
    # Garante melhor exibição de acentos no Windows PowerShell 5.1 e em consoles legados.
    try {
        $utf8Encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
        # As duas propriedades já trocam a página de código do console (SetConsoleCP e SetConsoleOutputCP): o chcp 65001
        # não é preciso.
        [Console]::InputEncoding = $utf8Encoding
        [Console]::OutputEncoding = $utf8Encoding
        $global:OutputEncoding = $utf8Encoding
    }
    catch {
        Write-Verbose "UTF-8 no console: $($_.Exception.Message)"
    }
}


function Enable-WinForgeTls12 {
    # O Windows PowerShell 5.1 em alguns sistemas só negocia TLS 1.0/1.1, que os servidores atuais recusam. Em 0
    # (SystemDefault), quem escolhe é o Windows, que já usa o 1.2 e o 1.3: somar o 1.2 tiraria o 1.3.
    try {
        if ([int][Net.ServicePointManager]::SecurityProtocol -eq 0) { return }

        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch {
        # Sem a enumeração (ambientes antigos): segue com o padrão do sistema.
    }
}


function Test-WinForgeTcpConnection {
    # Abre e fecha uma conexão TCP. Mostra se a internet responde mesmo quando o ping (ICMP) é bloqueado.
    # Nunca lança erro: tempo esgotado, recusa ou nome inválido dão $false.
    param (
        [Parameter(Mandatory)]
        [string]$ComputerName,

        [ValidateRange(1, 65535)]
        [int]$Port = 443,

        [ValidateRange(100, 30000)]
        [int]$TimeoutMilliseconds = 2000
    )

    $client = New-Object System.Net.Sockets.TcpClient

    try {
        $attempt = $client.BeginConnect($ComputerName, $Port, $null, $null)

        if (-not $attempt.AsyncWaitHandle.WaitOne($TimeoutMilliseconds, $false)) {
            return $false
        }

        $client.EndConnect($attempt)

        return [bool]$client.Connected
    }
    catch {
        return $false
    }
    finally {
        $client.Close()
    }
}


function Resolve-WinForgeDnsNames {
    <#
    Resolve os nomes todos ao mesmo tempo, com um prazo só para todos (TimeoutMilliseconds). Devolve uma tabela nome ->
    endereços IP (IPAddress[]), com $null para o nome que não virou endereço dentro do prazo (inexistente, DNS fora do ar
    ou sem resposta). Nunca lança erro.
    Sem prazo, a pergunta ao DNS esperaria o cliente DNS do Windows desistir: com o servidor sem responder, ele tenta de
    novo por até 10 segundos a cada nome, e um nome depois do outro somaria esse tempo. O prazo não interrompe a consulta
    do Windows: ela termina sozinha, em segundo plano, e a resposta que chega depois é ignorada.
    #>
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Name,

        [ValidateRange(500, 30000)]
        [int]$TimeoutMilliseconds = 5000
    )

    $result = @{}
    $pending = New-Object System.Collections.Generic.List[object]

    foreach ($item in @($Name | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)) {
        $result[$item] = $null

        try {
            $pending.Add([PSCustomObject]@{ Name = $item; Task = [System.Net.Dns]::GetHostAddressesAsync($item) })
        }
        catch {
            # Um nome que o .NET recusa antes de perguntar (longo demais, inválido) fica sem endereço.
            Write-Verbose "DNS ${item}: $($_.Exception.Message)"
        }
    }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()

    foreach ($entry in $pending) {
        $left = [int][Math]::Max(0, $TimeoutMilliseconds - $clock.ElapsedMilliseconds)

        try {
            if ($entry.Task.Wait($left)) {
                $addresses = @($entry.Task.Result | Where-Object { $null -ne $_ })
                if ($addresses.Count -gt 0) { $result[$entry.Name] = $addresses }
            }
        }
        catch {
            Write-Verbose "DNS $($entry.Name): $($_.Exception.Message)"
        }
    }

    return $result
}


function Test-WinForgeDnsResolution {
    # Verdadeiro se o nome vira ao menos um endereço IP dentro do prazo (Resolve-WinForgeDnsNames). Nunca lança erro: nome
    # inexistente, DNS fora do ar ou sem resposta no prazo dão $false.
    param (
        [Parameter(Mandatory)]
        [string]$Name,

        [ValidateRange(500, 30000)]
        [int]$TimeoutMilliseconds = 5000
    )

    return ($null -ne (Resolve-WinForgeDnsNames -Name @($Name) -TimeoutMilliseconds $TimeoutMilliseconds)[$Name])
}


function Initialize-WinForgeEnvironment {
    Set-WinForgeConsoleEncoding
    Enable-WinForgeTls12
}


function Get-WinForgeNewestFirst {
    <#
    Os arquivos que este PC grava (logs, relatórios), do mais novo para o mais velho, pela data de gravação. Um arquivo com
    data no futuro foi gravado com o relógio do PC adiantado, depois acertado: ele não é o mais novo, e vai para o fim,
    depois dos outros. Assim a limpeza dos logs guarda os de hoje e o pacote de suporte leva o log da sessão de agora.
    #>
    param (
        [AllowEmptyCollection()][object[]]$Files = @(),
        [datetime]$Now = (Get-Date)
    )

    # Uma folga para o relógio acertado pela internet durante a sessão.
    $limit = $Now.AddMinutes(10)
    $valid = @($Files | Where-Object { $null -ne $_ })
    $current = @($valid | Where-Object { $_.LastWriteTime -le $limit } | Sort-Object -Property LastWriteTime -Descending)
    $future = @($valid | Where-Object { $_.LastWriteTime -gt $limit } | Sort-Object -Property LastWriteTime -Descending)

    return @($current + $future)
}


function Get-WinForgeGuiHostUI {
    # A interface do host da janela (WinForge.GuiHostUI), que grava o log das ações; $null fora da janela.
    if (-not (Test-WinForgeGuiMode)) { return $null }

    $variable = Get-Variable -Name WinForgeGuiHost -Scope Global -ErrorAction SilentlyContinue
    if ($null -eq $variable -or $null -eq $variable.Value) { return $null }

    try { return $variable.Value.GuiUI } catch { return $null }
}


function Get-WinForgeStopGate {
    # Quem guarda o Parar da janela (HoldStop, na WinForge.GuiHostUI); $null fora dela e numa janela aberta antes de os
    # arquivos do WinForge serem trocados, que ainda não sabe esperar.
    $ui = Get-WinForgeGuiHostUI

    if ($null -eq $ui -or $null -eq $ui.PSObject.Methods["HoldStop"]) { return $null }

    return $ui
}


function Suspend-WinForgeStop {
    <#
    Daqui até Resume-WinForgeStop, o Parar da janela (e o fechar) espera: o trecho anota o que mudou ou religa o que foi
    desligado, e cortado no meio deixaria o PC mudado sem o Histórico, ou um serviço parado. O finally sozinho não basta:
    um Parar que chega com ele já rodando corta o resto. Use em trechos curtos, sem perguntas, e feche sempre: numa lista,
    abra antes do try, saia do laço com Test-WinForgeStopAsked e feche no fim do finally; com um corpo demorado, abra na
    última linha do try. No menu de texto não faz nada.
    Um Parar que já saiu chega aqui, antes do trecho. -NoWait: não espera por ele (quem já está num finally).
    #>
    param ([switch]$NoWait)

    $ui = Get-WinForgeStopGate
    if ($null -eq $ui -or $ui.HoldStop() -or $NoWait) { return }

    while ($ui.StopOnTheWay) { Start-Sleep -Milliseconds 30 }
}


function Resume-WinForgeStop {
    # Fecha o trecho de Suspend-WinForgeStop. Se a pessoa clicou em Parar durante ele, a ação para aqui.
    $ui = Get-WinForgeStopGate
    if ($null -eq $ui -or -not $ui.ReleaseStop()) { return }

    while ($ui.StopOnTheWay) { Start-Sleep -Milliseconds 30 }
}


function Test-WinForgeStopAsked {
    # Há um Parar esperando o trecho de Suspend-WinForgeStop terminar: quem percorre uma lista para no item de agora.
    $ui = Get-WinForgeStopGate

    return ($null -ne $ui -and [bool]$ui.StopAsked)
}


function Start-WinForgeLogging {
    <#
    Abre o log da sessão em %LOCALAPPDATA%\WinForge\logs (os 20 mais recentes ficam). Idempotente: chamar de novo com o
    log ativo não abre um segundo. No console, é o transcript do PowerShell; na janela, o próprio host grava cada linha
    que as ações escrevem, com a hora: o transcript não vê o que passa pelo host da janela, e o log ficaria vazio.
    #>
    if ($script:WinForgeLoggingActive) {
        return $true
    }

    try {
        $logDirectory = Join-Path (Get-WinForgeDataPath) "logs"

        if (-not (Test-Path -LiteralPath $logDirectory)) {
            [void](New-Item -Path $logDirectory -ItemType Directory -Force)
        }

        # Mantém apenas os 20 logs mais recentes (os de data no futuro, de um relógio adiantado, contam como os mais velhos).
        Get-WinForgeNewestFirst -Files @(Get-ChildItem -LiteralPath $logDirectory -Filter "winforge-*.log" -ErrorAction SilentlyContinue) |
            Select-Object -Skip 20 |
            Remove-Item -Force -ErrorAction SilentlyContinue

        $script:WinForgeLogPath = Join-Path $logDirectory "winforge-$((Get-Date).ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)).log"
        $gui = Get-WinForgeGuiHostUI

        if ($null -ne $gui -and $null -ne $gui.PSObject.Methods["OpenLog"]) {
            $header = (Get-WinForgeText 'WinForge Build {0} - {1} - {2} - PowerShell {3}' "$($script:WinForgeBuild)" "$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture))" "$env:COMPUTERNAME" "$($PSVersionTable.PSVersion)")
            if (-not $gui.OpenLog($script:WinForgeLogPath, $header)) { throw (Get-WinForgeText 'o log não pôde ser aberto') }
            $script:WinForgeLogMode = "Gui"
        }
        else {
            [void](Start-Transcript -Path $script:WinForgeLogPath -Force)
            $script:WinForgeLogMode = "Transcript"
        }

        $script:WinForgeLoggingActive = $true
        return $true
    }
    catch {
        $script:WinForgeLogPath = $null
        return $false
    }
}


function Stop-WinForgeLogging {
    try {
        if ($script:WinForgeLoggingActive) {
            if ($script:WinForgeLogMode -eq "Gui") {
                $gui = Get-WinForgeGuiHostUI
                if ($null -ne $gui) { $gui.CloseLog() }
            }
            else {
                [void](Stop-Transcript)
            }
        }
    }
    catch {
        Write-Verbose "Fechar o registro da sessão: $($_.Exception.Message)"
    }

    $script:WinForgeLoggingActive = $false
}


function Get-WinForgeLogPath {
    return $script:WinForgeLogPath
}


function Write-WinForgeSecret {
    <#
    Mostra um segredo na tela (a senha de uma rede Wi-Fi, a chave de recuperação do BitLocker) sem que ele vá para o log,
    como uma linha "rótulo : valor" (Write-WinForgeKeyValue), que o resumo da janela mostra. Na janela, o log grava o
    rótulo com "[fora do log]" no lugar do valor; no menu de texto, o log é pausado durante a linha.
    #>
    param (
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value,
        [int]$LabelWidth = 24
    )

    $padded = $Label.PadRight($LabelWidth)
    $gui = Get-WinForgeGuiHostUI

    if ($null -ne $gui -and $null -ne $gui.PSObject.Methods["WriteSecretValue"]) {
        $gui.WriteSecretValue($padded, $Value, [ConsoleColor]::Cyan, (Get-WinForgeText '[fora do log]'))
        return
    }

    $paused = $false

    if ($script:WinForgeLoggingActive -and $script:WinForgeLogMode -eq "Transcript") {
        try { [void](Stop-Transcript); $paused = $true } catch { $paused = $false }
    }

    Write-Host "  " -NoNewline
    Write-Host $padded -ForegroundColor DarkGray -NoNewline
    Write-Host " : " -ForegroundColor DarkGray -NoNewline
    Write-Host $Value -ForegroundColor Cyan

    if ($paused) {
        try { [void](Start-Transcript -Path $script:WinForgeLogPath -Append) } catch { $script:WinForgeLoggingActive = $false }
    }
}


function Add-WinForgeOpenTime {
    <#
    Anota em logs\abertura.log quanto a janela (ou o menu) levou para abrir: a data, a versão, os segundos, se abriu como
    Administrador e, com -Marks (nome e segundos), a que altura cada parte da abertura terminou. Ficam as 100 aberturas mais
    recentes. Serve para medir a abertura num PC de verdade; uma falha aqui não muda nada.
    #>
    param (
        [Parameter(Mandatory)][double]$Seconds,
        [string]$Kind = "Gui",
        [System.Collections.IDictionary]$Marks = @{}
    )

    try {
        $folder = Join-Path (Get-WinForgeDataPath) "logs"
        if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force) }

        $path = Join-Path $folder "abertura.log"
        $culture = [System.Globalization.CultureInfo]::InvariantCulture
        $line = "{0}  Build {1}  {2}  {3} s  {4}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss", $culture), $script:WinForgeBuild, $Kind, $Seconds.ToString("0.00", $culture), $(if (Test-WinForgeAdministrator) { "admin" } else { "user" })
        $steps = @($Marks.Keys | ForEach-Object { "$_ $(([double]$Marks[$_]).ToString("0.00", $culture))" })
        if ($steps.Count -gt 0) { $line += "  ($($steps -join ', '))" }

        $lines = @()

        if (Test-Path -LiteralPath $path -PathType Leaf) { $lines = @([System.IO.File]::ReadAllLines($path) | Select-Object -Last 99) }

        [System.IO.File]::WriteAllLines($path, [string[]](@($lines) + @($line)))
    }
    catch {
        Write-Verbose "Tempo de abertura: $($_.Exception.Message)"
    }
}


function Add-WinForgeWindowProblem {
    <#
    Anota em logs\janela.log uma parte da janela que não pôde ser mostrada: a data, a versão, a parte (Part) e o motivo
    (Reason, os erros do momento, um por linha). A janela roda sem console, e sem isto a falha some sem deixar rastro; o
    Pacote de suporte leva o arquivo. Ficam as 200 linhas mais recentes. Uma falha aqui não muda nada.
    #>
    param (
        [Parameter(Mandatory)][string]$Part,
        [string[]]$Reason = @()
    )

    try {
        $folder = Join-Path (Get-WinForgeDataPath) "logs"
        if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force) }

        $path = Join-Path $folder "janela.log"
        $stamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss", [System.Globalization.CultureInfo]::InvariantCulture)
        $new = @("$stamp  Build $($script:WinForgeBuild)  $Part")

        # Cada motivo numa linha só (um erro do .NET pode trazer quebras de linha), com um limite por linha.
        foreach ($text in @($Reason | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 10)) {
            $line = ([regex]::Replace([string]$text, '[\p{Cc}\p{Zl}\p{Zp}]+', ' ')).Trim()
            if ($line.Length -gt 500) { $line = $line.Substring(0, 500) }
            $new += "    $line"
        }

        $lines = @()
        if (Test-Path -LiteralPath $path -PathType Leaf) { $lines = @([System.IO.File]::ReadAllLines($path)) }

        $all = @($lines) + $new
        if ($all.Count -gt 200) { $all = @($all | Select-Object -Last 200) }

        [System.IO.File]::WriteAllLines($path, [string[]]$all)
    }
    catch {
        Write-Verbose "Log da janela: $($_.Exception.Message)"
    }
}


function Get-WinForgeLatestLogFile {
    # O log mais recente da pasta de logs (a janela e as ações gravam logs em sessões separadas, então o caminho em
    # memória não serve para a janela). $null quando ainda não há nenhum.
    try {
        $directory = Join-Path (Get-WinForgeDataPath) "logs"

        if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
            return $null
        }

        $latest = Get-WinForgeNewestFirst -Files @(Get-ChildItem -LiteralPath $directory -Filter "winforge-*.log" -File -ErrorAction Stop) |
            Select-Object -First 1

        if ($null -eq $latest) { return $null }

        return $latest.FullName
    }
    catch {
        return $null
    }
}


# ---------------------------------------------------------------------------
# Registro
# ---------------------------------------------------------------------------

function Get-WinForgeRegistryValueOrNull {
    param (
        [string]$Path,
        [string]$Name
    )

    try {
        $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        return $item.$Name
    }
    catch {
        return $null
    }
}


function Get-WinForgeRegistryNumber {
    # O número de um valor do registro, ou $null sem o valor. Um texto que não é número, ou um valor binário, deixado por
    # outro programa no lugar de um DWORD, também dá $null: convertido direto, ele derrubaria a tela inteira.
    param (
        [string]$Path,
        [string]$Name
    )

    $value = Get-WinForgeRegistryValueOrNull -Path $Path -Name $Name
    $number = 0L

    if ($null -eq $value -or $value -is [array] -or -not [long]::TryParse([string]$value, [ref]$number)) { return $null }

    return $number
}


function ConvertTo-WinForgeRegistryDWord {
    <#
    O número de um REG_DWORD como o PowerShell 5.1 grava: um Int32. O REG_DWORD são 32 bits sem sinal, e o provedor do
    registro devolve acima de 2.147.483.647 um UInt32 (as cores do Windows, com o alfa em FF, passam disso): o mesmo
    padrão de bits vira um Int32 negativo, e o Windows guarda os mesmos 4 bytes. Aceita de -2.147.483.648 a
    4.294.967.295; fora disso, erro.
    #>
    param ([Parameter(Mandatory)]$Value)

    $number = [long]$Value

    if ($number -lt [int]::MinValue -or $number -gt [long][uint32]::MaxValue) {
        throw (Get-WinForgeText 'o valor {0} não cabe num DWORD do registro' "$Value")
    }

    if ($number -gt [int]::MaxValue) { return [int]($number - 4294967296) }

    return [int]$number
}


function ConvertTo-WinForgeRegistryQWord {
    # O número de um REG_QWORD como o PowerShell grava (Int64): acima de 9.223.372.036.854.775.807, o UInt64 que o provedor
    # do registro devolve vira o Int64 com os mesmos 8 bytes.
    param ([Parameter(Mandatory)]$Value)

    if ($Value -is [uint64] -and $Value -gt [uint64][long]::MaxValue) {
        return [BitConverter]::ToInt64([BitConverter]::GetBytes([uint64]$Value), 0)
    }

    return [long]$Value
}


function Set-WinForgeRegistryDWord {
    # Value: de -2.147.483.648 a 4.294.967.295, o jeito que o provedor do registro lê (ConvertTo-WinForgeRegistryDWord).
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        $Value
    )

    $data = ConvertTo-WinForgeRegistryDWord -Value $Value

    # -ErrorAction Stop: com a preferência padrão (Continue), um "acesso negado" só escreveria um erro e quem chamou
    # seguiria como se o valor tivesse sido gravado (anotando no Histórico e guardando backup de algo que não mudou).
    if (-not (Test-Path -LiteralPath $Path)) {
        [void](New-Item -Path $Path -Force -ErrorAction Stop)
    }

    [void](New-ItemProperty -LiteralPath $Path -Name $Name -Value $data -PropertyType DWord -Force -ErrorAction Stop)
}


function Set-WinForgeRegistryBinary {
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [byte[]]$Value
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        [void](New-Item -Path $Path -Force -ErrorAction Stop)
    }

    [void](New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType Binary -Force -ErrorAction Stop)
}


function Get-WinForgeRegistryValueKind {
    # O tipo de um valor de registro, como o Windows o guarda (DWord, QWord, String, ExpandString, MultiString, Binary...),
    # ou "" quando o valor não existe ou não pôde ser lido.
    param (
        [string]$Path,
        [string]$Name
    )

    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop

        if (@($key.GetValueNames()) -notcontains $Name) {
            return ""
        }

        return [string]$key.GetValueKind($Name)
    }
    catch {
        return ""
    }
}


function Set-WinForgeRegistryValue {
    # Grava um valor com o tipo dado (o de Get-WinForgeRegistryValueKind), para devolver um valor ao que era: um texto
    # volta como texto, não como número. Tipos que o PowerShell não grava (None, Unknown) voltam como binário.
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Kind,

        [AllowNull()]
        $Value
    )

    if ($Kind -eq "DWord") {
        $data = ConvertTo-WinForgeRegistryDWord -Value $Value
    }
    elseif ($Kind -eq "QWord") {
        $data = ConvertTo-WinForgeRegistryQWord -Value $Value
    }
    elseif ($Kind -eq "MultiString") {
        $data = [string[]]@($Value | Where-Object { $null -ne $_ })
    }
    elseif ($Kind -eq "String" -or $Kind -eq "ExpandString") {
        $data = [string]$Value
    }
    else {
        $Kind = "Binary"
        $data = [byte[]]@($Value | Where-Object { $null -ne $_ })
    }

    if (-not (Test-Path -LiteralPath $Path)) {
        [void](New-Item -Path $Path -Force -ErrorAction Stop)
    }

    [void](New-ItemProperty -LiteralPath $Path -Name $Name -Value $data -PropertyType $Kind -Force -ErrorAction Stop)
}


function Get-WinForgeRegistryValues {
    # Todos os valores nomeados de uma chave (nome -> valor), na ordem do registro. Chave ausente ou sem acesso = vazio.
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    $values = [ordered]@{}

    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop

        foreach ($name in $key.GetValueNames()) {
            if (-not [string]::IsNullOrEmpty($name)) {
                $values[$name] = $key.GetValue($name)
            }
        }
    }
    catch {
        # Sem a chave, não há valores.
    }

    return $values
}


function Remove-WinForgeRegistryValue {
    # Remove um valor de registro. Só "a chave ou o valor já não existem" não é erro: sem permissão, o valor continua lá e
    # quem chamou precisa saber (desfazer um ajuste não pode dizer que voltou ao original sem ter voltado).
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    $key = Get-Item -LiteralPath $Path -ErrorAction Stop

    if (@($key.GetValueNames()) -notcontains $Name) {
        return
    }

    Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
}


function Get-WinForgeMissingRegistryKey {
    # A chave mais de cima que ainda não existe num caminho do registro ("" quando ele existe): gravar um valor ali a cria,
    # com as de baixo, e o desfazer precisa saber quais tirar (Clear-WinForgeEmptyRegistryKey).
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    $missing = ""
    $current = $Path

    while ($current -and -not (Test-Path -LiteralPath $current)) {
        $missing = $current
        $cut = $current.LastIndexOf([char]'\')
        $current = $(if ($cut -gt 0) { $current.Substring(0, $cut) } else { "" })
    }

    return $missing
}


function Clear-WinForgeEmptyRegistryKey {
    <#
    Tira a chave Path e as de cima dela, até Top (a de Get-WinForgeMissingRegistryKey, criada junto com o valor). Só saem as
    vazias: com um valor ou outra chave dentro, alguém já a usa. Top fora do caminho não tira nada. Não falha: uma chave
    vazia a mais não tem efeito nenhum.
    #>
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [string]$Top = ""
    )

    if ($Top -notlike "HK*:\?*" -or -not "$Path\".StartsWith("$Top\", [StringComparison]::OrdinalIgnoreCase)) { return }

    try {
        $current = $Path

        while ($current.Length -ge $Top.Length) {
            $key = Get-Item -LiteralPath $current -ErrorAction SilentlyContinue

            if ($null -ne $key) {
                if ($key.ValueCount -gt 0 -or $key.SubKeyCount -gt 0) { return }
                Remove-Item -LiteralPath $current -Force -ErrorAction Stop
            }

            $current = $current.Substring(0, $current.LastIndexOf([char]'\'))
        }
    }
    catch {
        Write-Verbose "Chave vazia ${Path}: $($_.Exception.Message)"
    }
}


function Test-WinForgeRegistryKey {
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    return [bool](Test-Path -LiteralPath $Path -PathType Container)
}


function Set-WinForgeRegistryKeyDefault {
    # Cria a chave (e as de cima) e define o valor padrão dela como texto.
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [string]$Value = ""
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        [void](New-Item -Path $Path -Force -ErrorAction Stop)
    }

    Set-ItemProperty -LiteralPath $Path -Name "(default)" -Value $Value -ErrorAction Stop
}


function Remove-WinForgeRegistryKey {
    # Remove a chave com tudo o que há dentro; com -OnlyIfEmpty, só se não tiver subchaves nem valores. Chave ausente não
    # é erro.
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [switch]$OnlyIfEmpty
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    if ($OnlyIfEmpty) {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        $hasValues = @($key.GetValueNames() | Where-Object { -not [string]::IsNullOrEmpty($_) }).Count -gt 0

        if ($hasValues -or $key.SubKeyCount -gt 0) {
            return
        }
    }

    Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
}


# ---------------------------------------------------------------------------
# O arquivo que um comando ou uma entrada do registro aponta, e se ele ainda existe
# ---------------------------------------------------------------------------

function Get-WinForgeWow64PathVariants {
    <#
    Onde um caminho gravado por um programa de 32 bits fica de fato num Windows de 64 bits. Para ele, System32 é a pasta
    SysWOW64, Sysnative é a System32 de verdade e Arquivos de Programas (também %ProgramFiles% e %CommonProgramFiles%) é
    "Program Files (x86)". Devolve só os caminhos traduzidos (sem o original); vazio quando nenhuma tradução se aplica.
    #>
    param (
        [AllowEmptyString()][string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { return @() }

    $expanded = [Environment]::ExpandEnvironmentVariables($Path.Trim().Trim('"'))
    $pairs = @()

    $windows = $(if (-not [string]::IsNullOrWhiteSpace($env:WINDIR)) { $env:WINDIR } else { $env:SystemRoot })

    if (-not [string]::IsNullOrWhiteSpace($windows)) {
        $windows = $windows.TrimEnd('\')
        $pairs += , @("$windows\System32", "$windows\SysWOW64")
        $pairs += , @("$windows\Sysnative", "$windows\System32")
    }

    # ProgramW6432 é sempre a pasta de 64 bits, mesmo quando ProgramFiles já foi traduzida para a de 32.
    $programFiles = $(if (-not [string]::IsNullOrWhiteSpace($env:ProgramW6432)) { $env:ProgramW6432 } else { $env:ProgramFiles })
    $programFilesX86 = ${env:ProgramFiles(x86)}

    if (-not [string]::IsNullOrWhiteSpace($programFiles) -and -not [string]::IsNullOrWhiteSpace($programFilesX86) -and
        -not [string]::Equals($programFiles.TrimEnd('\'), $programFilesX86.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) {
        $pairs += , @($programFiles.TrimEnd('\'), $programFilesX86.TrimEnd('\'))
    }

    $variants = @()

    foreach ($pair in $pairs) {
        $from = [string]$pair[0]

        if ($expanded.StartsWith($from + "\", [StringComparison]::OrdinalIgnoreCase)) {
            $variants += ([string]$pair[1] + $expanded.Substring($from.Length))
        }
    }

    return @($variants)
}


function Test-WinForgeLocalPathMissing {
    <#
    Verdadeiro só quando o caminho é um arquivo local (C:\...) numa unidade que o Windows vê como disco fixo e o arquivo
    não existe. Caminho de rede, de uma unidade que não está ligada ou que não é disco fixo (pendrive, cartão, DVD,
    unidade de rede mapeada: a letra pode ser hoje de outro aparelho, e a pasta de rede pode só estar fora do ar) ou que
    não dá para entender (aspas e argumentos no meio, caracteres que um caminho não tem) fica como "não sei": falso.
    Um HD externo USB costuma aparecer como disco fixo: desconectado, a letra some e o caminho fica como "não sei"; com
    outro disco na mesma letra, não há como distinguir.
    O caminho pode ter sido gravado por um programa de 32 bits: só falta quando não existe nem como está escrito nem na
    tradução de 32 bits (Get-WinForgeWow64PathVariants). Sem isso, um arquivo que um instalador de 32 bits pôs em
    System32, e que está na verdade em SysWOW64, pareceria apagado.
    #>
    param (
        [AllowEmptyString()][string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }

    $expanded = [Environment]::ExpandEnvironmentVariables($Path.Trim().Trim('"'))

    if ($expanded -notmatch '^[A-Za-z]:\\') { return $false }
    if ($expanded -match '[%"<>|*?]' -or $expanded.IndexOf([char]':', 2) -ge 0) { return $false }

    $drive = $expanded.Substring(0, 3)

    if ((Get-WinForgeDriveType -Root $drive) -ne "Fixed") { return $false }
    if (-not (Test-Path -LiteralPath $drive -PathType Container)) { return $false }

    if (Test-Path -LiteralPath $expanded) { return $false }

    foreach ($variant in @(Get-WinForgeWow64PathVariants -Path $expanded)) {
        if (Test-Path -LiteralPath $variant) { return $false }
    }

    return $true
}


function Test-WinForgeRegistryViewMismatch {
    # Verdadeiro quando o WinForge roda num PowerShell de 32 bits num Windows de 64 bits: aí o Windows troca, por baixo,
    # o registro (SOFTWARE vira WOW6432Node) e as pastas do sistema (System32 vira SysWOW64), e a busca do que aponta para
    # um arquivo que não existe olharia as chaves e os arquivos errados.
    return ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess)
}


function Get-WinForgeRegistryViewMismatchText {
    return (Get-WinForgeText 'o WinForge está aberto num PowerShell de 32 bits, que enxerga outra parte do registro e das pastas do sistema; feche e abra de novo pelo atalho do WinForge')
}


function Get-WinForgeCommandTargetPath {
    <#
    O arquivo que uma linha de comando executa: "C:\App\app.exe" --min, C:\App\app.exe /x ou rundll32.exe C:\x.dll,Entry
    (aí, a DLL). Devolve "" quando não dá para saber (sem caminho completo, msiexec, comandos do sistema).
    #>
    param (
        [AllowEmptyString()][string]$Command
    )

    $text = ([string]$Command).Trim()

    if ([string]::IsNullOrWhiteSpace($text)) { return "" }

    if ($text.StartsWith('"', [StringComparison]::Ordinal)) {
        $close = $text.IndexOf([char]'"', 1)
        if ($close -lt 2) { return "" }
        $target = $text.Substring(1, $close - 1)
        $rest = $text.Substring($close + 1).Trim()
    }
    else {
        $match = [regex]::Match($text, '^(.+?\.(exe|com|bat|cmd))(\s|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if (-not $match.Success) { return "" }
        $target = $match.Groups[1].Value
        $rest = $text.Substring($match.Length).Trim()
    }

    if ([IO.Path]::GetFileName($target) -ieq "rundll32.exe" -or $target -ieq "rundll32") {
        $dll = ($rest -split ',', 2)[0].Trim().Trim('"')
        return $(if ($dll -match '^[A-Za-z]:\\|^%') { $dll } else { "" })
    }

    if ($target -notmatch '^[A-Za-z]:\\|^%') { return "" }

    return $target
}


# ---------------------------------------------------------------------------
# Formatação
# ---------------------------------------------------------------------------

# Os números do WinForge saem como no português do Brasil (vírgula decimal), qualquer que seja o idioma do Windows: o
# texto em volta é sempre em português. Sem isto, o PowerShell escreve "8.23 GB" ao montar um texto com "$(...)".
# Montado na primeira vez que é usado (Get-WinForgeNumberFormat).
$script:WinForgeNumberFormat = $null


function Get-WinForgeNumberFormat {
    # Os separadores do idioma do WinForge: vírgula decimal e ponto de milhar em português e espanhol ("4,5", "12.345");
    # ponto decimal e vírgula de milhar em inglês ("4.5", "12,345").
    if ($null -eq $script:WinForgeNumberFormat) {
        $format = [System.Globalization.NumberFormatInfo]::InvariantInfo.Clone()

        if ((Get-WinForgeLanguage) -eq "en") {
            $format.NumberDecimalSeparator = "."
            $format.NumberGroupSeparator = ","
        }
        else {
            $format.NumberDecimalSeparator = ","
            $format.NumberGroupSeparator = "."
        }

        $script:WinForgeNumberFormat = $format
    }

    return $script:WinForgeNumberFormat
}


function Format-WinForgeBytes {
    <#
    Texto legível para tamanhos, como o Explorador mostra: três algarismos significativos e vírgula decimal ("8,23 GB",
    "47,6 GB", "476 GB", "1,5 GB"). Valores nulos, inválidos ou <= 0 viram $ZeroText.
    #>
    param (
        [object]$Bytes,
        [string]$ZeroText = "0 B"
    )

    try {
        $value = [double]$Bytes
    }
    catch {
        return $ZeroText
    }

    if ([double]::IsNaN($value) -or [double]::IsInfinity($value) -or $value -le 0) {
        return $ZeroText
    }

    $units = @("B", "KB", "MB", "GB", "TB", "PB")
    $index = 0

    while ($value -ge 1024 -and $index -lt ($units.Count - 1)) {
        $value = $value / 1024
        $index++
    }

    if ($index -eq 0) {
        return "$([Math]::Round($value, 0)) B"
    }

    # Duas casas abaixo de 10, uma abaixo de 100, nenhuma daí para cima. O arredondamento pode cruzar a faixa (9,996 vira
    # 10,00): a conta é refeita com uma casa a menos. E 1023,7 KB arredondaria para "1024 KB": vira "1 MB".
    $digits = $(if ($value -lt 10) { 2 } elseif ($value -lt 100) { 1 } else { 0 })
    $rounded = [Math]::Round($value, $digits)

    if ($digits -gt 0 -and $rounded -ge [Math]::Pow(10, 3 - $digits)) {
        $digits--
        $rounded = [Math]::Round($value, $digits)
    }

    if ($rounded -ge 1024 -and $index -lt ($units.Count - 1)) {
        $index++
        $digits = 2
        $rounded = [Math]::Round($value / 1024, $digits)
    }

    $pattern = $(if ($digits -gt 0) { "0." + ("#" * $digits) } else { "0" })

    return "$($rounded.ToString($pattern, (Get-WinForgeNumberFormat))) $($units[$index])"
}


function Format-WinForgeNumber {
    # "12.345", "4,5", "3,69": um número com os separadores do português do Brasil, até $Decimals casas (zeros à direita
    # somem). Montar o texto com "$(...)" escreveria "4.5" e "12345".
    param (
        [Parameter(Mandatory)][double]$Value,
        [ValidateRange(0, 6)][int]$Decimals = 0
    )

    $pattern = "#,##0" + $(if ($Decimals -gt 0) { "." + ("#" * $Decimals) } else { "" })

    return $Value.ToString($pattern, (Get-WinForgeNumberFormat))
}


function Format-WinForgeDateTime {
    # "21/10/2026 21:40" (ou outro padrão, como "dd/MM"), sempre com barras e dois pontos: num padrão de data, "/" e ":"
    # viram os separadores do idioma do Windows (pontos no alemão, por exemplo), e o texto em volta é o do WinForge. O
    # padrão é traduzido como um texto da interface ("dd/MM/yyyy" vira "MM/dd/yyyy" em inglês), e os nomes (AM/PM) são
    # os da cultura invariante.
    param (
        [Parameter(Mandatory)][datetime]$When,
        [string]$Pattern = "dd/MM/yyyy HH:mm"
    )

    return $When.ToString((Get-WinForgeText $Pattern), [System.Globalization.CultureInfo]::InvariantCulture)
}


function Format-WinForgeCount {
    # "1 etapa", "3 etapas", "0 etapas", "12.345 itens": a quantidade (com o separador de milhar do português) e a palavra
    # no singular ou no plural certo, em vez de "etapa(s)".
    param (
        [Parameter(Mandatory)][int]$Count,
        [Parameter(Mandatory)][string]$One,
        [Parameter(Mandatory)][string]$Many
    )

    return "$(Format-WinForgeNumber -Value $Count) $(if ($Count -eq 1) { $One } else { $Many })"
}


function ConvertTo-WinForgeHeadline {
    # A primeira letra em maiúscula, para um texto curto virar o título da faixa ("antivírus desligado" -> "Antivírus
    # desligado") ou o começo de uma frase. Pela regra invariante, e não pela do idioma do Windows (num Windows em turco, o
    # "i" viraria "İ"). Um texto vazio continua vazio. Fica no Core porque todas as páginas a usam.
    param ([AllowEmptyString()][string]$Text)

    $value = ([string]$Text).Trim()
    if ($value.Length -eq 0) { return "" }

    return $value.Substring(0, 1).ToUpperInvariant() + $value.Substring(1)
}


function Join-WinForgeList {
    # "C:", "C: e D:", "C:, D: e E:": uma enumeração como se escreve no idioma do WinForge ("C: and D:", "C: y D:"). Em
    # espanhol, o "y" vira "e" antes de palavra com som de i ("Chrome e Internet Explorer").
    param (
        [AllowEmptyCollection()][string[]]$Items = @()
    )

    $list = @($Items | Where-Object { -not [string]::IsNullOrEmpty($_) })

    if ($list.Count -le 1) { return ($list -join "") }

    $head = $list[0..($list.Count - 2)] -join ", "
    $last = $list[$list.Count - 1]

    if ((Get-WinForgeLanguage) -eq "es" -and $last -match '^(?i)h?[ií](?![aeoáéó])') { return "$head e $last" }

    return (Get-WinForgeText '{0} e {1}' "$head" "$last")
}


function Join-WinForgeShortList {
    # Como Join-WinForgeList, mas curta para caber na faixa de resultado: até Limit nomes, todos; com mais, os três
    # primeiros e quantos faltam ("Git, VLC, Zoom e mais 4").
    param (
        [AllowEmptyCollection()][string[]]$Items = @(),
        [ValidateRange(4, 100)][int]$Limit = 4
    )

    $list = @($Items | Where-Object { -not [string]::IsNullOrEmpty($_) })

    if ($list.Count -le $Limit) { return (Join-WinForgeList -Items $list) }

    return (Get-WinForgeText '{0} e mais {1}' "$($list[0..2] -join ', ')" "$(Format-WinForgeNumber -Value ($list.Count - 3))")
}


function Get-WinForgeSelectionQuestion {
    # A confirmação de uma lista marcada: "Remover Clipchamp?", "Remover Clipchamp e Mapas?" (até três nomes, que a janela
    # mostra na própria pergunta) ou "Remover os 5 aplicativos marcados?". Many é a palavra no plural, masculina.
    param (
        [Parameter(Mandatory)][string]$Verb,
        [Parameter(Mandatory)][string[]]$Names,
        [Parameter(Mandatory)][string]$Many,
        [int]$Limit = 3
    )

    if ($Names.Count -le $Limit) {
        return (Get-WinForgeText '{0} {1}?' "$Verb" "$(Join-WinForgeList -Items $Names)")
    }

    return (Get-WinForgeText '{0} os {1} {2} marcados?' "$Verb" "$($Names.Count)" "$Many")
}


function Get-WinForgeErrorCode {
    <#
    O código de um erro do Windows, como "0x80073CFA": o primeiro que aparece na mensagem ou, na falta dele, o HResult da
    exceção. Os HResult genéricos do .NET e do PowerShell (0x80131500, 0x80131501, 0x80131509, 0x80131600) não dizem nada
    sobre a causa e ficam de fora. Vazio quando não há código.
    #>
    param (
        [string]$Message,
        [int]$HResult = 0
    )

    $match = [regex]::Match([string]$Message, '0x[0-9A-Fa-f]{8}')

    if ($match.Success) {
        return "0x" + $match.Value.Substring(2).ToUpperInvariant()
    }

    if ($HResult -lt 0 -and $HResult -notin @(-2146233088, -2146233087, -2146233079, -2146232832)) {
        return ("0x{0:X8}" -f $HResult)
    }

    return ""
}


function Format-WinForgeRelativeTime {
    # "há 3 dias", "há 2 horas", "agora há pouco": mostra quando algo aconteceu sem obrigar a pessoa a fazer a conta.
    # Um horário até um dia no futuro (fuso, relógio um pouco adiantado) conta como "agora há pouco"; mais que isso, a data
    # foi gravada com o relógio errado, e o texto diz "com data no futuro" em vez de fingir que foi agora.
    param (
        [Parameter(Mandatory)]
        [datetime]$When,

        [datetime]$Now = (Get-Date)
    )

    $span = $Now - $When

    if ($span.TotalDays -le -1) { return (Get-WinForgeText 'com data no futuro') }

    if ($span.TotalMinutes -lt 1) { return (Get-WinForgeText 'agora há pouco') }

    if ($span.TotalHours -lt 1) {
        $amount = [int][Math]::Floor($span.TotalMinutes)
        $unit = @((Get-WinForgeText 'minuto'), (Get-WinForgeText 'minutos'))
    }
    elseif ($span.TotalDays -lt 1) {
        $amount = [int][Math]::Floor($span.TotalHours)
        $unit = @((Get-WinForgeText 'hora'), (Get-WinForgeText 'horas'))
    }
    elseif ($span.TotalDays -lt 30) {
        $amount = [int][Math]::Floor($span.TotalDays)
        $unit = @((Get-WinForgeText 'dia'), (Get-WinForgeText 'dias'))
    }
    elseif ($span.TotalDays -lt 365) {
        $amount = [int][Math]::Floor($span.TotalDays / 30)
        $unit = @((Get-WinForgeText 'mês'), (Get-WinForgeText 'meses'))
    }
    else {
        $amount = [int][Math]::Floor($span.TotalDays / 365)
        $unit = @((Get-WinForgeText 'ano'), (Get-WinForgeText 'anos'))
    }

    $word = if ($amount -eq 1) { $unit[0] } else { $unit[1] }

    return (Get-WinForgeText 'há {0} {1}' "$amount" "$word")
}


function Format-WinForgeDuration {
    param (
        [TimeSpan]$Span
    )

    # O relógio pode ser ajustado durante uma etapa longa; duração negativa não faz sentido.
    if ($Span.Ticks -lt 0) { $Span = [TimeSpan]::Zero }

    # Arredondada antes de escolher o formato: 59,6 segundos é "1min 00s", e não "60s".
    $Span = [TimeSpan]::FromSeconds([Math]::Round($Span.TotalSeconds))

    if ($Span.TotalHours -ge 1) { return ("{0}h {1:00}min" -f [int][Math]::Floor($Span.TotalHours), $Span.Minutes) }
    if ($Span.TotalMinutes -ge 1) { return ("{0}min {1:00}s" -f [int][Math]::Floor($Span.TotalMinutes), $Span.Seconds) }
    return ("{0}s" -f [int]$Span.TotalSeconds)
}


# Quanto tempo esta sessão já esperou uma resposta no menu de texto (Add-WinForgeWaitedTime).
$script:WinForgeWaited = [TimeSpan]::Zero


function Add-WinForgeWaitedTime {
    param ([TimeSpan]$Span)

    $script:WinForgeWaited += $Span
}


function Get-WinForgeWaitedTime {
    <#
    Quanto tempo esta sessão já passou esperando a pessoa responder: as perguntas da janela (GuiUI.Waited, em
    GuiHost.psm1) e as do menu de texto. As durações do Otimizar o descontam, como o relógio da ação: a pessoa pode
    responder a última pergunta horas depois, e o PC não trabalhou esse tempo.
    #>
    $waited = $script:WinForgeWaited
    $window = Get-Variable -Name WinForgeGuiHost -Scope Global -ValueOnly -ErrorAction SilentlyContinue

    if ($null -ne $window) {
        try { $waited += [TimeSpan]$window.GuiUI.Waited } catch { Write-Verbose "Sem o tempo das perguntas da janela: $($_.Exception.Message)" }
    }

    return $waited
}


# ---------------------------------------------------------------------------
# Seleção por números ("1,3,5-7")
# ---------------------------------------------------------------------------

function ConvertTo-WinForgeSelectionIndexes {
    # Aceita "1,3,5", "1 3 5", "2-4" e combinações ("1, 3-5"). Vírgula, ponto e vírgula e espaço separam itens.
    # Lança erro com mensagem clara se algo for inválido. Os limites são validados antes de expandir intervalos,
    # para que "1-999999999" não consuma memória. Só dígitos 0-9: [int] não converte dígitos de outros alfabetos.
    param (
        [string]$InputText,
        [int]$Maximum
    )

    if ([string]::IsNullOrWhiteSpace($InputText)) {
        return @()
    }

    if ($Maximum -lt 1) {
        throw (Get-WinForgeText 'Não há itens para escolher.')
    }

    # "3 - 5" vira "3-5" antes de separar por espaços.
    $normalized = [regex]::Replace($InputText, "\s*-\s*", "-")
    $segments = @($normalized -split "[,;\s]+" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

    if ($segments.Count -eq 0) {
        return @()
    }

    $indexes = New-Object System.Collections.Generic.List[int]

    foreach ($part in $segments) {
        if ($part -match "^([0-9]{1,9})-([0-9]{1,9})$") {
            $first = [int]$Matches[1]
            $last = [int]$Matches[2]

            if ($first -gt $last) {
                throw (Get-WinForgeText 'O intervalo ''{0}'' está invertido.' "$part")
            }

            $values = @($first, $last)
            $expand = $true
        }
        elseif ($part -match "^[0-9]{1,9}$") {
            $values = @([int]$part)
            $expand = $false
        }
        else {
            throw (Get-WinForgeText '''{0}'' não é um número nem um intervalo válido.' "$part")
        }

        foreach ($value in $values) {
            if ($value -lt 1 -or $value -gt $Maximum) {
                throw (Get-WinForgeText 'O número {0} está fora da lista (1 a {1}).' "$value" "$Maximum")
            }
        }

        if ($expand) {
            $values = $values[0]..$values[1]
        }

        foreach ($value in $values) {
            if (-not $indexes.Contains($value)) {
                $indexes.Add($value)
            }
        }
    }

    return @($indexes)
}


# ---------------------------------------------------------------------------
# Programas nativos
# ---------------------------------------------------------------------------

function Invoke-WinForgeNative {
    <#
    Executa um programa nativo mostrando a saída na tela e sem devolver linhas ao pipeline.
    Na interface gráfica não há console visível: stdout e stderr são capturados e escritos linha a linha,
    na ordem em que chegam. Lança erro se o código de saída for diferente de zero (exceto com -IgnoreExitCode).
    Com -PassThru devolve o código de saída.
    #>
    param (
        [Parameter(Mandatory)]
        [string]$FilePath,

        [string[]]$Arguments = @(),

        [switch]$IgnoreExitCode,

        [switch]$PassThru
    )

    # Um programa que não existe não pode parecer um sucesso: com $ErrorActionPreference = Continue (o padrão da janela
    # e do console), o "não reconhecido" do PowerShell não interrompe a função e o código de saída ficaria 0.
    if ($null -eq (Get-Command -Name $FilePath -ErrorAction SilentlyContinue)) {
        throw (Get-WinForgeText 'O programa ''{0}'' não foi encontrado neste PC.' "$FilePath")
    }

    # Sem isto, o código de uma chamada anterior pareceria ser o deste programa se ele nem chegasse a definir um.
    $global:LASTEXITCODE = 0

    if (Test-WinForgeGuiMode) {
        # Ferramentas que gravam em UTF-16 (SFC) deixam caracteres nulos entre as letras; eles são removidos.
        $progress = @{ Last = -1.0 }

        & $FilePath @Arguments 2>&1 | ForEach-Object {
            $line = ([string]$_) -replace "`0", ""

            if (Test-WinForgeEchoLine -Line $line -State $progress) { Write-Host $line }
        }
    }
    else {
        & $FilePath @Arguments | Out-Host
    }

    $exitCode = $LASTEXITCODE

    if (-not $IgnoreExitCode -and $null -ne $exitCode -and $exitCode -ne 0) {
        throw (Get-WinForgeText 'Comando ''{0} {1}'' finalizou com código {2}.' "$FilePath" "$($Arguments -join ' ')" "$exitCode")
    }

    if ($PassThru) {
        return $exitCode
    }
}


function Invoke-WinForgeWatchedNative {
    <#
    Executa um programa nativo, como Invoke-WinForgeNative, sem ficar preso a ele: o programa roda em segundo plano
    (Start-WinForgeInBackground), a saída aparece enquanto chega e, a cada segundo, -Watch diz se ainda vale esperar. É para
    o que abre outros programas e só termina quando eles fecham: o winget espera o desinstalador do programa, e o de um
    jogo pode ser o próprio iniciador, que continua aberto depois de remover o jogo.
    Watch recebe um hashtable com Seconds (desde o começo), QuietSeconds (desde a última linha da saída que diz algo) e
    RootId (o processo de quem o programa é filho), e devolve vazio para continuar ou uma palavra, que volta em Verdict: a
    espera termina ali, só o programa é encerrado, e o que ele abriu continua como está.
    Devolve ExitCode ($null quando a espera terminou antes do programa), Lines e Verdict (vazio quando o programa
    terminou). -Quiet: a saída não aparece na tela. O Parar interrompe a espera. Um programa que não existe ou não abre
    lança o motivo.
    #>
    param (
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$Arguments = @(),
        [scriptblock]$Watch = $null,
        [switch]$Quiet
    )

    if ($null -eq (Get-Command -Name $FilePath -ErrorAction SilentlyContinue)) {
        throw (Get-WinForgeText 'O programa ''{0}'' não foi encontrado neste PC.' "$FilePath")
    }

    $queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    $lines = New-Object System.Collections.Generic.List[string]
    $echo = @{ Last = -1.0 }
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $silence = [System.Diagnostics.Stopwatch]::StartNew()
    $checked = [System.Diagnostics.Stopwatch]::StartNew()
    $verdict = ""
    $exitCode = $null
    $started = Get-Date

    $task = Start-WinForgeInBackground -ArgumentList @($FilePath, [string[]]$Arguments, $queue) -ScriptBlock {
        param ([string]$program, [string[]]$with, $written)

        $global:LASTEXITCODE = 0

        & $program @with 2>&1 | ForEach-Object { $written.Enqueue((([string]$_) -replace "`0", "")) }

        $LASTEXITCODE
    }

    $show = {
        $line = ""

        while ($queue.TryDequeue([ref]$line)) {
            $lines.Add($line)
            if (-not (Test-WinForgeEchoLine -Line $line -State $echo)) { continue }

            if (-not [string]::IsNullOrWhiteSpace($line)) { $silence.Restart() }
            if (-not $Quiet) { Write-Host $line }
        }
    }

    try {
        while (-not $task.Handle.AsyncWaitHandle.WaitOne(200)) {
            . $show

            if ($null -eq $Watch -or $checked.ElapsedMilliseconds -lt 1000) { continue }

            $checked.Restart()
            $verdict = [string](& $Watch @{ Seconds = $clock.Elapsed.TotalSeconds; QuietSeconds = $silence.Elapsed.TotalSeconds; RootId = $PID })
            if ($verdict) { break }
        }

        if (-not $verdict) {
            $received = Receive-WinForgeInBackground -Task $task -TimeoutSeconds 86400
            . $show

            if (-not $received.Completed) { throw $(if ($received.Error) { [string]$received.Error } else { (Get-WinForgeText 'O programa ''{0}'' não abriu.' "$FilePath") }) }

            $exitCode = [int](@($received.Output | Where-Object { $null -ne $_ }) | Select-Object -Last 1)
            $global:LASTEXITCODE = $exitCode
        }
    }
    finally {
        # Largado no meio (o veredito, o Parar, um erro): só o programa é encerrado. O que ele abriu fica com quem parou a
        # espera (o Parar da janela encerra a árvore; um desinstalador esperando a pessoa continua aberto).
        if (-not $task.Done) {
            Stop-WinForgeInBackground -Task $task
            Stop-WinForgeStartedTool -FilePath $FilePath -Since $started
        }
    }

    return [PSCustomObject]@{ ExitCode = $exitCode; Lines = @($lines); Verdict = $verdict }
}


function Stop-WinForgeStartedTool {
    # Encerra um programa que um processo abriu (RootId; o padrão é este WinForge), sem tocar no que ele abriu: os filhos
    # diretos com o nome dele, abertos de Since em diante.
    param (
        [Parameter(Mandatory)][string]$FilePath,
        [datetime]$Since = [datetime]::MinValue,
        [int]$RootId = $PID
    )

    $file = "$([System.IO.Path]::GetFileNameWithoutExtension($FilePath)).exe"
    $from = $(if ($Since -gt [datetime]::MinValue) { $Since.AddSeconds(-2) } else { $Since })
    $mine = @(Get-WinForgeProcessRow | Where-Object { [int]$_.ParentProcessId -eq $RootId -and [string]$_.Name -eq $file -and ($null -eq $_.CreationDate -or [datetime]$_.CreationDate -ge $from) })

    if ($mine.Count -gt 0) { [void](Stop-WinForgeChildTools -Processes $mine) }
}


function Get-WinForgeProgressPercent {
    <#
    O percentual de uma linha de progresso do DISM ("[====    25.0%    ====]"), do SFC ("Verification 25% complete."
    / "Verificação 25% concluída." / "Se completó la comprobación de 25%.") ou do winget ("  ████▒▒▒▒  40%" e
    "  ████▒▒▒▒  512 KB / 1.50 MB"), do CHKDSK ("Progress: 39235 of 1994752 done; Stage:  1%; Total:  1%; ETA: ...",
    em qualquer idioma: vale o percentual do estágio) ou do defrag ("Retrim:  77% complete..."), ou $null quando a linha é
    outra coisa. Reconhece só esses formatos: o que não for reconhecido continua aparecendo inteiro.
    #>
    param ([string]$Line)

    if ([string]::IsNullOrEmpty($Line)) { return $null }

    $number = $null

    if ($Line -match '^\s*\[[=\s]*([0-9]{1,3}(?:[.,][0-9]+)?)%[=\s]*\]\s*$') {
        $number = $Matches[1]
    }
    elseif ($Line -match '^\s*[^0-9%]{1,60}?([0-9]{1,3})%\s+(?:complete|completo|conclu[^\s.]*|done)\.{0,3}\s*$') {
        $number = $Matches[1]
    }
    elseif ($Line -match '^\s*[^\s:;]{1,20}:\s*[0-9]+\s+\S+\s+[0-9]+\s+[^;:%]{1,30};\s*[^;:%]{1,30}:\s*([0-9]{1,3})%;\s*[^;:%]{1,30}:\s*[0-9]{1,3}%;') {
        $number = $Matches[1]
    }
    elseif ($Line -match '^\s*Se complet\S*\s+la\s+comprobaci\S*\s+de\s+([0-9]{1,3})\s?%\.?\s*$') {
        # O SFC em espanhol: "Se completó la comprobación de 25%."
        $number = $Matches[1]
    }
    elseif ($Line -match '^[\s\x08]*[\u2588\u2593\u2592\u2591]+[\s\x08]+([0-9]{1,3})%\s*$') {
        $number = $Matches[1]
    }
    elseif ($Line -match '^[\s\x08]*[\u2588\u2593\u2592\u2591]+[\s\x08]+([0-9]+(?:[.,][0-9]+)?)\s*(B|KB|MB|GB)\s*/\s*([0-9]+(?:[.,][0-9]+)?)\s*(B|KB|MB|GB)\s*$') {
        # Download do winget: tamanho baixado / tamanho total.
        $units = @{ B = 1.0; KB = 1024.0; MB = 1048576.0; GB = 1073741824.0 }
        $culture = [System.Globalization.CultureInfo]::InvariantCulture
        $done = [double]::Parse(($Matches[1] -replace ',', '.'), $culture) * $units[$Matches[2].ToUpperInvariant()]
        $total = [double]::Parse(($Matches[3] -replace ',', '.'), $culture) * $units[$Matches[4].ToUpperInvariant()]

        if ($total -le 0) { return $null }

        return [math]::Min(100.0, [math]::Round($done / $total * 100, 1))
    }

    if ($null -eq $number) { return $null }

    $value = [double]::Parse(($number -replace ',', '.'), [System.Globalization.CultureInfo]::InvariantCulture)

    if ($value -gt 100) { return $null }

    return $value
}


function Test-WinForgeProgressStepShown {
    # Barras de progresso chegam uma linha por atualização (dezenas por etapa). Na tela basta uma a cada 10 pontos:
    # a primeira, o 100% e a de uma nova etapa (quando o percentual volta a baixar). Last guarda a última exibida.
    param (
        [Parameter(Mandatory)]
        [double]$Percent,

        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $last = [double]$State.Last

    $show = ($last -lt 0) -or ($Percent -lt $last) -or ($Percent -ge ($last + 10)) -or ($Percent -ge 100 -and $last -lt 100)

    if ($show) { $State.Last = $Percent }

    return $show
}


function Test-WinForgeEchoLine {
    <#
    Se uma linha da saída de um programa aparece na tela. Os quadros do indicador de espera do winget ("-", "\", "|", "/")
    nunca aparecem; barras de progresso aparecem uma a cada 10 pontos (Test-WinForgeProgressStepShown); uma linha em branco,
    só a primeira depois de um texto; o resto sempre. O DISM escreve uma linha em branco junto de cada percentual, e sem os
    percentuais, que são resumidos, elas chegavam às dezenas: os detalhes técnicos, que acompanham o fim da saída, ficavam
    vazios por minutos.
    State é o mesmo @{ Last = -1.0 } durante toda a execução do programa. Above guarda o que veio antes desta linha.
    #>
    param (
        [string]$Line,

        [Parameter(Mandatory)]
        [hashtable]$State
    )

    # Os quadros do indicador são curtos; as linhas de verdade quase nunca.
    if ($Line.Length -le 8 -and $Line -match '^[\s\x08]*[-\\|/][\s\x08]*$') { return $false }

    if ([string]::IsNullOrWhiteSpace($Line)) {
        if ($State["Above"] -in @("Blank", "Progress")) { return $false }

        $State["Above"] = "Blank"
        return $true
    }

    $percent = $null

    # A maioria das linhas não tem "%" nem " / ": nem chama o reconhecedor.
    if ($Line.Contains("%") -or $Line.Contains(" / ")) { $percent = Get-WinForgeProgressPercent -Line $Line }

    $State["Above"] = $(if ($null -eq $percent) { "Text" } else { "Progress" })

    if ($null -eq $percent) { return $true }

    return (Test-WinForgeProgressStepShown -Percent $percent -State $State)
}


function Invoke-WinForgeCapture {
    <#
    Executa um programa nativo e devolve ExitCode, Lines e Text. Com -Echo as linhas também aparecem na tela
    enquanto chegam, o que evita uma janela parada durante comandos demorados (CHKDSK, DISM). Linhas e Text trazem
    tudo; só a tela resume as barras de progresso (Test-WinForgeProgressStepShown).
    Com -ProgressActivity, o percentual das linhas de progresso (DISM, SFC: Get-WinForgeProgressPercent) vai também para
    a barra de progresso (na janela, a barra enche e o texto ao lado diz "62% · ..."), a cada ponto inteiro.
    #>
    param (
        [Parameter(Mandatory)]
        [string]$FilePath,

        [string[]]$Arguments = @(),

        [switch]$Echo,

        [string]$ProgressActivity = "",

        # O que vem depois do percentual no texto da barra.
        [string]$ProgressStatus = (Get-WinForgeText 'não feche o WinForge até terminar')
    )

    $lines = New-Object System.Collections.Generic.List[string]
    $progress = @{ Last = -1.0; Bar = -1 }

    # Um programa que não existe não pode parecer um sucesso: com $ErrorActionPreference = Continue (o padrão da janela
    # e do console), o "não reconhecido" do PowerShell não interrompe a função e o código de saída ficaria 0.
    if ($null -eq (Get-Command -Name $FilePath -ErrorAction SilentlyContinue)) {
        throw (Get-WinForgeText 'O programa ''{0}'' não foi encontrado neste PC.' "$FilePath")
    }

    $global:LASTEXITCODE = 0

    & $FilePath @Arguments 2>&1 | ForEach-Object {
        $line = ([string]$_) -replace "`0", ""
        $lines.Add($line)

        if ($Echo -and (Test-WinForgeEchoLine -Line $line -State $progress)) {
            Write-Host $line
        }

        if ($ProgressActivity -and ($line.Contains("%") -or $line.Contains(" / "))) {
            $percent = Get-WinForgeProgressPercent -Line $line

            if ($null -ne $percent -and [int][Math]::Floor($percent) -ne [int]$progress.Bar) {
                $progress.Bar = [int][Math]::Floor($percent)
                Write-Progress -Activity $ProgressActivity -Status "$($progress.Bar)% · $ProgressStatus" -PercentComplete $progress.Bar
            }
        }
    }

    return [PSCustomObject]@{
        ExitCode = $LASTEXITCODE
        Lines    = @($lines)
        Text     = ($lines -join "`n")
    }
}


# ---------------------------------------------------------------------------
# As ferramentas que o WinForge abre
# ---------------------------------------------------------------------------

function Get-WinForgeLaunchers {
    <#
    Os iniciadores de jogos que também desinstalam os jogos deles: o "desinstalador" do jogo é o próprio iniciador, com um
    pedido, e ele continua aberto depois de remover o jogo. Quem espera por ele não volta nunca. Files: os programas dele;
    Name: como a pessoa o conhece; Link: o endereço com que o Windows pede a remoção a ele, quando há.
    #>
    return @(
        @{ Name = "Steam"; Files = @("steam.exe"); Link = '^steam://uninstall/[0-9]+$' },
        @{ Name = "Ubisoft Connect"; Files = @("UbisoftConnect.exe", "upc.exe", "Uplay.exe"); Link = '^uplay://uninstall/[0-9]+$' },
        @{ Name = "Riot Client"; Files = @("RiotClientServices.exe"); Link = "" },
        @{ Name = "Epic Games Launcher"; Files = @("EpicGamesLauncher.exe"); Link = "" },
        @{ Name = "Battle.net"; Files = @("Battle.net.exe", "Battle.net Launcher.exe"); Link = "" },
        @{ Name = "GOG GALAXY"; Files = @("GalaxyClient.exe"); Link = "" },
        @{ Name = "EA app"; Files = @("EADesktop.exe", "EALauncher.exe", "Origin.exe"); Link = "" }
    )
}


function Get-WinForgeProcessRow {
    # Os processos do Windows (ProcessId, ParentProcessId, Name, CreationDate), direto dele (WinForge.WindowsReading, em
    # GuiHost.psm1): o Parar é atendido no fio da janela, e com o WMI travado (às vezes, o motivo de a pessoa parar) ela
    # ficaria sem responder. Sem essa leitura (o menu de texto), o Win32_Process; nenhum quando nem ele responde.
    try {
        $rows = [WinForge.WindowsReading]::GetProcesses()
        if (@($rows).Count -gt 0) { return $rows }
    }
    catch {
        Write-Verbose "Processos: $($_.Exception.Message)"
    }

    try {
        return @(Get-CimInstance -ClassName Win32_Process -OperationTimeoutSec 10 -ErrorAction Stop)
    }
    catch {
        return @()
    }
}


function Get-WinForgeDescendantProcesses {
    <#
    Os processos que descendem deste WinForge (os filhos e os filhos deles: o DISM e o DismHost que ele abre, o winget e o
    instalador do programa, o atualizador de um navegador), numa leitura só (Get-WinForgeProcessRow). Fica de fora o conhost: o
    console do próprio WinForge mora num deles, e ele termina sozinho com quem o usa. Fica de fora também o MpCmdRun: depois
    do Parar, é ele que pede ao Windows Defender para cancelar a verificação (fechar a janela nessa hora não pode matar o
    pedido e deixar a verificação rodando por horas). E ficam de fora os iniciadores de jogos (Get-WinForgeLaunchers) e o que
    eles abriram: a Steam que o desinstalador de um jogo abriu é o programa da pessoa, e o Parar não a fecha. Um "filho"
    mais velho que o pai é um número de processo reaproveitado, e não entra. Devolve ProcessId, Name e CreationDate de
    cada um. -Rows: os processos já lidos.
    #>
    param (
        [int]$RootId = $PID,
        [object[]]$Rows = $null
    )

    # O 0 e o 4 são o próprio Windows: a árvore deles é o PC inteiro.
    if ($RootId -le 4) { return @() }

    $all = @(if ($null -ne $Rows) { $Rows } else { Get-WinForgeProcessRow })
    $skip = @("conhost.exe", "MpCmdRun.exe") + @(Get-WinForgeLaunchers | ForEach-Object { $_.Files })
    $byParent = @{}
    $started = @{}

    foreach ($row in $all) {
        $parent = [int]$row.ParentProcessId
        if (-not $byParent.ContainsKey($parent)) { $byParent[$parent] = New-Object System.Collections.ArrayList }
        [void]$byParent[$parent].Add($row)
        $started[[int]$row.ProcessId] = $row.CreationDate
    }

    $found = New-Object System.Collections.ArrayList
    $seen = New-Object 'System.Collections.Generic.HashSet[int]'
    $queue = New-Object 'System.Collections.Generic.Queue[int]'
    [void]$seen.Add($RootId)
    $queue.Enqueue($RootId)

    while ($queue.Count -gt 0) {
        $parentId = $queue.Dequeue()
        if (-not $byParent.ContainsKey($parentId)) { continue }

        foreach ($row in $byParent[$parentId]) {
            $id = [int]$row.ProcessId
            if (-not $seen.Add($id)) { continue }

            $parentStart = $started[$parentId]
            if ($null -ne $parentStart -and $null -ne $row.CreationDate -and [datetime]$row.CreationDate -lt [datetime]$parentStart) { continue }
            if (([string]$row.Name) -in $skip) { continue }

            [void]$found.Add($row)
            $queue.Enqueue($id)
        }
    }

    return @($found)
}


function Stop-WinForgeChildTools {
    <#
    Quando uma ação é interrompida, o que ela iniciou não pode continuar rodando escondido: encerra a árvore de processos
    que descende deste WinForge (Get-WinForgeDescendantProcesses), dos mais novos para os mais velhos, ou a lista dada
    (Processes, lida antes de a ação parar: depois, o DismHost já não tem o DISM como pai). Um processo só é encerrado se
    ainda for o mesmo (a hora de início confere). O serviço que instala as atualizações do Windows não é filho do
    WinForge e termina sozinho o que estiver fazendo. Devolve quantos foram encerrados.
    #>
    param ([object[]]$Processes = $null)

    # Sempre uma lista (sob Set-StrictMode, uma lista vazia que vira $null não tem Count).
    $targets = @(if ($null -ne $Processes) { $Processes } else { Get-WinForgeDescendantProcesses })
    $stopped = 0

    for ($i = $targets.Count - 1; $i -ge 0; $i--) {
        $row = $targets[$i]

        try {
            $process = Get-Process -Id ([int]$row.ProcessId) -ErrorAction Stop

            if ($null -ne $row.CreationDate -and [Math]::Abs(($process.StartTime - [datetime]$row.CreationDate).TotalSeconds) -gt 2) { continue }

            Stop-Process -Id $process.Id -Force -ErrorAction Stop
            $stopped++
        }
        catch {
            continue
        }
    }

    return $stopped
}


# ---------------------------------------------------------------------------
# Exclusão segura
# ---------------------------------------------------------------------------

function Remove-WinForgeItem {
    <#
    Remove um arquivo ou pasta. Atalhos de pasta (junção/link simbólico) são removidos como atalho, sem tocar no
    conteúdo de destino: o Windows PowerShell 5.1 pode seguir o link em Remove-Item -Recurse e apagar o que está fora
    da pasta limpa. Em pastas, apaga o que for possível e lança erro se algum item continuar em uso.
    #>
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop

    if (-not $item.PSIsContainer) {
        if ($item.IsReadOnly) {
            $item.IsReadOnly = $false
        }

        $item.Delete()
        return
    }

    if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
        $item.Delete()
        return
    }

    $failed = $false

    foreach ($child in @($item.EnumerateFileSystemInfos())) {
        try {
            Remove-WinForgeItem -Path $child.FullName
        }
        catch {
            $failed = $true
        }
    }

    if ($failed) {
        throw (Get-WinForgeText 'Há itens em uso em ''{0}''.' "$($item.Name)")
    }

    if (($item.Attributes -band [System.IO.FileAttributes]::ReadOnly) -ne 0) {
        $item.Attributes = $item.Attributes -band (-bnot [System.IO.FileAttributes]::ReadOnly)
    }

    $item.Delete()
}


function Test-WinForgeRealFolder {
    # Se o caminho é uma pasta de verdade, e não um atalho de pasta (junção ou link simbólico) que leva a outro lugar.
    param ([Parameter(Mandatory)][AllowEmptyString()][string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }

    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        return ([bool]$item.PSIsContainer -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0)
    }
    catch {
        return $false
    }
}


function New-WinForgePrivateFolder {
    <#
    Cria uma pasta temporária nova que só os Administradores e o SYSTEM abrem, na pasta Temp do Windows (C:\Windows\Temp),
    e devolve o caminho. É para o que não pode ficar ao alcance dos programas comuns da conta, como as senhas de Wi-Fi
    exportadas em texto. A Temp da conta (%TEMP%) não serve: os programas da conta que rodam sem Administrador leem o que
    está nela, também o que o WinForge elevado grava, e a variável vem do perfil (HKCU\Environment), que eles podem trocar.
    A pasta nasce já com a permissão fechada, sem herança da pasta de cima e sem nenhum instante aberta; o nome é
    aleatório. Quem chama apaga a pasta ao terminar (Remove-WinForgeFolder). Lança erro quando não consegue criá-la.
    #>
    param (
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9-]+$')]
        [string]$Prefix
    )

    # Administradores (S-1-5-32-544) e SYSTEM (S-1-5-18).
    $rules = [ordered]@{ "S-1-5-32-544" = "FullControl"; "S-1-5-18" = "FullControl" }
    $parent = Join-Path (Get-WinForgeWindowsFolder) "Temp"

    for ($attempt = 0; $attempt -lt 3; $attempt++) {
        $path = Join-Path $parent ("{0}-{1}" -f $Prefix, [guid]::NewGuid().ToString("N"))
        if (New-WinForgeSecuredFolder -Path $path -Rules $rules) { return $path }
    }

    throw (Get-WinForgeText 'não foi possível criar uma pasta temporária protegida')
}


function New-WinForgeSecuredFolder {
    <#
    Cria a pasta Path já com a permissão de Rules (SID = direitos, como "S-1-5-18" = "FullControl"), valendo para o que
    ficar dentro dela, sem herança da pasta de cima e sem nenhum instante com outra permissão. Os grupos vão pelo SID: o
    nome deles muda com o idioma do Windows. Uma pasta que já existe não é reaproveitada, porque a permissão dela seria a
    de quem a criou: devolve $false sem mexer nela. Devolve $true quando cria.
    #>
    param (
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Rules
    )

    if (Test-Path -LiteralPath $Path) { return $false }

    $inherit = [System.Security.AccessControl.InheritanceFlags]"ContainerInherit, ObjectInherit"
    $security = New-Object System.Security.AccessControl.DirectorySecurity
    $security.SetAccessRuleProtection($true, $false)

    foreach ($rule in $Rules.GetEnumerator()) {
        $security.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                    (New-Object System.Security.Principal.SecurityIdentifier([string]$rule.Key)),
                    [System.Security.AccessControl.FileSystemRights]([string]$rule.Value),
                    $inherit,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Allow)))
    }

    # O Windows PowerShell 5.1 (.NET Framework) cria com a permissão pelo Directory.CreateDirectory; o PowerShell 7
    # (.NET), pelo FileSystemAclExtensions.Create.
    if ($null -ne [System.IO.Directory].GetMethod("CreateDirectory", [type[]]@([string], [System.Security.AccessControl.DirectorySecurity]))) {
        [void][System.IO.Directory]::CreateDirectory($Path, $security)
    }
    else {
        [System.IO.FileSystemAclExtensions]::Create((New-Object System.IO.DirectoryInfo($Path)), $security)
    }

    return $true
}


function Remove-WinForgeFolder {
    <#
    Apaga uma pasta do próprio WinForge (temporária, de dados, da atualização) com Remove-WinForgeItem: um atalho de pasta
    lá dentro sai como atalho, sem levar o que está do outro lado. O Remove-Item -Recurse do Windows PowerShell 5.1 segue
    junções e apagaria o conteúdo de destino, o que, com o WinForge elevado, alcançaria pastas do sistema. Pasta ausente
    não é erro. Com -Quiet, o que não pôde ser apagado fica para trás sem erro (para limpezas de fim de ação).
    #>
    param (
        [Parameter(Mandatory)][AllowEmptyString()][string]$Path,
        [switch]$Quiet
    )

    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) { return }

    try {
        Remove-WinForgeItem -Path $Path
    }
    catch {
        if (-not $Quiet) { throw }
        Write-Verbose "Pasta não apagada ($Path): $($_.Exception.Message)"
    }
}


function Get-WinForgeCloudOnlyAttributeMask {
    <#
    Os atributos de um arquivo que não está inteiro neste PC (o OneDrive e os outros serviços com arquivos sob demanda):
    Offline (0x1000) e RecallOnDataAccess (0x400000, "not fully present locally"). O tamanho dele é o da nuvem; no disco,
    quase nada; e abri-lo faz o Windows baixá-lo.
    #>
    return [int](0x1000 -bor 0x400000)
}


function Get-WinForgePathStats {
    <#
    Percorre um arquivo ou pasta sem seguir atalhos de pasta (junções e links simbólicos), que poderiam levar a
    outras pastas, a ciclos ou a contar duas vezes o mesmo conteúdo. Devolve Size (bytes), Local (os bytes que estão
    neste disco: sem os arquivos que estão só na nuvem, Get-WinForgeCloudOnlyAttributeMask), Files e Newest (data de
    alteração mais recente). Itens ilegíveis são ignorados: o resultado é uma estimativa.
    -ExcludeShellMetadata ignora desktop.ini e Thumbs.db, que não são conteúdo do usuário.
    A soma fica em variáveis locais, sem chamar um bloco por arquivo: Analisar uso de espaço passa por cada arquivo do
    perfil, e um bloco chamado a cada um, somando nas propriedades de um objeto, deixaria a soma cinco vezes mais lenta.
    #>
    param (
        [string]$Path,
        [switch]$ExcludeShellMetadata
    )

    $size = [int64]0
    $local = [int64]0
    $files = [int64]0
    $newest = [datetime]::MinValue
    $cloudOnly = Get-WinForgeCloudOnlyAttributeMask

    if (-not [string]::IsNullOrWhiteSpace($Path) -and (Test-Path -LiteralPath $Path)) {
        try {
            $root = Get-Item -LiteralPath $Path -Force -ErrorAction Stop

            if (-not $root.PSIsContainer) {
                if (-not ($ExcludeShellMetadata -and ($root.Name -eq "desktop.ini" -or $root.Name -eq "Thumbs.db"))) {
                    $size = [int64]$root.Length
                    if (([int]$root.Attributes -band $cloudOnly) -eq 0) { $local = $size }
                    $files = [int64]1
                    $newest = $root.LastWriteTime
                }
            }
            else {
                $pending = New-Object System.Collections.Generic.Stack[string]
                $pending.Push($root.FullName)

                while ($pending.Count -gt 0) {
                    $current = $pending.Pop()

                    try {
                        foreach ($entry in (New-Object System.IO.DirectoryInfo -ArgumentList $current).EnumerateFileSystemInfos()) {
                            try {
                                if ($entry -is [System.IO.DirectoryInfo]) {
                                    if (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
                                        $pending.Push($entry.FullName)
                                    }

                                    continue
                                }

                                if ($ExcludeShellMetadata -and ($entry.Name -eq "desktop.ini" -or $entry.Name -eq "Thumbs.db")) { continue }

                                $size += $entry.Length
                                if (([int]$entry.Attributes -band $cloudOnly) -eq 0) { $local += $entry.Length }
                                $files++

                                $written = $entry.LastWriteTime
                                if ($written -gt $newest) { $newest = $written }
                            }
                            catch {
                                # Item removido ou inacessível durante a leitura.
                            }
                        }
                    }
                    catch {
                        # Pasta inacessível: segue com as demais.
                    }
                }
            }
        }
        catch {
            # Caminho inacessível: devolve o que foi somado.
        }
    }

    return [PSCustomObject]@{
        Size   = $size
        Local  = $local
        Files  = $files
        Newest = $newest
    }
}


# Quanto um comando do Windows feito sobre o WMI pode esperar a resposta (Invoke-WinForgeCimCommand). Mais que os 15
# segundos das consultas diretas ao WMI: a primeira leitura dos discos pode precisar ligar o serviço de armazenamento, o
# que num HD lento demora, e um prazo curto demais diria "não foi possível ler" num PC só lento. A leitura dos discos
# físicos pelo WMI (Diagnostics.psm1) usa o mesmo número, escrito na chamada.
$script:WinForgeCimTimeoutSec = 60

# Uma leitura do PC inteiro (a verificação rápida, o relatório, o Início) faz dezenas de consultas ao Windows, cada uma com
# o prazo dela. Com o WMI parado, os prazos se somavam: a verificação rápida levava 8 minutos. Depois de duas consultas sem
# resposta, somando um minuto, o parado é o Windows, e não a consulta: as que faltam esperam só o prazo curto, e o que não
# foi lido sai como sempre ("Não foi possível ler"). Num PC só lento, as respostas chegam, e nada muda.
$script:WinForgeReadRun = [PSCustomObject]@{ Active = $false; Silent = 0; Waited = 0.0 }
$script:WinForgeReadRunSec = 60
$script:WinForgeShortReadSec = 5


function Enter-WinForgeReadRun {
    # Começa uma leitura do PC inteiro. Devolve $false dentro de outra (o relatório lê o Início): quem começou é quem termina
    # (Exit-WinForgeReadRun, num finally). -Keep: continua a conta da anterior, como as etapas do Início na janela.
    param ([switch]$Keep)

    if ($script:WinForgeReadRun.Active) { return $false }

    $script:WinForgeReadRun.Active = $true
    if (-not $Keep) { $script:WinForgeReadRun.Silent = 0; $script:WinForgeReadRun.Waited = 0.0 }

    return $true
}


function Exit-WinForgeReadRun {
    $script:WinForgeReadRun.Active = $false
}


function Get-WinForgeReadTimeout {
    # Quanto uma consulta espera: Seconds, o prazo dela, ou o curto quando o Windows já deixou outras sem resposta.
    param ([Parameter(Mandatory)][int]$Seconds)

    $run = $script:WinForgeReadRun
    if (-not $run.Active -or $run.Silent -lt 2 -or $run.Waited -lt $script:WinForgeReadRunSec) { return $Seconds }

    return [Math]::Min($Seconds, $script:WinForgeShortReadSec)
}


function Add-WinForgeSilentRead {
    # Uma consulta que passou do prazo sem resposta, e quanto esperou.
    param ([Parameter(Mandatory)][double]$Waited)

    if (-not $script:WinForgeReadRun.Active) { return }

    $script:WinForgeReadRun.Silent++
    $script:WinForgeReadRun.Waited += $Waited
}


function Read-WinForgeCim {
    # Uma consulta direta ao WMI (Get-CimInstance), com prazo, que entra na conta da leitura do PC inteiro. Um erro sobe como
    # veio.
    param (
        [Parameter(Mandatory)][string]$ClassName,
        [string]$Namespace = "",
        [string]$Filter = "",
        [int]$TimeoutSeconds = 15
    )

    $with = @{ ClassName = $ClassName; OperationTimeoutSec = (Get-WinForgeReadTimeout -Seconds $TimeoutSeconds) }
    if ($Namespace) { $with["Namespace"] = $Namespace }
    if ($Filter) { $with["Filter"] = $Filter }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        return @(Get-CimInstance @with -ErrorAction Stop)
    }
    catch {
        if ($clock.Elapsed.TotalSeconds -ge $with["OperationTimeoutSec"] - 0.5) { Add-WinForgeSilentRead -Waited $clock.Elapsed.TotalSeconds }
        throw
    }
}


function Invoke-WinForgeCimCommand {
    <#
    Um comando do Windows feito sobre o WMI (os dos módulos Defender, NetSecurity, Storage e PnpDevice: Get-MpComputerStatus,
    Get-NetFirewallProfile, Get-Partition, Get-PnpDevice...) com prazo. Esses comandos não têm o -OperationTimeoutSec das
    consultas diretas ao WMI, e um WMI com defeito, um disco morrendo ou o serviço do Defender travado os deixam parados
    sem fim. A consulta roda como um trabalho do próprio processo (-AsJob, que esses comandos têm); passado o prazo, ela é
    largada com um erro, como uma consulta ao WMI sem resposta, e o Parar também a interrompe. Um comando sem -AsJob roda
    direto.
    O Invoke-WinForgeInBackground não serve aqui: num runspace novo, o módulo do comando seria carregado de novo a cada
    consulta, e o resultado voltaria com os tipos daquele runspace, e não com os deste.
    #>
    param (
        [Parameter(Mandatory)][string]$Name,

        [hashtable]$Parameters = @{}
    )

    $command = Get-Command -Name $Name -ErrorAction Stop

    if (-not $command.Parameters.ContainsKey("AsJob")) {
        return @(& $command @Parameters -ErrorAction Stop)
    }

    $limit = Get-WinForgeReadTimeout -Seconds $script:WinForgeCimTimeoutSec
    $job = & $command @Parameters -AsJob -ErrorAction Stop

    if (-not (Wait-Job -Job $job -Timeout $limit)) {
        Add-WinForgeSilentRead -Waited $limit

        # Parar o trabalho esperando por ele travaria do mesmo jeito: o pedido de parada vai sem espera, e o trabalho
        # termina sozinho (ou junto com o WinForge).
        # O erro é de tempo esgotado (TimeoutException): quem chama pode não tentar de novo outra consulta que travaria igual.
        try { [void]$job.StopJobAsync() } catch { Write-Verbose "A consulta $Name não aceitou o pedido de parada." }
        throw (New-Object System.TimeoutException (Get-WinForgeText 'o Windows não respondeu em {0} segundos' "$limit"))
    }

    try {
        return @(Receive-Job -Job $job -ErrorAction Stop)
    }
    finally {
        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
    }
}


function Invoke-WinForgeCommandWithDeadline {
    <#
    Um comando do Windows que não tem prazo nem -AsJob (Get-BitLockerVolume, Get-AppxPackage, Checkpoint-Computer...), num
    runspace à parte e com prazo: o serviço por trás dele travado deixaria a tela parada sem fim, e o Parar não o
    interrompe por dentro. Name e Parameters são o comando e os parâmetros dele. Devolve Output (o que o comando escreveu,
    os mesmos objetos) e Warnings (o texto dos avisos dele). Um erro do comando volta como o mesmo registro de erro, com o
    código e o tipo dele; passado o prazo, o erro é de tempo esgotado (TimeoutException), como em
    Invoke-WinForgeCimCommand, e o comando é abandonado. TimedOutText: a frase desse erro, quando a comum não serve.
    #>
    param (
        [Parameter(Mandatory)][string]$Name,

        [hashtable]$Parameters = @{},

        [ValidateRange(1, 86400)]
        [int]$TimeoutSeconds = $script:WinForgeCimTimeoutSec,

        [string]$TimedOutText = ""
    )

    $task = Start-WinForgeInBackground -ArgumentList @($Name, $Parameters) -ScriptBlock {
        param ([string]$Command, [hashtable]$With)

        $warned = $null

        try {
            $written = @(& $Command @With -ErrorAction Stop -WarningAction SilentlyContinue -WarningVariable warned)
            [PSCustomObject]@{ Output = $written; Warnings = @($warned | ForEach-Object { [string]$_ }); Failure = $null }
        }
        catch {
            [PSCustomObject]@{ Output = @(); Warnings = @($warned | ForEach-Object { [string]$_ }); Failure = $_ }
        }
    }

    $TimeoutSeconds = Get-WinForgeReadTimeout -Seconds $TimeoutSeconds
    $run = Receive-WinForgeInBackground -Task $task -TimeoutSeconds $TimeoutSeconds

    if ($run.TimedOut) {
        if (-not $TimedOutText) { $TimedOutText = (Get-WinForgeText 'o Windows não respondeu em {0} segundos' "$TimeoutSeconds") }
        throw (New-Object System.TimeoutException $TimedOutText)
    }

    $answer = @($run.Output) | Select-Object -Last 1

    if ($null -eq $answer) { throw $(if ($run.Error) { $run.Error } else { (Get-WinForgeText 'o Windows não respondeu') }) }
    if ($null -ne $answer.Failure) { throw $answer.Failure }

    return [PSCustomObject]@{ Output = @($answer.Output); Warnings = @($answer.Warnings) }
}


function Get-WinForgeAppxPackage {
    # Os aplicativos (pacotes AppX) da conta de quem abriu o WinForge, com prazo: com o serviço de implantação ocupado (a
    # Microsoft Store atualizando), o Get-AppxPackage pode ficar parado sem fim. Name: só os pacotes com esse nome.
    param ([string]$Name = "")

    $with = @{}
    if ($Name) { $with["Name"] = $Name }

    return @((Invoke-WinForgeCommandWithDeadline -Name "Get-AppxPackage" -Parameters $with).Output | Where-Object { $null -ne $_ })
}


function Get-WinForgeExplorerPath {
    # O explorer.exe da pasta que o próprio Windows informa (Get-WinForgeWindowsFolder), e não da variável windir, que uma
    # variável da conta troca. Pelo nome só, o Windows o procura também onde a conta manda (o PATH e as App Paths dela), e
    # um programa com esse nome abriria com o Administrador do WinForge.
    return (Join-Path (Get-WinForgeWindowsFolder) "explorer.exe")
}


function Invoke-WinForgeInBackground {
    <#
    Roda um bloco em outro runspace e espera por ele em fatias curtas, até $TimeoutSeconds. É para chamadas que podem
    demorar e que o botão Parar não consegue interromper por dentro (por exemplo, a consulta COM do Windows Update): a
    espera aqui continua interrompível, e um bloco que não termina a tempo é abandonado.
    O bloco roda num runspace novo e não enxerga as funções do WinForge; os valores entram por -ArgumentList (param).
    Devolve Completed, TimedOut, Output (o que o bloco escreveu) e Error (texto do primeiro erro, ou vazio).
    Quem tem outro trabalho a fazer enquanto o bloco roda usa as duas metades: Start-WinForgeInBackground e
    Receive-WinForgeInBackground.
    #>
    param (
        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [object[]]$ArgumentList = @(),

        [ValidateRange(1, 86400)]
        [int]$TimeoutSeconds = 60
    )

    $task = Start-WinForgeInBackground -ScriptBlock $ScriptBlock -ArgumentList $ArgumentList

    return (Receive-WinForgeInBackground -Task $task -TimeoutSeconds $TimeoutSeconds)
}


function Add-WinForgeStuckTask {
    # Anota uma tarefa que foi largada sem terminar (o Windows não respondeu no prazo, ou a pessoa parou). A lista vale
    # para o processo inteiro: a tarefa é largada num runspace, e quem fecha o WinForge está em outro. As que já terminaram
    # saem dela aqui: o monitor na bandeja fica aberto por semanas.
    param ([Parameter(Mandatory)]$Shell)

    $tasks = [AppDomain]::CurrentDomain.GetData("WinForge.StuckTasks")

    if ($null -eq $tasks) {
        $tasks = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
        [AppDomain]::CurrentDomain.SetData("WinForge.StuckTasks", $tasks)
    }

    foreach ($task in $tasks.ToArray()) {
        if (-not (Test-WinForgeTaskRunning -Shell $task)) { $tasks.Remove($task) }
    }

    [void]$tasks.Add($Shell)
}


function Test-WinForgeTaskRunning {
    # Se uma tarefa em segundo plano (um [powershell]) ainda roda, também a que já recebeu o pedido de parar.
    param ([Parameter(Mandatory)]$Shell)

    return ([string]$Shell.InvocationStateInfo.State -in @("Running", "Stopping"))
}


function Stop-WinForgeStuckProcess {
    <#
    A última coisa que o WinForge faz ao fechar. Uma tarefa largada que continua presa no Windows (Add-WinForgeStuckTask)
    seguraria o processo aberto, sem janela, até o Windows responder: um script que chama a verificação rápida ficaria
    esperando, e a atualização, também. Dá alguns segundos para ela sair sozinha (o fim de uma ação ainda pode estar
    gravando) e, se não sair, encerra o processo com o código dado. Sem nada preso, não faz nada.
    #>
    param (
        [int]$ExitCode = 0,
        [int]$WaitSeconds = 3
    )

    $tasks = [AppDomain]::CurrentDomain.GetData("WinForge.StuckTasks")
    if ($null -eq $tasks) { return }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()

    while (@($tasks.ToArray() | Where-Object { Test-WinForgeTaskRunning -Shell $_ }).Count -gt 0) {
        if ($clock.Elapsed.TotalSeconds -ge $WaitSeconds) { [Environment]::Exit($ExitCode) }
        Start-Sleep -Milliseconds 50
    }
}


function Start-WinForgeInBackground {
    <#
    Começa um bloco em outro runspace e devolve a tarefa sem esperar por ela: quem chama faz outra coisa enquanto isso
    (o Estado da proteção e a auditoria leem o antivírus e o firewall enquanto o Windows Update responde) e depois a recebe
    com Receive-WinForgeInBackground. Uma tarefa que não vai ser recebida (quem a começou parou antes) é largada com
    Stop-WinForgeInBackground, num finally.
    #>
    param (
        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [object[]]$ArgumentList = @()
    )

    $shell = [powershell]::Create()

    try {
        [void]$shell.AddScript($ScriptBlock.ToString())

        foreach ($argument in $ArgumentList) {
            [void]$shell.AddArgument($argument)
        }

        $handle = $shell.BeginInvoke()
    }
    catch {
        $shell.Dispose()
        throw
    }

    # O prazo conta daqui: o tempo que o bloco rodou enquanto quem chama fazia outra coisa já vale.
    return [PSCustomObject]@{ Shell = $shell; Handle = $handle; Clock = [System.Diagnostics.Stopwatch]::StartNew(); Done = $false }
}


function Receive-WinForgeInBackground {
    <#
    Espera, em fatias curtas, por uma tarefa de Start-WinForgeInBackground, até $TimeoutSeconds desde o começo dela, e
    devolve Completed, TimedOut, Output e Error, como Invoke-WinForgeInBackground. A espera continua interrompível pelo
    Parar; uma tarefa que não termina a tempo é abandonada.
    #>
    param (
        [Parameter(Mandatory)]
        $Task,

        [ValidateRange(1, 86400)]
        [int]$TimeoutSeconds = 60
    )

    $shell = $Task.Shell
    $finished = $false
    $waiting = [System.Diagnostics.Stopwatch]::StartNew()
    $TimeoutSeconds = Get-WinForgeReadTimeout -Seconds $TimeoutSeconds

    try {
        while (-not $Task.Handle.AsyncWaitHandle.WaitOne(200)) {
            if ($Task.Clock.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
                Add-WinForgeSilentRead -Waited $waiting.Elapsed.TotalSeconds
                return [PSCustomObject]@{ Completed = $false; TimedOut = $true; Output = @(); Error = "" }
            }
        }

        $finished = $true
        $output = @()
        $errorText = ""

        try {
            $output = @($shell.EndInvoke($Task.Handle))
        }
        catch {
            $errorText = [string]$_.Exception.Message
        }

        if (-not $errorText -and $shell.Streams.Error.Count -gt 0) {
            $errorText = [string]$shell.Streams.Error[0]
        }

        return [PSCustomObject]@{ Completed = (-not $errorText); TimedOut = $false; Output = @($output); Error = $errorText }
    }
    finally {
        $Task.Done = $true

        if ($finished) {
            $shell.Dispose()
        }
        else {
            # Tempo esgotado ou interrompido: pede para parar sem esperar (Dispose bloquearia numa chamada COM presa).
            Add-WinForgeStuckTask -Shell $shell
            try { [void]$shell.BeginStop($null, $null) } catch { Write-Verbose "A tarefa em segundo plano não aceitou o pedido de parada: $($_.Exception.Message)" }
        }
    }
}


function Stop-WinForgeInBackground {
    # Larga uma tarefa de Start-WinForgeInBackground que não vai ser recebida: pede para parar sem esperar. Uma tarefa já
    # recebida (ou nenhuma) fica como está.
    param ($Task)

    if ($null -eq $Task -or [bool]$Task.Done) { return }

    $Task.Done = $true

    try {
        # Já terminado, o runspace é só liberado; ainda rodando, pedir para parar não espera (Dispose bloquearia numa chamada
        # COM presa).
        if ($Task.Handle.IsCompleted) { $Task.Shell.Dispose() } else { Add-WinForgeStuckTask -Shell $Task.Shell; [void]$Task.Shell.BeginStop($null, $null) }
    }
    catch {
        Write-Verbose "A tarefa em segundo plano não aceitou o pedido de parada: $($_.Exception.Message)"
    }
}


# Quantos pedidos de "não suspender" estão abertos e em qual thread (Set-WinForgeKeepAwake).
$script:WinForgeKeepAwakeDepth = 0
$script:WinForgeKeepAwakeThread = -1


function Set-WinForgeThreadExecutionState {
    # Chama o SetThreadExecutionState do Windows. Devolve $false quando a API não está disponível ou recusou o pedido.
    param (
        [Parameter(Mandatory)]
        [bool]$KeepAwake
    )

    try {
        if (-not ("WinForge.PowerNative" -as [type])) {
            Add-Type -Namespace WinForge -Name PowerNative -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll")]
public static extern uint SetThreadExecutionState(uint flags);
'@ -ErrorAction Stop
        }

        $continuous = [uint32]2147483648
        $systemRequired = [uint32]1

        if ($KeepAwake) {
            $flags = $continuous -bor $systemRequired
        }
        else {
            $flags = $continuous
        }

        return ([WinForge.PowerNative]::SetThreadExecutionState($flags) -ne 0)
    }
    catch {
        return $false
    }
}


function Set-WinForgeKeepAwake {
    <#
    Impede que o Windows suspenda o PC enquanto uma manutenção longa roda (SetThreadExecutionState).
    O pedido vale para a thread atual: chame com -Enabled $false (em um finally) ao terminar.
    Os pedidos se acumulam: o Windows guarda só o último estado da thread, então uma ação longa dentro de outra (o reparo
    dentro do Otimizar) desligaria, ao terminar, o pedido da de fora, e o PC poderia dormir no meio das
    etapas seguintes. Aqui cada -Enabled $true conta um pedido, cada -Enabled $false fecha um, e o PC só volta a poder
    dormir quando o último fecha.
    Retorna $false quando a API não está disponível (e aí o pedido não conta: quem recebeu $false não precisa fechá-lo).
    #>
    param (
        [Parameter(Mandatory)]
        [bool]$Enabled
    )

    # A contagem é da thread que fez os pedidos (o estado do Windows também é): uma ação que começa em outra thread começa
    # do zero, mesmo que a anterior tenha sido interrompida sem fechar o seu pedido.
    $thread = [System.Threading.Thread]::CurrentThread.ManagedThreadId

    if ($script:WinForgeKeepAwakeThread -ne $thread) {
        $script:WinForgeKeepAwakeThread = $thread
        $script:WinForgeKeepAwakeDepth = 0
    }

    if ($Enabled) {
        if ($script:WinForgeKeepAwakeDepth -gt 0) {
            # Já pedido por uma ação de fora, que continua valendo.
            $script:WinForgeKeepAwakeDepth++
            return $true
        }

        if (-not (Set-WinForgeThreadExecutionState -KeepAwake $true)) {
            return $false
        }

        $script:WinForgeKeepAwakeDepth = 1
        return $true
    }

    if ($script:WinForgeKeepAwakeDepth -gt 1) {
        # Uma ação de fora ainda precisa do PC acordado.
        $script:WinForgeKeepAwakeDepth--
        return $true
    }

    $script:WinForgeKeepAwakeDepth = 0

    return (Set-WinForgeThreadExecutionState -KeepAwake $false)
}


function New-WinForgeExplorerClosedError {
    <#
    O erro de quando o Explorador ficou fechado: o WinForge o fechou e ele não voltou. A frase é a de sempre; a marca
    WinForgeExplorerClosed diz a quem chama que a pessoa está sem a barra de tarefas e sem a área de trabalho, para a tela
    dizer como trazê-lo de volta. Quem decide lê a marca, e não a frase.
    #>
    param (
        [Parameter(Mandatory)][string]$Message,
        [Exception]$Inner = $null
    )

    $failure = $(if ($null -ne $Inner) { [System.Management.Automation.RuntimeException]::new($Message, $Inner) } else { [System.Management.Automation.RuntimeException]::new($Message) })
    $failure.Data["WinForgeExplorerClosed"] = $true
    return $failure
}


function Restart-WinForgeExplorerShell {
    # Configurações do Explorador e da barra de tarefas são recarregadas pelo shell.
    # O Windows relança o shell sozinho (no contexto do usuário). Só abrimos o explorer.exe
    # manualmente se isso não acontecer, porque um explorer iniciado por um processo elevado
    # herda privilégios de Administrador.
    $currentSessionId = (Get-Process -Id $PID).SessionId

    $getSessionExplorer = {
        @(
            Get-Process -Name "explorer" -ErrorAction SilentlyContinue |
                Where-Object { $_.SessionId -eq $currentSessionId }
        )
    }.GetNewClosure()

    $previousProcessIds = @(& $getSessionExplorer | Select-Object -ExpandProperty Id)

    # Com o Explorador fechado, o Parar espera ele voltar (uns 20 segundos, no pior caso): cortado aqui, a pessoa ficaria
    # sem a barra de tarefas e sem o Iniciar.
    Suspend-WinForgeStop

    try {
        if ($previousProcessIds.Count -gt 0) {
            & $getSessionExplorer | Stop-Process -Force -ErrorAction SilentlyContinue
        }

        # 1) Aguarda o encerramento dos processos antigos.
        $exitDeadline = [DateTime]::UtcNow.AddSeconds(5)
        $stillRunning = $false

        do {
            $stillRunning = @(
                Get-Process -ErrorAction SilentlyContinue |
                    Where-Object { $previousProcessIds -contains $_.Id }
            ).Count -gt 0

            if (-not $stillRunning) { break }

            Start-Sleep -Milliseconds 100
        } while ([DateTime]::UtcNow -lt $exitDeadline)

        if ($stillRunning) {
            throw (Get-WinForgeText 'O Explorer do Windows não pôde ser encerrado.')
        }

        # 2) Dá tempo ao Windows para relançar o shell automaticamente.
        $autoDeadline = [DateTime]::UtcNow.AddSeconds(6)

        do {
            if (@(& $getSessionExplorer).Count -gt 0) {
                return
            }

            Start-Sleep -Milliseconds 250
        } while ([DateTime]::UtcNow -lt $autoDeadline)

        # 3) Fallback: inicia manualmente. Elevado com a conta de outro Administrador, não: o explorer.exe aberto daqui
        # seria o Explorador (a área de trabalho, o Iniciar e a barra de tarefas) dessa conta, com Administrador, na tela de
        # quem usa o PC, e tudo o que a pessoa abrisse por ele rodaria na conta do outro, elevado. O motivo diz como trazê-lo
        # de volta na conta dela: o Gerenciador de Tarefas do Ctrl + Shift + Esc roda na conta de quem está na frente da tela.
        $session = Get-WinForgeSessionInfo

        if ([bool](Get-WinForgeJsonValue -Object $session -Name "UserMismatch" -Default $false)) {
            throw (New-WinForgeExplorerClosedError -Message (Get-WinForgeText 'o Windows não o abriu de novo sozinho, e aberto pelo WinForge ele seria da conta {0}; para trazê-lo de volta, tecle Ctrl + Shift + Esc e, no Gerenciador de Tarefas, use Executar nova tarefa com explorer' "$(Get-WinForgeJsonValue -Object $session -Name 'User' -Default '')"))
        }

        # Daqui em diante, o Explorador está fechado até aparecer de novo: uma falha deixa a marca.
        try {
            [void](Start-Process -FilePath (Get-WinForgeExplorerPath) -ErrorAction Stop)
        }
        catch {
            throw (New-WinForgeExplorerClosedError -Message ([string]$_.Exception.Message) -Inner $_.Exception)
        }

        $startupDeadline = [DateTime]::UtcNow.AddSeconds(8)

        do {
            if (@(& $getSessionExplorer).Count -gt 0) {
                return
            }

            Start-Sleep -Milliseconds 200
        } while ([DateTime]::UtcNow -lt $startupDeadline)

        throw (New-WinForgeExplorerClosedError -Message (Get-WinForgeText 'O Explorer do Windows não reiniciou no tempo esperado.'))
    }
    finally {
        Resume-WinForgeStop
    }
}


function Set-WinForgeHighPerformancePowerPlan {
    # Ativa o plano Alto desempenho. Devolve $true/$false; com -PassThru, Guid (o plano ativado; vazio no SCHEME_MIN) e
    # Created (se uma cópia nova do plano foi criada agora), ou $null quando nada funcionou.
    param (
        [switch]$ThrowOnFailure,

        # Uma cópia do plano que o WinForge já criou antes: se ela ainda existe, é ativada em vez de criar outra (sem
        # isso, cada aplicação deixaria mais um "Alto desempenho" na lista de planos).
        [string]$PreferredGuid = "",

        [switch]$PassThru
    )

    $outcome = $null

    if (-not (Get-Command "powercfg.exe" -ErrorAction SilentlyContinue)) {
        if ($ThrowOnFailure) {
            throw (Get-WinForgeText 'powercfg.exe não foi encontrado.')
        }

        if ($PassThru) { return $null }
        return $false
    }

    # GUID do plano Alto desempenho. O fallback SCHEME_MIN é usado somente se necessário.
    $highPerformanceGuid = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"
    $guidPattern = "[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}"

    $activate = {
        param ([string]$Scheme)
        return ((Invoke-WinForgeCapture -FilePath "powercfg.exe" -Arguments @("/setactive", $Scheme)).ExitCode -eq 0)
    }

    if ($PreferredGuid -match "^$guidPattern$" -and (& $activate $PreferredGuid)) {
        $outcome = [PSCustomObject]@{ Guid = $PreferredGuid.ToLowerInvariant(); Created = $false }
    }
    elseif (& $activate $highPerformanceGuid) {
        $outcome = [PSCustomObject]@{ Guid = $highPerformanceGuid; Created = $false }
    }
    else {
        # Em algumas instalações o plano pode não estar disponível. Nesse caso, recria a partir do template oficial.
        $duplicate = Invoke-WinForgeCapture -FilePath "powercfg.exe" -Arguments @("/duplicatescheme", $highPerformanceGuid)

        if ($duplicate.ExitCode -eq 0) {
            $newGuid = [regex]::Match($duplicate.Text, $guidPattern).Value

            if (-not [string]::IsNullOrWhiteSpace($newGuid)) {
                if (& $activate $newGuid) {
                    $outcome = [PSCustomObject]@{ Guid = $newGuid.ToLowerInvariant(); Created = $true }
                }
                else {
                    # Uma cópia que não pôde ser ativada só ocuparia a lista de planos.
                    [void](Invoke-WinForgeCapture -FilePath "powercfg.exe" -Arguments @("/delete", $newGuid))
                }
            }
        }

        # Fallback conhecido do powercfg: SCHEME_MIN representa o mínimo de economia de energia, ou seja, Alto desempenho.
        if ($null -eq $outcome -and (& $activate "SCHEME_MIN")) {
            $outcome = [PSCustomObject]@{ Guid = ""; Created = $false }
        }
    }

    if ($null -eq $outcome -and $ThrowOnFailure) {
        throw (Get-WinForgeText 'Não foi possível definir o plano de energia como Alto desempenho.')
    }

    if ($PassThru) { return $outcome }

    return ($null -ne $outcome)
}


# ---------------------------------------------------------------------------
# Última manutenção (usada pelo relatório e pela tela inicial)
# ---------------------------------------------------------------------------

function Get-WinForgeLastMaintenancePath {
    return (Join-Path (Get-WinForgeDataPath) "last-maintenance.json")
}


function ConvertTo-WinForgeSnapshotDocument {
    # Uma foto do PC (At, FreeBytes, StartupItems) como dicionário para o JSON; sem foto, $null.
    param ($Snapshot)

    if ($null -eq $Snapshot) {
        return $null
    }

    return [ordered]@{
        At           = ([datetime]$Snapshot.At).ToString("o", [System.Globalization.CultureInfo]::InvariantCulture)
        FreeBytes    = $Snapshot.FreeBytes
        StartupItems = $Snapshot.StartupItems
    }
}


function ConvertFrom-WinForgeSnapshotDocument {
    # O inverso de ConvertTo-WinForgeSnapshotDocument. Foto ausente ou ilegível = $null (arquivos de versões antigas).
    param ($Document)

    if ($null -eq $Document) {
        return $null
    }

    try {
        $at = [datetime]::Parse([string]$Document.At, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
        $free = $Document.PSObject.Properties["FreeBytes"]
        $startup = $Document.PSObject.Properties["StartupItems"]

        return [PSCustomObject]@{
            At           = $at
            FreeBytes    = $(if ($null -ne $free -and $null -ne $free.Value) { [int64]$free.Value } else { $null })
            StartupItems = $(if ($null -ne $startup -and $null -ne $startup.Value) { [int]$startup.Value } else { $null })
        }
    }
    catch {
        return $null
    }
}


function Set-WinForgeLastMaintenance {
    # Guarda em memória e em disco: a janela e as ações rodam em sessões separadas, e o relatório
    # precisa enxergar uma manutenção feita antes de o WinForge ser reaberto.
    # Before e After são as fotos do PC no começo e no fim (espaço livre e itens na inicialização); podem faltar.
    param (
        [object[]]$Results,
        [datetime]$StartedAt = (Get-Date),
        $Before = $null,
        $After = $null,

        # Quanto desse tempo foi esperando a pessoa (Get-WinForgeWaitedTime): não conta na duração.
        [TimeSpan]$Waited = [TimeSpan]::Zero,

        # Como rodou (o nível do Otimizar: optimize-quick, optimize-recommended ou optimize, a Completa; as manutenções da
        # 3.50 e anteriores, quick, full ou deep); vai para o histórico.
        [string]$ProfileId = "",

        # A execução: gravada de novo com o mesmo RunId, a entrada do histórico é substituída, e não repetida.
        [string]$RunId = "",

        # Só no histórico: a execução não passa a ser a última manutenção (a Otimização rápida, que não conta como a
        # manutenção do mês no Início, no monitor e no relatório).
        [switch]$HistoryOnly
    )

    if (-not $HistoryOnly) {
        $script:WinForgeLastMaintenance = [PSCustomObject]@{
            StartedAt = $StartedAt
            Results   = @($Results)
            Before    = $Before
            After     = $After
            Waited    = $Waited
        }

        try {
            $document = [ordered]@{
                StartedAt = $StartedAt.ToString("o", [System.Globalization.CultureInfo]::InvariantCulture)
                Before    = (ConvertTo-WinForgeSnapshotDocument -Snapshot $Before)
                After     = (ConvertTo-WinForgeSnapshotDocument -Snapshot $After)
                WaitedSeconds = [int][Math]::Round($Waited.TotalSeconds)
                Results   = @(
                    foreach ($result in @($Results)) {
                        [ordered]@{
                            Etapa   = [string]$result.Etapa
                            Status  = [string]$result.Status
                            Kind    = [string]$result.Kind
                            Duracao = [string]$result.Duracao
                        }
                    }
                )
            }

            Write-WinForgeStateJson -Path (Get-WinForgeLastMaintenancePath) -InputObject $document -Depth 4
        }
        catch {
            # O histórico em disco é um complemento; a memória já tem o resultado.
            Write-Verbose "Última manutenção: $($_.Exception.Message)"
        }
    }

    try {
        $entry = New-WinForgeMaintenanceHistoryEntry -Results $Results -StartedAt $StartedAt -Before $Before -After $After -ProfileId $ProfileId -RunId $RunId -Waited $Waited
        # O "gravou?" não sai daqui: no fim do resumo da manutenção ele apareceria na tela como uma linha "True".
        [void](Add-WinForgeMaintenanceHistory -Entry $entry)
    }
    catch {
        # Idem: o histórico é só um complemento.
        Write-Verbose "Histórico de manutenções: $($_.Exception.Message)"
    }
}


function Get-WinForgeLastMaintenance {
    # O registro da última manutenção, ou $null quando não há (ou ele é de outra versão). -Strict: um registro que existe,
    # mas não pôde ser lido (preso por outro programa, sem permissão), lança erro em vez de passar por "nunca rodou".
    param ([switch]$Strict)

    if ($null -ne $script:WinForgeLastMaintenance) {
        return $script:WinForgeLastMaintenance
    }

    $state = Read-WinForgeStateFile -Path (Get-WinForgeLastMaintenancePath)

    if ($Strict -and [string]$state.Status -eq "Unreadable") {
        throw (Get-WinForgeText 'Não foi possível ler o registro da última manutenção.')
    }

    try {
        $document = $state.Document

        if ($null -eq $document) {
            return $null
        }

        $startedAt = [datetime]::Parse([string]$document.StartedAt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)

        # Arquivos gravados por versões anteriores não têm Before/After.
        $before = $document.PSObject.Properties["Before"]
        $after = $document.PSObject.Properties["After"]

        return [PSCustomObject]@{
            StartedAt = $startedAt
            Results   = @($document.Results)
            Before    = $(if ($null -ne $before) { ConvertFrom-WinForgeSnapshotDocument -Document $before.Value } else { $null })
            After     = $(if ($null -ne $after) { ConvertFrom-WinForgeSnapshotDocument -Document $after.Value } else { $null })
            Waited    = [TimeSpan]::FromSeconds([Math]::Max(0, [int]((Get-WinForgeJsonValue -Object $document -Name "WaitedSeconds" -Default 0) -as [int])))
        }
    }
    catch {
        # Arquivo ausente, truncado ou de outra versão: trata como "nunca rodou".
        return $null
    }
}


# ---------------------------------------------------------------------------
# Histórico de manutenções (as últimas, para ver tendências)
# ---------------------------------------------------------------------------

$script:WinForgeMaintenanceHistoryLimit = 20


function Get-WinForgeMaintenanceHistoryLimit {
    return [int]$script:WinForgeMaintenanceHistoryLimit
}


function Get-WinForgeJsonValue {
    # Lê uma propriedade de um objeto vindo do JSON sem falhar quando ela não existe (modo estrito) ou é nula.
    param (
        $Object,
        [string]$Name,
        $Default = $null
    )

    if ($null -eq $Object) {
        return $Default
    }

    $property = $Object.PSObject.Properties[$Name]

    if ($null -eq $property -or $null -eq $property.Value) {
        return $Default
    }

    return $property.Value
}


function Get-WinForgeMaintenanceHistoryPath {
    return (Join-Path (Get-WinForgeDataPath) "maintenance-history.json")
}


function New-WinForgeMaintenanceHistoryEntry {
    # Uma linha do histórico: quando, quanto durou, o perfil, quantas etapas deram certo/ressalva/falha e as fotos do PC.
    param (
        [object[]]$Results,
        [datetime]$StartedAt,
        [datetime]$EndedAt = (Get-Date),
        $Before = $null,
        $After = $null,
        [string]$ProfileId = "",

        # A execução (o Otimizar grava duas vezes a mesma: no fim da parte automática e no fim); "" nas antigas.
        [string]$RunId = "",

        # Quanto desse tempo foi esperando a pessoa (Get-WinForgeWaitedTime): a duração é a do trabalho.
        [TimeSpan]$Waited = [TimeSpan]::Zero
    )

    $rows = @($Results | Where-Object { $null -ne $_ })

    $count = {
        param ([string]$Kind)
        @($rows | Where-Object { $null -ne $_.PSObject.Properties["Kind"] -and $_.Kind -eq $Kind }).Count
    }

    $seconds = [int][math]::Max(0, [math]::Round(($EndedAt - $StartedAt - $Waited).TotalSeconds))

    # O que as etapas disseram ter liberado (Data.FreedBytes: a limpeza e os componentes; o que vai para a Lixeira, como os
    # restos de programas, não conta, porque o espaço só volta quando ela é esvaziada), e não a variação do espaço livre,
    # que mistura o que as atualizações ocuparam. Cada etapa devolve um resultado só, então a
    # soma não conta nada duas vezes. $null quando nenhuma etapa mediu.
    $freed = $null

    foreach ($row in $rows) {
        $data = Get-WinForgeJsonValue -Object $row -Name "Data"
        if (-not ($data -is [System.Collections.IDictionary]) -or -not $data.Contains("FreedBytes") -or $null -eq $data["FreedBytes"]) { continue }

        try {
            $bytes = [int64]$data["FreedBytes"]
            if ($bytes -lt 0) { continue }
            if ($null -eq $freed) { $freed = [int64]0 }
            $freed += $bytes
        }
        catch {
            continue
        }
    }

    return [PSCustomObject]@{
        StartedAt       = $StartedAt
        DurationSeconds = $seconds
        ProfileId       = $ProfileId
        RunId           = $RunId
        Freed           = $freed
        Ok              = [int](& $count "Ok")
        Warning         = [int](& $count "Warning")
        Failed          = [int](& $count "Failed")
        Skipped         = [int](& $count "Skipped")
        FreeBefore      = $(if ($null -ne $Before) { Get-WinForgeJsonValue -Object $Before -Name "FreeBytes" } else { $null })
        FreeAfter       = $(if ($null -ne $After) { Get-WinForgeJsonValue -Object $After -Name "FreeBytes" } else { $null })
        StartupBefore   = $(if ($null -ne $Before) { Get-WinForgeJsonValue -Object $Before -Name "StartupItems" } else { $null })
        StartupAfter    = $(if ($null -ne $After) { Get-WinForgeJsonValue -Object $After -Name "StartupItems" } else { $null })
        Steps           = @(
            foreach ($row in $rows) {
                [PSCustomObject]@{
                    Etapa   = [string](Get-WinForgeJsonValue -Object $row -Name "Etapa" -Default "")
                    Kind    = [string](Get-WinForgeJsonValue -Object $row -Name "Kind" -Default "")
                    Duracao = [string](Get-WinForgeJsonValue -Object $row -Name "Duracao" -Default "")
                }
            }
        )
    }
}


function ConvertFrom-WinForgeMaintenanceHistoryDocument {
    # Uma linha do JSON como entrada do histórico. Linha ilegível = $null; campos que faltam ficam nulos ou zerados.
    param ($Document)

    if ($null -eq $Document) {
        return $null
    }

    try {
        $startedAt = [datetime]::Parse([string](Get-WinForgeJsonValue -Object $Document -Name "StartedAt"), [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)

        $number = {
            param ([string]$Name)
            $value = Get-WinForgeJsonValue -Object $Document -Name $Name
            if ($null -eq $value) { return $null }
            return [int64]$value
        }

        return [PSCustomObject]@{
            StartedAt       = $startedAt
            DurationSeconds = [int](Get-WinForgeJsonValue -Object $Document -Name "DurationSeconds" -Default 0)
            ProfileId       = [string](Get-WinForgeJsonValue -Object $Document -Name "ProfileId" -Default "")
            RunId           = [string](Get-WinForgeJsonValue -Object $Document -Name "RunId" -Default "")
            Freed           = (& $number "Freed")
            Ok              = [int](Get-WinForgeJsonValue -Object $Document -Name "Ok" -Default 0)
            Warning         = [int](Get-WinForgeJsonValue -Object $Document -Name "Warning" -Default 0)
            Failed          = [int](Get-WinForgeJsonValue -Object $Document -Name "Failed" -Default 0)
            Skipped         = [int](Get-WinForgeJsonValue -Object $Document -Name "Skipped" -Default 0)
            FreeBefore      = (& $number "FreeBefore")
            FreeAfter       = (& $number "FreeAfter")
            StartupBefore   = (& $number "StartupBefore")
            StartupAfter    = (& $number "StartupAfter")
            Steps           = @(
                foreach ($step in @(Get-WinForgeJsonValue -Object $Document -Name "Steps" -Default @())) {
                    [PSCustomObject]@{
                        Etapa   = [string](Get-WinForgeJsonValue -Object $step -Name "Etapa" -Default "")
                        Kind    = [string](Get-WinForgeJsonValue -Object $step -Name "Kind" -Default "")
                        Duracao = [string](Get-WinForgeJsonValue -Object $step -Name "Duracao" -Default "")
                    }
                }
            )
        }
    }
    catch {
        return $null
    }
}


function Get-WinForgeMaintenanceHistory {
    # As manutenções registradas, da mais recente para a mais antiga (a ordem em que foram gravadas, e não a das datas: com
    # o relógio atrasado, uma manutenção nova teria data "antiga"). Arquivo ausente ou ilegível = lista vazia (um arquivo
    # estragado volta da cópia anterior). -Status devolve também o estado da leitura, para quem vai gravar.
    param ([switch]$Status)

    $read = [PSCustomObject]@{ Status = "Unreadable"; Document = $null }

    try {
        $read = Read-WinForgeStateFile -Path (Get-WinForgeMaintenanceHistoryPath)

        if ($null -eq $read.Document) {
            if ($Status) { return [PSCustomObject]@{ Status = $read.Status; Entries = @() } }
            return @()
        }

        $document = $read.Document

        $entries = @(
            foreach ($row in @($document)) {
                $entry = ConvertFrom-WinForgeMaintenanceHistoryDocument -Document $row
                if ($null -ne $entry) { $entry }
            }
        )

        if ($Status) { return [PSCustomObject]@{ Status = $read.Status; Entries = $entries } }
        return $entries
    }
    catch {
        if ($Status) { return [PSCustomObject]@{ Status = "Unreadable"; Entries = @() } }
        return @()
    }
}


function Get-WinForgeMaintenanceFreed {
    <#
    O que as etapas das manutenções disseram ter liberado, somado: o número de "Liberado nas manutenções", no Início e no
    Histórico de manutenções. Devolve Total ($null quando nenhuma mediu: as gravadas antes da 4.0 não têm a medida) e
    Measured (quantas mediram). Em decimal, e no máximo o que cabe num Int64: o arquivo fica numa pasta em que qualquer
    programa da conta grava, e dois valores enormes passariam do Int64 na soma. Um valor negativo não entra.
    #>
    param ([object[]]$History)

    $measured = @($History | Where-Object { $null -ne $_ } | ForEach-Object { Get-WinForgeJsonValue -Object $_ -Name "Freed" } | Where-Object { $null -ne $_ })
    $total = [decimal]0

    foreach ($bytes in $measured) {
        if ([int64]$bytes -gt 0) { $total += [decimal][int64]$bytes }
    }

    return [PSCustomObject]@{
        Total    = $(if ($measured.Count -gt 0) { [int64][Math]::Min($total, [decimal][int64]::MaxValue) } else { $null })
        Measured = $measured.Count
    }
}


function Add-WinForgeMaintenanceHistory {
    # Acrescenta uma entrada e mantém só as últimas. Devolve $true se gravou.
    param (
        [Parameter(Mandatory)]
        $Entry
    )

    try {
        return [bool](Invoke-WinForgeStateLock -ScriptBlock { Save-WinForgeMaintenanceHistoryEntry -Entry $Entry })
    }
    catch {
        return $false
    }
}


function Save-WinForgeMaintenanceHistoryEntry {
    # O ler-acrescentar-gravar de Add-WinForgeMaintenanceHistory (que o faz dentro da trava).
    param (
        [Parameter(Mandatory)]
        $Entry
    )

    try {
        $current = Get-WinForgeMaintenanceHistory -Status

        # Sem conseguir ler o histórico gravado, gravar agora deixaria só esta entrada.
        if ($current.Status -eq "Unreadable") { return $false }

        # A mesma execução gravada de novo (o Otimizar grava ao fim da parte automática e outra vez no fim) substitui a
        # entrada dela, reconhecida pelo RunId: o histórico não fica com a mesma manutenção duas vezes. Sem RunId (as
        # gravadas por versões anteriores), nada é substituído.
        $runId = [string](Get-WinForgeJsonValue -Object $Entry -Name "RunId" -Default "")
        $existing = @($current.Entries | Where-Object {
            $null -ne $_ -and ([string]::IsNullOrEmpty($runId) -or [string](Get-WinForgeJsonValue -Object $_ -Name "RunId" -Default "") -ne $runId)
        })
        # A nova entra na frente e a mais antiga gravada sai: ordenar pela data descartaria a nova se o relógio estivesse
        # atrasado (bateria da placa-mãe fraca, por exemplo), com a gravação dizendo que deu certo.
        $all = @(@($Entry) + $existing | Select-Object -First (Get-WinForgeMaintenanceHistoryLimit))

        $documents = @(
            foreach ($item in $all) {
                [ordered]@{
                    StartedAt       = ([datetime]$item.StartedAt).ToString("o", [System.Globalization.CultureInfo]::InvariantCulture)
                    DurationSeconds = $item.DurationSeconds
                    ProfileId       = $item.ProfileId
                    RunId           = [string](Get-WinForgeJsonValue -Object $item -Name "RunId" -Default "")
                    Freed           = (Get-WinForgeJsonValue -Object $item -Name "Freed")
                    Ok              = $item.Ok
                    Warning         = $item.Warning
                    Failed          = $item.Failed
                    Skipped         = $item.Skipped
                    FreeBefore      = $item.FreeBefore
                    FreeAfter       = $item.FreeAfter
                    StartupBefore   = $item.StartupBefore
                    StartupAfter    = $item.StartupAfter
                    Steps           = @(
                        foreach ($step in @($item.Steps)) {
                            [ordered]@{ Etapa = $step.Etapa; Kind = $step.Kind; Duracao = $step.Duracao }
                        }
                    )
                }
            }
        )

        # Um único item continua lista no JSON.
        Write-WinForgeStateJson -Path (Get-WinForgeMaintenanceHistoryPath) -InputObject $documents -Depth 5 -AsList

        return $true
    }
    catch {
        return $false
    }
}


# ---------------------------------------------------------------------------
# Histórico de mudanças (o diário; o desfazer e a tela ficam em Journal.psm1)
# ---------------------------------------------------------------------------

function Get-WinForgeChangeJournalPath {
    return (Join-Path (Get-WinForgeDataPath) "changes.json")
}


function Get-WinForgeChangeJournalLimit {
    return 200
}


function Get-WinForgeChanges {
    # As mudanças anotadas, da mais recente para a mais antiga. Arquivo ausente ou ilegível = nenhuma (um arquivo estragado
    # volta da cópia anterior). -Status devolve também o estado da leitura, para quem vai gravar.
    param ([switch]$Status)

    $read = [PSCustomObject]@{ Status = "Unreadable"; Document = $null }
    try { $read = Read-WinForgeStateFile -Path (Get-WinForgeChangeJournalPath) } catch { $read = [PSCustomObject]@{ Status = "Unreadable"; Document = $null } }

    $document = $read.Document

    if ($null -eq $document) {
        if ($Status) { return [PSCustomObject]@{ Status = $read.Status; Changes = @() } }
        return @()
    }

    $entries = @(
        foreach ($item in @(Get-WinForgeJsonValue -Object $document -Name "Changes" -Default @())) {
            $at = [datetime]::MinValue
            $atText = [string](Get-WinForgeJsonValue -Object $item -Name "At" -Default "")

            if (-not [datetime]::TryParse($atText, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$at)) { continue }

            [PSCustomObject]@{
                Id     = [string](Get-WinForgeJsonValue -Object $item -Name "Id" -Default "")
                At     = $at
                Action = [string](Get-WinForgeJsonValue -Object $item -Name "Action" -Default "")
                Text   = [string](Get-WinForgeJsonValue -Object $item -Name "Text" -Default "")
                Undo   = (Get-WinForgeJsonValue -Object $item -Name "Undo" -Default $null)
                Undone = [bool](Get-WinForgeJsonValue -Object $item -Name "Undone" -Default $false)
            }
        }
    )

    # Na ordem do arquivo, que é a das anotações (a mais recente primeiro). A data de cada uma vem do relógio do PC, que
    # pode ter estado atrasado ou adiantado: ela é mostrada, mas não decide a ordem.
    $ordered = @($entries | Where-Object { $_.Id })

    if ($Status) { return [PSCustomObject]@{ Status = $read.Status; Changes = $ordered } }
    return $ordered
}


function Save-WinForgeChanges {
    # Grava a lista inteira na ordem recebida (a anotada por último primeiro), até o limite: saem as anotadas há mais
    # tempo, e não as de data mais antiga, que pode ter vindo de um relógio atrasado. Falha em silêncio: o diário nunca
    # interrompe uma ação.
    param (
        [AllowEmptyCollection()][object[]]$Changes = @()
    )

    try {
        $kept = @($Changes | Select-Object -First (Get-WinForgeChangeJournalLimit))
        $document = [ordered]@{
            Format  = "WinForge.Changes"
            Version = 1
            Changes = @($kept | ForEach-Object {
                    [ordered]@{
                        Id     = $_.Id
                        At     = ([datetime]$_.At).ToString("o", [System.Globalization.CultureInfo]::InvariantCulture)
                        Action = $_.Action
                        Text   = $_.Text
                        Undo   = $_.Undo
                        Undone = [bool]$_.Undone
                    }
                })
        }

        Write-WinForgeStateJson -Path (Get-WinForgeChangeJournalPath) -InputObject $document -Depth 8

        return $true
    }
    catch {
        return $false
    }
}


function Add-WinForgeChange {
    <#
    Anota uma mudança. Action é o nome curto ("DNS"); Text, o que mudou ("Cloudflare em 1 adaptador"). Undo
    é $null (não dá para desfazer) ou uma hashtable com Kind e os dados de Undo-WinForgeChange: registry (File),
    startup (Items), tweak (Id), tweak-off (Id, Before e After), dns, feature (Name, Action), winget-pin (Items) ou
    keyboard-hotkeys (Before e After).
    Devolve o Id da mudança ("" se não foi possível anotar).
    #>
    param (
        [Parameter(Mandatory)][string]$Action,
        [Parameter(Mandatory)][string]$Text,
        $Undo = $null,
        [datetime]$At = (Get-Date)
    )

    # Anotar nunca interrompe a ação que mudou o PC: qualquer falha aqui só deixa a mudança fora do histórico.
    Suspend-WinForgeStop -NoWait

    try {
        $id = [guid]::NewGuid().ToString("N").Substring(0, 12)

        $saved = Invoke-WinForgeStateLock -ScriptBlock {
            $current = Get-WinForgeChanges -Status

            # Sem conseguir ler o diário gravado, gravar agora deixaria só esta mudança: as outras perderiam o desfazer.
            if ($current.Status -eq "Unreadable") { return $false }

            $changes = @([PSCustomObject]@{ Id = $id; At = $At; Action = $Action; Text = $Text; Undo = $Undo; Undone = $false }) + @($current.Changes)
            return (Save-WinForgeChanges -Changes $changes)
        }

        if ($saved) { return $id }
    }
    catch {
        Write-Verbose "Histórico de mudanças: $($_.Exception.Message)"
    }
    finally {
        Resume-WinForgeStop
    }

    # A mudança já foi feita, e quem anota não espera a resposta: o aviso sai daqui, na tela e no log da ação, para a
    # pessoa saber que o desfazer não vai estar no Histórico.
    if (Get-Command Write-WinForgeStatus -ErrorAction SilentlyContinue) {
        Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'A mudança foi feita, mas não entrou no Histórico de mudanças: o arquivo dele está em uso ou não pôde ser gravado.')
    }

    return ""
}


function Set-WinForgeChangeUndone {
    param (
        [Parameter(Mandatory)][string]$Id
    )

    [void](Invoke-WinForgeStateLock -ScriptBlock {
            $current = Get-WinForgeChanges -Status
            if ($current.Status -eq "Unreadable") { return }

            $changes = @($current.Changes)

            foreach ($change in $changes) {
                if ($change.Id -eq $Id) { $change.Undone = $true }
            }

            [void](Save-WinForgeChanges -Changes $changes)
        })
}


function Set-WinForgeChangesUndone {
    # Marca como desfeitas as mudanças ainda ativas de um tipo com um dado valor (por exemplo, o ajuste "explorer.ext"
    # desfeito pela página Ajustes do Windows): elas não aparecem mais para desfazer. Falha em silêncio.
    param (
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][string]$Value
    )

    try {
        [void](Invoke-WinForgeStateLock -ScriptBlock {
                $current = Get-WinForgeChanges -Status
                if ($current.Status -eq "Unreadable") { return }

                $changes = @($current.Changes)
                $marked = 0

                foreach ($change in $changes) {
                    if ($change.Undone -or $null -eq $change.Undo) { continue }
                    if ([string](Get-WinForgeJsonValue -Object $change.Undo -Name "Kind" -Default "") -ne $Kind) { continue }
                    if ([string](Get-WinForgeJsonValue -Object $change.Undo -Name $Key -Default "") -ne $Value) { continue }

                    $change.Undone = $true
                    $marked++
                }

                if ($marked -gt 0) { [void](Save-WinForgeChanges -Changes $changes) }
            })
    }
    catch {
        Write-Verbose "Histórico de mudanças: $($_.Exception.Message)"
    }
}


# Os tipos de desfazer que o Undo-WinForgeChange (Journal) sabe fazer, um para cada caso do switch dele. Uma anotação de
# outro tipo (gravada por uma versão mais nova ou de desenvolvimento) fica no histórico sem o desfazer: o botão só
# apareceria para falhar.
$script:WinForgeUndoKinds = @("registry", "startup", "tweak", "tweak-off", "dns", "feature", "keyboard-hotkeys", "winget-pin")

function Test-WinForgeChangeUndoable {
    # Se a mudança tem como ser desfeita agora (tem um modo de desfazer que esta versão conhece e ainda não foi desfeita).
    param (
        [Parameter(Mandatory)]$Change
    )

    if ($Change.Undone -or $null -eq $Change.Undo) { return $false }

    return ([string](Get-WinForgeJsonValue -Object $Change.Undo -Name "Kind" -Default "") -in $script:WinForgeUndoKinds)
}


function Add-WinForgeUninstalledProgram {
    # Guarda o nome e o ID de um programa desinstalado pelo WinForge, para a busca de restos (os 50 mais recentes).
    param (
        [Parameter(Mandatory)][string]$Name,
        [string]$Id = ""
    )

    try {
        [void](Invoke-WinForgeStateLock -ScriptBlock {
                $list = @(Get-WinForgeSetting -Name "UninstalledPrograms" -Default @()) | Where-Object { $null -ne $_ -and [string](Get-WinForgeJsonValue -Object $_ -Name "Name" -Default "") -ne $Name }
                $list = @([PSCustomObject]@{ Name = $Name; Id = $Id; At = (Get-Date).ToString("yyyy-MM-dd", [System.Globalization.CultureInfo]::InvariantCulture) }) + @($list) | Select-Object -First 50
                [void](Set-WinForgeSetting -Name "UninstalledPrograms" -Value @($list))
            })
    }
    catch {
        Write-Verbose "Não foi possível guardar o programa desinstalado: $($_.Exception.Message)"
    }
}

Export-ModuleMember -Function *
