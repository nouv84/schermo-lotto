@echo off
rem Avvia lo schermo delle estrazioni del Lotto  (SCHERMO-LOTTO-AVVIO)
cd /d "%~dp0"

rem Controllo: la cartella deve essere C:\LottoSchermo (Windows non lascia scrivere in C:\Windows)
echo %~dp0 | find /i "\Windows\" >nul && goto posto_sbagliato
echo %~dp0 | find /i "\Program Files" >nul && goto posto_sbagliato

rem 1) Programma che scarica i numeri (resta nascosto in sottofondo)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0aggiorna.ps1"

rem 2) Attende che internet sia pronto e che arrivino i primi numeri
timeout /t 30 /nobreak >nul

rem 3) Apre la pagina a schermo intero (per chiuderla: Alt+F4)
start "" msedge --kiosk "%~dp0schermo.html" --edge-kiosk-type=fullscreen --no-first-run --user-data-dir="%~dp0profilo-edge"
goto :eof

:posto_sbagliato
echo.
echo  ATTENZIONE: la cartella LottoSchermo e' nel posto sbagliato:
echo     %~dp0
echo.
echo  Deve essere direttamente in  C:\LottoSchermo
echo  Estrai di nuovo lo zip scegliendo come destinazione  C:\
echo  (vedi ISTRUZIONI.txt). Poi cancella questa cartella.
echo.
pause
