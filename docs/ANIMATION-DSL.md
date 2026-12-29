# Invent an animation on the fly 🎬

Angel / Dr. Useful can **make up a brand-new animation live**, send it to
the buddy, watch him perform it immediately, and have it **saved into the
character pack** so it can be replayed by name forever after. No rebuild,
no restart.

```bash
buddyctl animate-example moonwalk > /tmp/moonwalk.json   # start from an example
buddyctl animate-create /tmp/moonwalk.json               # validate + save + play now
buddyctl animate moonwalk                                # replay it any time
buddyctl animations                                      # built-ins + custom list
buddyctl animate-show moonwalk                           # the saved definition
buddyctl animate-delete moonwalk                         # remove from the pack
```

Or raw HTTP (localhost + bearer token, see CONNECTOR.md):

```
POST /animations        {"animation": {…DSL…}, "play": true, "save": true}
GET  /animations        built-ins + custom metadata
GET  /animations/<name> saved definition
DELETE /animations/<name>
POST /animate           {"animation": "moonwalk"}   (custom names work too)
POST /say               {"text": "watch this", "animation": "moonwalk"}
```

Saved animations live in the character-pack overlay
`~/.config/desktop-buddy/characters/<character>/animations/<name>.json`
(the installed pack in `/usr/share` is read-only; the overlay wins).
Shipped examples also live in `characters/<id>/animations/` in the repo:
**moonwalk**, **superhero-landing**, **tea-party**, **orbit-spin**
(true 3D full spin). In the 2D fallback, 3D fields are approximated
(rotateY squashes width, z/rotateX ignored) — nothing breaks.

## The DSL (JSON, data only)

```json
{
  "name": "moonwalk",
  "description": "Slides backwards, sparkle finish",
  "character": "desk-trio",
  "author": "angel",
  "duration": 2.4,
  "loop": false,
  "keyframes": [
    {"t": 0,   "pose": {"armL": 0.6, "armR": -0.6, "legL": 0.5, "legR": -0.5,
                        "mouth": "grin"}},
    {"t": 0.6, "ease": "easeInOut", "dx": -70, "facing": 1,
     "pose": {"body": {"rotate": -0.08, "y": -4}, "armL": -0.6, "armR": 0.6,
              "head": {"rotate": 0.15}}},
    {"t": 1.8, "ease": "easeOut",
     "pose": {"armR": -2.9, "eyes": {"shape": "wink"}, "mouth": "grin"},
     "say": "Smooth, right?", "emote": "✨",
     "particles": {"type": "sparkles", "count": 18}},
    {"t": 2.4, "pose": {"armR": -0.25, "mouth": "smile"}}
  ]
}
```

- `name` — `[a-z][a-z0-9-]{1,40}`, must not shadow a built-in.
- `duration` — seconds, 0.2–30. `loop` — `false`, `true` (forever), or
  1–20 repeats. `character` — pack to save into (default: current buddy).
- `keyframes` — 1–64, time-ordered, `t` within the duration. Poses
  interpolate between keyframes with the **arriving** keyframe's `ease`:
  `linear easeIn easeOut easeInOut bounce elastic step`.
- `dx` — pixels travelled across that segment (negative = backwards
  relative to facing). `facing` — `-1` or `1`, flips him at that keyframe.

### Pose parts

| Part | Fields (ranges) |
|---|---|
| `body` | `x` −160..160, `y` −160..80 (negative = up), `z` −160..160 depth, `rotate`/`rotateZ` −3.2..3.2 rad, `rotateX` −3.2..3.2, `rotateY` −12.6..12.6 (full spins!), `scaleX`/`scaleY`/`scaleZ` 0.3..2.2, `squash` 0.4..1.8 |
| `head` | `x`/`y`/`z` −60..60, `rotate`/`rotateZ` −1.6..1.6, `rotateX` −1.6..1.6, `rotateY` −3.2..3.2 |
| `armL` `armR` | `rotate`/`rotateZ`/`rotateX`/`rotateY` −3.4..3.4 (0 = hanging, ±π = straight up; bare number = rotate) |
| `legL` `legR` | `rotate`/`rotateZ`/`rotateX`/`rotateY` −2.2..2.2 |
| `earL` `earR` | `rotate`/`rotateZ`/`rotateX`/`rotateY` −1.6..1.6 (bear ears wiggle) |
| `eyes` | `open` 0..1.6, `lookX`/`lookY` −1..1, `shape`: normal happy heart star dizzy wink |
| `mouth` | `smile frown open o flat grin tongue` (bare string or `{"shape": …}`) |

Missing fields hold their previous/default value, so keyframes only say
what changes.

### Triggers on a keyframe

- `say` (≤280 chars) — speech bubble + TTS (`"speak": false` for bubble only)
- `emote` (≤8 chars) — floating emoji/glyph over his head
- `particles` — `{"type": stars|hearts|notes|confetti|sparkles|zzz|bubbles|leaves|snow, "count": 1..60}`

## Safety / sandbox

The DSL is **data, never code**: strict whitelist of parts/fields/values,
numeric ranges, size caps, validated twice (`buddyctl` before sending, the
C++ host authoritatively — same rules in `tools/animdsl.py` and
`cpp/main.cpp`). Unknown fields, out-of-range numbers, backwards times,
or built-in name collisions are rejected with a list of errors and
nothing plays or saves. The API stays localhost + bearer token only.
