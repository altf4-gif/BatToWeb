@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul
title CTB_free3d
cd /d "%~dp0"

rem ================= SETTINGS =================
set "MAIL=https://www.temporary-mail.net/ru"
set "MESHY=https://meshy.ai/ru"
set "MINLINES=100"
set "MINCHARS=30000"
set "LOAD_LIMIT=15"
set "MESHY_LIMIT=40"
set "WAIT_MESHY=10"
set "WAIT_NEXT=30"
set "MAXTRY=30"
set "COPY_PROFILE=1"
set "BASE=%LOCALAPPDATA%\CTB_free3d"
set "PSFILE=%~dp0cdp.ps1"
rem ============================================

if exist banner.txt type banner.txt
echo.
if not exist "%PSFILE%" (echo [X] net faila cdp.ps1 ryadom s batnikom & pause & exit /b 1)
if not exist "%BASE%" mkdir "%BASE%"

set "CHROME=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=%LocalAppData%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" (echo [X] Chrome ne nayden & pause & exit /b 1)
set "UD=%LocalAppData%\Google\Chrome\User Data"
if not exist "%UD%" (echo [X] net papki Chrome User Data & pause & exit /b 1)

set "SW="
set "SH="
for /f "usebackq tokens=1,2" %%a in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%" -Mode screen`) do (set "SW=%%a" & set "SH=%%b")
if not defined SW set "SW=1920"
if not defined SH set "SH=1040"
set /a HW=SW/2
set /a HH=SH/2
echo Screen: %SW%x%SH%
echo Chrome: %CHROME%
echo.

set /a N=0
if exist "%UD%\Default\" (set /a N+=1 & set "P[!N!]=Default")
for /d %%D in ("%UD%\Profile *") do (set /a N+=1 & set "P[!N!]=%%~nxD")
if %N%==0 (echo [X] profili ne naydeny & pause & exit /b 1)
echo Profili Chrome:
for /l %%i in (1,1,%N%) do echo   [%%i] !P[%%i]!
echo.

set "CNT="
set /p CNT=Skolko seansov 1 / 2 / 4: 
if "%CNT%"=="1" goto cntok
if "%CNT%"=="2" goto cntok
if "%CNT%"=="4" goto cntok
echo [X] mozhno tolko 1, 2 ili 4 - 3 nelzya
pause
exit /b 1
:cntok
if %CNT% GTR %N% (echo [X] profiley vsego %N% - sozdayesh eshche v Chrome & pause & exit /b 1)

if "%COPY_PROFILE%"=="1" (
    set "KILL="
    set /p KILL=Zakryt ves Chrome pered startom? nuzhno dlya kopirovaniya profilya y/n: 
    if /i "!KILL!"=="y" (
        taskkill /f /im chrome.exe >nul 2>&1
        timeout /t 3 /nobreak >nul
    )
)
echo.

for /l %%i in (1,1,%CNT%) do (
    call :session %%i
    if %%i LSS %CNT% (
        echo --- pauza %WAIT_NEXT% s do sleduyushchego seansa ---
        timeout /t %WAIT_NEXT% /nobreak >nul
    )
)
echo.
echo ALL DONE
pause
exit /b 0


:session
set "IDX=%~1"
set "PROF=!P[%IDX%]!"
set /a PORT=9221+%IDX%
set "UDD=%BASE%\ud\%IDX%"
set "PIDF=%BASE%\p%IDX%.pid"

if "%CNT%"=="1" (set PX=0& set PY=0& set PW=%SW%& set PH=%SH%)
if "%CNT%"=="2" (
    if "%IDX%"=="1" (set PX=0& set PY=0& set PW=%HW%& set PH=%SH%)
    if "%IDX%"=="2" (set PX=%HW%& set PY=0& set PW=%HW%& set PH=%SH%)
)
if "%CNT%"=="4" (
    if "%IDX%"=="1" (set PX=0& set PY=0& set PW=%HW%& set PH=%HH%)
    if "%IDX%"=="2" (set PX=%HW%& set PY=0& set PW=%HW%& set PH=%HH%)
    if "%IDX%"=="3" (set PX=0& set PY=%HH%& set PW=%HW%& set PH=%HH%)
    if "%IDX%"=="4" (set PX=%HW%& set PY=%HH%& set PW=%HW%& set PH=%HH%)
)

echo.
echo === SEANS %IDX% : profil !PROF! : port %PORT% ===

if "%COPY_PROFILE%"=="1" if not exist "%UDD%\Default\Preferences" (
    echo   kopiruyu profil !PROF! v svoyu papku...
    robocopy "%UD%" "%UDD%" "Local State" /R:1 /W:1 /NFL /NDL /NJH /NJS >nul
    robocopy "%UD%\!PROF!" "%UDD%\Default" /E /XD Cache "Code Cache" GPUCache DawnCache GrShaderCache "Service Worker" /R:1 /W:1 /NFL /NDL /NJH /NJS >nul
)
if not exist "%UDD%" mkdir "%UDD%"

set /a TRY=0
:mail
set /a TRY+=1
echo   [popytka !TRY!] otkryvayu pochtu...
powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%" -Mode launch -Port %PORT% -Chrome "%CHROME%" -Udd "%UDD%" -Url "%MAIL%" -X !PX! -Y !PY! -W !PW! -H !PH! -PidFile "%PIDF%" -Timeout 25
if errorlevel 1 goto retry

powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%" -Mode wait -Port %PORT% -Url "%MAIL%" -UrlMatch "temporary-mail.net" -MinLines %MINLINES% -MinChars %MINCHARS% -Timeout %LOAD_LIMIT%
if errorlevel 1 goto retry

echo   [OK] pochta zagruzilas - HTML bolshe %MINLINES% strok
echo   zhdu %WAIT_MESHY% s...
timeout /t %WAIT_MESHY% /nobreak >nul

powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%" -Mode open -Port %PORT% -Url "%MESHY%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%" -Mode wait -Port %PORT% -Url "%MESHY%" -UrlMatch "meshy.ai" -MinLines %MINLINES% -MinChars %MINCHARS% -Timeout %MESHY_LIMIT%
if errorlevel 1 (echo   [!] meshy dolgo gruzitsya - seans prodolzhaetsya) else (echo   [OK] meshy.ai/ru zagruzilsya)
goto :eof

:retry
echo   [!] ne zagruzilas za %LOAD_LIMIT% s - restart seansa, popytka !TRY!
powershell -NoProfile -ExecutionPolicy Bypass -File "%PSFILE%" -Mode close -Port %PORT% -PidFile "%PIDF%"
timeout /t 2 /nobreak >nul
if !TRY! GEQ %MAXTRY% (echo   [!] limit popytok - propuskayu seans & goto :eof)
goto mail