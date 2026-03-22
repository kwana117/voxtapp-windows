@echo off
setlocal enabledelayedexpansion

:: VoxTapp Windows — Transcription Script
:: Uses OpenAI Whisper API via curl

set "TEMP_DIR=%TEMP%\voxtapp"
set "AUDIO_FILE=%TEMP_DIR%\dictation.wav"
set "RESULT_FILE=%TEMP_DIR%\dictation.result"
set "CONFIG_FILE=%~dp0config.ini"

:: Create temp directory
if not exist "%TEMP_DIR%" mkdir "%TEMP_DIR%"

:: Read API key from config.ini
set "API_KEY="
for /f "usebackq tokens=1,* delims==" %%a in ("%CONFIG_FILE%") do (
    set "key=%%a"
    set "val=%%b"
    if "!key!"=="OpenAI_API_Key" set "API_KEY=!val!"
    if "!key!"=="WhisperModel" set "MODEL=!val!"
    if "!key!"=="Language" set "LANGUAGE=!val!"
    if "!key!"=="SampleRate" set "SAMPLE_RATE=!val!"
)

:: Trim spaces from values
for /f "tokens=*" %%a in ("!API_KEY!") do set "API_KEY=%%a"
for /f "tokens=*" %%a in ("!MODEL!") do set "MODEL=%%a"
for /f "tokens=*" %%a in ("!LANGUAGE!") do set "LANGUAGE=%%a"
for /f "tokens=*" %%a in ("!SAMPLE_RATE!") do set "SAMPLE_RATE=%%a"

if not defined MODEL set "MODEL=whisper-1"
if not defined SAMPLE_RATE set "SAMPLE_RATE=16000"

:: Validate API key
if not defined API_KEY (
    echo ERROR: OpenAI API key not configured in config.ini >&2
    exit /b 1
)
if "!API_KEY!"=="sk-COLOCA-A-TUA-CHAVE-AQUI" (
    echo ERROR: Please set your OpenAI API key in config.ini >&2
    exit /b 1
)

:: Handle command
if "%~1"=="" goto usage
if "%~1"=="transcribe" goto transcribe
goto usage

:transcribe
:: Check audio file exists
if not exist "%AUDIO_FILE%" (
    echo ERROR: Audio file not found: %AUDIO_FILE% >&2
    exit /b 1
)

:: Check file size (skip if too small — likely empty recording)
for %%F in ("%AUDIO_FILE%") do set "FILE_SIZE=%%~zF"
if !FILE_SIZE! LSS 5000 (
    echo Recording too short, skipped. >&2
    del /q "%AUDIO_FILE%" 2>nul
    echo. > "%RESULT_FILE%"
    exit /b 0
)

:: Build curl command for Whisper API
set "CURL_CMD=curl -s -X POST "https://api.openai.com/v1/audio/transcriptions""
set "CURL_CMD=!CURL_CMD! -H "Authorization: Bearer !API_KEY!""
set "CURL_CMD=!CURL_CMD! -F "file=@!AUDIO_FILE!""
set "CURL_CMD=!CURL_CMD! -F "model=!MODEL!""
set "CURL_CMD=!CURL_CMD! -F "response_format=text""

:: Add language if specified
if defined LANGUAGE if not "!LANGUAGE!"=="" (
    set "CURL_CMD=!CURL_CMD! -F "language=!LANGUAGE!""
)

:: Call Whisper API
for /f "usebackq delims=" %%r in (`!CURL_CMD!`) do set "RESULT=%%r"

:: Trim result
for /f "tokens=*" %%a in ("!RESULT!") do set "RESULT=%%a"

:: Write result
if defined RESULT (
    if not "!RESULT!"=="" (
        echo|set /p="!RESULT!" > "%RESULT_FILE%"
    ) else (
        echo. > "%RESULT_FILE%"
    )
) else (
    echo. > "%RESULT_FILE%"
)

:: Clean up audio file
del /q "%AUDIO_FILE%" 2>nul

exit /b 0

:usage
echo Usage: %~nx0 transcribe
exit /b 1
