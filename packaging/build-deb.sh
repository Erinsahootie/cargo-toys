#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# ------------------------------------------------------------
# Purpose: build and packaging steps for the product.
# UI links: none; produces the installed application whose
# interface is defined by the QML sources in this project.

set -u; cd "$(dirname "$0")/.."
# Reports a fatal error and exits with a failure status.
fail() { echo "COMPLETELY FAILED!!! — desktop-buddy deb: $1"; exit 1; }
command -v dpkg-deb >/dev/null || fail "dpkg-deb missing"
VERSION=0.34.0
STAGE="$(mktemp -d /tmp/desktop-buddy-deb.XXXXXX)" || fail mktemp
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/DEBIAN" "$STAGE/usr/share/desktop-buddy/src" \
  "$STAGE/usr/share/applications" "$STAGE/usr/share/doc/desktop-buddy" "$STAGE/usr/bin" \
  "$STAGE/usr/lib/desktop-buddy" "$STAGE/usr/lib/systemd/user"
for item in CMakeLists.txt README.md LICENSE cpp qml packaging docs tools tests characters; do
  cp -r "$item" "$STAGE/usr/share/desktop-buddy/src/" || fail "copy $item"; done
cp packaging/desktop-buddy.desktop "$STAGE/usr/share/applications/"
cp README.md LICENSE docs/CONNECTOR.md docs/VOICE-SETUP.md docs/ANIMATION-DSL.md docs/BRIDGE.md "$STAGE/usr/share/doc/desktop-buddy/"
install -m 0755 packaging/desktop-buddy-build.sh "$STAGE/usr/bin/desktop-buddy-build"
install -m 0755 packaging/desktop-buddy.launcher "$STAGE/usr/bin/desktop-buddy"
install -m 0755 tools/buddyctl.py "$STAGE/usr/bin/buddyctl"
install -m 0755 tools/buddy_bridge.py "$STAGE/usr/bin/buddy-bridge"
install -m 0755 packaging/desktop-buddy-install-voice.sh "$STAGE/usr/bin/desktop-buddy-install-voice"
ln -sf desktop-buddy "$STAGE/usr/bin/cargo-toys"
ln -sf desktop-buddy "$STAGE/usr/bin/cargo-cult"
ln -sf desktop-buddy "$STAGE/usr/bin/build-break"
ln -sf desktop-buddy-build "$STAGE/usr/bin/cargo-toys-build"
ln -sf desktop-buddy-build "$STAGE/usr/bin/cargo-cult-build"
ln -sf desktop-buddy-build "$STAGE/usr/bin/build-break-build"
install -m 0644 packaging/desktop-buddy-bridge.service "$STAGE/usr/lib/systemd/user/desktop-buddy-bridge.service"
install -m 0644 tools/animdsl.py "$STAGE/usr/lib/desktop-buddy/animdsl.py"
install -m 0644 tools/jokes.py "$STAGE/usr/lib/desktop-buddy/jokes.py"
install -m 0644 tools/behaviors.py "$STAGE/usr/lib/desktop-buddy/behaviors.py"
install -m 0644 tools/facts.py "$STAGE/usr/lib/desktop-buddy/facts.py"
install -m 0644 tools/kokoro_say.py "$STAGE/usr/lib/desktop-buddy/kokoro_say.py"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: desktop-buddy
Version: $VERSION
Section: kde
Priority: optional
Architecture: all
Maintainer: Erin and contributors
Depends: libc6, python3
Recommends: cmake, g++, qt6-base-dev, qt6-declarative-dev, qt6-quick3d-dev, qml6-module-qtquick3d, liblayershellqtinterface-dev, speech-dispatcher, espeak-ng, spectacle, grim, rhvoice, rhvoice-english, python3-venv, curl
Description: Cargo Toys-Build Break — animated desktop companion (crate, paperclip, paper & pencil, true 3D GPU)
 True 3D GPU crate (default, front and centre) + desk trio (QtQuick3D procedural meshes, OpenGL, adapter logged;
 loud 2D fallback only if no GPU/QtQuick3D). Lives on the desktop / top
 of the dock: walks, waves, dances, sleeps,
 drag-and-throw physics, speech bubble, local TTS + push-to-talk mic,
 and a localhost hook-in API so Angel / Dr. Useful can drive him and
 invent new animations on the fly (keyframe DSL, saved into the pack).
 Build-on-install package (source in /usr/share/desktop-buddy/src).
EOF
cat > "$STAGE/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "configure" ]; then
  echo "Cargo Toys-Build Break: building on this machine..."
  if /usr/bin/desktop-buddy-build; then
    echo "Cargo Toys-Build Break installed. Run it: cargo-toys"
  else
    echo "Cargo Toys-Build Break: BUILD FAILED (see above). Re-run: sudo cargo-toys-build"
  fi
fi
exit 0
EOF
chmod 0755 "$STAGE/DEBIAN/postinst"
find "$STAGE" -type d -exec chmod 0755 {} +
OUT="desktop-buddy_${VERSION}_all.deb"
dpkg-deb --build --root-owner-group "$STAGE" "$OUT" || fail dpkg-deb
echo "Built: $OUT"; echo "COMPLETED SUCCESS!!!"
