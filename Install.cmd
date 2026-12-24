@echo off
rem Speed Trap installer. Plain batch: it only copies files with Windows' own robocopy.
rem
rem   Install.cmd                       install or update into %LOCALAPPDATA%\VODKA
rem   Install.cmd "D:\Games\VODKA"      install or update into another VODKA folder
rem   Install.cmd /uninstall            remove Speed Trap (add a folder after it if needed)
rem
rem It copies scripts\speed_trap.luau, scripts\lib\speed_trap_*.luau and scripts\speed_trap\ into
rem VODKA's scripts folder, and saves your old speed_trap_config.luau as .bak if it differs.
rem No downloads, no registry, no system settings.

setlocal EnableExtensions
set "SRC=%~dp0scripts"
set "GAME=%LOCALAPPDATA%\VODKA"
set "MODE=install"
set "PAUSE_AT_END=1"

:args
if "%~1"=="" goto args_done
if /i "%~1"=="/uninstall" (set "MODE=uninstall") else if /i "%~1"=="/nopause" (set "PAUSE_AT_END=") else set "GAME=%~1"
shift
goto args
:args_done

set "SCRIPTS=%GAME%\scripts"

if not exist "%GAME%\vise_core.dll" (
    echo VODKA with VISE was not found in: %GAME%
    echo Run it again with your VODKA folder, for example:  Install.cmd "D:\Games\VODKA"
    set "RESULT=1"
    goto end
)

if /i "%MODE%"=="uninstall" goto uninstall

if not exist "%SRC%\speed_trap.luau" (
    echo The scripts folder is missing next to Install.cmd. Extract the whole zip first.
    set "RESULT=1"
    goto end
)

echo Installing Speed Trap into %SCRIPTS%
if not exist "%SCRIPTS%\lib" mkdir "%SCRIPTS%\lib"

rem Keep the player's edited config.
if exist "%SCRIPTS%\lib\speed_trap_config.luau" (
    fc /b "%SCRIPTS%\lib\speed_trap_config.luau" "%SRC%\lib\speed_trap_config.luau" >nul 2>&1
    if errorlevel 1 (
        copy /y "%SCRIPTS%\lib\speed_trap_config.luau" "%SCRIPTS%\lib\speed_trap_config.luau.bak" >nul
        echo   your old speed_trap_config.luau was saved as speed_trap_config.luau.bak
    )
)

rem robocopy exit codes below 8 mean success.
robocopy "%SRC%" "%SCRIPTS%" speed_trap.luau /IS /IT /NJH /NJS /NDL /NFL /NP /R:1 /W:1
if errorlevel 8 goto copy_failed
robocopy "%SRC%\lib" "%SCRIPTS%\lib" speed_trap_*.luau /IS /IT /NJH /NJS /NDL /NFL /NP /R:1 /W:1
if errorlevel 8 goto copy_failed
robocopy "%SRC%\speed_trap" "%SCRIPTS%\speed_trap" /E /IS /IT /NJH /NJS /NDL /NFL /NP /R:1 /W:1
if errorlevel 8 goto copy_failed
echo   copied speed_trap.luau, lib\speed_trap_*.luau and speed_trap\

set "VER="
for /f tokens^=2^ delims^=^" %%v in ('findstr /c:"local VERSION =" "%SCRIPTS%\speed_trap.luau"') do set "VER=%%v"
echo.
echo Speed Trap %VER% installed. Start the game; vise.log should show "[SpeedTrap] Speed Trap %VER% loaded".
set "RESULT=0"
goto end

:copy_failed
echo.
echo Copying failed. Close the game if it is running, check the folder is writable, and try again.
set "RESULT=1"
goto end

:uninstall
echo Removing Speed Trap from %SCRIPTS%
if exist "%SCRIPTS%\speed_trap.luau" del /q "%SCRIPTS%\speed_trap.luau" && echo   removed speed_trap.luau
if exist "%SCRIPTS%\lib\speed_trap_*.luau" del /q "%SCRIPTS%\lib\speed_trap_*.luau" && echo   removed lib\speed_trap_*.luau
if exist "%SCRIPTS%\speed_trap\" rmdir /s /q "%SCRIPTS%\speed_trap" && echo   removed speed_trap\
echo Done. A saved speed_trap_config.luau.bak, if any, is left in place.
set "RESULT=0"

:end
if defined PAUSE_AT_END pause
exit /b %RESULT%
