@echo off
setlocal EnableExtensions
rem ======================================================================
rem  VODKA 0.5.3 + Night Smoke Fix - one-click start
rem
rem  Put this file in the SAME folder as vodka.exe (the extracted official
rem  VODKA 0.5.3 vodka-win64.zip, with the smoke-fix vodka.exe copied over
rem  the original). Double-click it.
rem
rem  First start: it asks where your game is (once), downloads the runtimes
rem  VODKA needs if they are missing, then starts the game.
rem  You can also drag game_scarlett_master.exe onto this file.
rem ======================================================================

rem ---------------- SETTINGS (edit these if you want) -------------------
rem Game: full path to game_scarlett_master.exe. Leave empty to be asked.
set "GAME_EXE="
rem Console profile: series-x or series-s
set "CONSOLE=series-x"
rem Render resolution, e.g. 1920x1080, 2560x1440, 3840x2160
set "RESOLUTION=2560x1440"
rem DLSS preset (letter) - leave as L unless you know you want another
set "DLSS_PRESET=L"
rem Ray tracing: hardware or off
set "RT=hardware"
rem DLC you OWN on your Xbox account, store ids separated by commas.
rem Leave empty if you do not own any DLC.
set "OWNED_DLC="
rem Skip the intro videos: 1 = yes, 0 = no
set "SKIP_INTRO=1"
rem ----------------------------------------------------------------------

set "SMOKEFIX_SHA256=04F355195411E95E2FB1520D9CA755E40889514A1FF6805B0FAE8BE1616D36BC"

rem --- Find vodka.exe (beside this file, or in a vodka-win64 subfolder) ---
set "root=%~dp0"
if exist "%root%vodka.exe" goto have_root
if exist "%root%vodka-win64\vodka.exe" (set "root=%root%vodka-win64\" & goto have_root)
echo [ERROR] vodka.exe was not found next to this file:
echo         "%~dp0"
echo Put Play-Vodka-0.5.3-SmokeFix.cmd in the folder that has vodka.exe,
echo vodka-launcher.exe and the shader-replace folder.
goto fail
:have_root
if "%root:~-1%"=="\" set "root=%root:~0,-1%"

if not exist "%root%\shader-replace\" (
    echo [ERROR] The shader-replace folder is missing from "%root%".
    echo Extract the WHOLE official VODKA 0.5.3 vodka-win64.zip into this folder,
    echo not just the .exe files. See SETUP.txt.
    goto fail
)

rem --- Is this the smoke-fix vodka.exe? (the launcher can update it away) ---
set "exehash="
for /f "usebackq delims=" %%h in (`powershell -NoProfile -Command "(Get-FileHash -Algorithm SHA256 -LiteralPath '%root%\vodka.exe').Hash"`) do set "exehash=%%h"
if /i not "%exehash%"=="%SMOKEFIX_SHA256%" (
    echo [WARNING] vodka.exe is NOT the 0.5.3 smoke-fix build.
    echo           Its SHA-256 is %exehash%
    echo           Download vodka.exe from the v0.5.3-smokefix release again and
    echo           copy it over this one. Do not accept launcher updates.
    echo           Starting anyway in 10 seconds - close this window to stop.
    timeout /t 10 >nul
)

rem --- CPU must have AVX2 (this build uses it) ---
powershell -NoProfile -Command "Add-Type -Name K -Namespace W -MemberDefinition '[DllImport(\"kernel32.dll\")] public static extern bool IsProcessorFeaturePresent(int f);'; if ([W.K]::IsProcessorFeaturePresent(40)) { exit 0 } else { exit 1 }" >nul 2>&1
if errorlevel 1 (
    echo [WARNING] Windows reports that this CPU has no AVX2. This vodka.exe
    echo           needs AVX2 and will close immediately without it.
    timeout /t 10 >nul
)

rem --- Find the game ---
set "asked=0"
if not "%~1"=="" set "GAME_EXE=%~1"
if defined GAME_EXE goto check_game
if exist "%root%\game-path.txt" set /p GAME_EXE=<"%root%\game-path.txt"
if defined GAME_EXE goto check_game
if exist "%root%\launcher-config.json" (
    for /f "usebackq delims=" %%g in (`powershell -NoProfile -Command "try { (Get-Content -Raw -LiteralPath '%root%\launcher-config.json' | ConvertFrom-Json).paths.gameDir } catch {}"`) do set "GAME_EXE=%%g"
)
if defined GAME_EXE goto check_game
:ask_game
set /a asked+=1
if %asked% GTR 3 (
    echo [ERROR] No valid game path given. Edit GAME_EXE at the top of this file,
    echo         or drag game_scarlett_master.exe onto this file.
    goto fail
)
echo.
echo Where is your game? Paste the full path to game_scarlett_master.exe
echo (or the folder that contains it) and press Enter.
set "GAME_EXE="
set /p "GAME_EXE=Game path: "
if not defined GAME_EXE goto ask_game
:check_game
set "GAME_EXE=%GAME_EXE:"=%"
if exist "%GAME_EXE%\game_scarlett_master.exe" set "GAME_EXE=%GAME_EXE%\game_scarlett_master.exe"
if "%GAME_EXE:~-1%"=="\" set "GAME_EXE=%GAME_EXE:~0,-1%"
if exist "%GAME_EXE%\game_scarlett_master.exe" set "GAME_EXE=%GAME_EXE%\game_scarlett_master.exe"
if not exist "%GAME_EXE%" (
    echo [ERROR] Not found: "%GAME_EXE%"
    if exist "%root%\game-path.txt" del "%root%\game-path.txt"
    goto ask_game
)
> "%root%\game-path.txt" echo %GAME_EXE%
for %%d in ("%GAME_EXE%") do set "GAME_DIR=%%~dpd"
if "%GAME_DIR:~-1%"=="\" set "GAME_DIR=%GAME_DIR:~0,-1%"

rem --- Runtimes (Direct3D 12 Agility SDK, DLSS, Streamline, MFG, FSR, SDL3) ---
if exist "%root%\D3D12\D3D12Core.dll" if exist "%root%\dlss\nvngx_dlss.dll" if exist "%root%\streamline\sl.interposer.dll" goto runtimes_ok
echo.
echo Runtimes are missing - downloading them now with VODKA's own
echo scripts\get-runtimes.ps1 (verified downloads, needs internet)...
if not exist "%root%\scripts\get-runtimes.ps1" (
    echo [ERROR] scripts\get-runtimes.ps1 is missing. Extract the whole official
    echo         vodka-win64.zip, or open vodka-launcher.exe once and install the
    echo         runtimes there.
    goto fail
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%root%\scripts\get-runtimes.ps1' -Destination '%root%' -Components D3D12,DLSS,DLSSRR,Streamline,MFG,FSR,SDL3"
if not exist "%root%\D3D12\D3D12Core.dll" (
    echo [ERROR] The runtime download did not finish. Check your internet
    echo         connection and run this file again, or install the runtimes
    echo         from vodka-launcher.exe.
    goto fail
)
:runtimes_ok

rem --- Saves and shader cache: same folders the VODKA launcher uses ---
set "DATA_DIR=%root%\data"
set "CACHE_DIR=%root%\cache"
if exist "%root%\launcher-config.json" (
    for /f "usebackq delims=" %%p in (`powershell -NoProfile -Command "try { $c=(Get-Content -Raw -LiteralPath '%root%\launcher-config.json' | ConvertFrom-Json).paths; if ($c.dataDir) { 'DATA_DIR=' + $c.dataDir }; if ($c.cacheDir) { 'CACHE_DIR=' + $c.cacheDir } } catch {}"`) do set "%%p"
)
if not exist "%CACHE_DIR%" mkdir "%CACHE_DIR%"
if not exist "%DATA_DIR%" mkdir "%DATA_DIR%"

rem --- Environment: what vodka-launcher.exe passes ---
for /f "delims==" %%v in ('set LARP_ 2^>nul') do set "%%v="
set "LARP_LOG=info"
set "NO_COLOR=1"
set "LARP_MEM_LOG=1"
set "LARP_GAME_DIR=%GAME_DIR%"
set "LARP_CACHE_DIR=%CACHE_DIR%"
set "LARP_DATA_DIR=%DATA_DIR%"
set "LARP_SHADER_REPLACE=%root%\shader-replace"
set "LARP_DLSS_PATH=%root%\dlss"
if exist "%root%\fsr\" set "LARP_FSR_PATH=%root%\fsr"
set "LARP_STREAMLINE_DIR=%root%\streamline"
if exist "%root%\mfg\MFGUnlocker.dll" set "LARP_MFG_UNLOCKER=%root%\mfg\MFGUnlocker.dll"
if exist "%GAME_DIR%\bindings.ini" set "LARP_MNK_BINDINGS=%GAME_DIR%\bindings.ini"
set "LARP_OVERLAY_THEME=ember;accent=#30f915;accent-fg=#0c0c0c"
if defined RESOLUTION set "LARP_RESOLUTION=%RESOLUTION%"
if defined DLSS_PRESET set "LARP_DLSS_PRESET=%DLSS_PRESET%"
if defined OWNED_DLC set "LARP_OWNED=%OWNED_DLC%"
set "LARP_RT=%RT%"
set "LARP_SUBRENDER_WORKERS=8"
set "LARP_LAZY_PIPELINES=0"
set "LARP_PERF_OVERLAY=0"
set "LARP_ULTRAWIDE=0"
set "LARP_DS_TRIGGER_STRENGTH=strong"
set "extra="
if "%SKIP_INTRO%"=="1" set "extra=-- -skipToIIS"

rem --- Logs: one per run in logs\runs (newest 20 kept) + crash dumps ---
set "runs=%root%\logs\runs"
if not exist "%runs%" mkdir "%runs%"
for /f %%t in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "stamp=%%t"
set "log=%runs%\run-%stamp%.log"
set "LARP_CRASH_DUMP_DIR=%runs%"
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%runs%' -Filter 'run-*.log' | Sort-Object Name -Descending | Select-Object -Skip 20 | Remove-Item; Get-ChildItem -LiteralPath '%runs%' -Filter '*.dmp' | Sort-Object Name -Descending | Select-Object -Skip 5 | Remove-Item"

echo.
echo VODKA 0.5.3 + smoke fix is starting.
echo   Game:  %GAME_EXE%
echo   Saves: %DATA_DIR%
echo   Log:   %log%
echo First start compiles shaders and takes several minutes - this is normal.
echo Leave this window open while you play.

pushd "%root%" || goto fail
"%root%\vodka.exe" run "%GAME_EXE%" --execute --console %CONSOLE% %extra% > "%log%" 2>&1
set "result=%errorlevel%"
popd
>> "%log%" echo VODKA exited with code %result%

if exist "%~dp0Check-Vodka-Run.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Check-Vodka-Run.ps1" "%log%"
if "%result%"=="0" goto done
echo.
echo VODKA exited with code %result%.
if "%result%"=="-1073741795" echo   = illegal instruction: this CPU has no AVX2, so this build cannot run.
if "%result%"=="-1073741515" echo   = a DLL is missing: run this file again to re-download runtimes, or
if "%result%"=="-1073741515" echo     install the Microsoft Visual C++ 2015-2022 x64 Redistributable.
if "%result%"=="-1073741819" echo   = access violation (crash). Send the log above when asking for help.
echo When asking for help, send this log file:
echo   %log%
:done
pause
exit /b %result%

:fail
echo.
pause
exit /b 1
