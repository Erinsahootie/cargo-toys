#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# ------------------------------------------------------------
# Purpose: build and packaging steps for the product.
# UI links: none; produces the installed application whose
# interface is defined by the QML sources in this project.

set -u
SRC="${BUDDY_SRC:-/usr/share/desktop-buddy/src}"; PREFIX="${BUDDY_PREFIX:-/usr}"
# Reports a fatal error and exits with a failure status.
fail() { echo "COMPLETELY FAILED!!! — desktop-buddy build: $1"; exit 1; }
[ -d "$SRC" ] || fail "source not found at $SRC (reinstall the .deb)"
missing=""; for t in cmake g++; do command -v "$t" >/dev/null || missing="$missing $t"; done
if [ -n "$missing" ]; then
  echo "Install build deps, one line:"
  echo "sudo apt install cmake g++ qt6-base-dev qt6-declarative-dev qt6-quick3d-dev qml6-module-qtquick3d liblayershellqtinterface-dev"
  echo "Then re-run, one line:"; echo "sudo desktop-buddy-build"; fail "deps missing"
fi
WORK="$(mktemp -d /tmp/desktop-buddy-build.XXXXXX)" || fail mktemp
trap 'rm -rf "$WORK"' EXIT; cp -r "$SRC/." "$WORK/" || fail copy; cd "$WORK" || fail cd
echo "== Tests =="; python3 -m unittest discover -s tests -v || fail "tests"
echo "== Configure + build =="
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release || fail "cmake (Qt6 dev missing?)"
cmake --build build -j"$(nproc)" || fail compile
echo "== QML load check =="
QT_QPA_PLATFORM=offscreen ./build/desktop-buddy --check-qml || fail "QML load"
rm -f "$PREFIX/bin/desktop-buddy"
cmake --install build --prefix "$PREFIX" || fail install
sed -e "s|/usr/lib/desktop-buddy/desktop-buddy|$PREFIX/lib/desktop-buddy/desktop-buddy|" \
    packaging/desktop-buddy.launcher > "$PREFIX/bin/desktop-buddy" || fail launcher
ln -sf desktop-buddy "$PREFIX/bin/cargo-toys"; ln -sf desktop-buddy "$PREFIX/bin/cargo-cult"; ln -sf desktop-buddy "$PREFIX/bin/build-break"
ln -sf desktop-buddy-build "$PREFIX/bin/cargo-toys-build" 2>/dev/null || true
ln -sf desktop-buddy-build "$PREFIX/bin/cargo-cult-build" 2>/dev/null || true
ln -sf desktop-buddy-build "$PREFIX/bin/build-break-build" 2>/dev/null || true
chmod 0755 "$PREFIX/bin/desktop-buddy" "$PREFIX/bin/buddyctl" "$PREFIX/bin/buddy-bridge" 2>/dev/null || true
GOT="$("$PREFIX/lib/desktop-buddy/desktop-buddy" --version)" || fail version
[ "$GOT" = "desktop-buddy 0.34.0" ] || fail "version $GOT"
QT_QPA_PLATFORM=offscreen "$PREFIX/bin/desktop-buddy" --check-qml || fail "installed QML check"
echo "Installed. Run it, one line:"; echo "cargo-toys"; echo "COMPLETED SUCCESS!!!"
