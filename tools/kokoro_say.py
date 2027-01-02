#!/usr/bin/env python3
# ------------------------------------------------------------
# Purpose: Cargo Toys-Build Break support tooling.
# UI links: supports the companion overlay in qml/Main.qml through the localhost API in cpp/main.cpp.

# SPDX-License-Identifier: GPL-3.0-or-later
# Cargo Toys-Build Break Kokoro helper: stdin text -> WAV file, fully local.
# Kokoro-82M weights are Apache-2.0; kokoro-onnx is MIT. No cloud.
import argparse
import re
import sys

VOICE_RE = re.compile(r"^[ab][fm]_[a-z]+$")


# Returns the lang for.
def lang_for(voice):
    return "en-gb" if voice.startswith("b") else "en-us"


# Program entry point: parses arguments and runs the application.
def main():
    ap = argparse.ArgumentParser(description="Kokoro local TTS for Cargo Toys-Build Break")
    ap.add_argument("--model", required=True)
    ap.add_argument("--voices", required=True)
    ap.add_argument("--voice", default="am_michael")
    ap.add_argument("--speed", type=float, default=1.0)
    ap.add_argument("--output", required=True)
    args = ap.parse_args()
    if not VOICE_RE.match(args.voice):
        print(f"bad kokoro voice: {args.voice}", file=sys.stderr)
        return 2
    text = sys.stdin.read().strip()
    if not text:
        return 0
    speed = max(0.5, min(2.0, args.speed))
    from kokoro_onnx import Kokoro
    import soundfile as sf

    kokoro = Kokoro(args.model, args.voices)
    samples, sample_rate = kokoro.create(
        text, voice=args.voice, speed=speed, lang=lang_for(args.voice))
    sf.write(args.output, samples, sample_rate)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
