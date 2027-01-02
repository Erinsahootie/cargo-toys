#!/usr/bin/env python3
"""buddy-bridge — connect the companion agents to Cargo Toys-Build Break via clubhouse.
SPDX-License-Identifier: GPL-3.0-or-later

Runs ON the reference box, outbound only. No inbound ports are opened and the
buddy's localhost token never leaves the box: this bridge reads it from
~/.config/desktop-buddy/token and talks to 127.0.0.1:18765 itself.

How it works:
  1. A human creates a dedicated clubhouse agent + room (docs/BRIDGE.md).
  2. `buddy-bridge setup` stores that agent's clubhouse token locally
     (~/.config/desktop-buddy/clubhouse-token, 0600, typed on the box,
     never in chat) plus bridge.json (room, URL, allowlist).
  3. The product owner turns ON Settings -> "Clubhouse bridge" in the buddy (OFF by
     default). Until then this process idles and touches nothing.
  4. The bridge polls the room outbound (https MagicDNS / tailnet /
     loopback only, redirects refused). The companion agents post one line:
         buddy say Hi the product owner! --anim wave
         buddy animate dance
         buddy antic trash-basketball
         buddy check performance
         buddy walk right            (or left/center/dock/trash/900 700)
         buddy follow cursor 30
         buddy stop
         buddy joke                  (buddy joke adult = dirty, opt-in)
         buddy fact [bear|tech|space|nature]
         buddy state
         buddy script [{"type":"walkTo","target":"trash"},{"type":"antic","antic":"watch-tv"}]
         buddy voice https://example/clip.mp3 Hi the product owner, it's really me
     Allowlist ONLY: say / animate / antic / check (read-only) / walk /
     follow / stop / joke / fact / state / script (validated safe steps) /
     voice (the companion agent's actual voice clip, separate Settings toggle, off
     default). No destruction, no animate-create, no shell, ever.
     Adult jokes only if the product owner turned Adult humor on in Settings.
  5. Results post back as `BUDDY-RESULT ...`; mic transcripts post as
     `BUDDY-INBOX ...` only if Settings -> "Bridge posts mic" is on
     (also off by default).

Commands:
  buddy-bridge setup     # one-time, on the box, prompts for token
  buddy-bridge status    # config + toggles, never prints tokens
  buddy-bridge run       # poll loop (systemd --user friendly)
  buddy-bridge once      # one poll cycle (testing)
"""
# ------------------------------------------------------------
# Purpose: Cargo Toys-Build Break support tooling.
# UI links: supports the companion overlay in qml/Main.qml through the localhost API in cpp/main.cpp.

import getpass, hashlib, ipaddress, json, os, pathlib, re, socket, sys, time
import urllib.error, urllib.parse, urllib.request

for _p in (pathlib.Path(__file__).parent, pathlib.Path("/usr/lib/desktop-buddy"),
           pathlib.Path("/usr/share/desktop-buddy/src/tools")):
    if (_p / "animdsl.py").exists():
        sys.path.insert(0, str(_p)); break
import animdsl

VERSION = "0.34.0"
BUDDY_BASE = os.environ.get("BUDDY_URL", "http://127.0.0.1:18765")
DEFAULT_URL = "https://infektedpc.tailf1f652.ts.net"
DEFAULT_ROOM = "buddy"
DEFAULT_ALLOW_FROM = ["dr-useful", "hootie", "erin", "joel"]
CHECKS = ["desktop", "system", "performance", "gpu", "memory", "cpu",
          "disk", "battery", "network", "processes"]
COMMANDS = ["say", "animate", "antic", "check", "voice", "walk",
            "follow", "stop", "joke", "fact", "state", "script"]  # whole allowlist
TARGETS = ["left", "right", "center", "dock", "dock-top", "floor",
           "trash", "text", "random", "cursor"]
STEP_TYPES = ["say", "animate", "emote", "antic", "walkTo", "moveTo",
              "runTo", "follow", "patrol", "wait", "weather", "joke",
              "fact", "face", "jump", "stop"]
MAX_SCRIPT_CHARS = 2000
MAX_SCRIPT_STEPS = 20  # bridge is stricter than local buddyctl (50)
MAX_SAY = 500
MAX_PER_POLL = 5
MAX_VOICE_BYTES = 8 * 1024 * 1024
VOICE_EXTS = {".wav", ".mp3", ".ogg", ".opus", ".m4a", ".flac"}
POLL_SECONDS = 4


# Returns the configuration directory.
# UI: settings section of the right-click panel.
def config_dir():
    return pathlib.Path(os.environ.get(
        "XDG_CONFIG_HOME", pathlib.Path.home() / ".config")) / "desktop-buddy"


# Reads the JSON.
def _read_json(path, default):
    try:
        return json.loads(path.read_text())
    except Exception:
        return default


# Loads the configuration.
# UI: settings section of the right-click panel.
def load_config():
    cfg = {"clubhouseUrl": DEFAULT_URL, "room": DEFAULT_ROOM,
           "agentId": "desktop-buddy", "allowFrom": list(DEFAULT_ALLOW_FROM),
           "pollSeconds": POLL_SECONDS}
    cfg.update(_read_json(config_dir() / "bridge.json", {}))
    return cfg


# Loads settings.
# UI: settings section of the right-click panel.
def load_settings():
    # Buddy's own settings.json is the master switch (the product owner's toggle).
    return _read_json(config_dir() / "settings.json", {})


# Bridges the enabled.
# UI: companion API state shown in the right-click panel.
def bridge_enabled(settings=None):
    return (settings if settings is not None else load_settings()) \
        .get("bridgeEnabled") is True


# Returns whether the voice is enabled.
# UI: talk controls and speech bubble.
def voice_enabled(settings=None):
    # the companion agent's real voice clips: separate opt-in, off by default.
    return (settings if settings is not None else load_settings()) \
        .get("bridgeVoiceEnabled") is True


# Returns whether the inbox is enabled.
def inbox_enabled(settings=None):
    return (settings if settings is not None else load_settings()) \
        .get("bridgePostInbox") is True


def validate_clubhouse_url(url):
    """Token may only travel https, or http to loopback / tailnet / .ts.net.
    Anything else is refused so a typo can't leak the clubhouse token."""
    u = urllib.parse.urlparse((url or "").strip())
    if u.scheme not in ("https", "http") or not u.hostname:
        raise ValueError(f"bad clubhouse URL {url!r}")
    if u.username or u.password:
        raise ValueError("clubhouse URL must not embed credentials")
    host = u.hostname.lower()
    if u.scheme == "https":
        return url.rstrip("/")
    if host in ("localhost",) or host.endswith(".ts.net"):
        return url.rstrip("/")
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        raise ValueError("plain http only to loopback, tailnet (100.64/10) "
                         "or *.ts.net; use https otherwise")
    if ip.is_loopback or ip in ipaddress.ip_network("100.64.0.0/10"):
        return url.rstrip("/")
    raise ValueError("plain http only to loopback, tailnet (100.64/10) "
                     "or *.ts.net; use https otherwise")


# _NoRedirect: Redirect handler that refuses every redirect, so credentials never follow one.
class _NoRedirect(urllib.request.HTTPRedirectHandler):
    # Returns the redirect request.
    def redirect_request(self, *a, **k):
        return None  # never follow a redirect carrying a bearer token


# Returns the http as JSON.
def http_json(method, url, token, body=None, timeout=10):
    req = urllib.request.Request(
        url, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json",
                 "Authorization": "Bearer " + token})
    opener = urllib.request.build_opener(_NoRedirect)
    try:
        with opener.open(req, timeout=timeout) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        try:
            return e.code, json.loads(e.read() or b"{}")
        except Exception:
            return e.code, {"error": e.reason}


# Returns the companion token.
# UI: character overlay canvas.
def buddy_token():
    p = config_dir() / "token"
    return p.read_text().strip() if p.exists() else ""


# Returns the clubhouse token.
def clubhouse_token():
    p = config_dir() / "clubhouse-token"
    return p.read_text().strip() if p.exists() else ""


# ---- the companion agent's actual voice clips -------------------------------------------
# Not realtime streaming: Dr generates a clip, posts its https link,
# bridge (poll ~4s) downloads + buddy plays it. Seconds of latency,
# like a voice note, not a live call. Privacy: whoever can read the
# #buddy room sees the link; expiring anyone-with-link storage links
# are readable by anyone holding them until expiry. The product owner opts in via
# Settings -> "Bridge voice clips" (off by default).
# UI: talk controls and speech bubble.
def validate_voice_url(url):
    u = urllib.parse.urlparse((url or "").strip())
    if u.scheme != "https" or not u.hostname:
        raise ValueError("voice clip URL must be https")
    if u.username or u.password:
        raise ValueError("voice clip URL must not embed credentials")
    host = u.hostname.lower()
    if host in ("localhost",) or host.endswith((".local", ".ts.net", ".lan")):
        raise ValueError("voice clip URL host refused (local/tailnet)")
    try:
        ip = ipaddress.ip_address(host)
        if not ip.is_global:
            raise ValueError("voice clip URL IP refused (not public)")
    except ValueError as e:
        if "refused" in str(e):
            raise
    ext = pathlib.PurePosixPath(u.path).suffix.lower()
    if ext and ext not in VOICE_EXTS:
        raise ValueError(f"voice clip extension {ext} not audio")
    return url.strip()


# Returns the host is public.
def _host_is_public(host):
    try:
        infos = socket.getaddrinfo(host, 443, proto=socket.IPPROTO_TCP)
    except Exception:
        return False
    for info in infos:
        try:
            if not ipaddress.ip_address(info[4][0]).is_global:
                return False
        except Exception:
            return False
    return bool(infos)


# _VoiceRedirect: Owns the voice redirect state and behaviour. UI: talk controls and speech bubble.
class _VoiceRedirect(urllib.request.HTTPRedirectHandler):
    # Returns the redirect request.
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_voice_url(newurl)  # https + public only, every hop
        return super().redirect_request(req, fp, code, msg, headers, newurl)


# Returns the sniff audio ext.
def sniff_audio_ext(data):
    if data[:4] == b"RIFF" and data[8:12] == b"WAVE":
        return ".wav"
    if data[:3] == b"ID3" or data[:2] in (b"\xff\xfb", b"\xff\xf3", b"\xff\xf2"):
        return ".mp3"
    if data[:4] == b"OggS":
        return ".ogg"
    if data[:4] == b"fLaC":
        return ".flac"
    if data[4:8] == b"ftyp":
        return ".m4a"
    return ""


def download_voice_clip(url, opener=None):
    """Download a capped, sniffed audio clip into voice-inbox. Returns path."""
    validate_voice_url(url)
    host = urllib.parse.urlparse(url).hostname
    if opener is None and not _host_is_public(host):
        raise ValueError("voice clip host does not resolve to a public IP")
    req = urllib.request.Request(url, headers={"User-Agent": "desktop-buddy-bridge"})
    op = opener or urllib.request.build_opener(_VoiceRedirect)
    with op.open(req, timeout=30) as r:
        final = r.geturl() if hasattr(r, "geturl") else url
        validate_voice_url(final)
        ctype = (r.headers.get("Content-Type") or "").split(";")[0].strip().lower()
        if ctype and not (ctype.startswith("audio/")
                          or ctype in ("application/octet-stream",
                                       "binary/octet-stream")):
            raise ValueError(f"voice clip content-type {ctype} not audio")
        data = r.read(MAX_VOICE_BYTES + 1)
    if len(data) > MAX_VOICE_BYTES:
        raise ValueError("voice clip too big (8MB max)")
    ext = sniff_audio_ext(data)
    if not ext:
        raise ValueError("voice clip is not recognisable audio (wav/mp3/ogg/flac/m4a)")
    inbox = config_dir() / "voice-inbox"
    inbox.mkdir(parents=True, exist_ok=True)
    os.chmod(inbox, 0o700)
    # prune: keep newest 20 clips, drop anything over a day old
    clips = sorted(inbox.iterdir(), key=lambda f: f.stat().st_mtime, reverse=True)
    for old in clips[19:]:
        old.unlink(missing_ok=True)
    for old in clips:
        if time.time() - old.stat().st_mtime > 86400:
            old.unlink(missing_ok=True)
    name = hashlib.sha256(data).hexdigest()[:16] + ext
    path = inbox / name
    path.write_bytes(data)
    os.chmod(path, 0o600)
    return path


# ---- command parsing: the allowlist, nothing else -----------------------
def parse_command(body):
    """Return (cmd, args_dict) or None if not a buddy command.
    Raises ValueError for a buddy command that is malformed/refused."""
    text = (body or "").strip()
    if not text.lower().startswith("buddy "):
        return None
    rest = text[6:].strip()
    if not rest:
        raise ValueError("usage: buddy say|animate|antic|check|walk|"
                         "follow|stop|joke|fact|state|script|voice ...")
    cmd, _, arg = rest.partition(" ")
    cmd, arg = cmd.lower(), arg.strip()
    if cmd not in COMMANDS:
        raise ValueError(
            f"refused: '{cmd}' is not on the bridge allowlist "
            f"({', '.join(COMMANDS)} only; no destruction/shell)")
    if cmd == "say":
        anim = ""
        m = re.search(r"\s--anim\s+(\S+)\s*$", arg)
        if m:
            anim, arg = m.group(1), arg[:m.start()].strip()
        if not arg:
            raise ValueError("usage: buddy say <text> [--anim wave]")
        if len(arg) > MAX_SAY:
            raise ValueError(f"say text too long ({MAX_SAY} max)")
        if anim and not animdsl.NAME_RE.match(anim):
            raise ValueError(f"bad animation name {anim!r}")
        return cmd, {"text": arg, "animation": anim, "speak": True}
    if cmd == "animate":
        if not animdsl.NAME_RE.match(arg):
            raise ValueError("usage: buddy animate <name>")
        return cmd, {"animation": arg}
    if cmd == "antic":
        if arg not in animdsl.ANTICS:
            raise ValueError(f"unknown antic {arg!r}; antics: "
                             f"{', '.join(animdsl.ANTICS)}")
        return cmd, {"antic": arg}
    if cmd == "voice":
        url, _, caption = arg.partition(" ")
        validate_voice_url(url)
        caption = caption.strip()
        if len(caption) > MAX_SAY:
            raise ValueError(f"voice caption too long ({MAX_SAY} max)")
        return cmd, {"url": url, "caption": caption or "Dr. Useful"}
    if cmd == "walk":
        parts = arg.split()
        run = "--run" in parts
        parts = [x for x in parts if x != "--run"]
        body = {"action": "runTo" if run else "walkTo"}
        if len(parts) == 1 and parts[0].lower() in TARGETS:
            body["target"] = parts[0].lower()
        elif parts and all(x.replace(".", "", 1).isdigit() for x in parts[:2]):
            body["x"] = float(parts[0])
            if len(parts) > 1:
                body["y"] = float(parts[1])
            if not (0 <= body["x"] <= 10000
                    and 0 <= body.get("y", 0) <= 10000):
                raise ValueError("walk coords out of range")
        else:
            raise ValueError("usage: buddy walk <target>|<x> [y] [--run]; "
                             f"targets: {', '.join(TARGETS)}")
        return cmd, body
    if cmd == "follow":
        parts = arg.split()
        target = parts[0].lower() if parts else "cursor"
        if target not in TARGETS:
            raise ValueError(f"unknown follow target {target!r}")
        seconds = float(parts[1]) if len(parts) > 1 else 20
        if not (1 <= seconds <= 120):
            raise ValueError("follow seconds must be 1..120")
        return cmd, {"action": "follow", "target": target,
                     "seconds": seconds}
    if cmd == "stop":
        return cmd, {"action": "stop",
                     "clearQueue": arg.lower() in ("clear", "--clear-queue")}
    if cmd == "joke":
        adult = arg.lower() in ("adult", "dirty", "--adult")
        if arg and not adult:
            raise ValueError("usage: buddy joke [adult]")
        return cmd, {"adult": adult, "speak": True}
    if cmd == "fact":
        cat = arg.lower()
        if cat not in ("", "bear", "tech", "space", "nature"):
            raise ValueError("usage: buddy fact [bear|tech|space|nature]")
        return cmd, {"category": cat, "speak": True}
    if cmd == "state":
        return cmd, {}
    if cmd == "script":
        if len(arg) > MAX_SCRIPT_CHARS:
            raise ValueError(f"script too long ({MAX_SCRIPT_CHARS} chars max)")
        try:
            data = json.loads(arg)
        except Exception:
            raise ValueError("script must be a JSON list of steps")
        steps = data.get("steps") if isinstance(data, dict) else data
        if not isinstance(steps, list) or not (1 <= len(steps)
                                               <= MAX_SCRIPT_STEPS):
            raise ValueError(f"script steps must be 1..{MAX_SCRIPT_STEPS}")
        for i, st in enumerate(steps):
            if not isinstance(st, dict) or st.get("type") not in STEP_TYPES:
                raise ValueError(f"steps[{i}].type not allowed "
                                 "(no destruction/fire/check/shell steps)")
            if st["type"] == "say" and len(st.get("text", "")) > 500:
                raise ValueError(f"steps[{i}] say text >500 chars")
            if st.get("target") and st["target"] not in TARGETS:
                raise ValueError(f"steps[{i}] unknown target")
            if st["type"] == "antic" and st.get("antic") not in animdsl.ANTICS:
                raise ValueError(f"steps[{i}] unknown antic")
            if st["type"] == "fact" and st.get("category","") not in ("","bear","tech","space","nature"):
                raise ValueError(f"steps[{i}] fact category")
        return cmd, {"steps": steps, "replace": True}
    # check: read-only whitelist, same as buddyctl check
    kind = arg.lower()
    if kind not in CHECKS:
        raise ValueError(f"unknown check {arg!r}; checks: {', '.join(CHECKS)}")
    return cmd, {"kind": kind}


def execute(cmd, args, buddy_call=None, settings=None, voice_opener=None):
    """Run one allowlisted command against the LOCAL buddy API."""
    call = buddy_call or (lambda m, p, b=None: http_json(m, BUDDY_BASE + p,
                                                          buddy_token(), b))
    if cmd == "say":
        code, r = call("POST", "/say", args)
    elif cmd == "animate":
        code, r = call("POST", "/animate", args)
    elif cmd == "antic":
        code, r = call("POST", "/antic", args)
    elif cmd == "voice":
        if not voice_enabled(settings):
            raise ValueError("voice clips off in buddy Settings "
                             "(Bridge voice clips toggle)")
        path = download_voice_clip(args["url"], opener=voice_opener)
        code, r = call("POST", "/voice-file",
                       {"path": str(path), "caption": args["caption"]})
    elif cmd in ("walk", "follow", "stop"):
        code, r = call("POST", "/control", args)
    elif cmd == "joke":
        if args.get("adult") and not (settings or load_settings()) \
                .get("adultHumor") is True:
            raise ValueError("adult jokes off in buddy Settings "
                             "(Adult humor toggle)")
        code, r = call("POST", "/joke", args)
    elif cmd == "fact":
        code, r = call("POST", "/fact", args)
    elif cmd == "state":
        code, r = call("GET", "/state")
    elif cmd == "script":
        code, r = call("POST", "/script", args)
    elif cmd == "check":
        code, r = call("GET", "/check/" + args["kind"])
    else:  # unreachable via parse_command; belt and braces
        raise ValueError(f"refused: {cmd}")
    if code >= 400 or not r.get("ok", True):
        raise ValueError(r.get("error", f"buddy API {code}"))
    return r


# Formats the result.
def format_result(msg_id, cmd, args, result):
    if cmd == "check":
        lines = [f"BUDDY-RESULT {msg_id} check {args['kind']}: "
                 f"{result.get('summary', '')}"]
        for tip in (result.get("suggestions") or [])[:5]:
            lines.append(f"  tip: {tip}")
        return "\n".join(lines)[:9000]
    if cmd == "say":
        return f"BUDDY-RESULT {msg_id} said: {args['text'][:200]}"
    if cmd == "voice":
        return f"BUDDY-RESULT {msg_id} voice clip playing: {args['caption'][:200]}"
    if cmd == "state":
        st = result.get("state") or {}
        return (f"BUDDY-RESULT {msg_id} state: anim={st.get('anim')} "
                f"seq={st.get('seq') or '-'} x={st.get('x')} y={st.get('y')} "
                f"mood={st.get('mood')} queue={st.get('queue')}")[:900]
    if cmd == "joke":
        return f"BUDDY-RESULT {msg_id} joke ({'adult' if args.get('adult') else 'clean'}): ok"
    if cmd == "fact":
        return f"BUDDY-RESULT {msg_id} fact ({args.get('category') or 'random'}): ok"
    if cmd == "script":
        return f"BUDDY-RESULT {msg_id} script queued: {len(args.get('steps', []))} steps"
    if cmd in ("walk", "follow", "stop"):
        return f"BUDDY-RESULT {msg_id} {cmd} {args.get('target', '')}: ok"
    name = args.get("animation") or args.get("antic") or ""
    return f"BUDDY-RESULT {msg_id} {cmd} {name}: ok"


# ---- bridge state (last seen message; replay protection) ----------------
# UI: companion API state shown in the right-click panel.
def load_state():
    return _read_json(config_dir() / "bridge-state.json",
                      {"lastSeenId": "", "processed": []})


# Saves the state.
# UI: settings section of the right-click panel.
def save_state(state):
    d = config_dir(); d.mkdir(parents=True, exist_ok=True)
    state["processed"] = state.get("processed", [])[-200:]
    p = d / "bridge-state.json"
    p.write_text(json.dumps(state))
    os.chmod(p, 0o600)


# Bridge: Owns the bridge state and behaviour. UI: companion API state shown in the right-click panel.
class Bridge:
    # Initialises the instance with the given parameters.
    def __init__(self, cfg=None, club_call=None, buddy_call=None):
        self.cfg = cfg or load_config()
        self.url = validate_clubhouse_url(self.cfg["clubhouseUrl"])
        self.room = self.cfg["room"]
        self.agent_id = self.cfg.get("agentId", "desktop-buddy")
        self.allow_from = [a.lower() for a in self.cfg.get("allowFrom",
                                                           DEFAULT_ALLOW_FROM)]
        self._club = club_call or (
            lambda m, p, b=None: http_json(m, self.url + p,
                                           clubhouse_token(), b))
        self._buddy = buddy_call

    # Returns the post.
    def post(self, text):
        code, r = self._club("POST", f"/rooms/{self.room}/messages",
                             {"body": text[:9500]})
        if code >= 400:
            raise RuntimeError(f"clubhouse post {code}: {r.get('error')}")
        return r

    def poll_once(self, settings=None):
        """One cycle. Returns list of human-readable actions taken."""
        if not bridge_enabled(settings):
            return ["bridge off in buddy Settings (bridgeEnabled); idle"]
        state = load_state()
        since = state.get("lastSeenId", "")
        path = f"/rooms/{self.room}/messages?limit=100"
        if since:
            path += "&since=" + urllib.parse.quote(since)
        code, r = self._club("GET", path)
        if code == 400 and since:
            # Cursor fell out of the room (reset/pruned): re-baseline,
            # never replay history.
            state = {"lastSeenId": "", "processed": state.get("processed", [])}
            code, r = self._club("GET", f"/rooms/{self.room}/messages?limit=100")
            since = ""
        if code >= 400:
            raise RuntimeError(f"clubhouse poll {code}: {r.get('error')}")
        msgs = r.get("messages", [])
        actions = []
        if not since and msgs:
            # First run / re-baseline: mark history seen, run nothing old.
            state["lastSeenId"] = msgs[-1]["id"]
            save_state(state)
            return [f"baselined at {msgs[-1]['id']} "
                    f"({len(msgs)} old messages not replayed)"]
        done = 0
        for m in msgs:
            state["lastSeenId"] = m["id"]
            if m.get("from", "").lower() == self.agent_id.lower():
                continue  # our own results/inbox: never loop
            if m["id"] in state.get("processed", []):
                continue
            body = m.get("body", "")
            if body.startswith(("BUDDY-RESULT", "BUDDY-INBOX")):
                continue
            if m.get("from", "").lower() not in self.allow_from:
                continue  # not the companion agents/project direction: ignore silently
            try:
                parsed = parse_command(body)
            except ValueError as e:
                self.post(f"BUDDY-RESULT {m['id']} refused: {e}")
                state.setdefault("processed", []).append(m["id"])
                actions.append(f"refused {m['id']}: {e}")
                continue
            if parsed is None:
                continue  # ordinary room chat, not for the buddy
            if done >= MAX_PER_POLL:
                actions.append("rate limit: rest deferred to next poll")
                # leave lastSeen before this message so it runs next cycle
                idx = msgs.index(m)
                state["lastSeenId"] = msgs[idx - 1]["id"] if idx else since
                break
            cmd, args = parsed
            try:
                result = execute(cmd, args, self._buddy, settings=settings)
                self.post(format_result(m["id"], cmd, args, result))
                actions.append(f"{cmd} from {m['from']}: ok")
            except Exception as e:
                self.post(f"BUDDY-RESULT {m['id']} {cmd} failed: {e}")
                actions.append(f"{cmd} from {m['from']}: failed {e}")
            state.setdefault("processed", []).append(m["id"])
            done += 1
        save_state(state)
        if inbox_enabled(settings):
            actions += self._post_inbox()
        return actions

    # Returns the post inbox.
    def _post_inbox(self):
        call = self._buddy or (lambda m, p, b=None: http_json(
            m, BUDDY_BASE + p, buddy_token(), b))
        try:
            code, r = call("GET", "/inbox")
        except Exception:
            return []
        out = []
        for msg in r.get("messages", []):
            text = msg.get("text", "") if isinstance(msg, dict) else str(msg)
            if text.strip():
                self.post(f"BUDDY-INBOX Erin said: {text.strip()[:1000]}")
                out.append("posted mic inbox line")
        return out


# ---- CLI -----------------------------------------------------------------
def cmd_setup(argv):
    cfg = load_config()
    print("Cargo Toys-Build Break clubhouse bridge setup (on this box only).")
    print("First, a human creates the agent + room in the clubhouse")
    print("(docs/BRIDGE.md has the exact admin commands).")
    url = input(f"Clubhouse URL [{cfg['clubhouseUrl']}]: ").strip() \
        or cfg["clubhouseUrl"]
    cfg["clubhouseUrl"] = validate_clubhouse_url(url)
    cfg["room"] = input(f"Room id [{cfg['room']}]: ").strip() or cfg["room"]
    allow = input("Allow commands from (comma ids) "
                  f"[{','.join(cfg['allowFrom'])}]: ").strip()
    if allow:
        cfg["allowFrom"] = [a.strip().lower() for a in allow.split(",")
                            if a.strip()]
    token = getpass.getpass(
        "Paste the desktop-buddy clubhouse token (hidden, stays on "
        "this box, never chat): ").strip()
    if len(token) < 16:
        raise SystemExit("token looks too short; nothing saved")
    d = config_dir(); d.mkdir(parents=True, exist_ok=True)
    os.chmod(d, 0o700)
    (d / "bridge.json").write_text(json.dumps(cfg, indent=2))
    os.chmod(d / "bridge.json", 0o600)
    (d / "clubhouse-token").write_text(token + "\n")
    os.chmod(d / "clubhouse-token", 0o600)
    code, me = http_json("GET", cfg["clubhouseUrl"] + "/whoami", token)
    if code >= 400:
        print(f"Saved, but whoami failed ({code}: {me.get('error')}). "
              "Check URL/token/room, then run: buddy-bridge status")
    else:
        print(f"Saved. Clubhouse sees this bridge as: {me.get('id')} "
              f"(gate paused: {me.get('paused')})")
    print("Next: buddy Settings -> tick 'Clubhouse bridge' (off by "
          "default), then run: buddy-bridge run")
    print("Or as a service: systemctl --user enable --now "
          "desktop-buddy-bridge")
    return 0


# Handles the cmd status notification.
def cmd_status(argv):
    cfg, settings = load_config(), load_settings()
    print(f"buddy-bridge {VERSION}")
    print(f"  clubhouse: {cfg['clubhouseUrl']}  room: #{cfg['room']}")
    print(f"  allow from: {', '.join(cfg['allowFrom'])}")
    print(f"  allowlist: {', '.join(COMMANDS)} (nothing else)")
    print(f"  clubhouse token file: "
          f"{'present (0600)' if clubhouse_token() else 'MISSING - run buddy-bridge setup'}")
    print(f"  buddy token file: "
          f"{'present' if buddy_token() else 'missing - run desktop-buddy once'}")
    print(f"  Settings bridgeEnabled: {bridge_enabled(settings)} "
          f"(off by default)")
    print(f"  Settings bridgePostInbox: {inbox_enabled(settings)} "
          f"(off by default)")
    print(f"  Settings bridgeVoiceEnabled: {voice_enabled(settings)} "
          f"(off by default; Dr voice clips)")
    print(f"  last seen message: {load_state().get('lastSeenId') or '(none)'}")
    return 0


# Returns the cmd run.
# UI: character overlay canvas.
def cmd_run(argv):
    bridge = Bridge()
    once = "once" in argv
    print(f"buddy-bridge {VERSION}: polling #{bridge.room} outbound; "
          f"allowlist {', '.join(COMMANDS)}; Ctrl-C stops", flush=True)
    while True:
        try:
            for line in bridge.poll_once():
                print(" ", line, flush=True)
        except Exception as e:
            print(f"  bridge error (retrying): {e}", flush=True)
        if once:
            return 0
        time.sleep(max(2, int(bridge.cfg.get("pollSeconds", POLL_SECONDS))))


# Program entry point: parses arguments and runs the application.
def main(argv):
    cmd = argv[0] if argv else "status"
    if cmd == "setup":
        return cmd_setup(argv[1:])
    if cmd == "status":
        return cmd_status(argv[1:])
    if cmd in ("run", "once"):
        return cmd_run(argv)
    print(__doc__)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
