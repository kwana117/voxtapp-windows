; ============================================
; VoxTapp Windows — Global Voice Dictation
; AutoHotkey v2 — Ctrl+Alt+L toggle
; ============================================
#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent

; ============================================
; Configuration
; ============================================
configFile := A_ScriptDir "\config.ini"
tempDir := A_Temp "\voxtapp"
audioFile := tempDir "\dictation.wav"
resultFile := tempDir "\dictation.result"
soundsDir := A_ScriptDir "\sounds\"

; Create temp directory
if !DirExist(tempDir)
    DirCreate(tempDir)

; Read config.ini
hotkeyStr := IniRead(configFile, "General", "Hotkey", "^!l")
autoEnterStr := IniRead(configFile, "General", "AutoEnter", "true")
AUTO_ENTER := (autoEnterStr = "true")
apiKey := IniRead(configFile, "API", "OpenAI_API_Key", "")
whisperModel := IniRead(configFile, "API", "WhisperModel", "whisper-1")
language := IniRead(configFile, "API", "Language", "")
sampleRate := IniRead(configFile, "Audio", "SampleRate", "16000")
PILL_W := Integer(IniRead(configFile, "UI", "PillWidth", "320"))
PILL_H := Integer(IniRead(configFile, "UI", "PillHeight", "48"))
PILL_Y := Integer(IniRead(configFile, "UI", "PillY", "8"))
DISMISS_TIME := Integer(IniRead(configFile, "UI", "DismissTime", "3500"))

; Validate API key
if (apiKey = "" || apiKey = "sk-COLOCA-A-TUA-CHAVE-AQUI") {
    MsgBox("Please configure your OpenAI API key in config.ini`n`n" configFile, "VoxTapp — Setup Required", "Icon!")
    ExitApp
}

; ============================================
; State variables
; ============================================
isRecording := false
recPID := 0
targetHwnd := 0
pillGui := ""
pillWV := ""
pillCreated := false
dismissTimer := 0
beatTimer := 0
beatIndex := 0
waveTimer := 0
waveValues := [4, 6, 8, 6, 4]
waveEnergy := 0.3

BEAT_INTERVAL := 400  ; ms
BEAT_PATTERN := [true, true, false, false, false, false, false, false]

; ============================================
; Sound feedback
; ============================================
PlayFeedback(filename, vol := 50) {
    global soundsDir
    f := soundsDir filename
    if FileExist(f)
        SoundPlay(f)
}

StopLoadingSound() {
    global beatTimer, beatIndex
    if beatTimer {
        SetTimer(beatTimer, 0)
        beatTimer := 0
    }
    beatIndex := 0
}

StartLoadingSound() {
    global beatTimer, beatIndex, BEAT_INTERVAL, BEAT_PATTERN
    StopLoadingSound()
    PlayFeedback("bong-001.mp3")
    beatIndex := 1
    beatCallback := BeatTick
    beatTimer := beatCallback
    SetTimer(beatCallback, BEAT_INTERVAL)
}

BeatTick() {
    global beatIndex, BEAT_PATTERN
    beatIndex := Mod(beatIndex, 8) + 1
    if BEAT_PATTERN[beatIndex]
        PlayFeedback("bong-001.mp3")
}

; ============================================
; Pill UI (native AHK GUI with WebView2 if available, else native controls)
; ============================================
; Using native AHK GUI for simplicity and reliability

CreatePill() {
    global pillGui, pillCreated, PILL_W, PILL_H, PILL_Y

    if pillCreated
        return

    ; Get primary monitor dimensions
    MonitorGetWorkArea(MonitorGetPrimary(), &mX, &mY, &mW, &mH)
    pillX := mX + (mW - PILL_W) // 2
    pillPosY := mY + PILL_Y

    ; Create frameless, always-on-top, click-through overlay
    pillGui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20")
    pillGui.BackColor := "1C1C20"
    pillGui.MarginX := 0
    pillGui.MarginY := 0

    ; Make window transparent (background color becomes transparent)
    ; We'll use a solid dark background instead since true transparency
    ; requires layered window tricks

    ; Wave bars (5 bars for recording state)
    barColors := ["FF5252", "FF5252", "FF5252", "FF5252", "FF5252"]
    barX := 16
    Loop 5 {
        barW := 4
        barH := waveValues[A_Index]
        barYPos := (PILL_H - barH) // 2
        pillGui.Add("Progress", "x" barX " y" barYPos " w" barW " h" barH " Background1C1C20 cFF5252 vWaveBar" A_Index, 100)
        barX += 7
    }

    ; Spinner text (for transcribing state)
    pillGui.Add("Text", "x16 y0 w20 h" PILL_H " Center BackgroundTrans cFF5252 vSpinnerText Hidden", "|")

    ; Main text label
    pillGui.Add("Text", "x55 y0 w" (PILL_W - 70) " h" PILL_H " BackgroundTrans cFFFFFF vPillText 0x200", "")

    ; Badge text
    pillGui.Add("Text", "x" (PILL_W - 130) " y" ((PILL_H - 20) // 2) " w120 h20 Right BackgroundTrans c888888 vBadgeText Hidden 0x200", "")

    pillGui.Show("x" pillX " y" pillPosY " w" PILL_W " h" PILL_H " NoActivate Hide")

    ; Round corners (Windows 11)
    try {
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", pillGui.Hwnd, "UInt", 33, "Int*", 2, "UInt", 4)
    }

    ; Set window opacity
    WinSetTransparent(230, pillGui.Hwnd)

    pillCreated := true
}

ShowPill() {
    global pillGui, pillCreated, PILL_W, PILL_H, PILL_Y
    if !pillCreated
        CreatePill()

    ; Reposition to current primary monitor center
    MonitorGetWorkArea(MonitorGetPrimary(), &mX, &mY, &mW, &mH)
    pillX := mX + (mW - PILL_W) // 2
    pillPosY := mY + PILL_Y

    pillGui.Show("x" pillX " y" pillPosY " w" PILL_W " h" PILL_H " NoActivate")
}

HidePill() {
    global pillGui, pillCreated
    StopLoadingSound()
    if pillCreated
        pillGui.Hide()
}

; ============================================
; Pill state updates
; ============================================
ShowRecording() {
    global pillGui, pillCreated
    if !pillCreated
        return
    ShowPill()

    ; Show wave bars, hide spinner
    Loop 5 {
        pillGui["WaveBar" A_Index].Visible := true
    }
    pillGui["SpinnerText"].Visible := false
    pillGui["PillText"].Text := "Recording..."
    pillGui["PillText"].Opt("cFFFFFF")
    pillGui["BadgeText"].Text := "Shift=Paste  Enter=Send"
    pillGui["BadgeText"].Visible := true

    ; Set dark background
    pillGui.BackColor := "1C1C20"
}

ShowTranscribing() {
    global pillGui, pillCreated, spinnerTimer, spinnerState
    if !pillCreated
        return

    ; Hide wave bars, show spinner
    Loop 5 {
        pillGui["WaveBar" A_Index].Visible := false
    }
    pillGui["SpinnerText"].Visible := true
    pillGui["PillText"].Text := "Transcribing..."
    pillGui["PillText"].Opt("c8CAAFF")
    pillGui["BadgeText"].Visible := false

    ; Darker blue-tinted background
    pillGui.BackColor := "181A28"

    ; Simple spinner animation (rotating characters)
    spinnerState := 0
    spinnerChars := ["|", "/", "-", "\"]
    spinnerCallback := SpinnerTick
    SetTimer(spinnerCallback, 150)
}

SpinnerTick() {
    global pillGui, pillCreated, spinnerState, isRecording
    static chars := ["|", "/", "-", "\"]
    if !pillCreated
        return
    spinnerState := Mod(spinnerState, 4) + 1
    try pillGui["SpinnerText"].Text := chars[spinnerState]
}

StopSpinner() {
    global
    try SetTimer(SpinnerTick, 0)
}

ShowResult(text) {
    global pillGui, pillCreated, dismissTimer, DISMISS_TIME
    if !pillCreated
        return
    StopLoadingSound()
    StopSpinner()
    PlayFeedback("confirmation-001.mp3")

    if (text = "")
        text := "(no text detected)"
    if (StrLen(text) > 42)
        text := SubStr(text, 1, 39) "..."

    ; Hide wave bars and spinner
    Loop 5 {
        pillGui["WaveBar" A_Index].Visible := false
    }
    pillGui["SpinnerText"].Visible := false
    pillGui["PillText"].Text := Chr(0x2713) " " text
    pillGui["PillText"].Opt("c78F0A0")
    pillGui["BadgeText"].Visible := false

    ; Green-tinted background
    pillGui.BackColor := "16221A"

    ; Auto-dismiss
    if dismissTimer
        SetTimer(dismissTimer, 0)
    dismissCallback := DismissPill
    dismissTimer := dismissCallback
    SetTimer(dismissCallback, -DISMISS_TIME)
}

DismissPill() {
    global dismissTimer
    HidePill()
    dismissTimer := 0
}

; ============================================
; Wave animation
; ============================================
StopWaveAnimation() {
    global waveTimer
    if waveTimer {
        SetTimer(WaveTick, 0)
        waveTimer := 0
    }
}

StartWaveAnimation() {
    global waveTimer, waveValues, waveEnergy
    StopWaveAnimation()
    waveValues := [4, 6, 8, 6, 4]
    waveEnergy := 0.3
    waveTimer := 1
    SetTimer(WaveTick, 80)
}

WaveTick() {
    global pillGui, pillCreated, isRecording, waveValues, waveEnergy, PILL_H
    if !pillCreated || !isRecording
        return

    ; Energy drifts slowly (simulates speech vs silence)
    waveEnergy := Max(0.05, Min(1.0, waveEnergy + (Random(0, 100) / 100 - 0.44) * 0.18))

    Loop 5 {
        ; Centre bars react more
        boost := (A_Index = 3) ? 1.5 : ((A_Index = 2 || A_Index = 4) ? 1.2 : 0.8)
        target := Floor(2 + waveEnergy * boost * Random(6, 18))
        waveValues[A_Index] := Floor(waveValues[A_Index] * 0.35 + target * 0.65)
    }
    ; Soft symmetry
    avg15 := Floor((waveValues[1] + waveValues[5]) / 2)
    waveValues[1] := avg15
    waveValues[5] := avg15
    avg24 := Floor((waveValues[2] + waveValues[4]) / 2)
    waveValues[2] := avg24
    waveValues[4] := avg24

    ; Update bar heights by moving and resizing
    Loop 5 {
        barH := Max(2, Min(PILL_H - 8, waveValues[A_Index]))
        barYPos := (PILL_H - barH) // 2
        try pillGui["WaveBar" A_Index].Move(, barYPos, , barH)
    }
}

; ============================================
; Find sox/rec executable
; ============================================
FindSox() {
    ; Check common locations
    paths := [
        A_ScriptDir "\sox\rec.exe",
        A_ScriptDir "\sox\sox.exe",
        "C:\Program Files\sox\sox.exe",
        "C:\Program Files (x86)\sox\sox.exe",
    ]
    for p in paths {
        if FileExist(p)
            return p
    }
    ; Try PATH
    try {
        RunWait('where sox', , "Hide", &pid)
        ; If where succeeded, sox is in PATH
        return "sox"
    }
    try {
        RunWait('where rec', , "Hide")
        return "rec"
    }
    return ""
}

soxPath := FindSox()

; ============================================
; Dictation control
; ============================================
StartDictation() {
    global isRecording, recPID, targetHwnd, audioFile, sampleRate, soxPath

    if isRecording
        return
    isRecording := true

    ; Save active window BEFORE any focus change
    targetHwnd := WinGetID("A")

    ; Delete old audio file if exists
    if FileExist(audioFile)
        FileDelete(audioFile)

    PlayFeedback("confirmation-001.mp3")

    CreatePill()
    ShowRecording()
    StartWaveAnimation()

    ; Start recording with sox/rec
    if (soxPath != "") {
        ; Use rec if available, else sox with rec functionality
        if InStr(soxPath, "rec") {
            cmd := '"' soxPath '" -r ' sampleRate ' -c 1 -b 16 "' audioFile '"'
        } else {
            ; sox can record via: sox -d -r 16000 -c 1 -b 16 output.wav
            cmd := '"' soxPath '" -d -r ' sampleRate ' -c 1 -b 16 "' audioFile '"'
        }
        Run(cmd, , "Hide", &recPID)
    } else {
        ; Fallback: use ffmpeg if available
        cmd := 'ffmpeg -y -f dshow -i audio="Microphone" -ar ' sampleRate ' -ac 1 -sample_fmt s16 "' audioFile '"'
        try Run(cmd, , "Hide", &recPID)
        catch {
            MsgBox("Could not find sox or ffmpeg for audio recording.`nPlease install sox and add it to your PATH or place it in the VoxTapp folder.", "VoxTapp — Error", "Icon!")
            isRecording := false
            HidePill()
            return
        }
    }
}

StopDictation(doAutoEnter := -1, stopSound := "") {
    global isRecording, recPID, targetHwnd, audioFile, resultFile
    global AUTO_ENTER, tempDir

    if !isRecording
        return
    isRecording := false

    if (doAutoEnter = -1)
        doAutoEnter := AUTO_ENTER

    StopWaveAnimation()

    ; Kill recording process
    if recPID {
        try ProcessClose(recPID)
        recPID := 0
    }

    ; Play stop sound
    if (stopSound != "")
        PlayFeedback(stopSound)
    else
        PlayFeedback("confirmation-002.mp3")

    ShowTranscribing()
    StartLoadingSound()

    ; Run transcription in background
    dictateScript := A_ScriptDir "\dictate.bat"
    callback := TranscriptionDone.Bind(doAutoEnter, targetHwnd)

    ; Use a shell command and wait for it in a timer to avoid blocking
    Run(A_ComSpec ' /c "' dictateScript '" transcribe', tempDir, "Hide", &transPID)

    ; Poll for result file (non-blocking)
    pollData := {pid: transPID, callback: callback, count: 0}
    pollFn := PollTranscription.Bind(pollData)
    SetTimer(pollFn, 200)
}

PollTranscription(data) {
    global resultFile
    data.count++

    ; Check if process still running (max 30 seconds)
    if (data.count > 150) {
        SetTimer(, 0)  ; Stop this timer
        data.callback.Call("")
        return
    }

    ; Check if result file exists and process is done
    try {
        if !ProcessExist(data.pid) {
            SetTimer(, 0)  ; Stop this timer
            result := ""
            if FileExist(resultFile) {
                result := Trim(FileRead(resultFile), " `t`n`r")
                try FileDelete(resultFile)
            }
            data.callback.Call(result)
        }
    }
}

TranscriptionDone(doAutoEnter, savedHwnd, result) {
    global
    StopLoadingSound()
    StopSpinner()

    if (result != "") {
        ; Put text in clipboard
        A_Clipboard := result

        ; Focus original window
        if savedHwnd {
            try WinActivate(savedHwnd)
            Sleep(300)
        }

        ; Paste
        Send("^v")

        ; Auto-enter if enabled
        if doAutoEnter {
            Sleep(50)
            Send("{Enter}")
        }
    }

    ShowResult(result)
}

CancelDictation() {
    global isRecording, recPID, audioFile

    if !isRecording
        return
    isRecording := false

    StopWaveAnimation()

    ; Kill recording
    if recPID {
        try ProcessClose(recPID)
        recPID := 0
    }

    PlayFeedback("question-004.mp3")
    HidePill()

    ; Clean up
    if FileExist(audioFile)
        FileDelete(audioFile)
}

; ============================================
; Hotkeys
; ============================================
; Main toggle hotkey (from config, default Ctrl+Alt+L)
Hotkey(hotkeyStr, ToggleDictation)

ToggleDictation(*) {
    global isRecording
    if isRecording
        StopDictation()
    else
        StartDictation()
}

; Escape — cancel recording
#HotIf isRecording
Escape::CancelDictation()

; Enter — stop and auto-enter
Enter::StopDictation(true, "confirmation-002.mp3")

; Shift — stop and paste WITHOUT Enter
~LShift Up::
~RShift Up::
{
    global isRecording
    if isRecording
        StopDictation(false)
}
#HotIf

; ============================================
; Tray menu
; ============================================
A_IconTip := "VoxTapp — Voice Dictation"
tray := A_TrayMenu
tray.Delete()
tray.Add("VoxTapp — Voice Dictation", (*) => "")
tray.Disable("VoxTapp — Voice Dictation")
tray.Add()
tray.Add("Start/Stop Recording`t" hotkeyStr, (*) => ToggleDictation())
tray.Add()
tray.Add("Open Config", (*) => Run(configFile))
tray.Add("Open Script Folder", (*) => Run(A_ScriptDir))
tray.Add()
tray.Add("Exit", (*) => ExitApp())

; ============================================
; Pre-warm pill on startup
; ============================================
SetTimer(PreWarm, -800)
PreWarm() {
    CreatePill()
}

; ============================================
; Startup notification
; ============================================
TrayTip("Ready! Press " hotkeyStr " to dictate.", "VoxTapp", "Mute")
