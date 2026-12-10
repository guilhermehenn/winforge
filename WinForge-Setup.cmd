@echo off
rem WinForge - instala o WinForge em Arquivos de Programas (ou atualiza a copia instalada). Aberto da pasta instalada,
rem oferece desinstalar. A desinstalacao tambem fica em Configuracoes > Aplicativos.
setlocal
rem A pagina de codigo do terminal volta a de antes no fim: o chcp e o PowerShell a trocam para UTF-8, e a troca
rem ficaria no terminal de quem digitou o comando. O numero e o ultimo item da linha do chcp; o ~n tira o ponto que
rem alguns idiomas poem depois dele ("850.").
set "WINFORGE_CP="
for /f "tokens=*" %%a in ('chcp') do for %%b in (%%a) do set "WINFORGE_CP=%%~nb"
chcp 65001 >nul
rem Numa pasta de rede (\\servidor\pasta) o cmd nao entra e reclamaria; os caminhos daqui em diante sao completos.
cd /d "%~dp0" 2>nul

rem Aberto de dentro do zip (o Explorador extrai so este arquivo) ou com a pasta extraida pela metade: avisa e para.
if not exist "%~dp0WinForge.Setup.ps1" goto faltam
if not exist "%~dp0modules\Modules.psd1" goto faltam

rem O Windows PowerShell 5.1 de 64 bits, pelo caminho completo (e nao o primeiro do PATH): aberto por um programa de 32
rem bits, o Program Files seria o (x86) e o registro, o de 32 bits. O Sysnative so existe para processos de 32 bits e
rem leva ao System32 de verdade.
set "WINFORGE_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "WINFORGE_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%WINFORGE_PS%" goto sempowershell

rem Antes de abrir, tira a marca de "baixado da internet" dos arquivos extraidos (evita avisos de seguranca) e confere
rem se uma politica do Windows (Diretiva de Grupo, que vale mais que o -ExecutionPolicy Bypass) barra os scripts:
rem Restricted, ou AllSigned com o script sem assinatura valida. Sem isto, o erro do PowerShell sairia em ingles. Um
rem comando (-Command) roda mesmo com a politica fechada; o 5 quer dizer que ela barra. Os caminhos vao por variavel de
rem ambiente, para funcionar com aspas simples no nome da pasta.
set "WINFORGE_ROOT=%~dp0"
set "WINFORGE_SCRIPT=WinForge.Setup.ps1"
set "WINFORGE_UNBLOCK=1"
"%WINFORGE_PS%" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "$r = $env:WINFORGE_ROOT; if ($env:WINFORGE_UNBLOCK) { Get-ChildItem -LiteralPath $r -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue }; $p = ''; foreach ($s in 'MachinePolicy', 'UserPolicy') { $p = [string](Get-ExecutionPolicy -Scope $s); if ($p -ne 'Undefined') { break } }; if ($p -eq 'Restricted' -or ($p -eq 'AllSigned' -and (Get-AuthenticodeSignature -LiteralPath (Join-Path $r $env:WINFORGE_SCRIPT)).Status -ne 'Valid')) { exit 5 }; exit 0" >nul 2>&1
if "%ERRORLEVEL%"=="5" goto politica

rem O script pede o Administrador sozinho (o aviso do Windows) e continua na janela do instalador (sem ela, num
rem console novo).
"%WINFORGE_PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0WinForge.Setup.ps1" %*
set "WINFORGE_CODE=%ERRORLEVEL%"
goto sair

:faltam
rem Ainda sem o PowerShell, o aviso sai nos tres idiomas do WinForge.
echo.
echo   Faltam arquivos do WinForge nesta pasta.
echo   Abra o WinForge.zip, clique em "Extrair tudo" e depois abra
echo   o WinForge-Setup.cmd que estiver na pasta nova.
echo.
echo   Some WinForge files are missing from this folder.
echo   Open WinForge.zip, click "Extract all" and then open
echo   WinForge-Setup.cmd from the new folder.
echo.
echo   Faltan archivos de WinForge en esta carpeta.
echo   Abre WinForge.zip, haz clic en "Extraer todo" y luego abre
echo   WinForge-Setup.cmd en la carpeta nueva.
echo.
goto falhou

:sempowershell
echo.
echo   O WinForge precisa do Windows PowerShell 5.1, e ele nao esta neste Windows:
echo   %WINFORGE_PS%
echo.
echo   WinForge needs Windows PowerShell 5.1, and it is not on this Windows.
echo.
echo   WinForge necesita Windows PowerShell 5.1, y no esta en este Windows.
echo.
goto falhou

:politica
echo.
echo   Uma politica do Windows (Diretiva de Grupo) bloqueia os scripts do
echo   PowerShell neste PC, e o WinForge e feito deles. Quem administra o PC
echo   pode liberar na politica de execucao do PowerShell (ExecutionPolicy).
echo.
echo   A Windows policy (Group Policy) blocks PowerShell scripts on this PC,
echo   and WinForge is made of them. Whoever manages this PC can allow them
echo   in the PowerShell execution policy (ExecutionPolicy).
echo.
echo   Una directiva de Windows (Directiva de grupo) bloquea los scripts de
echo   PowerShell en este PC, y WinForge esta hecho de ellos. Quien administra
echo   el PC puede permitirlos en la directiva de ejecucion (ExecutionPolicy).
echo.
goto falhou

:falhou
set "WINFORGE_CODE=1"
pause

:sair
if defined WINFORGE_CP chcp %WINFORGE_CP% >nul 2>&1
rem "endlocal & exit" na mesma linha: o valor e lido antes de a variavel ser descartada.
endlocal & exit /b %WINFORGE_CODE%
