# Cargo Toys-Build Break hook-in connector (Angel / Dr. Useful)

Local only. The buddy listens on `http://127.0.0.1:18765` and requires
`Authorization: Bearer <token>` where the token lives in
`~/.config/desktop-buddy/token` (0600, generated on first run).
**Never expose the port or token off the machine.** On the reference machine, Angel/Dr
reach it only from that box (or through an already-trusted Tailscale SSH
session running `buddyctl` there) — do not port-forward it.

## Easiest: buddyctl (installed with the deb)
```
buddyctl say "Hi there!" --anim wave
buddyctl animate dance
buddyctl antic trash-basketball   # GUI antics, see list below
buddyctl antic                    # list antics
buddyctl icons                    # detected trash/text icons
buddyctl emote love
buddyctl move --perch dock-top
buddyctl inbox        # what the user said to the mic (drains the queue)
buddyctl state
buddyctl animations
buddyctl animate-create my-move.json   # invent one on the fly
buddyctl destruction on|off|repair  # destruction playground
buddyctl weapons                    # pistol revolver machine-gun minigun
                                    # shotgun sniper crossbow laser rocket
                                    # grenade grenade-launcher dynamite rock
                                    # hammer sledgehammer mallet jackhammer
                                    # axe chainsaw circular-saw flamethrower
buddyctl weapon laser               # equip
buddyctl fire rocket --x 900 --y 400
buddyctl shout "machine gun!"       # shout command (mic does this too)
buddyctl check                      # list read-only checks
buddyctl check desktop              # ls ~/Desktop, names only
buddyctl check system|performance   # specs / specs + optimization tips
buddyctl check gpu|memory|cpu|disk|battery|network|processes
buddyctl check performance --speak  # buddy speaks summary + first tip
buddyctl walk-to right              # AI picks where he walks
buddyctl walk-to 900 700 --run      # screen coords (1920x1080)
buddyctl follow cursor 30           # follow the real cursor 30s
buddyctl patrol left right --pause 3
buddyctl script show.json           # queue a whole step script
buddyctl queue | queue-skip | queue-clear
buddyctl behaviors                  # animations/antics/control catalog
buddyctl events --since 0           # what happened (event ring)
buddyctl joke                       # clean bear/tech joke
buddyctl joke --adult               # dirty, only if the maintainer opted in
buddyctl fact [bear|tech|space|nature]  # random fact
```

## HTTP API
| Route | Body | Does |
|---|---|---|
| `GET /health` | – | no auth; liveness + version |
| `POST /say` | `{"text":"…","animation":"wave","speak":true}` | bubble + TTS + animation |
| `POST /animate` / `/emote` | `{"animation":"dance"}` | play animation |
| `POST /move` | `{"perch":"dock-top\|floor\|free","x":400}` | perch / position |
| `GET /animations` | – | built-ins + custom list |
| `POST /antic` / `/sequence` | `{"antic":"trash-basketball"}` | play GUI antic |
| `GET /antics` | – | antic/sequence list |
| `GET /icons` | – | detected trash/text icon positions (estimated) |
| `GET /state` | – | settings/state |
| `GET /inbox` | – | mic transcripts since last poll (drains) |
| `GET /weapons` / `/destruction` | – | weapon list |
| `POST /destruction` | `{"action":"on\|off\|select\|fire\|repair","weapon":"laser","x":900,"y":400}` | playground control |
| `POST /shout` | `{"text":"machine gun!"}` | shout command (equip/fire/repair) |
| `GET /check` | – | list read-only check kinds |
| `GET /check/<kind>` | `?speak=1` optional | desktop/system/performance/gpu/memory/cpu/disk/battery/network/processes |

Check CLI is a **read-only whitelist, no arbitrary shell**: the host reads
/proc + /sys + Qt storage info directly. **Guarantee:** small non-damaging subset only — no shell, no writes/deletes/kills/settings changes. Optional audit **off by default, in-memory only** (`GET /check-audit`). Privacy: desktop = top-level
names only (no contents/sizes), processes = name+pid+RSS (no cmdlines),
network = names/state (no addresses/MACs), no hostname. `performance`
returns `suggestions[]` generated from the specs (RAM pressure, load vs
cores, disk fullness, software GPU, uptime…). Token + localhost as above.

Animations: idle walk run wave think type sleep jump dance point celebrate
sad talk listen spin bow shrug clap peek sit laugh love angry surprised
yawn stretch stumble hide.

## AI control: where he walks + what he does 🎮
An AI connector can fully drive him — walk him somewhere, make him
follow the cursor, or queue a scripted sequence and watch events:
```
buddyctl walk-to trash        # targets: left right center dock floor
buddyctl walk-to 900 700      #   trash text random cursor, or x y
buddyctl follow cursor 30
buddyctl patrol left center right --pause 2
buddyctl stop --clear-queue
cat > /tmp/show.json <<'JSON'
{"name":"evening-show","steps":[
 {"type":"walkTo","target":"center"},
 {"type":"say","text":"Good evening! Showtime.","animation":"wave"},
 {"type":"antic","antic":"watch-tv"},
 {"type":"joke"},
 {"type":"weather","mode":"confetti-rain"},
 {"type":"walkTo","target":"dock"}]}
JSON
buddyctl script /tmp/show.json
buddyctl queue        # current step + pending count
buddyctl events       # step-start/step-done/move-arrived/joke...
buddyctl state        # live x/y/anim/seq/mood/queue (QML-fed, 1s)
```
| Route | Body | Does |
|---|---|---|
| `POST /control` | `{"action":"walkTo\|runTo\|follow\|patrol\|face\|jump\|stop","target":"right","x":900,"y":700,"speed":160,"seconds":30}` | move/follow/patrol/stop |
| `POST /script` / `/queue` | `{"name":"show","replace":true,"steps":[…]}` | queue 1..50 validated steps |
| `GET /queue` | – | current step, pending, paused, steps done |
| `POST /queue` | `{"action":"clear\|pause\|resume\|skip"}` | queue control (`DELETE /queue` = clear) |
| `GET /behaviors` | – | animations, 103 antics, control/step/target catalog |
| `GET /events?since=N` | – | event ring (last 200, in-memory) |
| `GET /state` | – | live state + settings |
| `POST /joke` | `{"adult":false,"speak":true}` | tell a joke (adult 403 unless opted in) |
| `GET /jokes` | – | joke counts + adult opt-in state |
| `POST /fact` | `{"category":"bear","speak":true}` | random fact (bear/tech/space/nature) |
| `GET /facts` | – | fact counts/categories + enabled state |

Step types (whitelist, data only): `say animate emote antic walkTo
moveTo runTo follow patrol wait weather joke fact face jump stop`.
**No destruction/fire/check/voice/settings/shell steps, ever** —
host-validated, coords/speeds/durations clamped, say ≤500 chars.
Steps run in order; walk steps finish on arrival, antic steps when
the antic ends. Autonomous antics/jokes never interrupt a script.

## Antics + jokes 🎭
**103 GUI antics** (`buddyctl antic` lists them): the original 11
plus dig-hole, chase-butterfly, catch-fish, picnic, campfire,
stargaze, snowball-fight, skateboard, pogo-stick, hula-hoop,
jump-rope, lift-weights, yoga, meditate, paint-screen, play-guitar,
drum-solo, dj-scratch, magic-trick, juggle, tightrope, trampoline,
rocket-ride, treasure-hunt, plant-flower, water-plants, rake-leaves,
fix-dock, polish-icons, honey-pot, bee-chase, squirrel-chase,
bird-watch, selfie, karaoke, tell-joke, roll-in-grass, sniff-flowers,
nap-under-tree, scratch-back, **watch-tv**, **itch-back**, **sit-taskbar** (sits on top of the bottom taskbar, legs dangling), **corner-lounge** (back against either side edge in the bottom corner, feet up on the taskbar; also Settings → lounge perches taskbar-sit/corner-left/corner-right), and **walk-perimeter** (all-fours patrol: taskbar top, up one edge, across the top, down the other)
(rubs his back against the side edge of the screen, wiggling
with relief), **christmas** (Santa hat, tree/lights/star/presents, snow over him), and **sing-bear-necessities**
(original desktop-remix verses inspired by the title phrase,
musical notes, sway-dance + back-scratch) (sits chilling in
front of his TV prop, popcorn + remote, laughing at the show).
Left alone he runs them from a **no-repeat shuffle bag** (all 94
before any repeat) with mood/energy drift and subtle idle life
(blinks, ear twitches, sniff, scratch, tiny yawn). Settings:
Autonomous antics on/off, antic spacing, joke spacing, random facts on/off + spacing (60 facts: bear/tech/space/nature, no-repeat bags).
**Jokes:** 72 clean bear/tech jokes by default, spaced minutes
apart so he isn't annoying. **54 dirty adult jokes exist but are
OFF by default** — only told when the maintainer turns on Settings →
🔞 Adult humor (then about half his jokes go dirty; `buddyctl joke
--adult` / bridge `buddy joke adult` are refused with the toggle off).

GUI antics / icon sequences (also via `animate`): trash-basketball
(notices trash, dribbles, "He shoots… he scores!", confetti),
read-paper (walks taskbar to text icon, pulls paper out, unfolds,
glasses, reads, page turn), knock-window, climb-icon, sit-clock,
chase-cursor (real cursor), push-notification, wipe-screen,
peek-window, ride-scrollbar, dock-door. Autonomous occasionally
(Settings → Icon antics off to stop). Icon spots estimated from
Bright & Cool Dock config + ~/Desktop, staged prop fallback.

Custom-connector copy for Angel's sandbox:
`~/workspace/custom-connectors/custom.desktop-buddy/CONNECTOR.md`.

## Invent an animation on the fly 🎬
Make up a new sequence live, play it now, save it into the character
pack, replay by name. Full DSL: docs/ANIMATION-DSL.md.
```
buddyctl animate-example moonwalk > /tmp/moonwalk.json
buddyctl animate-create /tmp/moonwalk.json   # validate + save + play
buddyctl animate moonwalk                    # replay saved custom
buddyctl animate-show moonwalk
buddyctl animate-delete moonwalk
buddyctl animate-validate my-move.json       # offline check
```
| Route | Body | Does |
|---|---|---|
| `POST /animations` | `{"animation":{…DSL…},"play":true,"save":true}` | validate/sandbox, play now, save into pack |
| `GET /animations` | – | built-ins + custom metadata |
| `GET /animations/<name>` | – | saved definition |
| `DELETE /animations/<name>` | – | remove from pack |

DSL in one breath: `name`, `duration`, `loop` (false/true/1-20),
`keyframes[]` with `t`, `ease` (linear/easeIn/easeOut/easeInOut/bounce/
elastic/step), `pose` parts body/head/armL/armR/legL/legR/earL/earR/
eyes/mouth (transforms + shapes), plus per-keyframe `say`, `emote`,
`particles`, `dx` travel, `facing`. Data only — strict whitelist +
ranges, validated in buddyctl and again in the host; bad definitions
are rejected with errors, nothing plays/saves. Saved to
`~/.config/desktop-buddy/characters/<id>/animations/<name>.json`.
Examples: moonwalk, superhero-landing, tea-party, orbit-spin.
Poses support true 3D transforms (rotateX/rotateY/rotateZ, z, scaleZ)
— the trio are QtQuick3D GPU meshes; 2D fallback approximates them.

## Five snapshot games/toys 🎮🎯🏹🗼🧩
`buddyctl game carnage|darts|archery|jenga|jigsaw|invite|off` (also
`buddyctl darts` / `buddyctl archery` / `buddyctl jenga` /
`buddyctl jigsaw` / `buddyctl carnage …`) /
`POST /destruction {action:"carnage"|"darts"|"archery"|"jenga"|"jigsaw"|"invite"}`.
Darts: dartboard on the snapshot, drag-back throw with sway/power,
3 darts each × 3 rounds vs Dr, bullseye 50 / rings 20..1. Archery:
target + bow draw power + per-round wind, 2 arrows each × 3 rounds,
rings 10..1. His darts/arrows stick in and crack/hole the picture;
misses damage the desktop. Icon Jenga: 10-layer tower of app-icon
blocks on the snapshot, drag a block sideways out (tight blocks make
the tower wobble; empty a layer or bad luck = TIMBER topple with
tumbling blocks; 12 pulled standing = win, best score saved).
Desktop Jigsaw: snapshot shuffled into 4×3 tiles, drag tiles home —
right spot snaps + locks with a ✓, wrong spot swaps; moves/time
tracked, best moves saved. `GET /state` reports game/turn/round/
scores/shots-left/wind + jengaPulled/jigsawMoves/jigsawPlaced.
Bridge: NOT allowlisted — the maintainer's local games.

## Desktop Carnage 🎮
`buddyctl carnage on|off|repair|invite` / `POST /destruction
{action:"carnage"|"invite"}`. He also invites the user occasionally
(Settings toggle/minutes, Play/Not now/Don't ask again card). On play:
snapshot of the real desktop (KDE spectacle → grim → others, no shell,
permission may be asked/denied; local 0600 file, deleted on exit, never
served by API/bridge; denied = labelled fake desktop), frozen under the
overlay; damage paint (cracks/holes/scorch/fire/debris) over the picture,
90s round, score/combo/best, repair/play-again/exit in the palette.
Bridge: NOT allowlisted — Carnage is the maintainer's local game.

## Destruction playground 💥
Fake GUI damage painted only on the buddy overlay (cracks, holes,
scorch, debris, smoke, shake; Dr dodges/celebrates) — never real
windows/icons/files. 26 tools in the palette (right-click →
Destruction playground, or the right-click Carnage tools submenu):
the guns/saws/hammers/axe plus `paint-splat` (random-colour splats),
`stamp` (novelty stamps), `ant-swarm` / `termite-swarm` (autonomous
swarms that wander a patch eating chewed holes), and `magic-wand`
(drag-erase damage). Keys 1–9 equip quick tools (1 machine gun,
2 shotgun, 3 laser, 4 chainsaw, 5 hammer, 6 paint, 7 stamp, 8 ants,
9 wand); Esc exits. Click/drag aim, Repair/clean resets. Shout a
weapon name at the push-to-talk mic to equip it ("machine gun!",
"paint splat!", "ant swarm!", "magic wand!"…), "fire!" to shoot at
the cursor, "repair!" to clean. `GET /weapons` lists all 26;
`buddyctl weapon paint-splat|stamp|ant-swarm|termite-swarm|magic-wand`
equips them too. Bridge still refuses destruction (local the maintainer game).

## Remote Dr/Angel via clubhouse bridge 🌉
The API above is localhost-only; remote hook-in goes through
`buddy-bridge` on the reference machine polling the clubhouse `#buddy` room
outbound (no inbound ports, buddy token never leaves the box).
Dr/Angel post `buddy say …` / `buddy animate …` / `buddy antic …` /
`buddy check …` / `buddy walk …` / `buddy follow …` / `buddy stop` /
`buddy joke [adult]` / `buddy fact [category]` / `buddy state` / `buddy script […]` — that
allowlist only — and get `BUDDY-RESULT …`
back; mic transcripts post as `BUDDY-INBOX …` only with the separate
Settings toggle. Off by default. Full setup + security:
[BRIDGE.md](BRIDGE.md).

`buddyctl talk start|stop|toggle` / `POST /talk {action}` — push-to-talk mic (also the KDE shortcut target). Settings: right-click buddy (mic combo capture, hold/toggle, voice, perch, size, wander, antics, bridge, destruction, checks).
