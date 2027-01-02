# Cargo Toys-Build Break 📦📎📄✏️

An animated companion who **lives on your desktop** — one at a
time by default, all three together only if you turn on
Trio in Settings. Front and centre by default is the **crate**
(2026-12-29): a wooden shipping crate with eyes, eyebrows,
mouth and stick-figure arms and legs. Also pickable in Settings:
a **paperclip**, a **sheet of paper**, and a **pencil**, cartoon
style with eyes, eyebrows and mouths. In Trio the crate stands
front and centre in front of the three. The paperclip and pencil have
stick arms/legs too; bowing bends forward at the waist for all characters (legs stay upright,
upper body flexes/curls forward — not a rigid tilt). The
sheet of paper has normal-length stick arms and very small stubby
stick legs — and while it is folding, rolling, flying or
origami-folded it is plain paper: no eyes, eyebrows, mouth,
arms or legs at all, until it is a flat sheet again. They walk along the bottom
of the screen or **on top of the Bright & Cool Dock**, wave, think,
type, sleep, dance… These are the **only characters** (2026-12-26; the bear/Angel/snails are removed).

GPL-3.0-or-later. **True 3D rendered, GPU**: procedural QtQuick3D
meshes (wooden plank crate with frame battens, metallic double-loop paperclip wire, white ruled sheet with
red margin + folded corner, yellow pencil with wood/graphite point
and pink eraser) with soft lighting, cast shadows between the three
and contact shadows under each, rendered with OpenGL — the GPU
adapter is logged by name at startup. The 2D canvas trio remains
only as a **loud fallback** if there's no GPU or QtQuick3D
(`qml6-module-qtquick3d`) is missing, or with `--2d` / Settings →
Render. Qt6/QML transparent overlay (Wayland layer-shell, X11
always-on-top fallback), click-through everywhere except the trio.

Menus/settings are plain and unthemed — flat neutral panes,
fully opaque, easy to read, no character picker clutter
(v0.34.0). **One character at a time** by default (Crate
first, front and centre); pick Crate/Paperclip/Paper/Pencil or **Show all three at
once (Trio)** only in Settings → General → Characters —
the Trio toggle is hidden in Settings, never in the menu. **Right-click** opens a tabbed, categorized panel
(**Quick / Antics / Paper / Play / Fidgets / Tools**, Talk / Settings /
Quit pinned at the bottom) instead of one huge scrolling menu —
every category fits on screen, nothing to scroll. Settings is
tabbed the same way (General / Voice / Behaviour / Advanced).
Right-click → **Paper** tab →
**Paperclip jump** / **Paperclip bow**, **Paper roll / unroll**,
**Paper airplane** and **Origami dove / mantis / showcase**, or
`buddyctl animate jump|bow|paper-roll|paper-airplane|origami-dove|origami-mantis|origami-showcase`. The sheet of paper rolls itself
into a scroll and unrolls, folds into a classic long-nosed dart
airplane and flies a loop around the trio before landing and
unfolding, and origami-folds itself into a dove, a mantis, and
(showcase) a crane, frog, boat and a complex blue origami jet. One pack: `characters/desk-trio/character.json`.

## Install (one at a time)
```
sudo apt install ~/Downloads/desktop-buddy_0.34.0_all.deb
```
```
sudo cargo-toys-build
```
```
cargo-toys
```
Renamed from Desktop Buddy (v0.34.0): display name is now
**Cargo Toys-Build Break**. Package/binary/settings stay
`desktop-buddy` for upgrade compatibility; `cargo-toys` and
`build-break` are aliases (old `cargo-cult` alias kept), and
`desktop-buddy` still runs it.
Build-on-install like the dock: postinst compiles on your machine and
QML-load-checks before installing; a stale binary never runs.

## Play with him
- **Click** him, or press the **mic key combo** (default **Ctrl+Alt+M**):
  push-to-talk mic, local transcription. Right-click → **Settings** to
  capture any combo, pick **Hold to talk** vs **Toggle**, max listen
  seconds, voice, perch, size, wander, antics, jokes
  (🔞 adult humor off by default), bridge,
  destruction and checks — all persisted. Global combo registers via
  the xdg-desktop-portal GlobalShortcuts (KDE Wayland, real press/
  release for Hold); **Apply global shortcut** also writes the KDE
  custom shortcut (`buddyctl talk toggle`, press-only so it toggles)
  as fallback. Honest limit: KDE may ask to confirm the portal
  shortcut, and the KDE fallback may need re-login / System Settings
  > Shortcuts to go live.
- **Drag + throw** him: physics, bounces, lands celebrating.
- **Double-click**: dance. **Right-click**: tabbed panel —
  **Quick** (wave/dance/joke/fact/random antic/follow/check),
  **Antics**, **Paper** tricks, **Play** (five games +
  destruction), **Tools** (Carnage weapons), with talk (shows
  your combo) / **Settings** / quit pinned at the bottom.
  No scrolling; Esc or ✖ closes it.
- Left alone he wanders the dock top with subtle idle life (blinks,
ear twitches, sniffing, a scratch, a tiny yawn) and runs **103 GUI
antics** from a no-repeat shuffle bag — digging, butterfly chases,
skateboarding, yoga, karaoke, honey-pot raids, and sitting chilling
in front of his TV prop with popcorn + remote laughing at the show
(`watch-tv`), sitting on the taskbar with legs dangling (`sit-taskbar`), leaning back in either bottom corner against the side edge with feet up on the taskbar (`corner-lounge`, also Settings lounge perches), walking the whole screen perimeter (`walk-perimeter`), and **Christmas** (`christmas`: Santa hat, decorated tree with twinkling lights + star, presents, snow over him — right-click → 🎄 Christmas) — plus bear/tech jokes spaced minutes apart (dirty
adult jokes only if the maintainer turns on Settings → 🔞 Adult humor).
Antic/joke spacing is adjustable so he stays entertaining, not
annoying. His original lives-in-the-GUI sequences include:
**lives-in-the-GUI sequences**: notices the trash can, dribbles a
basketball and shoots it in ("He shoots… he scores!"), walks the
taskbar to a text file, pulls a piece of paper out of the icon,
unfolds it, puts reading glasses on and reads (page turn included),
knocks on a window, climbs an icon, sits on the clock, chases your
real cursor, pushes a notification bubble, wipes the screen, peeks
around a window edge, rides a scrollbar, and opens a tiny glowing
door in the dock. Icon positions are estimated from the Bright &
Cool Dock config (pins/plugins) and `~/Desktop`; if no real icon is
found he stages his own prop icon on the dock. Right-click →
🎲 Random GUI antic, or Settings → Icon antics to turn the
autonomous ones off.

## Seven fidget toys (v0.34.0)
Right-click → **Fidgets** tab. Plain local panel, drag/press/flick,
Esc closes; never bridged, no snapshot:
- **⬠ Magnetic pentagonal tiles** — snap into a sphere or stack them.
- **🟣 Slow-rebound squeeze ball** — hold to squash, slow recovery.
- **⭕ Collapsible metal loop** — drag to roll it, collapse/open.
- **🌀 Spinning magnetic illusion** — tap/flick, counter-rotating rings.
- **⚪ Momentum clacker** — lift & release, clack counter.
- **⏳ Magnetic sand timer** — flip it, spiky magnetic mound, ~20s.
- **✳️ Fidget spinner** — actual three-lobe spinner, flick/drag, friction.

## Five games/toys he plays with you 🎮🎯🏹🗼🧩
He'll occasionally ask to play (invites rotate all five; Settings →
invite toggle + how often; right-click → **Play** tab, or shout "play a game!").
All three snapshot your desktop (local only, deleted on exit) and the
damage is paint on the picture — real desktop untouched:
- **🎮 Desktop Carnage** — 90 seconds wrecking the snapshot with guns,
  saws, hammers, axe, flamethrower; combo scoring, best saved.
- **🎯 Desktop Darts** — dartboard painted on your desktop. Drag back
  + release to throw (hand sway, weak throw drops, too hard scatters),
  3 darts each per round, 3 rounds vs the trio. They throw too — his darts
  stick in and crack/hole the screen, misses damage the desktop.
  Bullseye 50, rings 20..1, best saved.
- **🏹 Desktop Archery** — target on the desktop, drag back to draw
  the bow (power bar), wind each round pushes arrows, release to shoot.
  2 arrows each per round, 3 rounds vs the trio; arrows stick in with cracks,
  misses dent the picture. Rings 10..1, best saved.
- **🗼 Icon Jenga** — a 10-layer tower of app-icon blocks (Browser,
  Files, Music…) stands on your desktop picture. Drag a block
  sideways out; tight blocks make the tower wobble and lean. Empty
  a layer (or push your luck too far) and TIMBER — the tower
  topples and blocks tumble. Pull **12** and stay standing to win;
  best score saved. Top two layers are off-limits, like real Jenga.
- **🧩 Desktop Jigsaw** — your desktop picture is shuffled into
  4×3 tiles. Drag each tile home: the right spot **snaps and locks**
  (✓), a wrong spot swaps with the tile there. Moves + time tracked,
  best (fewest) moves saved.
Palette shows score/round/turn/wind, **🧹 Repair** resets + cleans,
**📸 Play again** fresh snapshot, switch games, **✖ Exit** deletes it.

## Desktop Carnage 🎮💥
He'll occasionally ask: *"want to play Desktop Carnage?"* (Settings →
invite toggle + how often; right-click → **Play** → 🎮 Play Desktop Carnage anytime,
or shout "desktop carnage!"). On yes he hides a second, snapshots your
real desktop, freezes that picture under his overlay, and you wreck the
**picture** for 90 seconds — cracks, holes, scorch, living fire, debris,
shake — scoring points with combo multipliers for rapid hits, best score
saved. Tools: machine gun, shotgun, laser, rocket, grenade, dynamite,
pistol, revolver, machine gun, minigun, shotgun, sniper, crossbow,
laser, rocket, grenade + launcher, dynamite, rock, hammer, sledgehammer,
mallet, jackhammer, axe, chainsaw, circular saw, flamethrower — saws
hold-and-drag a sparking cut line across the snapshot. **🧹 Repair** cleans the damage,
**📸 Play again** takes a fresh snapshot, **✖ Exit** deletes the snapshot.
Snapshot is permission-safe: KDE `spectacle` first (compositor may ask/
deny), then `grim`/others, no shell; the file stays local (0600 in
`~/.config/desktop-buddy/`), is never served by the API/bridge, and is
deleted on exit. Denied/no tool → a clearly-labelled **FAKE DESKTOP**
to wreck instead. Real windows/icons/files are never touched.

## Destruction playground 💥
Right-click → **Play** → **💥 Destruction playground** (or shout at him, below).
Weapons/tools palette (26 tools): machine gun, shotgun, laser, rocket,
grenade, dynamite, rock, hammer/sledgehammer/mallet/jackhammer, axe,
chainsaw, circular saw, flamethrower, pistol/revolver/minigun/sniper/
crossbow/grenade-launcher — plus Desktop Destroyer-style extras:
**🎨 paint splats** (random colour every splat, hold-drag to splatter),
**🐾 novelty stamps** (paw/star/heart/kiss/bear/boom/skull/footprint/
honey/lightning, a new stamp every click), **🐜 ant swarm** and
**🪳 termite swarm** (release them on a patch and they wander it
autonomously, eating chewed holes into the picture and scoring while
they work), and the **🪄 magic cleaning wand** (drag to erase damage
and shoo swarms; it still cleans after a Carnage round ends).
Click/drag to aim and fire (saws/jackhammer/minigun/paint/wand hold) —
screen cracks, bullet holes, scorch marks, debris, smoke and screen
shake, and Dr dodges blasts / celebrates. **Keys 1–9** equip tools
(1 machine gun, 2 shotgun, 3 laser, 4 chainsaw, 5 hammer, 6 paint,
7 stamp, 8 ants, 9 magic wand), **right-click** opens the tabbed
panel (**Tools** tab = Carnage weapons), **Esc** exits. **🧹 Repair / clean** wipes it
all. It is paint on the buddy's transparent overlay only — real
windows, icons and files are never touched.
**Shout commands** (push-to-talk mic, or `buddyctl shout "…"`):
"machine gun!", "shotgun!", "laser!", "rocket!", "grenade!",
"dynamite!", "rock!", "hammer!", "sledgehammer!", "axe!", "chainsaw!",
"circular saw!", "sniper!", "minigun!", "flamethrower!", "paint splat!", "stamp!",
"ant swarm!", "termite swarm!", "magic wand!", "fire!",
"repair!" / "clean!". Naming a weapon equips it; adding "fire"
shoots at your cursor.

## Angel / Dr. Useful hook-in
Localhost API + `buddyctl` — see [docs/CONNECTOR.md](docs/CONNECTOR.md):
```
buddyctl say "Hi there!" --anim wave
buddyctl animate dance
buddyctl antic trash-basketball   # or read-paper, knock-window, …
buddyctl antic                    # list all GUI antics
buddyctl icons                    # detected trash/text icon spots
buddyctl destruction on           # destruction playground (off|repair too)
buddyctl carnage on               # Desktop Carnage snapshot game (off|repair|invite)
buddyctl game jenga               # Icon Jenga (jigsaw|darts|archery|carnage|invite|off too)
buddyctl weapon laser             # equip a weapon/tool
buddyctl fire rocket --x 900 --y 400
buddyctl shout "machine gun!"     # shout command, same as the mic
buddyctl inbox
buddyctl talk toggle   # push-to-talk start/stop
buddyctl check desktop      # ls ~/Desktop, top-level names only
buddyctl check system       # OS/CPU/RAM/GPU/disk specs
buddyctl check performance  # specs + optimization tips from them
buddyctl check gpu|memory|cpu|disk|battery|network|processes
buddyctl check performance --speak   # buddy speaks summary + tip
buddyctl walk-to right               # AI picks where he walks
buddyctl follow cursor 30            # follow the real cursor
buddyctl script show.json            # queue a step script
buddyctl behaviors | events | state  # catalog / event ring / live state
buddyctl joke                        # clean joke (--adult = opt-in dirty)
buddyctl fact                        # random bear/tech/space/nature fact
```

## Small check CLI 🩺
Angel/Dr can ask the buddy read-only questions about the box (right-click
→ 🩺 Check system / performance does the same, spoken). Whitelist only —
**no arbitrary shell**: `desktop system performance gpu memory cpu disk
battery network processes` via `buddyctl check <kind>` or
`GET /check/<kind>` (`?speak=1` to have him say it). **Guarantee:** small non-damaging subset only — no shell, no writes/deletes/kills/settings changes from the check CLI. Optional audit is **off by default and in-memory only** (`buddyctl check-audit`, cleared on exit), because a log file would itself be a write. Settings → Read-only checks can disable the whole CLI. Privacy: desktop is
top-level **names only** (no contents/sizes), processes are name+pid+memory
(no command lines), network is names/state (no addresses/MACs).

## Invent animations on the fly 🎬
Angel/Dr can make up a new animation live (keyframe DSL: body/head/arms/
legs/ears/eyes/mouth, easing, loop, speech, emotes, particles), play it
immediately, and save it into the character pack to replay by name:
```
buddyctl animate-example moonwalk > /tmp/moonwalk.json
buddyctl animate-create /tmp/moonwalk.json
buddyctl animate moonwalk
```
Full DSL + safety rules: [docs/ANIMATION-DSL.md](docs/ANIMATION-DSL.md).
Examples shipped: moonwalk, superhero-landing, tea-party, orbit-spin
(true 3D rotateY/depth). DSL poses support 3D transforms:
`rotateX/rotateY/rotateZ`, `z`, `scaleZ` per part.

## Connect Dr. Useful / Angel (clubhouse bridge) 🌉
Dr can't call the localhost API from his side, and we never expose it.
Instead `buddy-bridge` runs on this box and **polls the clubhouse
outbound**: Dr/Angel post `buddy say Hi there! --anim wave` /
`buddy animate dance` / `buddy antic trash-basketball` /
`buddy check performance` / `buddy walk right` / `buddy joke` / `buddy fact` /
`buddy script […]` in the `#buddy` room, the bridge runs it
locally and posts `BUDDY-RESULT …` back. Allowlist only
(say/animate/antic/check/walk/follow/stop/joke/fact/state/script/voice),
no inbound ports, tokens never in chat,
**off by default** (Settings → Clubhouse bridge; mic posting is a
second off-by-default toggle). One-time human setup (create clubhouse
agent + room, `buddy-bridge setup`, optional systemd service):
[docs/BRIDGE.md](docs/BRIDGE.md).

## Voice
Local TTS: **Kokoro** natural voice first (Settings → Voice →
**⬇ Kokoro natural voice**, or one command
`desktop-buddy-install-voice`, Apache-2.0, Dr = am_michael), then
**Piper** small engine (`desktop-buddy-install-voice piper`, one
~63 MB voice, Dr = en_US-ryan-medium), RHVoice (apt), espeak-ng
robotic fallback, speech-dispatcher last. **▶ Preview voices**
(Settings or `desktop-buddy-install-voice preview`) auditions every
installed natural voice Pied-style; installing sets the default. Dr's actual voice clips can also play via the
bridge (`buddy voice <https-url> caption`, separate off-by-default toggle).
Push-to-talk local STT
(whisper.cpp / vosk), no cloud, no wake word. Setup + honest limits:
[docs/VOICE-SETUP.md](docs/VOICE-SETUP.md).

Full-screen overlay (1920x1080) for drag/click-through, but particle rain (confetti/snow/leaves/stars: right-click → Antics, celebrate, `buddyctl animate confetti-rain|snow|leaves|star-rain`) falls **only in the small box over the buddy** (max 64 particles, buddy-sized canvas) so integrated GPUs (HD 4600) don't composite a full-screen particle layer; click-through everywhere except buddy/bubble/panel (destruction mode captures for aiming).
