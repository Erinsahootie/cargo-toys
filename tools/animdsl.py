#!/usr/bin/env python3
"""Cargo Toys-Build Break animation DSL: validate connector-invented animations.

Data only — no code, no eval. The companion agents invent a keyframe sequence
as JSON; the buddy validates it here (buddyctl, before sending) and again
in the C++ host (authoritative), plays it immediately, and saves it into
the character pack overlay (~/.config/desktop-buddy/characters/<id>/
animations/<name>.json) so it persists and can be replayed by name.

SPDX-License-Identifier: GPL-3.0-or-later
"""
# ------------------------------------------------------------
# Purpose: Cargo Toys-Build Break support tooling.
# UI links: supports the companion overlay in qml/Main.qml through the localhost API in cpp/main.cpp.

import copy, math, re

BUILTIN = ["idle","walk","run","wave","think","type","sleep","jump","dance","point",
 "celebrate","sad","talk","listen","spin","bow","shrug","clap","peek","sit",
 "laugh","love","angry","surprised","yawn","stretch","stumble","hide","confetti-rain","snow","leaves","star-rain",
 "trash-basketball","read-paper",
 "knock-window","climb-icon","sit-clock","chase-cursor","push-notification","wipe-screen","peek-window","ride-scrollbar","dock-door",
 "dig-hole","chase-butterfly","catch-fish","picnic",
 "campfire","stargaze","snowball-fight","skateboard",
 "pogo-stick","hula-hoop","jump-rope","lift-weights",
 "yoga","meditate","paint-screen","play-guitar",
 "drum-solo","dj-scratch","magic-trick","juggle",
 "tightrope","trampoline","rocket-ride","treasure-hunt",
 "plant-flower","water-plants","rake-leaves","fix-dock",
 "polish-icons","honey-pot","bee-chase","squirrel-chase",
 "bird-watch","selfie","karaoke","tell-joke",
 "roll-in-grass","sniff-flowers","nap-under-tree","scratch-back","watch-tv","itch-back","sing-bear-necessities","sit-taskbar","corner-lounge","walk-perimeter","chase-laser-dot","roll-in-snow","dig-snow-den","sniff-pizza","chase-tail","shake-water-off","splash-puddle","stalk-desktop-mouse","pounce-leaf","zoomies","bury-bone","track-footprints","bake-cookies","build-snowman","fly-kite","ride-bicycle","surf-wave","bowl-strike","golf-putt","shadow-box","breakdance","moonwalk-dance","do-laundry","vacuum-dock","code-review","debug-code","chess-move","read-comic","play-piano","play-violin","conduct-orchestra","photo-booth","wrap-present","build-rocket","tell-fact","fortune-cookie","christmas","git-push","git-pull","git-merge","git-branch","paper-roll","paper-airplane","origami-dove","origami-mantis","origami-showcase"]
ANTICS = ["trash-basketball","read-paper",
 "knock-window","climb-icon","sit-clock","chase-cursor","push-notification","wipe-screen","peek-window","ride-scrollbar","dock-door",
 "dig-hole","chase-butterfly","catch-fish","picnic",
 "campfire","stargaze","snowball-fight","skateboard",
 "pogo-stick","hula-hoop","jump-rope","lift-weights",
 "yoga","meditate","paint-screen","play-guitar",
 "drum-solo","dj-scratch","magic-trick","juggle",
 "tightrope","trampoline","rocket-ride","treasure-hunt",
 "plant-flower","water-plants","rake-leaves","fix-dock",
 "polish-icons","honey-pot","bee-chase","squirrel-chase",
 "bird-watch","selfie","karaoke","tell-joke",
 "roll-in-grass","sniff-flowers","nap-under-tree","scratch-back","watch-tv","itch-back","sing-bear-necessities","sit-taskbar","corner-lounge","walk-perimeter","chase-laser-dot","roll-in-snow","dig-snow-den","sniff-pizza","chase-tail","shake-water-off","splash-puddle","stalk-desktop-mouse","pounce-leaf","zoomies","bury-bone","track-footprints","bake-cookies","build-snowman","fly-kite","ride-bicycle","surf-wave","bowl-strike","golf-putt","shadow-box","breakdance","moonwalk-dance","do-laundry","vacuum-dock","code-review","debug-code","chess-move","read-comic","play-piano","play-violin","conduct-orchestra","photo-booth","wrap-present","build-rocket","tell-fact","fortune-cookie","christmas","git-push","git-pull","git-merge","git-branch","paper-roll","paper-airplane","origami-dove","origami-mantis","origami-showcase"]
# 3D transforms: rotateX (nod/forward), rotateY (turn/spin, full turns
# allowed on body/head), rotateZ (tilt; "rotate" is its 2D alias), z depth.
PARTS = {  # part -> {field: (min, max, default)}
 "body":  {"x":(-160,160,0),"y":(-160,80,0),"z":(-160,160,0),
           "rotate":(-3.2,3.2,0),"rotateX":(-3.2,3.2,0),
           "rotateY":(-12.6,12.6,0),"rotateZ":(-3.2,3.2,0),
           "scaleX":(0.3,2.2,1),"scaleY":(0.3,2.2,1),"scaleZ":(0.3,2.2,1),
           "squash":(0.4,1.8,1)},
 "head":  {"x":(-60,60,0),"y":(-60,60,0),"z":(-60,60,0),
           "rotate":(-1.6,1.6,0),"rotateX":(-1.6,1.6,0),
           "rotateY":(-3.2,3.2,0),"rotateZ":(-1.6,1.6,0)},
 "armL":  {"rotate":(-3.4,3.4,0.25),"rotateX":(-3.4,3.4,0),
           "rotateY":(-3.4,3.4,0),"rotateZ":(-3.4,3.4,0.25)},
 "armR":  {"rotate":(-3.4,3.4,-0.25),"rotateX":(-3.4,3.4,0),
           "rotateY":(-3.4,3.4,0),"rotateZ":(-3.4,3.4,-0.25)},
 "legL":  {"rotate":(-2.2,2.2,0),"rotateX":(-2.2,2.2,0),
           "rotateY":(-2.2,2.2,0),"rotateZ":(-2.2,2.2,0)},
 "legR":  {"rotate":(-2.2,2.2,0),"rotateX":(-2.2,2.2,0),
           "rotateY":(-2.2,2.2,0),"rotateZ":(-2.2,2.2,0)},
 "earL":  {"rotate":(-1.6,1.6,0),"rotateX":(-1.6,1.6,0),
           "rotateY":(-1.6,1.6,0),"rotateZ":(-1.6,1.6,0)},
 "earR":  {"rotate":(-1.6,1.6,0),"rotateX":(-1.6,1.6,0),
           "rotateY":(-1.6,1.6,0),"rotateZ":(-1.6,1.6,0)},
 "eyes":  {"open":(0,1.6,1),"lookX":(-1,1,0),"lookY":(-1,1,0)},
}
MOUTHS = ["smile","frown","open","o","flat","grin","tongue"]
EYE_SHAPES = ["normal","happy","heart","star","dizzy","wink"]
EASINGS = ["linear","easeIn","easeOut","easeInOut","bounce","elastic","step"]
PARTICLES = ["stars","hearts","notes","confetti","sparkles","zzz","bubbles","leaves","snow"]
NAME_RE = re.compile(r"^[a-z][a-z0-9-]{1,40}$")
CHAR_RE = re.compile(r"^[a-z][a-z0-9-]{1,40}$")
MAX_KEYFRAMES, MAX_SAY, MAX_EMOTE = 64, 280, 8

# Returns the num.
def _num(v): return isinstance(v,(int,float)) and not isinstance(v,bool) and math.isfinite(v)

def validate(defn):
    """Return (normalized_def_or_None, [errors]). Never raises on bad input."""
    errs = []
    if not isinstance(defn, dict):
        return None, ["animation must be a JSON object"]
    allowed = {"name","description","character","duration","loop","keyframes","author"}
    for k in defn:
        if k not in allowed: errs.append(f"unknown field {k!r}")
    name = defn.get("name","")
    if not isinstance(name,str) or not NAME_RE.match(name):
        errs.append("name must match [a-z][a-z0-9-]{1,40}")
    if name in BUILTIN:
        errs.append(f"name {name!r} is a built-in animation; pick another")
    char = defn.get("character","")
    if char and (not isinstance(char,str) or not CHAR_RE.match(char)):
        errs.append("character must match [a-z][a-z0-9-]{1,40}")
    dur = defn.get("duration")
    if not _num(dur) or not (0.2 <= dur <= 30):
        errs.append("duration must be a number 0.2..30 (seconds)"); dur = dur if _num(dur) else 1
    loop = defn.get("loop", False)
    if not (isinstance(loop,bool) or (isinstance(loop,int) and 1 <= loop <= 20)):
        errs.append("loop must be true, false, or an integer 1..20"); loop = False
    desc = defn.get("description","")
    if not isinstance(desc,str) or len(desc) > 200: errs.append("description must be a string <=200 chars")
    author = defn.get("author","")
    if not isinstance(author,str) or len(author) > 40: errs.append("author must be a string <=40 chars")
    kfs = defn.get("keyframes")
    if not isinstance(kfs,list) or not (1 <= len(kfs) <= MAX_KEYFRAMES):
        errs.append(f"keyframes must be a list of 1..{MAX_KEYFRAMES}")
        return None, errs
    out_kfs, prev_t = [], -1
    for i,kf in enumerate(kfs):
        where = f"keyframes[{i}]"
        if not isinstance(kf,dict): errs.append(f"{where} must be an object"); continue
        for k in kf:
            if k not in {"t","ease","pose","say","speak","emote","particles","dx","facing"}:
                errs.append(f"{where}: unknown field {k!r}")
        t = kf.get("t")
        if not _num(t) or not (0 <= t <= dur):
            errs.append(f"{where}.t must be 0..duration"); t = 0
        if t < prev_t: errs.append(f"{where}.t goes backwards (keyframes must be time-ordered)")
        prev_t = t
        ease = kf.get("ease","easeInOut")
        if ease not in EASINGS: errs.append(f"{where}.ease must be one of {EASINGS}"); ease = "easeInOut"
        pose_in = kf.get("pose",{})
        if not isinstance(pose_in,dict): errs.append(f"{where}.pose must be an object"); pose_in = {}
        pose = {}
        for part, fields in pose_in.items():
            if part == "mouth":
                shape = fields.get("shape") if isinstance(fields,dict) else fields
                if shape not in MOUTHS: errs.append(f"{where}.pose.mouth shape must be one of {MOUTHS}")
                else: pose["mouth"] = {"shape": shape}
                continue
            if part not in PARTS:
                errs.append(f"{where}.pose: unknown part {part!r} (parts: {sorted(PARTS)+['mouth']})"); continue
            if _num(fields): fields = {"rotate": fields}  # shorthand: "armL": 2.4
            if not isinstance(fields,dict): errs.append(f"{where}.pose.{part} must be an object or number"); continue
            clean = {}
            for f,v in fields.items():
                if part == "eyes" and f == "shape":
                    if v not in EYE_SHAPES: errs.append(f"{where}.pose.eyes.shape must be one of {EYE_SHAPES}")
                    else: clean[f] = v
                    continue
                if f not in PARTS[part]:
                    errs.append(f"{where}.pose.{part}: unknown field {f!r}"); continue
                lo,hi,_ = PARTS[part][f]
                if not _num(v) or not (lo <= v <= hi):
                    errs.append(f"{where}.pose.{part}.{f} must be {lo}..{hi}")
                else: clean[f] = float(v)
            pose[part] = clean
        okf = {"t": float(t), "ease": ease, "pose": pose}
        say = kf.get("say","")
        if say:
            if not isinstance(say,str) or len(say) > MAX_SAY:
                errs.append(f"{where}.say must be a string <={MAX_SAY} chars")
            else: okf["say"] = say; okf["speak"] = bool(kf.get("speak", True))
        emote = kf.get("emote","")
        if emote:
            if not isinstance(emote,str) or len(emote) > MAX_EMOTE:
                errs.append(f"{where}.emote must be a string <={MAX_EMOTE} chars")
            else: okf["emote"] = emote
        parts = kf.get("particles")
        if parts is not None:
            if not isinstance(parts,dict) or parts.get("type") not in PARTICLES:
                errs.append(f"{where}.particles.type must be one of {PARTICLES}")
            else:
                count = parts.get("count", 12)
                if not isinstance(count,int) or not (1 <= count <= 60):
                    errs.append(f"{where}.particles.count must be 1..60"); count = 12
                okf["particles"] = {"type": parts["type"], "count": count}
        dx = kf.get("dx", 0)
        if dx:
            if not _num(dx) or not (-400 <= dx <= 400):
                errs.append(f"{where}.dx must be -400..400 (px travelled over the segment)")
            else: okf["dx"] = float(dx)
        facing = kf.get("facing")
        if facing is not None:
            if facing not in (-1,1): errs.append(f"{where}.facing must be -1 or 1")
            else: okf["facing"] = facing
        out_kfs.append(okf)
    if errs: return None, errs
    return {"name": name, "description": desc, "character": char, "author": author,
            "duration": float(dur), "loop": loop, "keyframes": out_kfs}, []

# Eases the value.
def ease_value(name, x):
    x = max(0.0, min(1.0, x))
    if name == "linear": return x
    if name == "step": return 0.0 if x < 1 else 1.0
    if name == "easeIn": return x*x
    if name == "easeOut": return 1-(1-x)*(1-x)
    if name == "bounce":
        if x < 1/2.75: return 7.5625*x*x
        if x < 2/2.75: x -= 1.5/2.75; return 7.5625*x*x + .75
        if x < 2.5/2.75: x -= 2.25/2.75; return 7.5625*x*x + .9375
        x -= 2.625/2.75; return 7.5625*x*x + .984375
    if name == "elastic":
        return 0.0 if x == 0 else 1.0 if x == 1 else \
            pow(2,-10*x)*math.sin((x*10-0.75)*(2*math.pi/3)) + 1
    return x*x*(3-2*x)  # easeInOut

def sample(defn, t):
    """Reference sampler (mirrors QML): pose dict at time t seconds."""
    kfs = defn["keyframes"]
    pose = {p: {f: d for f,(_,_,d) in fields.items()} for p,fields in PARTS.items()}
    pose["mouth"] = {"shape": "smile"}; pose["eyes"]["shape"] = "normal"
    if t <= kfs[0]["t"]: seg, frac = (kfs[0], kfs[0]), 1.0
    elif t >= kfs[-1]["t"]: seg, frac = (kfs[-1], kfs[-1]), 1.0
    else:
        for a,b in zip(kfs, kfs[1:]):
            if a["t"] <= t <= b["t"]:
                seg = (a,b); frac = ease_value(b["ease"], (t-a["t"])/max(1e-9,b["t"]-a["t"])); break
    a,b = seg
    # Returns the field.
    def field(kf, part, f, default):
        v = kf["pose"].get(part, {})
        if _num(v): v = {"rotate": v}
        return v.get(f, default) if isinstance(v, dict) else default
    for part, fields in PARTS.items():
        for f in fields:
            va = field(a, part, f, pose[part][f])
            vb = field(b, part, f, va)
            pose[part][f] = va + (vb-va)*frac
    for part in ("mouth","eyes"):
        # Shapes the of.
        def shape_of(kf):
            v = kf["pose"].get(part, {})
            return v.get("shape") if isinstance(v, dict) else v
        shape = shape_of(b) or shape_of(a)
        if shape: pose[part]["shape"] = shape
    return pose

EXAMPLES = {
 "moonwalk": {
  "name":"moonwalk","description":"Slides backwards, hat-tip arms, sparkle finish",
  "author":"example","duration":2.4,"loop":False,"keyframes":[
   {"t":0,"pose":{"body":{"rotate":0.08},"armL":0.6,"armR":-0.6,"legL":0.5,"legR":-0.5,"mouth":"grin"}},
   {"t":0.6,"ease":"easeInOut","dx":-70,"facing":1,"pose":{"body":{"rotate":-0.08,"y":-4},"armL":-0.6,"armR":0.6,"legL":-0.5,"legR":0.5,"head":{"rotate":0.15}}},
   {"t":1.2,"ease":"easeInOut","dx":-70,"pose":{"body":{"rotate":0.08},"armL":0.6,"armR":-0.6,"legL":0.5,"legR":-0.5}},
   {"t":1.8,"ease":"easeOut","pose":{"armR":-2.9,"head":{"rotate":-0.3},"eyes":{"shape":"wink"},"mouth":"grin"},
    "say":"Smooth, right?","emote":"✨","particles":{"type":"sparkles","count":18}},
   {"t":2.4,"ease":"easeInOut","pose":{"armR":-0.25,"head":{"rotate":0},"mouth":"smile"}}]},
 "superhero-landing": {
  "name":"superhero-landing","description":"Leaps up, crashes down into a hero pose",
  "author":"example","duration":1.6,"loop":False,"keyframes":[
   {"t":0,"pose":{"body":{"y":10,"squash":0.8},"armL":0.8,"armR":-0.8,"mouth":"flat"}},
   {"t":0.45,"ease":"easeOut","pose":{"body":{"y":-90,"rotate":0.25},"armL":2.8,"armR":-2.8,"legL":0.7,"legR":-0.4,"mouth":"open","eyes":{"open":1.3}}},
   {"t":0.85,"ease":"easeIn","pose":{"body":{"y":14,"squash":0.72,"rotate":0.3},"armR":-0.4,"armL":1.6,"legL":1.0,"legR":-0.9,"head":{"rotate":0.35},"mouth":"flat"},
    "particles":{"type":"stars","count":24},"emote":"💥"},
   {"t":1.6,"ease":"easeOut","pose":{"body":{"y":0,"squash":1,"rotate":0},"armL":0.25,"armR":-0.25,"legL":0,"legR":0,"head":{"rotate":-0.1},"mouth":"grin","eyes":{"shape":"star"}},
    "say":"Ta-da. The floor is fine."}]},
 "tea-party": {
  "name":"tea-party","description":"Sits, sips imaginary tea, pinky out, contented sigh",
  "author":"example","duration":3.2,"loop":True,"keyframes":[
   {"t":0,"pose":{"body":{"y":26},"legL":1.2,"legR":-1.2,"armR":-1.5,"mouth":"smile","eyes":{"shape":"happy"}}},
   {"t":0.9,"ease":"easeInOut","pose":{"body":{"y":26},"legL":1.2,"legR":-1.2,"armR":-2.35,"head":{"rotate":-0.22},"mouth":"o","eyes":{"open":0.4}},
    "particles":{"type":"bubbles","count":8}},
   {"t":1.7,"ease":"easeInOut","pose":{"body":{"y":26},"legL":1.2,"legR":-1.2,"armR":-1.5,"head":{"rotate":0.1},"mouth":"grin","earL":0.4,"earR":-0.4},
    "emote":"🍵"},
   {"t":3.2,"ease":"easeInOut","pose":{"body":{"y":26},"legL":1.2,"legR":-1.2,"armR":-1.5,"mouth":"smile","eyes":{"shape":"happy"}}}]},
}
EXAMPLES["orbit-spin"] = {
  "name":"orbit-spin","description":"True 3D: full body spin with depth hop, head counter-turn",
  "author":"example","duration":2.0,"loop":False,"keyframes":[
   {"t":0,"pose":{"body":{"rotateY":0,"z":0},"armL":{"rotateZ":1.57},"armR":{"rotateZ":-1.57},"mouth":"grin"}},
   {"t":0.7,"ease":"easeInOut","pose":{"body":{"rotateY":3.14,"y":-46,"z":-40},"head":{"rotateY":-0.8},
     "armL":{"rotateZ":2.6,"rotateX":0.8},"armR":{"rotateZ":-2.6,"rotateX":-0.8},
     "legL":{"rotateX":0.9},"legR":{"rotateX":-0.9},"mouth":"open"},
    "particles":{"type":"stars","count":20},"emote":"🌀"},
   {"t":1.4,"ease":"easeInOut","pose":{"body":{"rotateY":6.28,"y":0,"z":0},"head":{"rotateY":0},
     "armL":{"rotateZ":1.57},"armR":{"rotateZ":-1.57},"mouth":"grin","eyes":{"shape":"star"}},
    "say":"Full 3D spin. GPU, baby."},
   {"t":2.0,"ease":"easeOut","pose":{"body":{"rotateY":6.28},"armL":0.25,"armR":-0.25,"mouth":"smile"}}]}
for _ex in EXAMPLES.values():
    _ok, _errs = validate(copy.deepcopy(_ex))
    assert _ok, _errs
