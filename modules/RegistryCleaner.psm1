# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Guilherme Henn

# Limpeza do registro: remove só referências quebradas, isto é, entradas que apontam para arquivos que não existem mais
# (programas desinstalados que deixaram a entrada para trás, atalhos de inicialização para um .exe apagado...).
#
# É uma limpeza conservadora de propósito. Nada é removido sem backup (um .reg das chaves inteiras e um .json dos valores
# soltos), e o backup desfaz tudo pelo Histórico de mudanças. O WinForge não promete deixar o PC mais rápido com isso (a
# Microsoft não dá suporte a limpadores de registro, KB 2563254): o ganho é um registro sem referências quebradas e listas
# (inicialização, Aplicativos instalados) sem entradas fantasmas. Por isso ela fica em Limpeza e, desmarcada, no Verificar o
# PC, e não entra no Otimizar.


# ---------------------------------------------------------------------------
# O que procurar
# ---------------------------------------------------------------------------

function ConvertTo-WinForgeRegExePath {
    # "HKLM:\SOFTWARE\X" vira "HKLM\SOFTWARE\X", como o reg.exe espera.
    param ([Parameter(Mandatory)][string]$Path)

    return ($Path -replace '^(HKLM|HKCU|HKCR|HKU):\\', '$1\')
}


function Get-WinForgeRegistryChildValues {
    # As subchaves de uma chave, cada uma com os valores dela (Name, Path, Values). Chave ausente ou sem acesso = vazio. Uma
    # subchave que não pode ser lida fica de fora sozinha: sem saber o que há nela, ela não pode ser dada como quebrada.
    param ([Parameter(Mandatory)][string]$Path)

    # Uma lista, e não um array com +=: uma chave pode ter milhares de subchaves, e cada += copiaria o array inteiro.
    $children = New-Object System.Collections.Generic.List[object]

    foreach ($key in @(Get-ChildItem -LiteralPath $Path -ErrorAction SilentlyContinue)) {
        try {
            $values = @{}

            foreach ($name in $key.GetValueNames()) {
                $values[[string]$name] = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            }

            $full = [string]$key.PSPath -replace '^Microsoft\.PowerShell\.Core\\Registry::HKEY_LOCAL_MACHINE', 'HKLM:' -replace '^Microsoft\.PowerShell\.Core\\Registry::HKEY_CURRENT_USER', 'HKCU:'
            $children.Add([PSCustomObject]@{ Name = $key.PSChildName; Path = $full; Values = $values })
        }
        catch {
            Write-Verbose "Registro, $($key.PSChildName): $($_.Exception.Message)"
        }
    }

    return $children.ToArray()
}


function New-WinForgeRegistryIssue {
    # Uma referência quebrada. Value vazio = a chave inteira sai; senão, só aquele valor. Admin: a chave é do HKLM.
    param (
        [Parameter(Mandatory)][string]$Category,
        [Parameter(Mandatory)][string]$Key,
        [AllowEmptyString()][string]$Value = "",
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Missing
    )

    return [PSCustomObject]@{
        Category = $Category
        Key      = $Key
        Value    = $Value
        Name     = $Name
        Missing  = $Missing
        Admin    = ($Key -like "HKLM:*")
    }
}


function Get-WinForgeRegistryRoots {
    <#
    As chaves onde cada categoria procura (-Category), ou todas. É a mesma lista que o desfazer usa para conferir os
    backups (Get-WinForgeRegistryBackupRoots): escrita uma vez só, as duas não têm como se desencontrar.
    #>
    param ([string]$Category = "")

    $current = "Microsoft\Windows\CurrentVersion"
    $all = [ordered]@{
        "uninstall"   = @("HKCU:\Software\$current\Uninstall", "HKLM:\SOFTWARE\$current\Uninstall", "HKLM:\SOFTWARE\WOW6432Node\$current\Uninstall")
        "run"         = @("HKCU:\Software\$current\Run", "HKLM:\SOFTWARE\$current\Run", "HKLM:\SOFTWARE\WOW6432Node\$current\Run")
        "app-paths"   = @("HKCU:\Software\$current\App Paths", "HKLM:\SOFTWARE\$current\App Paths")
        "mui-cache"   = @("HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\MuiCache")
        "shared-dlls" = @("HKLM:\SOFTWARE\$current\SharedDLLs", "HKLM:\SOFTWARE\WOW6432Node\$current\SharedDLLs")
        "help-files"  = @("HKLM:\SOFTWARE\Microsoft\Windows\Help", "HKLM:\SOFTWARE\Microsoft\Windows\HTML Help")
        "fonts"       = @("HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts")
    }

    if ($Category) { return @($all[$Category]) }

    return @(foreach ($roots in $all.Values) { $roots })
}


function Get-WinForgeRegistryCategories {
    # As categorias, na ordem da tela. Admin: precisa de Administrador para remover (fica fora da busca sem ele).
    return @(
        [PSCustomObject]@{ Id = "uninstall"; Label = (Get-WinForgeText 'Desinstaladores que não existem mais'); Description = (Get-WinForgeText 'Programas que sumiram, mas continuam em Aplicativos instalados'); Admin = $false },
        [PSCustomObject]@{ Id = "run"; Label = (Get-WinForgeText 'Inicialização apontando para arquivos apagados'); Description = (Get-WinForgeText 'Ao entrar no Windows, ele tenta abrir algo que não existe mais'); Admin = $false },
        [PSCustomObject]@{ Id = "app-paths"; Label = (Get-WinForgeText 'Atalhos de nome de programas apagados'); Description = (Get-WinForgeText 'Nomes de programas que o Executar e o Iniciar não conseguem mais abrir'); Admin = $false },
        [PSCustomObject]@{ Id = "mui-cache"; Label = (Get-WinForgeText 'Nomes guardados de programas apagados'); Description = (Get-WinForgeText 'Cache que o Explorador guarda de cada programa já aberto'); Admin = $false },
        [PSCustomObject]@{ Id = "shared-dlls"; Label = (Get-WinForgeText 'Bibliotecas compartilhadas que não existem mais'); Description = (Get-WinForgeText 'Contagem de uso de bibliotecas já removidas'); Admin = $true },
        [PSCustomObject]@{ Id = "help-files"; Label = (Get-WinForgeText 'Arquivos de ajuda que não existem mais'); Description = (Get-WinForgeText 'Ajudas (.chm, .hlp) de programas desinstalados'); Admin = $true },
        [PSCustomObject]@{ Id = "fonts"; Label = (Get-WinForgeText 'Fontes que não existem mais'); Description = (Get-WinForgeText 'Fontes registradas cujo arquivo foi apagado'); Admin = $true }
    )
}


function Test-WinForgeInstallerCachePath {
    <#
    Verdadeiro para um desinstalador guardado na pasta de cache de um instalador, e não na do programa: Package Cache
    (pacotes WiX/Burn, como os Redistribuíveis do Visual C++), Caphyon (Advanced Installer) e InstallShield Installation
    Information. Outro programa de limpeza pode ter esvaziado esse cache com o programa ainda instalado; sem o
    desinstalador ali, não dá para saber se o programa saiu.
    #>
    param ([AllowEmptyString()][string]$Path)

    return ([string]$Path -match '\\(Package Cache|Caphyon|[^\\]*Installation Information)\\')
}


function Get-WinForgeDisplayIconPath {
    # O arquivo do ícone de uma entrada de Aplicativos instalados: "C:\App\app.exe",0 vira C:\App\app.exe.
    param ([AllowEmptyString()][string]$Icon)

    $text = ([string]$Icon).Trim()
    $text = ([regex]::Replace($text, ',\s*-?[0-9]+$', '')).Trim().Trim('"')

    return $text
}


function Find-WinForgeBrokenUninstallEntries {
    <#
    Entradas de Aplicativos instalados cujo desinstalador e pasta de instalação sumiram. As do Windows Installer (MSI)
    e os componentes do sistema ficam de fora: quem cuida delas é o próprio Windows. Também ficam as que ainda têm
    sinal de programa instalado: o ícone (DisplayIcon) num arquivo que existe, ou o desinstalador na pasta de cache de
    um instalador (Test-WinForgeInstallerCachePath), como os pacotes do Visual C++; tirar uma dessas da lista
    esconderia um programa que continua no PC.
    #>
    foreach ($root in @(Get-WinForgeRegistryRoots -Category "uninstall")) {
        foreach ($child in @(Get-WinForgeRegistryChildValues -Path $root)) {
            $values = $child.Values
            $name = [string]$values["DisplayName"]

            if ([string]::IsNullOrWhiteSpace($name)) { continue }
            if ([string]$values["SystemComponent"] -eq "1" -or [string]$values["WindowsInstaller"] -eq "1") { continue }

            if ($values.ContainsKey("BundleCachePath") -or $values.ContainsKey("BundleUpgradeCode")) { continue }

            $target = Get-WinForgeCommandTargetPath -Command ([string]$values["UninstallString"])

            if ([string]::IsNullOrWhiteSpace($target) -or (Test-WinForgeInstallerCachePath -Path $target)) { continue }
            if (-not (Test-WinForgeLocalPathMissing -Path $target)) { continue }

            $icon = Get-WinForgeDisplayIconPath -Icon ([string]$values["DisplayIcon"])

            if ($icon -and -not (Test-WinForgeLocalPathMissing -Path $icon)) { continue }

            $location = [string]$values["InstallLocation"]

            if (-not [string]::IsNullOrWhiteSpace($location) -and -not (Test-WinForgeLocalPathMissing -Path $location)) { continue }

            # Sem a pasta de instalação registrada, a do desinstalador faz as vezes dela: com a pasta ainda lá, o programa
            # pode estar instalado (só o desinstalador sumiu), e remover a entrada o tiraria da lista de Aplicativos.
            if ([string]::IsNullOrWhiteSpace($location)) {
                $cut = $target.TrimEnd('\').LastIndexOf([char]'\')
                $folder = $(if ($cut -gt 2) { $target.Substring(0, $cut) } else { "" })

                if (-not [string]::IsNullOrWhiteSpace($folder) -and -not (Test-WinForgeLocalPathMissing -Path $folder)) { continue }
            }

            New-WinForgeRegistryIssue -Category "uninstall" -Key $child.Path -Name $name.Trim() -Missing $target
        }
    }
}


function Find-WinForgeBrokenRunEntries {
    # Valores das chaves Run que abrem um arquivo que não existe mais.
    foreach ($root in @(Get-WinForgeRegistryRoots -Category "run")) {
        $values = Get-WinForgeRegistryValues -Path $root

        foreach ($name in @($values.Keys)) {
            $target = Get-WinForgeCommandTargetPath -Command ([string]$values[$name])

            if ($target -and (Test-WinForgeLocalPathMissing -Path $target)) {
                New-WinForgeRegistryIssue -Category "run" -Key $root -Value $name -Name $name -Missing $target
            }
        }
    }
}


function Find-WinForgeBrokenAppPaths {
    # App Paths: o nome curto de um programa (ex.: winword.exe) apontando para um arquivo que não existe mais.
    foreach ($root in @(Get-WinForgeRegistryRoots -Category "app-paths")) {
        foreach ($child in @(Get-WinForgeRegistryChildValues -Path $root)) {
            $target = ([string]$child.Values[""]).Trim()

            # Entre aspas, o caminho é o que está dentro delas ("C:\X\x.exe" /arg); sem aspas, o valor inteiro.
            if ($target.StartsWith('"', [StringComparison]::Ordinal)) { $target = Get-WinForgeCommandTargetPath -Command $target }

            if ($target -and (Test-WinForgeLocalPathMissing -Path $target)) {
                New-WinForgeRegistryIssue -Category "app-paths" -Key $child.Path -Name $child.Name -Missing $target
            }
        }
    }
}


function Find-WinForgeStaleMuiCache {
    # MuiCache: "C:\App\app.exe.FriendlyAppName" e "C:\App\app.exe.ApplicationCompany" de programas apagados.
    $root = @(Get-WinForgeRegistryRoots -Category "mui-cache")[0]
    $values = Get-WinForgeRegistryValues -Path $root

    foreach ($name in @($values.Keys)) {
        $match = [regex]::Match([string]$name, '^(.+\.(exe|dll))\.[A-Za-z]+$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

        if ($match.Success -and (Test-WinForgeLocalPathMissing -Path $match.Groups[1].Value)) {
            New-WinForgeRegistryIssue -Category "mui-cache" -Key $root -Value $name -Name ([IO.Path]::GetFileName($match.Groups[1].Value)) -Missing $match.Groups[1].Value
        }
    }
}


function Find-WinForgeMissingSharedDlls {
    # Os caminhos escritos por instaladores de 32 bits (System32 querendo dizer SysWOW64) são conferidos dos dois jeitos
    # (Test-WinForgeLocalPathMissing).
    foreach ($root in @(Get-WinForgeRegistryRoots -Category "shared-dlls")) {
        $values = Get-WinForgeRegistryValues -Path $root

        foreach ($name in @($values.Keys)) {
            if (Test-WinForgeLocalPathMissing -Path $name) {
                New-WinForgeRegistryIssue -Category "shared-dlls" -Key $root -Value $name -Name ([IO.Path]::GetFileName($name)) -Missing $name
            }
        }
    }
}


function Find-WinForgeMissingHelpFiles {
    # Help e HTML Help: o nome do arquivo de ajuda (valor) e a pasta dele (dado).
    foreach ($root in @(Get-WinForgeRegistryRoots -Category "help-files")) {
        $values = Get-WinForgeRegistryValues -Path $root

        foreach ($name in @($values.Keys)) {
            $folder = [string]$values[$name]

            if ([string]::IsNullOrWhiteSpace($folder)) { continue }

            # Sem Join-Path: com a pasta numa unidade que não existe mais, ele escreve um erro a cada entrada.
            $file = $folder.Trim().TrimEnd('\') + "\" + [string]$name

            if (Test-WinForgeLocalPathMissing -Path $file) {
                New-WinForgeRegistryIssue -Category "help-files" -Key $root -Value $name -Name $name -Missing $file
            }
        }
    }
}


function Find-WinForgeMissingFonts {
    # Fontes registradas: o dado é o arquivo, na pasta Fonts do Windows (nome simples) ou em qualquer lugar (caminho completo).
    $windows = Get-WinForgeWindowsFolder
    $root = @(Get-WinForgeRegistryRoots -Category "fonts")[0]
    $values = Get-WinForgeRegistryValues -Path $root

    foreach ($name in @($values.Keys)) {
        $file = [string]$values[$name]

        if ([string]::IsNullOrWhiteSpace($file)) { continue }

        $full = $(if ($file -match '^[A-Za-z]:\\') { $file } else { "$windows\Fonts\$file" })

        if (Test-WinForgeLocalPathMissing -Path $full) {
            New-WinForgeRegistryIssue -Category "fonts" -Key $root -Value $name -Name $name -Missing $full
        }
    }
}


function Find-WinForgeRegistryIssues {
    <#
    Procura as referências quebradas nas categorias pedidas (padrão: todas). Sem Administrador, as categorias que só
    existem no HKLM ficam de fora, e as entradas do HKLM das outras também: não daria para removê-las.
    #>
    param (
        [string[]]$Categories = @(Get-WinForgeRegistryCategories | ForEach-Object { $_.Id }),
        [bool]$IncludeMachine = (Test-WinForgeAdministrator)
    )

    if (Test-WinForgeRegistryViewMismatch) {
        throw (Get-WinForgeRegistryViewMismatchText)
    }

    # Os valores com %SystemRoot% ou %ProgramFiles% são lidos com as variáveis deste processo.
    Assert-WinForgeFolderVariablesTrusted

    $finders = @{
        "uninstall"   = "Find-WinForgeBrokenUninstallEntries"
        "run"         = "Find-WinForgeBrokenRunEntries"
        "app-paths"   = "Find-WinForgeBrokenAppPaths"
        "mui-cache"   = "Find-WinForgeStaleMuiCache"
        "shared-dlls" = "Find-WinForgeMissingSharedDlls"
        "help-files"  = "Find-WinForgeMissingHelpFiles"
        "fonts"       = "Find-WinForgeMissingFonts"
    }

    $issues = @()

    foreach ($category in @(Get-WinForgeRegistryCategories)) {
        if ($Categories -notcontains $category.Id) { continue }
        if ($category.Admin -and -not $IncludeMachine) { continue }

        try {
            $issues += @(& $finders[$category.Id])
        }
        catch {
            Write-Verbose "Categoria $($category.Id) ilegível: $($_.Exception.Message)"
        }
    }

    if (-not $IncludeMachine) {
        $issues = @($issues | Where-Object { -not $_.Admin })
    }

    return @($issues | Where-Object { $null -ne $_ })
}


# ---------------------------------------------------------------------------
# Backup e remoção
# ---------------------------------------------------------------------------

function Get-WinForgeRegistryBackupFolder {
    # A pasta dos backups. Quem salva a cria (Export-WinForgeRegistryBackup); o desfazer só lê.
    return (Join-Path (Get-WinForgeDataPath) "RegistryBackups")
}


function Get-WinForgeRegistryValueRecord {
    <#
    O que é preciso para recriar um valor: Key, Name, Kind (o tipo, como RegistryValueKind) e Data, com as variáveis de
    ambiente sem expandir. Binário vai em Base64 e números em texto, para o JSON não mudar nada. $null quando o valor não
    existe; Kind vazio quando o tipo não cabe no JSON (aí a chave vai inteira para o .reg). Lança erro se a chave não
    puder ser lida: sem saber o que havia, o valor não pode sair.
    #>
    param (
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )

    $item = Get-Item -LiteralPath $Key -ErrorAction Stop

    if (@($item.GetValueNames()) -notcontains $Name) { return $null }

    $kind = [string]$item.GetValueKind($Name)
    $raw = $item.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $data = $null

    if ($kind -eq "String" -or $kind -eq "ExpandString") { $data = [string]$raw }
    elseif ($kind -eq "DWord") { $data = ([int]$raw).ToString($invariant) }
    elseif ($kind -eq "QWord") { $data = ([int64]$raw).ToString($invariant) }
    elseif ($kind -eq "Binary") { $data = [Convert]::ToBase64String([byte[]]$raw) }
    elseif ($kind -eq "MultiString") { $data = @([string[]]$raw) }
    else { $kind = "" }

    return [PSCustomObject]@{ Key = $Key; Name = $Name; Kind = $kind; Data = $data }
}


function Export-WinForgeRegistryBackup {
    <#
    Salva o que vai mudar antes de mexer. Chaves inteiras (programas em Aplicativos instalados, App Paths) vão para um
    .reg, que o desfazer importa. Valores soltos (Run, MuiCache, SharedDLLs, ajudas, fontes) vão para um .json com a chave,
    o nome, o tipo e o dado de cada um: o desfazer recria só esses valores, e não a chave inteira, que voltaria também
    os valores que outros programas mudaram depois. Devolve File (o .reg, ou "") e Values (o .json, ou ""); lança erro
    se algo não pôde ser salvo (aí nada é removido). Como Administrador, as partes do reg export passam por uma pasta que só
    os Administradores alteram: outro programa da conta não troca o que entra no backup.
    #>
    param (
        [Parameter(Mandatory)][object[]]$Issues,
        [datetime]$At = (Get-Date)
    )

    $folder = Get-WinForgeRegistryBackupFolder
    [void](New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop)

    # Uma pasta que é atalho para outro lugar faria o WinForge gravar lá, como Administrador.
    if (([int](Get-Item -LiteralPath $folder -Force -ErrorAction Stop).Attributes -band [int][IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw (Get-WinForgeText 'a pasta dos backups do registro aponta para outro lugar: {0}' "$folder")
    }

    $stamp = $At.ToString('yyyy-MM-dd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    $file = Join-Path $folder "registro-$stamp.reg"
    $valuesFile = Join-Path $folder "registro-$stamp.json"
    $records = New-Object System.Collections.Generic.List[object]
    $recorded = @{}
    $keys = New-Object System.Collections.Generic.List[string]

    foreach ($issue in $Issues) {
        if ([string]::IsNullOrEmpty($issue.Value)) {
            if (-not $keys.Contains([string]$issue.Key)) { $keys.Add([string]$issue.Key) }
            continue
        }

        $id = "$($issue.Key)|$($issue.Value)".ToLowerInvariant()
        if ($recorded.ContainsKey($id)) { continue }
        $recorded[$id] = $true

        try {
            $record = Get-WinForgeRegistryValueRecord -Key $issue.Key -Name $issue.Value
        }
        catch {
            throw (Get-WinForgeText 'não foi possível salvar o backup de {0}' "$(ConvertTo-WinForgeRegExePath -Path $issue.Key)")
        }

        # Valor que já não existe: não há o que salvar (e a remoção dele vai falhar e ser contada).
        if ($null -eq $record) { continue }

        if ([string]::IsNullOrEmpty($record.Kind)) {
            # Tipo raro, que o JSON não guardaria igual: a chave inteira vai para o .reg.
            if (-not $keys.Contains([string]$issue.Key)) { $keys.Add([string]$issue.Key) }
            continue
        }

        $records.Add($record)
    }

    $regFile = ""

    if ($keys.Count -gt 0) {
        # O reg export grava em UTF-16 com o cabeçalho "Windows Registry Editor Version 5.00": o arquivo final leva o
        # cabeçalho uma vez e o resto de cada parte.
        $builder = New-Object System.Text.StringBuilder
        [void]$builder.AppendLine("Windows Registry Editor Version 5.00")
        $private = $(if (Test-WinForgeAdministrator) { New-WinForgePrivateFolder -Prefix "WinForge-registro" } else { "" })
        $partFile = Join-Path $(if ($private) { $private } else { $folder }) "parte-$([guid]::NewGuid().ToString('N')).reg"

        try {
            foreach ($key in $keys) {
                $run = Invoke-WinForgeCapture -FilePath "reg" -Arguments @("export", (ConvertTo-WinForgeRegExePath -Path $key), $partFile, "/y")

                if ($run.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $partFile -PathType Leaf)) {
                    throw (Get-WinForgeText 'não foi possível salvar o backup de {0}' "$(ConvertTo-WinForgeRegExePath -Path $key)")
                }

                $body = [IO.File]::ReadAllText($partFile) -replace '^\uFEFF?Windows Registry Editor Version 5\.00\r?\n', ''
                [void]$builder.AppendLine("")
                [void]$builder.Append($body.TrimEnd())
                [void]$builder.AppendLine("")
                Remove-Item -LiteralPath $partFile -Force -ErrorAction Stop
            }
        }
        finally {
            if ($private) { Remove-WinForgeFolder -Path $private -Quiet } else { Remove-Item -LiteralPath $partFile -Force -ErrorAction SilentlyContinue }
        }

        [IO.File]::WriteAllText($file, $builder.ToString(), [System.Text.Encoding]::Unicode)
        $regFile = $file
    }

    $jsonFile = ""

    if ($records.Count -gt 0) {
        try {
            Write-WinForgeStateJson -Path $valuesFile -InputObject ([ordered]@{ Format = "WinForge.RegistryValues"; Version = 1; Values = $records.ToArray() }) -Depth 6
        }
        catch {
            if ($regFile) { Remove-Item -LiteralPath $regFile -Force -ErrorAction SilentlyContinue }
            throw (Get-WinForgeText 'não foi possível salvar o backup dos valores do registro: {0}' "$(Get-WinForgeErrorReason -ErrorRecord $_)")
        }

        $jsonFile = $valuesFile
    }

    return [PSCustomObject]@{ File = $regFile; Values = $jsonFile }
}


function Test-WinForgeRegistryIssuePresent {
    # Se o que a referência aponta ainda está no registro: a chave (Value vazio) ou o valor. Ilegível = não está.
    param ([Parameter(Mandatory)]$Issue)

    if ([string]::IsNullOrEmpty([string]$Issue.Value)) { return (Test-Path -LiteralPath $Issue.Key) }

    return (Test-WinForgeRegistryValuePresent -Key $Issue.Key -Name ([string]$Issue.Value))
}


function Remove-WinForgeRegistryValueExact {
    <#
    Remove um valor pelo nome exato. O -Name do Remove-ItemProperty trata colchetes e asteriscos de um jeito que muda
    com a versão do PowerShell e com o -LiteralPath: um nome como C:\App[1]\app.exe.FriendlyAppName poderia casar com
    outro valor (que sairia sem backup) ou com nenhum (e a remoção falharia sempre). Aqui o nome vai direto para o
    Windows, sem curinga nenhum. Um valor que já não existe não é erro.
    #>
    param (
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )

    $match = [regex]::Match($Key, '^(HKCU|HKLM):\\(.+)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

    if (-not $match.Success) { throw (Get-WinForgeText 'chave do registro não reconhecida: {0}' "$Key") }

    $hive = $(if ($match.Groups[1].Value -ieq "HKLM") { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser })
    $subKey = $hive.OpenSubKey($match.Groups[2].Value, $true)

    if ($null -eq $subKey) { return }

    try {
        $subKey.DeleteValue($Name, $false)
    }
    finally {
        $subKey.Close()
    }
}


function Remove-WinForgeRegistryIssue {
    # Remove a referência quebrada: o valor, ou a chave inteira quando Value é vazio.
    param ([Parameter(Mandatory)]$Issue)

    if ([string]::IsNullOrEmpty($Issue.Value)) {
        Remove-Item -LiteralPath $Issue.Key -Recurse -Force -ErrorAction Stop
    }
    else {
        Remove-WinForgeRegistryValueExact -Key $Issue.Key -Name ([string]$Issue.Value)
    }
}


function Clear-WinForgeRegistryIssues {
    <#
    Salva o backup e remove as referências dadas, sem perguntar nada (a Verificação do PC e a tela usam esta parte).
    Anota a mudança no Histórico com o desfazer. Devolve um WinForge.Result com Data.Backup (o primeiro arquivo de
    backup), Data.BackupFiles (o .reg e/ou o .json) e Data.Removed.
    #>
    param (
        [Parameter(Mandatory)][object[]]$Issues
    )

    if (Test-WinForgeRegistryViewMismatch) {
        throw (Get-WinForgeRegistryViewMismatchText)
    }

    # A mesma regra da busca: a conferência de antes de remover também lê os caminhos com as variáveis.
    Assert-WinForgeFolderVariablesTrusted

    # A busca pode ter sido minutos antes (a Verificação do PC lista e só depois corrige): um disco ligado nesse
    # meio-tempo, ou um programa reinstalado, faz o arquivo voltar a existir, e a referência deixa de estar quebrada. O que
    # já saiu do registro (um desinstalador que tirou a própria chave) também fica de fora: não há o que salvar nem tirar.
    $present = @($Issues | Where-Object { $null -ne $_ -and (Test-WinForgeRegistryIssuePresent -Issue $_) })
    $gone = $Issues.Count - $present.Count
    $current = @($present | Where-Object { Test-WinForgeLocalPathMissing -Path ([string]$_.Missing) })
    $back = $present.Count - $current.Count
    $removed = 0
    $failures = @()
    $backup = $null
    $backupFiles = @()

    if ($current.Count -gt 0) {
        $backup = Export-WinForgeRegistryBackup -Issues $current
        $backupFiles = @(@([string]$backup.File, [string]$backup.Values) | Where-Object { -not [string]::IsNullOrEmpty($_) })
    }

    # Cada referência sai e é anotada sem o Parar no meio; ele vale entre uma e outra.
    Suspend-WinForgeStop

    try {
        foreach ($issue in $current) {
            if (Test-WinForgeStopAsked) { break }

            try {
                Remove-WinForgeRegistryIssue -Issue $issue
                $removed++
            }
            catch {
                $failures += "$($issue.Name): $(Get-WinForgeErrorReason -ErrorRecord $_)"
            }
        }
    }
    finally {
        # No finally: parar a ação no meio não deixa sem anotação (e sem o desfazer) o que já saiu.
        if ($removed -gt 0) {
            # File: as chaves inteiras (.reg); Values: os valores soltos (.json). Qualquer um dos dois pode faltar.
            [void](Add-WinForgeChange -Action (Get-WinForgeText 'Limpeza do registro') -Text (Format-WinForgeCount -Count $removed -One (Get-WinForgeText 'referência removida') -Many (Get-WinForgeText 'referências removidas')) -Undo @{ Kind = "registry"; File = [string]$backup.File; Values = [string]$backup.Values })
        }

        Resume-WinForgeStop
    }

    $removedText = Format-WinForgeCount -Count $removed -One (Get-WinForgeText 'referência removida') -Many (Get-WinForgeText 'referências removidas')

    $keptParts = @()
    if ($back -gt 0) { $keptParts += Format-WinForgeCount -Count $back -One (Get-WinForgeText 'referência voltou a apontar para um arquivo que existe e ficou') -Many (Get-WinForgeText 'referências voltaram a apontar para arquivos que existem e ficaram') }
    if ($gone -gt 0) { $keptParts += Format-WinForgeCount -Count $gone -One (Get-WinForgeText 'referência já tinha saído do registro') -Many (Get-WinForgeText 'referências já tinham saído do registro') }
    if ($keptParts.Count -gt 0) { $removedText += "; " + ($keptParts -join "; ") }

    $data = @{ Backup = $(if ($backupFiles.Count -gt 0) { $backupFiles[0] } else { "" }); BackupFiles = $backupFiles; Removed = $removed; Failures = @($failures); Back = $back; Gone = $gone }

    if ($current.Count -eq 0) { return (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'nada a remover: {0}' "$($keptParts -join '; ')") -Data $data) }

    if ($failures.Count -eq 0) { return (New-WinForgeResult -Kind Ok -Detail $removedText -Data $data) }
    if ($removed -eq 0) { return (New-WinForgeResult -Kind Failed -Detail (Get-WinForgeText 'nenhuma referência foi removida') -Data $data) }

    return (New-WinForgeResult -Kind Warning -Detail $(if ($failures.Count -eq 1) { (Get-WinForgeText '{0}; 1 não pôde ser removida' "$removedText") } else { (Get-WinForgeText '{0}; {1} não puderam ser removidas' "$removedText" "$($failures.Count)") }) -Data $data)
}


# ---------------------------------------------------------------------------
# Desfazer
# ---------------------------------------------------------------------------

function Get-WinForgeRegistryBackupRoots {
    <#
    As chaves de onde a limpeza tira alguma coisa (as raízes das buscas acima). O desfazer só devolve o que fica nelas: o
    backup mora em %LOCALAPPDATA%, onde qualquer programa da conta grava sem Administrador, e o desfazer pode rodar como
    Administrador. Um backup que mexe em outra chave não é usado.
    #>
    return @(Get-WinForgeRegistryRoots)
}


function Test-WinForgeRegistryBackupFile {
    <#
    Um arquivo de backup só é usado pelo desfazer se estiver direto na pasta de backups do registro do WinForge, com a
    extensão esperada (.reg para chaves inteiras, .json para valores) e sem ser um atalho para outro arquivo. O caminho
    vem do Histórico de mudanças, que fica em %LOCALAPPDATA% e pode ser alterado por qualquer programa da conta.
    #>
    param (
        [AllowEmptyString()][string]$Path,

        [Parameter(Mandatory)]
        [ValidateSet(".reg", ".json")]
        [string]$Extension
    )

    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if ($Path -match '(^|[\\/])[.][.]([\\/]|$)') { return $false }

    try {
        $full = [IO.Path]::GetFullPath($Path)
        $folder = [IO.Path]::GetFullPath((Get-WinForgeRegistryBackupFolder)).TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
    }
    catch {
        return $false
    }

    if (-not [string]::Equals([IO.Path]::GetDirectoryName($full), $folder, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    if (-not [string]::Equals([IO.Path]::GetExtension($full), $Extension, [StringComparison]::OrdinalIgnoreCase)) { return $false }

    $item = Get-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue

    if ($null -eq $item -or $item.PSIsContainer) { return $false }
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return $false }

    return $true
}


function Test-WinForgeRegistryKeyInBackupRoots {
    # Se a chave é uma das raízes da limpeza ou fica dentro de uma (-Exact: só as próprias raízes, que é de onde saem
    # os valores).
    param (
        [Parameter(Mandatory)][string]$Key,
        [switch]$Exact
    )

    foreach ($root in @(Get-WinForgeRegistryBackupRoots)) {
        if ([string]::Equals($Key, $root, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        if (-not $Exact -and $Key.StartsWith($root + "\", [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }

    return $false
}


function Test-WinForgeRegistryBackupKeys {
    <#
    Confere, antes de importar um .reg de backup, que ele só grava nas chaves da limpeza (Get-WinForgeRegistryBackupRoots)
    e não apaga nada (linhas "[-HKEY...]"). Assim um .reg preparado por outro programa e posto na pasta de backups não
    vira um jeito de gravar qualquer coisa no registro com Administrador.
    #>
    param (
        [Parameter(Mandatory)][string]$Path
    )

    try {
        $text = [IO.File]::ReadAllText($Path)
    }
    catch {
        return $false
    }

    $found = 0

    foreach ($line in ($text -split "`r?`n")) {
        $trimmed = $line.Trim()

        if (-not $trimmed.StartsWith("[", [StringComparison]::Ordinal)) { continue }

        $match = [regex]::Match($trimmed, '^\[(-?)(HKEY_LOCAL_MACHINE|HKEY_CURRENT_USER)\\(.+)\]$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

        if (-not $match.Success -or $match.Groups[1].Value -eq "-") { return $false }

        $hive = $(if ($match.Groups[2].Value -ieq "HKEY_LOCAL_MACHINE") { "HKLM:" } else { "HKCU:" })

        if (-not (Test-WinForgeRegistryKeyInBackupRoots -Key "$hive\$($match.Groups[3].Value)")) { return $false }

        $found++
    }

    return ($found -gt 0)
}


function Test-WinForgeRegistryValuePresent {
    # Se o valor existe hoje. Chave ausente ou ilegível = não existe (recriar vai dizer se dá para gravar ali).
    param (
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )

    try {
        $item = Get-Item -LiteralPath $Key -ErrorAction Stop
    }
    catch {
        return $false
    }

    return (@($item.GetValueNames()) -contains $Name)
}


function Set-WinForgeRegistryValueRecord {
    # Recria um valor do backup, com o mesmo tipo e o mesmo dado.
    param (
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name,
        [Parameter(Mandatory)][string]$Kind,
        $Data
    )

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture

    $value = switch ($Kind) {
        "String" { [string]$Data }
        "ExpandString" { [string]$Data }
        "DWord" { [int]::Parse([string]$Data, $invariant) }
        "QWord" { [int64]::Parse([string]$Data, $invariant) }
        "Binary" { , [Convert]::FromBase64String([string]$Data) }
        "MultiString" { , [string[]]@($Data) }
        default { throw (Get-WinForgeText 'tipo de valor desconhecido: {0}' "$Kind") }
    }

    if (-not (Test-Path -LiteralPath $Key)) {
        [void](New-Item -Path $Key -Force -ErrorAction Stop)
    }

    [void](New-ItemProperty -LiteralPath $Key -Name $Name -Value $value -PropertyType $Kind -Force -ErrorAction Stop)
}


function Restore-WinForgeRegistryValues {
    <#
    Desfaz a remoção de valores a partir do JSON do backup: recria só os que não existem hoje. Um valor que voltou a
    existir (o programa foi reinstalado e o gravou de novo) fica como está; devolver o dado antigo desfaria uma mudança
    que não foi do WinForge. Só valores das chaves da limpeza são recriados. Devolve Restored, Kept e Failed (os nomes
    que não voltaram); lança erro se o arquivo não puder ser lido.
    #>
    param (
        [Parameter(Mandatory)][string]$Path
    )

    $document = ConvertFrom-WinForgeStateText -Path $Path

    if ($null -eq $document) {
        throw (Get-WinForgeText 'não foi possível ler o backup dos valores do registro')
    }

    $restored = 0
    $kept = 0
    $failed = @()

    foreach ($entry in @(Get-WinForgeJsonValue -Object $document -Name "Values" -Default @())) {
        if ($null -eq $entry) { continue }

        $key = [string](Get-WinForgeJsonValue -Object $entry -Name "Key" -Default "")
        $name = [string](Get-WinForgeJsonValue -Object $entry -Name "Name" -Default "")
        $kind = [string](Get-WinForgeJsonValue -Object $entry -Name "Kind" -Default "")
        $data = Get-WinForgeJsonValue -Object $entry -Name "Data" -Default $null

        if (-not (Test-WinForgeRegistryKeyInBackupRoots -Key $key -Exact) -or $kind -notin @("String", "ExpandString", "DWord", "QWord", "Binary", "MultiString")) {
            $failed += $name
            continue
        }

        try {
            if (Test-WinForgeRegistryValuePresent -Key $key -Name $name) {
                $kept++
                continue
            }

            Set-WinForgeRegistryValueRecord -Key $key -Name $name -Kind $kind -Data $data
            $restored++
        }
        catch {
            $failed += $name
        }
    }

    return [PSCustomObject]@{ Restored = $restored; Kept = $kept; Failed = @($failed) }
}


function Import-WinForgeRegistryBackup {
    <#
    Devolve ao registro um .reg de backup da limpeza (reg import) e devolve o resultado do reg. Como Administrador, o que é
    conferido e importado é uma cópia numa pasta que só os Administradores alteram: o arquivo original fica em
    %LOCALAPPDATA%, e outro programa da conta poderia trocá-lo entre a conferência das chaves e a leitura do reg, para gravar
    qualquer chave com os direitos do WinForge. Lança erro quando a cópia não pode ser feita ou mexe em outras chaves.
    #>
    param ([Parameter(Mandatory)][string]$Path)

    # Sem Administrador, o reg só alcança o que qualquer programa da conta já alcança.
    if (-not (Test-WinForgeAdministrator)) { return (Invoke-WinForgeCapture -FilePath "reg" -Arguments @("import", $Path)) }

    $folder = New-WinForgePrivateFolder -Prefix "WinForge-registro"

    try {
        $copy = Join-Path $folder "backup.reg"
        Copy-Item -LiteralPath $Path -Destination $copy -Force -ErrorAction Stop

        if (-not (Test-WinForgeRegistryBackupKeys -Path $copy)) { throw (Get-WinForgeText 'o backup do registro mexe em chaves que a limpeza não toca e não foi usado') }

        return (Invoke-WinForgeCapture -FilePath "reg" -Arguments @("import", $copy))
    }
    finally {
        Remove-WinForgeFolder -Path $folder -Quiet
    }
}


# ---------------------------------------------------------------------------
# Ação
# ---------------------------------------------------------------------------

function Invoke-WinForgeRegistryCleanup {
    $title = (Get-WinForgeText 'Limpar o registro')

    Enter-WinForgeAction -Title $title

    $final = New-WinForgeResult -Kind Ok -Title $title

    try {
        $isAdmin = Test-WinForgeAdministrator

        Write-Progress -Activity $title -Status (Get-WinForgeText 'procurando referências a arquivos que não existem mais')

        try {
            $issues = @(Find-WinForgeRegistryIssues -IncludeMachine $isAdmin)
        }
        finally {
            Write-Progress -Activity $title -Completed
        }

        if (-not $isAdmin) {
            Write-WinForgeStatus -Type Info -Message (Get-WinForgeText 'Sem Administrador, só as entradas do seu usuário entram. Para incluir as do PC todo, feche o WinForge, abra de novo e aceite o aviso do Windows.')
        }

        if ($issues.Count -eq 0) {
            Write-WinForgeStatus -Type Success -Message (Get-WinForgeText 'Nenhuma referência quebrada foi encontrada.')
            Exit-WinForgeAction -Result (New-WinForgeResult -Kind Ok -Detail (Get-WinForgeText 'nenhuma referência quebrada') -Title $title)
            return
        }

        $categories = @(Get-WinForgeRegistryCategories | Where-Object { $id = $_.Id; @($issues | Where-Object { $_.Category -eq $id }).Count -gt 0 })

        foreach ($category in $categories) {
            Write-WinForgeKeyValue -Label $category.Label -Value (Format-WinForgeNumber -Value @($issues | Where-Object { $_.Category -eq $category.Id }).Count) -LabelWidth 48 -Passing
        }

        Write-Host ""
        [void](Write-WinForgeOtherAccountNotice -What 'as entradas do registro do usuário')

        # A lista completa fica nos detalhes técnicos: a chave, o valor e o arquivo que falta.
        foreach ($issue in $issues) {
            Write-Host (Get-WinForgeText '  {0}{1} -> falta {2}' "$(ConvertTo-WinForgeRegExePath -Path $issue.Key)" "$(if ($issue.Value) { ' : ' + $issue.Value })" "$($issue.Missing)") -ForegroundColor DarkGray
        }

        Write-Host ""
        Write-WinForgeStatus -Type Info -Passing -Message (Get-WinForgeText 'O WinForge salva um backup antes, e o Histórico de mudanças desfaz tudo. Isso não deixa o PC mais rápido: só tira entradas que levam a lugar nenhum.')
        Write-Host ""

        $options = @(
            foreach ($category in $categories) {
                $inCategory = @($issues | Where-Object { $_.Category -eq $category.Id })
                $examples = Join-WinForgeList -Items @($inCategory | ForEach-Object { $_.Name } | Select-Object -Unique -First 3)
                # Bibliotecas compartilhadas vêm desmarcadas: é uma contagem que os instaladores consultam, e quem decide
                # é a pessoa.
                @{ Key = $category.Id; Label = "$($category.Label) ($($inCategory.Count))"; Description = (Get-WinForgeText '{0}. Ex.: {1}' "$($category.Description)" "$examples"); Selected = ($category.Id -ne "shared-dlls") }
            }
        )

        $picked = Read-WinForgeMultiSelect -Message (Get-WinForgeText 'O que remover do registro?') -Options $options -ConfirmLabel (Get-WinForgeText 'Remover')

        if ($null -eq $picked -or @($picked).Count -eq 0) {
            Write-WinForgeStatus -Type Warning -Message (Get-WinForgeText 'Operação cancelada.')
            Exit-WinForgeAction -Result (New-WinForgeResult -Kind Skipped -Detail (Get-WinForgeText 'cancelado pelo usuário') -Title $title)
            return
        }

        $chosen = @($issues | Where-Object { @($picked) -contains $_.Category })

        Write-Progress -Activity $title -Status (Get-WinForgeText 'salvando o backup e removendo')

        try {
            $result = Clear-WinForgeRegistryIssues -Issues $chosen
        }
        finally {
            Write-Progress -Activity $title -Completed
        }

        foreach ($backupFile in @($result.Data.BackupFiles)) {
            Write-WinForgeKeyValue -Label (Get-WinForgeText 'Backup') -Value $backupFile -Passing
        }

        Write-Host ""

        foreach ($failure in @($result.Data.Failures) | Select-Object -First 5) {
            Write-WinForgeStatus -Type Error -Message "$failure."
        }

        if ([int]$result.Data.Removed -gt 0) {
            $removedText = Format-WinForgeCount -Count ([int]$result.Data.Removed) -One (Get-WinForgeText 'referência removida') -Many (Get-WinForgeText 'referências removidas')
            Write-WinForgeStatus -Type Success -Passing -Message "$removedText."
            Write-WinForgeStatus -Type Info -Passing -Message (Get-WinForgeText 'Para desfazer, use Manutenção > Histórico de mudanças.')

            # A faixa diz quantas saíram e leva ao Histórico de mudanças, onde fica o desfazer.
            # Numa ressalva (alguma não pôde ser removida), o título e a frase continuam os dela, e o botão também entra: o
            # que saiu tem desfazer do mesmo jeito.
            if ([string]$result.Kind -eq "Ok") {
                [void](Set-WinForgeResultView -Result $result -Headline (ConvertTo-WinForgeHeadline -Text $removedText) -Note (Get-WinForgeText 'Para desfazer, use Manutenção > Histórico de mudanças.') `
                        -Next "maintenance.changes" -NextLabel (Get-WinForgeText 'Histórico de mudanças'))
            }
            elseif ([string]$result.Kind -eq "Warning") {
                [void](Set-WinForgeResultView -Result $result -Next "maintenance.changes" -NextLabel (Get-WinForgeText 'Histórico de mudanças'))
            }
        }

        $result.Etapa = $title
        $final = $result
    }
    catch {
        Write-WinForgeStatus -Type Error -Message (Get-WinForgeText 'Não foi possível limpar o registro: {0}.' "$(Get-WinForgeErrorReason -ErrorRecord $_)")
        $final = New-WinForgeResult -Kind Failed -Detail (Get-WinForgeErrorReason -ErrorRecord $_) -Title $title
    }

    Exit-WinForgeAction -Result $final
}


Export-ModuleMember -Function *
