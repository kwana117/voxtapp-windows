@echo off
setlocal enabledelayedexpansion
title VoxTapp Windows — Installer
echo.
echo  =============================================
echo   VoxTapp Windows — Installer
echo  =============================================
echo.

:: Check if running from the correct directory
if not exist "%~dp0voxtapp.ahk" (
    echo ERROR: voxtapp.ahk not found. Run this installer from the VoxTapp folder.
    pause
    exit /b 1
)

:: ============================================
:: 1. Check AutoHotkey v2
:: ============================================
echo [1/4] Checking AutoHotkey v2...
set "AHK_PATH="

:: Check common install locations
if exist "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe" (
    set "AHK_PATH=C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
)
if exist "C:\Program Files\AutoHotkey\v2\AutoHotkey32.exe" (
    if not defined AHK_PATH set "AHK_PATH=C:\Program Files\AutoHotkey\v2\AutoHotkey32.exe"
)

:: Check if .ahk files are associated
if not defined AHK_PATH (
    for /f "tokens=*" %%i in ('where AutoHotkey64.exe 2^>nul') do set "AHK_PATH=%%i"
)
if not defined AHK_PATH (
    for /f "tokens=*" %%i in ('where AutoHotkey32.exe 2^>nul') do set "AHK_PATH=%%i"
)

if defined AHK_PATH (
    echo   OK: Found AutoHotkey at !AHK_PATH!
) else (
    echo   NOT FOUND: AutoHotkey v2
    echo.
    echo   Please download and install AutoHotkey v2 from:
    echo   https://www.autohotkey.com/
    echo.
    echo   Make sure to install version 2.0 or later.
    echo.
    set /p "OPEN_AHK=Open download page now? (Y/N): "
    if /i "!OPEN_AHK!"=="Y" start https://www.autohotkey.com/
    echo.
    echo   After installing, run this installer again.
    pause
    exit /b 1
)

:: ============================================
:: 2. Check sox
:: ============================================
echo [2/4] Checking sox (audio recording)...
set "SOX_FOUND=0"

:: Check in script directory
if exist "%~dp0sox\sox.exe" set "SOX_FOUND=1"
if exist "%~dp0sox\rec.exe" set "SOX_FOUND=1"

:: Check in PATH
where sox >nul 2>nul
if !errorlevel!==0 set "SOX_FOUND=1"
where rec >nul 2>nul
if !errorlevel!==0 set "SOX_FOUND=1"

:: Check common locations
if exist "C:\Program Files\sox\sox.exe" set "SOX_FOUND=1"
if exist "C:\Program Files (x86)\sox\sox.exe" set "SOX_FOUND=1"

if !SOX_FOUND!==1 (
    echo   OK: sox found
) else (
    echo   NOT FOUND: sox
    echo.
    echo   sox is needed to record audio from your microphone.
    echo   You can install it via:
    echo     - Chocolatey: choco install sox
    echo     - Download: https://sourceforge.net/projects/sox/files/sox/
    echo.
    echo   After installing, either:
    echo     a) Add sox to your PATH, or
    echo     b) Create a "sox" folder in the VoxTapp directory and put sox.exe there
    echo.
    set /p "OPEN_SOX=Open sox download page now? (Y/N): "
    if /i "!OPEN_SOX!"=="Y" start https://sourceforge.net/projects/sox/files/sox/
    echo.
)

:: ============================================
:: 3. Check curl
:: ============================================
echo [3/4] Checking curl...
where curl >nul 2>nul
if !errorlevel!==0 (
    echo   OK: curl found (included in Windows 11)
) else (
    echo   WARNING: curl not found.
    echo   curl should be included in Windows 10/11.
    echo   If missing, download from https://curl.se/windows/
)

:: ============================================
:: 4. Check sounds
:: ============================================
echo [4/4] Checking sound files...
set "SOUNDS_OK=1"
for %%s in (bong-001.mp3 confirmation-001.mp3 confirmation-002.mp3 question-004.mp3 cancel.mp3) do (
    if not exist "%~dp0sounds\%%s" (
        echo   MISSING: sounds\%%s
        set "SOUNDS_OK=0"
    )
)
if !SOUNDS_OK!==1 (
    echo   OK: All sound files present
)

:: ============================================
:: Check API key
:: ============================================
echo.
echo  ---------------------------------------------
echo   Configuration
echo  ---------------------------------------------

set "API_KEY="
for /f "usebackq tokens=1,* delims==" %%a in ("%~dp0config.ini") do (
    if "%%a"=="OpenAI_API_Key" set "API_KEY=%%b"
)
for /f "tokens=*" %%a in ("!API_KEY!") do set "API_KEY=%%a"

if "!API_KEY!"=="sk-COLOCA-A-TUA-CHAVE-AQUI" (
    echo.
    echo   IMPORTANT: You need to set your OpenAI API key!
    echo   Edit config.ini and replace "sk-COLOCA-A-TUA-CHAVE-AQUI" with your key.
    echo   Get your key at: https://platform.openai.com/api-keys
    echo.
    set /p "EDIT_CONFIG=Open config.ini now to set your API key? (Y/N): "
    if /i "!EDIT_CONFIG!"=="Y" notepad "%~dp0config.ini"
) else (
    echo   API key: configured
)

:: ============================================
:: Create startup shortcut (optional)
:: ============================================
echo.
set /p "ADD_STARTUP=Add VoxTapp to Windows startup? (Y/N): "
if /i "!ADD_STARTUP!"=="Y" (
    set "STARTUP_DIR=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
    set "SHORTCUT=!STARTUP_DIR!\VoxTapp.lnk"

    :: Create shortcut using PowerShell
    powershell -Command "$ws = New-Object -ComObject WScript.Shell; $s = $ws.CreateShortcut('!SHORTCUT!'); $s.TargetPath = '!AHK_PATH!'; $s.Arguments = '\"%~dp0voxtapp.ahk\"'; $s.WorkingDirectory = '%~dp0'; $s.Description = 'VoxTapp Voice Dictation'; $s.Save()"

    if exist "!SHORTCUT!" (
        echo   OK: Startup shortcut created
    ) else (
        echo   WARNING: Could not create startup shortcut
    )
)

:: ============================================
:: Done
:: ============================================
echo.
echo  =============================================
echo   Installation complete!
echo  =============================================
echo.
echo   To start VoxTapp:
echo     Double-click voxtapp.ahk
echo.
echo   Default hotkey: Ctrl+Alt+L
echo     - Press once to start recording
echo     - Press again (or Enter) to stop and paste
echo     - Shift stops and pastes WITHOUT Enter
echo     - Escape cancels
echo.
echo   Edit config.ini to change hotkey, language, etc.
echo.
pause
