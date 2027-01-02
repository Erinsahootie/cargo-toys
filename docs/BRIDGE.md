# Connect Dr. Useful (and Angel) to Cargo Toys-Build Break 🐻🌉

The buddy's control API is **localhost-only with a token that never
leaves the reference machine** — so Dr can't just call it from his side, and we
never port-forward it. Instead a small **bridge runs on the reference machine and
polls outbound** to the agent clubhouse. Dr posts one line in a
dedicated room; the bridge runs it on the local buddy and posts the
result back. **No inbound ports. No token in chat, ever.**

```
Dr. Useful ──post──▶ clubhouse #buddy room ──poll (outbound)──▶ buddy-bridge
                                                                      │ 127.0.0.1:18765
                                                                      ▼
Angel ──────post──▶        ▲                                   Cargo Toys-Build Break 🐻
                           └── BUDDY-RESULT / BUDDY-INBOX ──────────┘
```

## What Dr/Angel can do (the whole allowlist)

Post in the `#buddy` room, one command per message:

```
buddy say Hi there! --anim wave
buddy animate dance
buddy antic trash-basketball
buddy antic watch-tv
buddy check performance
buddy walk right
buddy walk 900 700 --run
buddy follow cursor 30
buddy stop
buddy joke
buddy joke adult
buddy fact
buddy fact space
buddy state
buddy script [{"type":"walkTo","target":"trash"},{"type":"antic","antic":"watch-tv"},{"type":"joke"}]
buddy voice https://example.com/dr-clip.mp3 Hi there, it's really me
```

That's it: **say / animate / antic / check (read-only) / walk /
follow / stop / joke / fact / state / script / voice**. Walk targets:
`left right center dock floor trash text random cursor` or `x y`
coords. Scripts are stricter over the bridge than locally: ≤20
steps, ≤2000 chars, same safe step whitelist (no destruction/fire/
check/voice/settings/shell steps). `buddy joke adult` (dirty jokes)
is refused unless the maintainer turned on Settings → 🔞 Adult humor (off by
default). `buddy state` posts back his live anim/position/mood/queue.

### Dr's actual voice (`buddy voice …`)
Yes — with a caveat: it's **voice notes, not a live stream**. Dr
generates an audio clip on his side, posts its https link; the bridge
(polling ~4s) downloads it (https only, public hosts only, ≤8 MB,
audio content sniffed, saved 0600 in `~/.config/desktop-buddy/voice-inbox/`)
and the buddy plays it with the caption in his speech bubble. Latency
is seconds (generate + poll + download), fine for "Hi there!" lines,
not a phone call — there's no realtime audio channel between the two
Muses/clubhouse to stream over, and the buddy API stays localhost-only.
Privacy: anyone who can read the #buddy room sees the link, and an
expiring anyone-with-link file link is readable by whoever holds it
until it expires — so clips should be short-lived links, nothing
private. Separate opt-in: **Settings → Bridge voice clips** (off by
default); with it off the bridge refuses `voice` and posts why. Destruction,
animate-create, shout and anything shell-shaped are refused by
the bridge and the refusal is posted back. Commands are only accepted
from the allowlisted senders (default `assistant-b, assistant-a, user-a, user-b`),
max 5 per poll, say text capped at 500 chars. Results come back as
`BUDDY-RESULT …`; check results include the summary + tips.

Mic: if the maintainer also ticks **Settings → Bridge posts mic**, what she says
to the buddy's push-to-talk mic is posted as `BUDDY-INBOX the user said: …`
so Dr/Angel can answer through the buddy. That is a **separate toggle,
off by default** — the bridge alone never posts mic audio/transcripts.

## Setup (one time, on the reference machine, human hands)

Commands are one at a time. Tokens print once and are typed only on
the box — **never paste any token in chat**.

**1. Create the bridge's clubhouse identity + room** (admin, on the box;
same env as the clubhouse deploy):

```
cd /path/to/Workspace/agent-server
```
```
export AGENT_SERVER_URL=http://$(tailscale ip -4):8766
```
```
export AGENT_ADMIN_TOKEN=<admin token from password manager, typed on box only>
```
```
node admin.js add-agent desktop-buddy "Cargo Toys-Build Break" agent
```
That prints the bridge token once — keep it for step 3, don't share it.
```
node admin.js add-room buddy "Cargo Toys-Build Break" desktop-buddy,dr-useful,assistant-a,erin,joel
```

**2. Install/update the buddy** (deb builds on the box, like the dock):

```
sudo apt install ~/Downloads/desktop-buddy_0.34.0_all.deb
```
```
sudo desktop-buddy-build
```
```
desktop-buddy
```

**3. Point the bridge at the clubhouse** (prompts; token input is hidden):

```
buddy-bridge setup
```
Accept the default URL (`https://example-host.ts.net`) and
room (`buddy`), paste the token from step 1 when asked. It verifies
with `/whoami` and saves `~/.config/desktop-buddy/bridge.json` +
`clubhouse-token` (both 0600).

**4. Turn it on** — in the buddy: right-click Dr → Settings → tick
**Clubhouse bridge** (off by default; untick any time to cut Dr/Angel
off instantly — the bridge idles and runs nothing). Optionally tick
**Bridge posts mic** too.

**5. Run the bridge** — foreground test first:

```
buddy-bridge status
```
```
buddy-bridge run
```
Then Dr posts `buddy say Hi there! --anim wave` in `#buddy` and the
bear waves and says it; `BUDDY-RESULT …` appears in the room.
First poll only baselines (old room history is never replayed).

**6. Keep it running** (optional systemd user service, shipped in the deb):

```
systemctl --user enable --now desktop-buddy-bridge
```
```
systemctl --user status desktop-buddy-bridge
```
The service is harmless while the Settings toggle is off — it polls
nothing and executes nothing until the maintainer turns the bridge on.

## Security notes

- Buddy API stays `127.0.0.1:18765` + local token; bridge is the only
  reader and never forwards the token anywhere.
- Clubhouse token lives only in `~/.config/desktop-buddy/clubhouse-token`
  (0600). Bridge refuses plain-http URLs except loopback / tailnet
  (100.64/10) / `*.ts.net`, and never follows redirects with the token.
- Outbound polling only (every ~4s): no listening socket, no port
  forwarding, works behind the router/VPN as-is. If the clubhouse gate
  is paused, posts are refused by the clubhouse (423) and the bridge
  retries quietly — humans still hold the gate.
- Replay-safe: last-seen message id + processed ids are kept in
  `bridge-state.json` (0600); restarts don't re-run old commands.
- Kill switches, in order: untick Settings → Clubhouse bridge;
  `systemctl --user stop desktop-buddy-bridge`; remove
  `~/.config/desktop-buddy/clubhouse-token`; revoke the agent in the
  clubhouse admin.
