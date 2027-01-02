#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Cargo Toys-Build Break natural voice installer — Pied-style, one command.
# the product owner found Pied (GUI that installs Piper + previews/downloads
# voices) and asked for a small voice engine so Buddy sounds good.
# This is that, built in: no Flatpak/Snap/AppImage, no sudo.
#
#   desktop-buddy-install-voice            Kokoro natural (default,
#                                          Dr = am_michael, ~142 MB)
#   desktop-buddy-install-voice kokoro [voice]
#   desktop-buddy-install-voice piper [voice]
#                                          small Piper engine + ONE
#                                          voice (~63 MB, default
#                                          en_US-ryan-medium)
#   desktop-buddy-install-voice preview    hear every installed
#                                          natural voice, one by one
#   desktop-buddy-install-voice list       voice catalogue
#
# Kokoro-82M weights are Apache-2.0, kokoro-onnx is MIT. Piper code
# is GPL-3.0-or-later; each Piper voice keeps its own dataset terms
# (MODEL_CARD is downloaded next to the voice — read it; e.g. Ryan
# is CC BY-NC-SA 4.0, personal use). Debian apt "piper" is a gaming
# mouse app, not TTS — never install that.
# ------------------------------------------------------------
# Purpose: build and packaging steps for the product.
# UI links: none; produces the installed application whose
# interface is defined by the QML sources in this project.

set -u
# Reports a fatal error and exits with a failure status.
fail() { echo "COMPLETELY FAILED!!! — desktop-buddy voice install: $1"; exit 1; }
BASE="$HOME/.local/share/desktop-buddy"
KOKORO_VOICES="am_michael bm_george am_adam am_onyx af_heart bf_emma"
# name|path-under-rhasspy/piper-voices|description
PIPER_CATALOGUE="en_US-ryan-medium|en/en_US/ryan/medium|US male, Dr default (CC BY-NC-SA 4.0)
en_US-joe-medium|en/en_US/joe/medium|US male, warm
en_GB-alan-medium|en/en_GB/alan/medium|British male
en_US-amy-medium|en/en_US/amy/medium|US female
en_US-lessac-medium|en/en_US/lessac/medium|US female, clear"

# Lists voices.
# UI: talk controls and speech bubble.
list_voices() {
  echo "Kokoro natural voices (one ~142 MB download gets all of them):"
  for v in $KOKORO_VOICES; do echo "  kokoro $v"; done
  echo "Piper small-engine voices (one ~63 MB download each):"
  echo "$PIPER_CATALOGUE" | while IFS='|' read -r n p d; do
    echo "  piper $n — $d"; done
  echo "Preview what is installed: desktop-buddy-install-voice preview"
}

# Plays the wav.
play_wav() {
  for player in pw-play paplay aplay; do
    if command -v "$player" >/dev/null; then "$player" "$1" || true; return; fi
  done
  echo "(no pw-play/paplay/aplay found — voice file made but not played)"
}

# Downloads the requested item.
download() { # url dest
  if command -v curl >/dev/null; then
    curl -fL --retry 3 -o "$2.part" "$1" || fail "download $1"
  elif command -v wget >/dev/null; then
    wget -O "$2.part" "$1" || fail "download $1"
  else
    fail "need curl or wget — run: sudo apt install curl"
  fi
  mv "$2.part" "$2" || fail "save $2"
}

# Make the installed voice Buddy's default, keeping every other
# setting. This is what makes "default good" stick after install.
# UI: talk controls and speech bubble.
set_default_voice() {
  python3 - "$1" <<'PYEOF' || fail "save default voice to settings.json"
import json, os, sys, tempfile
cfg = os.path.expanduser("~/.config/desktop-buddy")
os.makedirs(cfg, exist_ok=True)
path = os.path.join(cfg, "settings.json")
data = {}
if os.path.exists(path):
    try:
        with open(path) as f:
            data = json.load(f)
    except Exception:
        data = {}
if not isinstance(data, dict):
    data = {}
data["ttsVoice"] = sys.argv[1]
data.setdefault("voiceEnabled", True)
data.setdefault("voiceRate", 1.08)
fd, tmp = tempfile.mkstemp(dir=cfg, prefix="settings.", suffix=".tmp")
with os.fdopen(fd, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
os.replace(tmp, path)
print("Default voice set:", sys.argv[1])
PYEOF
}

# Handles kokoro helper.
kokoro_helper() {
  for c in /usr/lib/desktop-buddy/kokoro_say.py \
           /usr/share/desktop-buddy/src/tools/kokoro_say.py \
           "$(dirname "$0")/../tools/kokoro_say.py"; do
    [ -f "$c" ] && echo "$c" && return
  done
}

# Handles kokoro speak.
kokoro_speak() { # voice text
  local wav
  wav="$(mktemp /tmp/desktop-buddy-voice.XXXXXX.wav)"
  printf '%s\n' "$2" | "$BASE/kokoro-venv/bin/python" "$(kokoro_helper)" \
      --model "$BASE/kokoro/kokoro-v1.0.int8.onnx" \
      --voices "$BASE/kokoro/voices-v1.0.bin" \
      --voice "$1" --speed 1.08 --output "$wav" \
    || { rm -f "$wav"; fail "Kokoro synthesis ($1)"; }
  play_wav "$wav"
  rm -f "$wav"
}

# Installs the kokoro.
install_kokoro() {
  local voice="${1:-am_michael}"
  case " $KOKORO_VOICES " in *" $voice "*) ;; *)
    fail "unknown Kokoro voice $voice — try: desktop-buddy-install-voice list";; esac
  local venv="$BASE/kokoro-venv" kdir="$BASE/kokoro"
  local model="kokoro-v1.0.int8.onnx" voices="voices-v1.0.bin"
  local url="https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1"
  mkdir -p "$kdir" || fail "cannot create $kdir"
  command -v python3 >/dev/null || fail "python3 missing — run: sudo apt install python3 python3-venv curl"
  if [ ! -x "$venv/bin/python" ]; then
    echo "== Installing kokoro-onnx into $venv (one time) =="
    python3 -m venv "$venv" || fail "venv failed — run: sudo apt install python3-venv curl  then re-run: desktop-buddy-install-voice"
    "$venv/bin/pip" install --upgrade pip kokoro-onnx soundfile || fail "pip install kokoro-onnx (network?)"
  fi
  for f in "$model" "$voices"; do
    [ -s "$kdir/$f" ] || { echo "== Downloading $f =="; download "$url/$f" "$kdir/$f"; }
  done
  local size
  size=$(stat -c%s "$kdir/$model" 2>/dev/null || echo 0)
  [ "$size" -gt 50000000 ] || fail "Kokoro model too small ($size bytes) — delete $kdir/$model and re-run"
  [ -n "$(kokoro_helper)" ] || fail "kokoro_say.py helper not found (reinstall the buddy deb)"
  echo "== Test: Dr speaks with Kokoro $voice =="
  kokoro_speak "$voice" "Hi Erin! Dr. Useful at your service, with a proper natural voice at last."
  set_default_voice "kokoro:$voice"
  echo "Natural voice ready: Kokoro $voice (Apache-2.0) in $kdir"
  echo "Restart the buddy, then right-click him -> Settings -> Voice -> Test voice."
  echo "Hear the others: desktop-buddy-install-voice preview"
  echo "COMPLETED SUCCESS!!!"
}

# Handles piper path for.
piper_path_for() {
  echo "$PIPER_CATALOGUE" | while IFS='|' read -r n p d; do
    [ "$n" = "$1" ] && echo "$p"
  done
}

# Handles piper speak.
piper_speak() { # model-file text
  local wav
  wav="$(mktemp /tmp/desktop-buddy-voice.XXXXXX.wav)"
  printf '%s\n' "$2" | "$BASE/piper-venv/bin/piper" --model "$1" \
      --output_file "$wav" --length-scale 0.93 --sentence-silence 0.12 \
    || { rm -f "$wav"; fail "Piper synthesis ($1)"; }
  play_wav "$wav"
  rm -f "$wav"
}

# Installs the piper.
install_piper() {
  local voice="${1:-en_US-ryan-medium}"
  local rel
  rel="$(piper_path_for "$voice")"
  [ -n "$rel" ] || fail "unknown Piper voice $voice — try: desktop-buddy-install-voice list"
  local venv="$BASE/piper-venv" vdir="$BASE/voices"
  local url="https://huggingface.co/rhasspy/piper-voices/resolve/main/$rel"
  mkdir -p "$vdir" || fail "cannot create $vdir"
  command -v python3 >/dev/null || fail "python3 missing — run: sudo apt install python3 python3-venv curl"
  if [ ! -x "$venv/bin/piper" ]; then
    echo "== Installing Piper (piper-tts) into $venv (one time) =="
    python3 -m venv "$venv" || fail "venv failed — run: sudo apt install python3-venv curl  then re-run: desktop-buddy-install-voice piper"
    "$venv/bin/pip" install --upgrade pip piper-tts || fail "pip install piper-tts (network?)"
  fi
  for f in "$voice.onnx" "$voice.onnx.json"; do
    [ -s "$vdir/$f" ] || { echo "== Downloading $f =="; download "$url/$f" "$vdir/$f"; }
  done
  # MODEL_CARD keeps the voice's own licence terms next to it.
  # Best-effort: a missing card must not fail the voice install.
  if [ ! -s "$vdir/$voice.MODEL_CARD" ] && command -v curl >/dev/null; then
    curl -fsL -o "$vdir/$voice.MODEL_CARD.part" "$url/MODEL_CARD" \
      && mv "$vdir/$voice.MODEL_CARD.part" "$vdir/$voice.MODEL_CARD" \
      || rm -f "$vdir/$voice.MODEL_CARD.part"
  fi
  local size
  size=$(stat -c%s "$vdir/$voice.onnx" 2>/dev/null || echo 0)
  [ "$size" -gt 10000000 ] || fail "Piper voice too small ($size bytes) — delete $vdir/$voice.onnx and re-run"
  echo "== Test: Dr speaks with Piper $voice =="
  piper_speak "$vdir/$voice.onnx" "Hi Erin! Dr. Useful at your service, with a proper natural voice at last."
  set_default_voice "piper:$voice"
  echo "Natural voice ready: Piper $voice in $vdir (licence: $voice.MODEL_CARD)"
  echo "Restart the buddy, then right-click him -> Settings -> Voice -> Test voice."
  echo "COMPLETED SUCCESS!!!"
}

# Handles preview voices.
# UI: talk controls and speech bubble.
preview_voices() {
  local heard=0
  if [ -x "$BASE/kokoro-venv/bin/python" ] && [ -s "$BASE/kokoro/kokoro-v1.0.int8.onnx" ] \
     && [ -n "$(kokoro_helper)" ]; then
    for v in $KOKORO_VOICES; do
      echo "== Kokoro $v =="
      kokoro_speak "$v" "Hi Erin, this is $v. How does this voice sound?"
      heard=1
    done
  fi
  if [ -x "$BASE/piper-venv/bin/piper" ]; then
    for m in "$BASE"/voices/*.onnx; do
      [ -e "$m" ] || continue
      echo "== Piper $(basename "$m" .onnx) =="
      piper_speak "$m" "Hi Erin, this is $(basename "$m" .onnx). How does this voice sound?"
      heard=1
    done
  fi
  if [ "$heard" = 0 ]; then
    echo "No natural voice installed yet — nothing honest to preview"
    echo "(previewing the robotic fallback would lie to you). Install one:"
    echo "  desktop-buddy-install-voice          Kokoro, best quality"
    echo "  desktop-buddy-install-voice piper    Piper, smaller download"
    fail "no natural voice installed"
  fi
  echo "Pick one in Settings -> Voice, or set it as default:"
  echo "  desktop-buddy-install-voice kokoro am_michael"
  echo "  desktop-buddy-install-voice piper en_US-ryan-medium"
  echo "COMPLETED SUCCESS!!!"
}

case "${1:-kokoro}" in
  kokoro)  install_kokoro "${2:-am_michael}" ;;
  piper)   install_piper "${2:-en_US-ryan-medium}" ;;
  preview) preview_voices ;;
  list)    list_voices ;;
  -h|--help|help)
    echo "usage: desktop-buddy-install-voice [kokoro [voice]|piper [voice]|preview|list]"
    list_voices ;;
  am_*|bm_*|af_*|bf_*) install_kokoro "$1" ;;
  en_*)    install_piper "$1" ;;
  *) fail "unknown option $1 — try: desktop-buddy-install-voice list" ;;
esac
