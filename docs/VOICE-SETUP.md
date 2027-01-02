# Voice setup (all local, no cloud)

the maintainer: "he sounds fucking awful", "even more robotic and slower", then
"can we just use different voice software" and "we cant stream the
drs voice?" Yes to both — this doc is the result.

## The pick: Kokoro (new primary)

Free local TTS options, judged for the reference machine (Debian 13 KDE,
i5-4590S, 10 GB, no training GPU):

| Engine | Quality | Install friction | Verdict |
|---|---|---|---|
| **Kokoro-82M** (Apache-2.0, kokoro-onnx MIT) | Most natural here, 54 voices | One command, ~142 MB (int8 model + voices), CPU ONNX | **Primary. Dr = `am_michael`** |
| Piper (GPL) | Good, fast | venv + per-voice model, licence varies per voice | Kept as fallback if already installed |
| RHVoice (LGPL/GPL, apt) | Recorded-voice based, far less robotic than espeak, instant | `sudo apt install rhvoice rhvoice-english` | Instant apt fallback (bdl male / slt female) |
| eSpeak-ng variants | Robotic formant synth, however tuned | Already there | Last-resort fallback only |
| Festival / Flite | Old, robotic | apt | Rejected — no better than espeak |
| Mimic3 | Decent neural | Unmaintained (points to Piper), heavy pip deps | Rejected |
| Coqui XTTS | Excellent + cloning | PyTorch GBs, slow on this CPU, model licence non-commercial | Rejected |
| speech-dispatcher | Router, usually espeak underneath | Already there | Last resort |

Order in the buddy: **Kokoro → piper → RHVoice → espeak-ng →
speech-dispatcher**. The voice picker prefix always wins
(`kokoro:…`, `rhvoice:…`, `espeak:…`), and Settings → 🔊 Voice shows
"Speaking with: …" so you always know who's really talking.

## Install a natural voice: one click or one command

Easiest: right-click buddy → **Settings → 🔊 Voice** →
**⬇ Kokoro natural voice** (best quality) or **⬇ Piper small voice**
(smaller download). A terminal opens so you watch it download; it
ends `COMPLETED SUCCESS!!!`, sets that voice as Buddy's default in
`settings.json`, and speaks a test line. **▶ Preview voices** hears
every installed natural voice one by one (Pied-style), then pick in
the voice picker. Restart the buddy after installing.

Same thing from a terminal, one at a time on the reference machine:
```
desktop-buddy-install-voice
```
```
desktop-buddy-install-voice preview
```
```
desktop-buddy-install-voice list
```
```
pkill -f desktop-buddy; desktop-buddy
```
No sudo: Kokoro puts `kokoro-onnx` + `soundfile` into
`~/.local/share/desktop-buddy/kokoro-venv/`, int8 model (~114 MB) +
voices (~28 MB) into `~/.local/share/desktop-buddy/kokoro/`. Piper
puts `piper-tts` into `~/.local/share/desktop-buddy/piper-venv/` and
one voice (~63 MB) into `~/.local/share/desktop-buddy/voices/`.
If venv fails:
```
sudo apt install python3-venv curl
```
then re-run the installer. **Do not `sudo apt install piper`** — on
Debian that's a gaming-mouse app, not TTS.

Kokoro voices: `am_michael` (Dr default), `bm_george` (British Dr),
`am_adam`, `am_onyx`, `af_heart`, `bf_emma` — install a specific one
with `desktop-buddy-install-voice kokoro bm_george`. Piper voices:
`en_US-ryan-medium` (Dr default, CC BY-NC-SA 4.0 dataset — personal
use), `en_US-joe-medium`, `en_GB-alan-medium`, `en_US-amy-medium`,
`en_US-lessac-medium` — e.g.
`desktop-buddy-install-voice piper en_GB-alan-medium`. Each Piper
voice's `MODEL_CARD` (its own licence terms) downloads next to it.
Downloadable Piper voices also appear in the Settings picker before
download, labelled with the command that fetches them; picking one
early falls back honestly, never silent. Speed slider applies
(Kokoro has no pitch knob — pitch slider affects RHVoice/espeak/spd).
Presets: Natural Dr 1.08x, Warm 1.0x, Bright 1.18x.

Instant no-download alternative (worse than Kokoro, better than espeak):
```
sudo apt install rhvoice rhvoice-english
```

## Dr's actual voice (bridge voice clips)

Not a live stream — **voice notes**. There's no realtime audio channel
between Dr's Muse, the clubhouse and the buddy (clubhouse is text
posts; buddy API is localhost-only on purpose), so Dr generates a
clip, posts `buddy voice <https-url> <caption>` in #buddy, the bridge
downloads it (https/public-host only, ≤8 MB, audio sniffed, 0600 in
`~/.config/desktop-buddy/voice-inbox/`, pruned) and the buddy plays it
with the caption in his bubble. Latency: seconds. Privacy: room
readers see the link; anyone-with-link file links are readable until
expiry — short-lived links only, nothing private. Opt-in:
**Settings → Bridge voice clips** (off by default). Details:
[BRIDGE.md](BRIDGE.md).

## Listening (mic, push-to-talk)
Click the buddy, right-click → Talk to me, or press the **mic key
combo** (default **Ctrl+Alt+M**, capture your own in Settings:
Hold-to-talk or Toggle, max seconds, mic on/off). Records,
transcribes locally, shows "You said: …", queues for Angel/Dr
(`buddyctl inbox`). Portal GlobalShortcuts first (real press/release
on KDE Wayland, may ask to confirm once); KDE custom-shortcut
fallback toggles even in Hold mode and may need re-login.
Needs recorder (`pw-record`/`arecord`) + transcriber
(whisper.cpp `whisper-cli` + ggml model, or Vosk). No wake word —
push-to-talk only, never listens uninvited.
Settings persist in `~/.config/desktop-buddy/settings.json`
(`ttsVoice`, `voiceRate`, `voicePitch`, `voicePreset`, `micShortcut`,
`micMode`, `micSeconds`, `bridgeVoiceEnabled`).
