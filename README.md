# VoxTapp Windows

Global voice dictation for Windows. Press a hotkey anywhere, speak, and the transcribed text is pasted automatically.

Uses the **OpenAI Whisper API** for fast, accurate transcription in any language.

## How it works

1. Press **Ctrl+Alt+L** (configurable) in any application
2. A floating pill appears — speak into your microphone
3. Press the hotkey again (or **Enter**) to stop
4. Audio is sent to Whisper API → text is pasted where your cursor was
5. **Shift** stops and pastes WITHOUT pressing Enter
6. **Escape** cancels the recording

## Requirements

- **Windows 10/11** (64-bit)
- **AutoHotkey v2** (v2.0+)
- **sox** (for audio recording)
- **curl** (included in Windows 10/11)
- **OpenAI API key** ([get one here](https://platform.openai.com/api-keys))

## Installation

### Option 1: Quick install via terminal (PowerShell)

```powershell
# Clone the repo
git clone https://github.com/joaogoncalodias/voxtapp-windows.git
cd voxtapp-windows

# Install AutoHotkey v2 (if not installed)
winget install AutoHotkey.AutoHotkey

# Install sox (if not installed)
winget install -e --id ChrisWahlique.Sox

# If winget doesn't find sox, use Chocolatey:
# choco install sox.portable

# Set your OpenAI API key in config.ini
notepad config.ini
# Replace "sk-COLOCA-A-TUA-CHAVE-AQUI" with your actual API key

# Launch VoxTapp
start voxtapp.ahk
```

### Option 2: Quick install via terminal (cmd)

```cmd
:: Clone the repo
git clone https://github.com/joaogoncalodias/voxtapp-windows.git
cd voxtapp-windows

:: Install AutoHotkey v2 (if not installed)
winget install AutoHotkey.AutoHotkey

:: Install sox (if not installed)
winget install -e --id ChrisWahlique.Sox

:: Set your OpenAI API key
notepad config.ini

:: Launch VoxTapp
start voxtapp.ahk
```

### Option 3: Guided installer

```cmd
cd voxtapp-windows
install.bat
```

The installer checks all dependencies, validates your API key, and optionally adds VoxTapp to Windows startup.

### Manual sox installation (if winget/choco don't work)

1. Download sox from [sourceforge.net/projects/sox](https://sourceforge.net/projects/sox/files/sox/)
2. Either:
   - Install and add to PATH, **or**
   - Extract `sox.exe` into a `sox/` folder inside the VoxTapp directory

## Configuration

Edit `config.ini` to customize:

```ini
[General]
Hotkey=^!l          ; ^ = Ctrl, ! = Alt, # = Win, + = Shift
AutoEnter=true      ; Send Enter after pasting (true/false)

[API]
OpenAI_API_Key=sk-your-key-here
Language=           ; Leave empty for auto-detect, or: pt, en, es, fr...

[Audio]
SampleRate=16000    ; 16000 is optimal for Whisper
```

### Hotkey format (AHK v2)

| Symbol | Key |
|--------|-----|
| `^` | Ctrl |
| `!` | Alt |
| `#` | Win |
| `+` | Shift |

Examples: `^!l` = Ctrl+Alt+L, `#!d` = Win+Alt+D, `^+Space` = Ctrl+Shift+Space

## Start with Windows

Run `install.bat` and answer **Y** when asked to add to startup, or manually:

1. Press `Win+R`, type `shell:startup`, press Enter
2. Create a shortcut to `voxtapp.ahk` in that folder

## Cost

Whisper API costs ~$0.006/minute of audio. Normal usage is well under $1/month.

## License

MIT
