#!/usr/bin/env python3
"""buddyctl — control Cargo Toys-Build Break hook-in API (the companion agents).
SPDX-License-Identifier: GPL-3.0-or-later
Reads token from ~/.config/desktop-buddy/token, talks 127.0.0.1:18765 only.
  buddyctl say "hi the product owner" [--anim wave] [--no-speak]
  buddyctl animate dance | buddyctl emote love | buddyctl move --perch floor
  buddyctl state | buddyctl animations | buddyctl inbox | buddyctl health

Invent an animation on the fly (keyframe DSL, docs/ANIMATION-DSL.md):
  buddyctl animate-create my-move.json          # validate, save to pack, play now
  buddyctl animate-create - < my-move.json      # same, from stdin
  buddyctl animate-create my-move.json --no-play | --no-save
  buddyctl animate-validate my-move.json        # offline check only
  buddyctl animate-example moonwalk             # print an example to remix
  buddyctl animate-show moonwalk | buddyctl animate-delete moonwalk
  buddyctl animate moonwalk                     # replay a saved custom animation
  buddyctl antic                                # list GUI antics / sequences
  buddyctl antic trash-basketball               # he shoots, he scores
  buddyctl antic read-paper | knock-window | climb-icon | sit-clock
  buddyctl antic chase-cursor | push-notification | wipe-screen
  buddyctl antic peek-window | ride-scrollbar | dock-door
  buddyctl icons                                # detected trash/text icons
  buddyctl destruction on|off|repair            # fake GUI damage playground
  buddyctl carnage on|off|repair|invite         # Desktop Carnage snapshot game
  buddyctl game carnage|darts|archery|jenga|jigsaw|invite|off  # 5 snapshot games/toys
  buddyctl darts|archery|jenga|jigsaw           # start that game
  buddyctl weapons                              # list weapons/tools
  buddyctl weapon laser                         # equip (shout it at the mic too)
  buddyctl weapon chainsaw            # saws/hammers/axe/guns: see weapons
  buddyctl weapon paint-splat         # random-colour splats (key 6)
  buddyctl weapon stamp               # novelty stamps (key 7)
  buddyctl weapon ant-swarm           # autonomous ants eat a patch (key 8)
  buddyctl weapon termite-swarm       # autonomous termites eat a patch
  buddyctl weapon magic-wand          # drag-erase damage (key 9, Esc exits)
  buddyctl fire rocket --x 900 --y 400          # connector-triggered shot
  buddyctl shout "machine gun!"                 # voice/text shout command
  buddyctl shout "repair!"                      # clean all the paint off
  buddyctl check                                # list read-only checks
  buddyctl check desktop                        # ls ~/Desktop (names only)
  buddyctl check system|performance|gpu|memory|cpu|disk
  buddyctl check battery|network|processes      # top by memory, safe
  buddyctl check performance --speak            # buddy speaks summary+tip
  buddyctl check-audit                          # optional in-memory audit
  buddyctl talk [start|stop|toggle]             # push-to-talk mic (KDE shortcut target)
  # AI control: where he walks + what he does (docs/CONNECTOR.md)
  buddyctl walk-to right|left|center|dock|floor|trash|text|random|cursor
  buddyctl walk-to 900 700 [--run] [--speed 160]  # screen coords
  buddyctl run-to center | buddyctl move-to 400
  buddyctl follow cursor [seconds]              # chase/follow the cursor
  buddyctl patrol left right [--pause 3] [--run]
  buddyctl face left|right | buddyctl jump | buddyctl stop [--clear-queue]
  buddyctl script show.json                     # queue a step script
  buddyctl script - < show.json                 #   (say/antic/walkTo/...)
  buddyctl queue | queue-clear | queue-pause | queue-resume | queue-skip
  buddyctl behaviors | buddyctl events [--since N] | buddyctl state
  buddyctl joke [--adult]                       # adult needs Settings opt-in
  buddyctl fact [bear|tech|space|nature]        # random fact
  # GUARANTEE: check is a small read-only whitelist. No shell, no writes,
  # deletes, kills or settings changes. Audit off by default, memory only.
"""
# ------------------------------------------------------------
# Purpose: Cargo Toys-Build Break support tooling.
# UI links: supports the companion overlay in qml/Main.qml through the localhost API in cpp/main.cpp.

import json, os, sys, urllib.request, urllib.error, pathlib
for _p in (pathlib.Path(__file__).parent, pathlib.Path("/usr/lib/desktop-buddy"),
           pathlib.Path("/usr/share/desktop-buddy/src/tools")):
    if (_p/"animdsl.py").exists(): sys.path.insert(0, str(_p)); break
import animdsl
ANIMATIONS = animdsl.BUILTIN
WEAPONS = ["pistol","revolver","machine-gun","minigun","shotgun","sniper",
           "crossbow","laser","rocket","grenade","grenade-launcher","dynamite",
           "rock","hammer","sledgehammer","mallet","jackhammer","axe",
           "chainsaw","circular-saw","flamethrower","paint-splat","stamp",
           "ant-swarm","termite-swarm","magic-wand"]
CHECKS = ["desktop","system","performance","gpu","memory","cpu","disk",
          "battery","network","processes"]
TARGETS = ["left","right","center","dock","dock-top","floor","trash",
           "text","random","cursor"]
STEP_TYPES = ["say","animate","emote","antic","walkTo","moveTo","runTo",
              "follow","patrol","wait","weather","joke","fact","face","jump","stop"]
# Validates the target.
# UI: snapshot game overlay.
def validate_target(t):
    t = (t or "").strip().lower()
    if t not in TARGETS:
        raise SystemExit(f"unknown target {t!r}; targets: {', '.join(TARGETS)}")
    return t
def validate_script(data):
    """Offline shape-check a script; host re-validates authoritatively.
    Data only: no destruction/fire/check/voice/settings/shell steps."""
    steps = data.get("steps") if isinstance(data, dict) else data
    if not isinstance(steps, list) or not (1 <= len(steps) <= 50):
        raise SystemExit("script steps must be a list of 1..50")
    for i, st in enumerate(steps):
        if not isinstance(st, dict) or st.get("type") not in STEP_TYPES:
            raise SystemExit(f"steps[{i}].type must be one of {STEP_TYPES}")
        if st["type"] == "say" and not (1 <= len(st.get("text","")) <= 500):
            raise SystemExit(f"steps[{i}] say text must be 1..500 chars")
        if st["type"] in ("walkTo","moveTo","runTo","follow") and st.get("target"):
            validate_target(st["target"])
        if st["type"] == "antic" and st.get("antic") not in animdsl.ANTICS:
            raise SystemExit(f"steps[{i}] unknown antic {st.get('antic')!r}")
        if st["type"] == "fact" and st.get("category","") not in ("","bear","tech","space","nature"):
            raise SystemExit(f"steps[{i}] fact category must be bear|tech|space|nature")
    body = {"steps": steps}
    if isinstance(data, dict):
        if "name" in data: body["name"] = str(data["name"])[:60]
        if "replace" in data: body["replace"] = bool(data["replace"])
    return body
# Parses the walk.
# UI: character overlay canvas.
def parse_walk(rest, run=False):
    body = {"action": "runTo" if run or "--run" in rest else "walkTo"}
    args = [a for a in rest if not a.startswith("--")]
    if "--speed" in rest:
        body["speed"] = float(rest[rest.index("--speed")+1])
        args = [a for a in args if a != rest[rest.index("--speed")+1]]
    if len(args) == 1 and not args[0].replace(".","",1).isdigit():
        body["target"] = validate_target(args[0])
    elif len(args) >= 1:
        body["x"] = float(args[0])
        if len(args) >= 2: body["y"] = float(args[1])
    else:
        raise SystemExit("usage: buddyctl walk-to <target>|<x> [y] [--run]")
    return body
# Validates the check.
# UI: companion API state shown in the right-click panel.
def validate_check(kind):
    k = (kind or "").strip().lower()
    if k not in CHECKS:
        raise SystemExit(f"unknown check {kind!r}; checks: {', '.join(CHECKS)}")
    return k
ALIASES = {"machinegun":"machine-gun","machine gun":"machine-gun",
           "shot gun":"shotgun","flame thrower":"flamethrower","tnt":"dynamite",
           "stone":"rock","circular saw":"circular-saw","circle saw":"circular-saw",
           "chain saw":"chainsaw","saw":"chainsaw","sledge hammer":"sledgehammer",
           "sledge":"sledgehammer","jack hammer":"jackhammer","hatchet":"axe",
           "mini gun":"minigun","sniper rifle":"sniper","rifle":"sniper",
           "grenade launcher":"grenade-launcher",
           "paint":"paint-splat","splat":"paint-splat",
           "novelty stamp":"stamp","ants":"ant-swarm","ant":"ant-swarm",
           "termites":"termite-swarm","termite":"termite-swarm",
           "magic cleaning wand":"magic-wand",
           "cleaning wand":"magic-wand","magic wand":"magic-wand"}
# Normalises the weapon.
# UI: destruction playground overlay.
def normalize_weapon(name):
    n = (name or "").strip().lower().replace("_","-")
    n = ALIASES.get(n, ALIASES.get(n.replace("-"," "), n))
    if n not in WEAPONS:
        raise SystemExit(f"unknown weapon {name!r}; weapons: {', '.join(WEAPONS)}")
    return n
BASE = os.environ.get("BUDDY_URL", "http://127.0.0.1:18765")
# Returns the token.
def token():
    p = pathlib.Path(os.environ.get("XDG_CONFIG_HOME", pathlib.Path.home()/".config"))/"desktop-buddy"/"token"
    return p.read_text().strip() if p.exists() else ""
# Sends a request to the peer and returns the response.
def call(method, path, body=None):
    req = urllib.request.Request(BASE+path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type":"application/json","Authorization":"Bearer "+token()})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        try: detail = json.loads(e.read() or b"{}")
        except Exception: detail = {}
        raise SystemExit(f"buddy API {e.code}: {detail.get('error', e.reason)}"
                         + ("; ".join([""]+detail.get("errors",[])) if detail.get("errors") else ""))
# Validates the animation.
# UI: character overlay canvas.
def validate_animation(name):
    # Built-ins checked locally; custom names are checked by the buddy
    # (it knows what is saved in the pack), so only shape-check those here.
    if name in ANIMATIONS or animdsl.NAME_RE.match(name or ""): return name
    raise SystemExit(f"unknown animation {name!r}; built-ins: {', '.join(ANIMATIONS)}")
# Loads the defn.
def load_defn(arg):
    raw = sys.stdin.read() if arg == "-" else pathlib.Path(arg).read_text()
    try: return json.loads(raw)
    except json.JSONDecodeError as e: raise SystemExit(f"not valid JSON: {e}")
# Returns the checked defn.
# UI: companion API state shown in the right-click panel.
def checked_defn(arg):
    defn, errs = animdsl.validate(load_defn(arg))
    if errs: raise SystemExit("invalid animation:\n  " + "\n  ".join(errs))
    return defn
# Program entry point: parses arguments and runs the application.
def main(argv):
    if not argv: print(__doc__); return 2
    cmd, rest = argv[0], argv[1:]
    if cmd == "say":
        anim = rest[rest.index("--anim")+1] if "--anim" in rest else ""
        if anim: validate_animation(anim)
        text = " ".join(a for a in rest if not a.startswith("--") and a != anim)
        print(call("POST","/say",{"text":text,"animation":anim,"speak":"--no-speak" not in rest}))
    elif cmd in ("animate","emote"):
        print(call("POST","/"+cmd,{"animation":validate_animation(rest[0])}))
    elif cmd == "animate-create":
        defn = checked_defn(rest[0])
        body = {"animation": defn, "play": "--no-play" not in rest,
                "save": "--no-save" not in rest}
        print(json.dumps(call("POST","/animations",body), indent=2))
    elif cmd == "animate-validate":
        defn = checked_defn(rest[0])
        print(f"OK: {defn['name']} ({len(defn['keyframes'])} keyframes, "
              f"{defn['duration']}s, loop={defn['loop']})")
    elif cmd == "animate-example":
        name = rest[0] if rest else "moonwalk"
        if name not in animdsl.EXAMPLES:
            raise SystemExit(f"examples: {', '.join(animdsl.EXAMPLES)}")
        print(json.dumps(animdsl.EXAMPLES[name], indent=2))
    elif cmd == "animate-show":
        print(json.dumps(call("GET","/animations/"+validate_animation(rest[0])), indent=2))
    elif cmd == "animate-delete":
        print(call("DELETE","/animations/"+validate_animation(rest[0])))
    elif cmd == "move":
        body={}
        if "--perch" in rest: body["perch"]=rest[rest.index("--perch")+1]
        if "--x" in rest: body["x"]=float(rest[rest.index("--x")+1])
        print(call("POST","/move",body))
    elif cmd == "antic":
        if not rest or rest[0] in ("list","--list"):
            print("\n".join(animdsl.ANTICS))
        elif rest[0] in animdsl.ANTICS:
            print(call("POST","/antic",{"antic":rest[0]}))
        else: raise SystemExit(f"unknown antic {rest[0]!r}; antics: {', '.join(animdsl.ANTICS)}")
    elif cmd == "carnage":
        act = rest[0] if rest else "on"
        if act not in ("on","off","repair","invite"):
            raise SystemExit("usage: buddyctl carnage on|off|repair|invite")
        print(call("POST","/destruction",
                   {"action":"carnage" if act=="on" else act}))
    elif cmd in ("game","darts","archery","jenga","jigsaw"):
        act = cmd if cmd in ("darts","archery","jenga","jigsaw") else (rest[0] if rest else "invite")
        if act not in ("carnage","darts","archery","jenga","jigsaw","invite","off","repair"):
            raise SystemExit("usage: buddyctl game carnage|darts|archery|jenga|jigsaw|invite|off")
        print(call("POST","/destruction",{"action":act}))
    elif cmd == "destruction":
        act = rest[0] if rest else "on"
        if act not in ("on","off","repair","clean"):
            raise SystemExit("usage: buddyctl destruction on|off|repair")
        print(call("POST","/destruction",{"action":act}))
    elif cmd == "weapons":
        print("\n".join(WEAPONS))
    elif cmd == "weapon":
        print(call("POST","/destruction",
                   {"action":"select","weapon":normalize_weapon(" ".join(rest))}))
    elif cmd == "fire":
        body = {"action":"fire","weapon":normalize_weapon(rest[0]) if rest else "machine-gun"}
        if "--x" in rest: body["x"] = float(rest[rest.index("--x")+1])
        if "--y" in rest: body["y"] = float(rest[rest.index("--y")+1])
        print(call("POST","/destruction",body))
    elif cmd == "shout":
        print(call("POST","/shout",{"text":" ".join(rest)}))
    elif cmd == "check":
        # Read-only whitelist; host reads /proc+/sys, no shell anywhere.
        if not rest or rest[0] in ("list","--list"):
            print("\n".join(CHECKS))
        else:
            kind = validate_check(rest[0])
            path = "/check/" + kind + ("?speak=1" if "--speak" in rest else "")
            print(json.dumps(call("GET", path), indent=2))
    elif cmd == "talk":
        act = rest[0] if rest else "toggle"
        if act not in ("start","stop","toggle"):
            raise SystemExit("usage: buddyctl talk [start|stop|toggle]")
        print(call("POST","/talk",{"action":act}))
    elif cmd == "check-audit":
        print(json.dumps(call("GET","/check-audit"), indent=2))
    elif cmd == "icons":
        print(json.dumps(call("GET","/icons"), indent=2))
    elif cmd in ("walk-to","move-to","run-to"):
        print(call("POST","/control",parse_walk(rest, run=(cmd=="run-to"))))
    elif cmd == "follow":
        body = {"action":"follow",
                "target":validate_target(rest[0] if rest else "cursor")}
        if len(rest) > 1: body["seconds"] = float(rest[1])
        print(call("POST","/control",body))
    elif cmd == "patrol":
        pts = [{"target":validate_target(a)} for a in rest
               if not a.startswith("--")
               and a != (rest[rest.index("--pause")+1] if "--pause" in rest else None)]
        body = {"action":"patrol","points":pts or [{"target":"left"},
                {"target":"right"}],"run":"--run" in rest}
        if "--pause" in rest:
            body["pauseSeconds"] = float(rest[rest.index("--pause")+1])
        print(call("POST","/control",body))
    elif cmd == "face":
        print(call("POST","/control",{"action":"face",
            "facing":-1 if rest and rest[0] == "left" else 1}))
    elif cmd == "jump":
        print(call("POST","/control",{"action":"jump"}))
    elif cmd == "stop":
        print(call("POST","/control",{"action":"stop",
            "clearQueue":"--clear-queue" in rest}))
    elif cmd == "script":
        data = load_defn(rest[0] if rest else "-")
        print(json.dumps(call("POST","/script",validate_script(data)), indent=2))
    elif cmd in ("queue","queue-clear","queue-pause","queue-resume","queue-skip"):
        if cmd == "queue":
            print(json.dumps(call("GET","/queue"), indent=2))
        else:
            print(call("POST","/queue",{"action":cmd.split("-",1)[1]}))
    elif cmd == "joke":
        print(call("POST","/joke",{"adult":"--adult" in rest,
            "speak":"--no-speak" not in rest}))
    elif cmd == "fact":
        cat = rest[0].lower() if rest and not rest[0].startswith("-") else ""
        if cat not in ("","bear","tech","space","nature"):
            raise SystemExit("fact category must be bear|tech|space|nature")
        print(call("POST","/fact",{"category":cat,
            "speak":"--no-speak" not in rest}))
    elif cmd == "events":
        since = rest[rest.index("--since")+1] if "--since" in rest else "0"
        print(json.dumps(call("GET",f"/events?since={int(since)}"), indent=2))
    elif cmd in ("state","animations","inbox","health","antics",
                 "behaviors","jokes","facts"):
        print(json.dumps(call("GET","/"+cmd), indent=2))
    else:
        print(__doc__); return 2
    return 0
if __name__ == "__main__": raise SystemExit(main(sys.argv[1:]))
