@echo off
rem WinForge - menu de texto no terminal. Aceita os parametros do script, por exemplo:
rem   WinForge-Console.cmd -Action Report -ReportDirectory "D:\Relatorios"
setlocal
rem A pasta de onde o comando foi digitado: um -ReportDirectory relativo vale a partir dela.
set "WINFORGE_CALLER_DIR=%CD%"
rem A pagina de codigo do terminal volta a de antes no fim: o chcp e o PowerShell a trocam para UTF-8, e a troca
rem ficaria no terminal de quem digitou o comando. O numero e o ultimo item da linha do chcp; o ~n tira o ponto que
rem alguns idiomas poem depois dele ("850.").
set "WINFORGE_CP="
for /f "tokens=*" %%a in ('chcp') do for %%b in (%%a) do set "WINFORGE_CP=%%~nb"
chcp 65001 >nul
rem Numa pasta de rede (\\servidor\pasta) o cmd nao entra e reclamaria; os caminhos daqui em diante sao completos.
cd /d "%~dp0" 2>nul

rem "-Action Check" (como primeiro argumento) e para tarefas e scripts: nao desbloqueia arquivos, nao pausa e devolve o
rem codigo de saida da verificacao (0 em dia, 1 atencao, 2 critico, 3 nao foi possivel avaliar). O que impede a
rem verificacao de rodar (um arquivo que falta, o PowerShell ausente ou barrado por uma politica) tambem sai com o 3.
set "WINFORGE_QUIET="
if /i "%~1"=="-Action" if /i "%~2"=="Check" set "WINFORGE_QUIET=1"
if /i "%~1"=="-Action:Check" set "WINFORGE_QUIET=1"

rem Aberto de dentro do zip (o Explorador extrai so este arquivo) ou com a pasta extraida pela metade: avisa e para.
if not exist "%~dp0WinForge.Console.ps1" goto faltam
if not exist "%~dp0modules\Modules.psd1" goto faltam

rem O Windows PowerShell 5.1 de 64 bits, pelo caminho completo (e nao o primeiro do PATH): aberto por um programa de 32
rem bits, o System32 seria trocado pelo SysWOW64 e o PowerShell de 32 bits leria outra parte do registro (inicializacao
rem e ajustes errados). O Sysnative so existe para processos de 32 bits e leva ao System32 de verdade.
set "WINFORGE_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "WINFORGE_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%WINFORGE_PS%" goto sempowershell

rem Antes de abrir, tira a marca de "baixado da internet" dos arquivos extraidos (evita avisos de seguranca; com
rem -Action Check, nao mexe em nada) e confere se uma politica do Windows (Diretiva de Grupo, que vale mais que o
rem -ExecutionPolicy Bypass) barra os scripts: Restricted, ou AllSigned com o script sem assinatura valida. Sem isto, o
rem erro do PowerShell sairia em ingles e a verificacao, com o 1 (atencao). Um comando (-Command) roda mesmo com a
rem politica fechada; o 5 quer dizer que ela barra. Os caminhos vao por variavel de ambiente, para funcionar com aspas
rem simples no nome da pasta.
set "WINFORGE_ROOT=%~dp0"
set "WINFORGE_SCRIPT=WinForge.Console.ps1"
set "WINFORGE_UNBLOCK=1"
if defined WINFORGE_QUIET set "WINFORGE_UNBLOCK="
"%WINFORGE_PS%" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "$r = $env:WINFORGE_ROOT; if ($env:WINFORGE_UNBLOCK) { Get-ChildItem -LiteralPath $r -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue }; $p = ''; foreach ($s in 'MachinePolicy', 'UserPolicy') { $p = [string](Get-ExecutionPolicy -Scope $s); if ($p -ne 'Undefined') { break } }; if ($p -eq 'Restricted' -or ($p -eq 'AllSigned' -and (Get-AuthenticodeSignature -LiteralPath (Join-Path $r $env:WINFORGE_SCRIPT)).Status -ne 'Valid')) { exit 5 }; exit 0" >nul 2>&1
if "%ERRORLEVEL%"=="5" goto politica

rem WINFORGE_FROM_CMD: quem pausa no fim, quando algo da errado, e este arquivo (o script nao pausa de novo).
set "WINFORGE_FROM_CMD=1"
"%WINFORGE_PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0WinForge.Console.ps1" %*
set "WINFORGE_CODE=%ERRORLEVEL%"

if defined WINFORGE_QUIET goto sair

if not "%WINFORGE_CODE%"=="0" (
    echo.
    echo   O WinForge terminou com o codigo %WINFORGE_CODE%: a mensagem acima diz o motivo.
    echo   WinForge ended with code %WINFORGE_CODE%: the message above says why.
    echo   WinForge termino con el codigo %WINFORGE_CODE%: el mensaje de arriba dice el motivo.
    pause
)
goto sair

:faltam
rem Ainda sem o PowerShell, o aviso sai nos tres idiomas do WinForge.
echo.
echo   Faltam arquivos do WinForge nesta pasta.
echo   Abra o WinForge.zip, clique em "Extrair tudo" e depois abra
echo   o WinForge-Console.cmd que estiver na pasta nova.
echo.
echo   Some WinForge files are missing from this folder.
echo   Open WinForge.zip, click "Extract all" and then open
echo   WinForge-Console.cmd from the new folder.
echo.
echo   Faltan archivos de WinForge en esta carpeta.
echo   Abre WinForge.zip, haz clic en "Extraer todo" y luego abre
echo   WinForge-Console.cmd en la carpeta nueva.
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
rem Numa tarefa ou script (-Action Check), sem pausa: o codigo 3 e "nao foi possivel avaliar".
set "WINFORGE_CODE=1"
if defined WINFORGE_QUIET set "WINFORGE_CODE=3"
if not defined WINFORGE_QUIET pause

:sair
if defined WINFORGE_CP chcp %WINFORGE_CP% >nul 2>&1
rem "endlocal & exit" na mesma linha: o valor e lido antes de a variavel ser descartada.
endlocal & exit /b %WINFORGE_CODE%
