@echo off
rem WinForge - abre a janela (interface grafica). Para o menu de texto, use WinForge-Console.cmd.
setlocal
rem Numa pasta de rede (\\servidor\pasta) o cmd nao entra e reclamaria; os caminhos daqui em diante sao completos.
cd /d "%~dp0" 2>nul

rem Aberto de dentro do zip (o Explorador extrai so este arquivo), com a pasta extraida pela metade ou com um arquivo
rem posto em quarentena pelo antivirus, o PowerShell abriria escondido e nada apareceria: avisa e para.
if not exist "%~dp0WinForge.Gui.ps1" goto faltam
if not exist "%~dp0modules\Modules.psd1" goto faltam

rem O Windows PowerShell 5.1 de 64 bits, pelo caminho completo (e nao o primeiro do PATH): aberto por um programa de 32
rem bits, o System32 seria trocado pelo SysWOW64 e o PowerShell de 32 bits leria outra parte do registro (inicializacao
rem e ajustes errados). O Sysnative so existe para processos de 32 bits e leva ao System32 de verdade.
set "WINFORGE_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "WINFORGE_PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%WINFORGE_PS%" goto sempowershell

rem Antes de abrir, tira a marca de "baixado da internet" dos arquivos extraidos (evita avisos de seguranca) e confere
rem se uma politica do Windows (Diretiva de Grupo, que vale mais que o -ExecutionPolicy Bypass) barra os scripts:
rem Restricted, ou AllSigned com o script sem assinatura valida. Sem isto, o PowerShell escondido pararia no erro e
rem nada apareceria. Um comando (-Command) roda mesmo com a politica fechada; o 5 quer dizer que ela barra. Os caminhos
rem vao por variavel de ambiente, para funcionar com aspas simples no nome da pasta.
set "WINFORGE_ROOT=%~dp0"
set "WINFORGE_SCRIPT=WinForge.Gui.ps1"
set "WINFORGE_UNBLOCK=1"
"%WINFORGE_PS%" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "$r = $env:WINFORGE_ROOT; if ($env:WINFORGE_UNBLOCK) { Get-ChildItem -LiteralPath $r -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue }; $p = ''; foreach ($s in 'MachinePolicy', 'UserPolicy') { $p = [string](Get-ExecutionPolicy -Scope $s); if ($p -ne 'Undefined') { break } }; if ($p -eq 'Restricted' -or ($p -eq 'AllSigned' -and (Get-AuthenticodeSignature -LiteralPath (Join-Path $r $env:WINFORGE_SCRIPT)).Status -ne 'Valid')) { exit 5 }; exit 0" >nul 2>&1
if "%ERRORLEVEL%"=="5" goto politica

rem A janela abre sempre como Administrador: o script se reabre pedindo a permissao (aviso do Windows). Nenhum
rem console fica visivel. O "(call )" zera o ERRORLEVEL: o start nao o zera quando consegue abrir, e um valor de antes
rem pareceria uma falha dele.
(call )
start "" "%WINFORGE_PS%" -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0WinForge.Gui.ps1"
if errorlevel 1 goto naoabriu

endlocal
exit /b 0

:faltam
rem Ainda sem o PowerShell, o aviso sai nos tres idiomas do WinForge.
echo.
echo   Faltam arquivos do WinForge nesta pasta.
echo   Abra o WinForge.zip, clique em "Extrair tudo" e depois abra
echo   o WinForge.cmd que estiver na pasta nova.
echo.
echo   Some WinForge files are missing from this folder.
echo   Open WinForge.zip, click "Extract all" and then open
echo   WinForge.cmd from the new folder.
echo.
echo   Faltan archivos de WinForge en esta carpeta.
echo   Abre WinForge.zip, haz clic en "Extraer todo" y luego abre
echo   WinForge.cmd en la carpeta nueva.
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

:naoabriu
echo.
echo   O Windows nao abriu o PowerShell: a mensagem acima diz o motivo.
echo   Um antivirus ou uma politica do PC pode estar bloqueando.
echo.
echo   Windows did not open PowerShell: the message above says why.
echo   An antivirus or a PC policy may be blocking it.
echo.
echo   Windows no abrio PowerShell: el mensaje de arriba dice el motivo.
echo   Un antivirus o una directiva del PC puede estar bloqueandolo.
echo.
goto falhou

:falhou
pause
endlocal & exit /b 1
