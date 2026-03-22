# VoxTapp Windows — Build Instructions

## Contexto

Este projecto é um **port para Windows** do VoxTapp (macOS), uma aplicação de dictação por voz global.
O projecto macOS original está em `/Users/joaogoncalodias/voxtapp/` — usa-o como referência para lógica, UI, e UX.

### O que o VoxTapp faz
1. O utilizador carrega num atalho global (qualquer app) → começa a gravar áudio
2. Uma **pill UI flutuante** aparece no topo do ecrã com feedback visual (wave bars animadas)
3. O utilizador carrega novamente (ou Enter) → para de gravar
4. O áudio é enviado para a **OpenAI Whisper API** → transcrição
5. O texto transcrito é **colado automaticamente** onde o cursor estava
6. Opcionalmente, envia **Enter** depois de colar (auto-Enter)
7. Escape cancela a gravação

### Máquina destino
- **Processador**: AMD Ryzen 5 5600H (3.30 GHz, 6 cores/12 threads)
- **RAM**: 8 GB
- **GPU**: NVIDIA GeForce RTX 3060 Laptop GPU, 6 GB VRAM
- **Armazenamento**: 477 GB
- **SO**: Windows 11 Home, 64-bit

### Decisão: Whisper API em vez de local
Usamos a **OpenAI Whisper API** em vez de whisper.cpp local porque:
- 8 GB de RAM é apertado para o modelo large-v3 (~6-8 GB)
- Elimina a necessidade de compilar whisper.cpp com CUDA no Windows
- Elimina download do modelo de 3 GB
- Instalação fica trivial
- Custo é negligível (~$0.006/minuto, <$1/mês para uso normal)
- Trade-off: requer internet (aceitável para desktop)

---

## Arquitectura

### Stack tecnológico

| Componente | Tecnologia | Notas |
|---|---|---|
| **Automação + hotkeys** | AutoHotkey v2 | Substitui Hammerspoon. Linguagem de scripting nativa Windows para hotkeys globais, GUI, clipboard, window management |
| **Gravação áudio** | sox (Windows build) | Mesmo `rec` command, disponível via download directo ou chocolatey |
| **Transcrição** | OpenAI Whisper API | `POST https://api.openai.com/v1/audio/transcriptions` com modelo `whisper-1` |
| **HTTP client** | curl (incluído no Windows 11) | Para enviar áudio à API |
| **UI flutuante** | AutoHotkey v2 GUI | Pill overlay transparente com animações |
| **Clipboard + paste** | AutoHotkey v2 nativo | `A_Clipboard` + `Send "^v"` |
| **Sons** | AutoHotkey v2 `SoundPlay` | Mesmos ficheiros MP3 do projecto macOS |
| **Config** | Ficheiro `.env` ou `.ini` | API key OpenAI + preferências |

### Mapeamento macOS → Windows

| macOS (Hammerspoon/Lua) | Windows (AutoHotkey v2) |
|---|---|
| `hs.hotkey.bind({"cmd","alt"}, "L", fn)` | `#!l::` (Win+Alt+L) ou `^!l::` (Ctrl+Alt+L) |
| `hs.eventtap.new(keyDown, fn)` | `Hotkey` ou `InputHook` |
| `hs.window.focusedWindow()` | `WinGetID("A")` / `WinActivate(hwnd)` |
| `hs.webview` (pill UI) | `Gui()` com `+AlwaysOnTop -Caption +ToolWindow` e `WinSetTransparent` |
| `hs.eventtap.keyStroke({"cmd"}, "v")` | `Send "^v"` |
| `hs.eventtap.keyStroke({}, "return")` | `Send "{Enter}"` |
| `hs.sound.getByFile(path):play()` | `SoundPlay(path)` |
| `hs.task.new(cmd):start()` | `Run(cmd, , "Hide", &PID)` |
| `pbcopy` | `A_Clipboard := text` |
| `hs.timer.doAfter(s, fn)` | `SetTimer(fn, -ms)` |
| `hs.timer.doEvery(s, fn)` | `SetTimer(fn, ms)` |
| `hs.screen.mainScreen():frame()` | `MonitorGetWorkArea(MonitorGetPrimary(), &x, &y, &w, &h)` |

---

## Plano de Implementação

### Ficheiros a criar

```
voxtapp-windows/
├── CLAUDE.md              ← (este ficheiro — contexto e instruções)
├── voxtapp.ahk            ← Script principal AutoHotkey v2 (equivalente ao hammerspoon-init.lua)
├── dictate.bat             ← Script de transcrição (equivalente ao dictate.sh)
├── config.ini              ← Configuração (API key, atalhos, preferências)
├── install.bat             ← Instalador automático
├── sounds/                 ← Copiar do projecto macOS
│   ├── bong-001.mp3
│   ├── confirmation-001.mp3
│   ├── confirmation-002.mp3
│   ├── question-004.mp3
│   └── cancel.mp3
├── README.md               ← Documentação para o utilizador Windows
└── LICENSE                 ← MIT
```

### Fase 1: Estrutura base e config (`config.ini` + `install.bat`)

**config.ini:**
```ini
[General]
; Atalho global para iniciar/parar gravação
; Formato AHK v2: ^ = Ctrl, ! = Alt, # = Win, + = Shift
Hotkey=^!l

; Enviar Enter automaticamente depois de colar o texto
AutoEnter=true

[API]
; Chave da API OpenAI (obrigatória)
; Obter em: https://platform.openai.com/api-keys
OpenAI_API_Key=sk-COLOCA-A-TUA-CHAVE-AQUI

; Modelo Whisper
WhisperModel=whisper-1

; Idioma (deixar vazio para auto-detect, ou: pt, en, es, etc.)
Language=

[Audio]
; Sample rate para gravação (16000 é o ideal para Whisper)
SampleRate=16000

[UI]
; Largura e altura da pill UI
PillWidth=320
PillHeight=48
; Posição Y do topo (pixels do topo do ecrã)
PillY=8
; Tempo em ms para esconder a pill após resultado
DismissTime=3500
```

**install.bat:**
- Verificar se AutoHotkey v2 está instalado, senão orientar download
- Verificar se sox está instalado/acessível, senão descarregar
- Verificar se curl existe (Windows 11 traz por defeito)
- Copiar sons para a pasta correcta
- Criar atalho no Startup do Windows (opcional)
- Validar que a API key está configurada

### Fase 2: Gravação de áudio (`dictate.bat`)

Adaptar `dictate.sh` para Windows:
- Usar `sox` / `rec` (mesma sintaxe, paths Windows)
- Ficheiros temporários em `%TEMP%\voxtapp\` em vez de `/tmp/`
- Após gravação, enviar para Whisper API via curl:

```bat
curl -s -X POST "https://api.openai.com/v1/audio/transcriptions" ^
  -H "Authorization: Bearer %API_KEY%" ^
  -F "file=@%AUDIO_FILE%" ^
  -F "model=whisper-1" ^
  -F "response_format=text"
```

- Guardar resultado em `%TEMP%\voxtapp\dictation.result`
- Copiar para clipboard via `clip.exe` ou echo | clip

### Fase 3: Script principal AHK (`voxtapp.ahk`)

Este é o ficheiro mais complexo. Estrutura:

```
1. Leitura de config.ini
2. Variáveis de estado (isRecording, targetWindow, etc.)
3. Funções de som (PlayFeedback)
4. Pill UI (CreatePill, UpdatePill, ShowRecording, ShowTranscribing, ShowResult, HidePill)
5. Wave animation timer
6. Controlo de gravação (StartDictation, StopDictation, CancelDictation)
7. Hotkeys (principal, Escape, Enter, Shift)
8. Auto-start (pill pré-aquecida)
```

**Detalhes da Pill UI em AHK v2:**
- Criar `Gui()` com opções `+AlwaysOnTop -Caption +ToolWindow +E0x20` (click-through)
- Usar `WinSetTransparent` para fundo semi-transparente
- A pill deve ter:
  - Fundo escuro semi-transparente (rgba equivalente)
  - 5 barras vermelhas animadas (wave) durante gravação
  - Spinner durante transcrição
  - Texto verde com ✓ no resultado
  - Badge "⇧ Paste ↵ Send" clicável durante gravação
- Animação das wave bars: `SetTimer` a cada 80ms, actualizar altura das barras (usar `GuiControl` ou GDI+)
- **Alternativa mais simples**: usar um webview/embedded HTML (via ActiveX WebBrowser2 ou Edge WebView2) para reutilizar o HTML/CSS exacto do macOS. Isto poupa imenso trabalho de UI.

**Recomendação forte: usar WebView2 para a pill UI.**
O Windows 11 traz o Edge WebView2 runtime pré-instalado. Isto permite:
- Reutilizar 100% do HTML/CSS da pill do macOS (já testado e bonito)
- Animações CSS nativas (wave bars, spinner, transitions)
- Comunicação AHK ↔ WebView via `window.chrome.webview.postMessage`
- Zero dependências extra

Se WebView2 for demasiado complexo de integrar com AHK, a alternativa é fazer a pill com controlos nativos AHK (mais feio mas funcional).

### Fase 4: Flow completo integrado

1. Utilizador carrega **Ctrl+Alt+L** (ou hotkey configurada)
2. AHK guarda `WinGetID("A")` (janela activa)
3. AHK lança `rec` via `Run()` para gravar áudio
4. Pill aparece com "Recording..." + wave bars animadas
5. Utilizador carrega novamente (ou Enter)
6. AHK mata o processo `rec`
7. Pill muda para "Transcribing..." + spinner
8. AHK lança `dictate.bat stop-transcribe-only` (ou faz curl directamente)
9. curl envia áudio para Whisper API
10. Resultado guardado em ficheiro + clipboard
11. AHK faz `WinActivate(savedHwnd)` para focar janela original
12. AHK faz `Send "^v"` para colar
13. Se AutoEnter, faz `Send "{Enter}"`
14. Pill mostra "✓ texto..." em verde, desaparece após 3.5s

### Fase 5: Instalador e polish

- `install.bat` interactivo
- README.md com instruções claras
- Atalho no Startup folder (opcional)
- Tray icon com menu (Start/Stop, Settings, Exit)
- Verificação de actualizações da API key

---

## Referência: Código macOS original

Os ficheiros originais do macOS estão em `/Users/joaogoncalodias/voxtapp/`:
- `hammerspoon-init.lua` — **503 linhas** — toda a lógica de UI, hotkeys, estados, animações
- `dictate.sh` — **127 linhas** — gravação sox + transcrição whisper.cpp
- `install.sh` — **67 linhas** — instalação automática
- `sounds/` — 5 ficheiros MP3 (CC0, Kenney) — copiar directamente

**LÊ estes ficheiros antes de começar a implementar.** Reproduz a mesma UX fielmente:
- Mesmos estados (Recording → Transcribing → Result/Cancel)
- Mesmos sons nos mesmos momentos
- Mesmo visual da pill (cores, tamanhos, animações)
- Mesma lógica de hotkeys (Enter = stop+send, Shift = stop+paste sem Enter, Escape = cancel)
- Mesmo beat pattern no loading sound (lub-dub: 2 beats close, 2 beats silence)

---

## Regras de Desenvolvimento

1. **AutoHotkey v2** — NÃO v1. A sintaxe é diferente. Usar `.ahk` com `#Requires AutoHotkey v2.0`
2. **Encoding UTF-8 com BOM** — AHK v2 precisa de BOM para caracteres especiais
3. **Paths Windows** — usar `A_Temp "\voxtapp\"` para temporários, `A_ScriptDir` para relativos
4. **Testar cada fase** antes de avançar para a próxima
5. **Não over-engineer** — manter simples, um script AHK principal + um BAT para transcrição
6. **API key segura** — nunca hardcoded, sempre do config.ini
7. **Atalho diferente do macOS** — Windows não tem ⌥⌘, usar **Ctrl+Alt+L** como default
8. **sox no Windows** — pode precisar de path completo se não estiver no PATH do sistema

## Notas importantes

- O utilizador que vai usar isto não é técnico — a instalação deve ser o mais simples possível
- Priorizar que funcione (MVP) antes de polir a UI
- Se a pill com WebView2 for complexa demais, começar com uma pill simples em AHK nativo e iterar
- Todos os sons já estão na pasta `sounds/` — foram copiados do projecto macOS
