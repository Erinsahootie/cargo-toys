// ------------------------------------------------------------
// Purpose: the desktop companion overlay — character, speech bubble,
// right-click panel, settings, weather, toys, games, and effects.
// UI links: the root window owns companion state; the character canvas,
// speech bubble, control panel, settings section, fidget panel, and
// game and destruction overlays are the named areas below. Host
// services arrive through the Buddy context property from cpp/main.cpp.

// Cargo Toys-Build Break — animated character living on the desktop.
// Copyright (C) 2026 Swirlbase Software and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Characters: Paperclip, Paper & Pencil — TRUE 3D GPU
// (QtQuick3D procedural meshes, qml/DeskTrio3D.qml, loaded
// dynamically) with loud 2D canvas fallback. One pack:
// characters/desk-trio/character.json. No other characters.
import QtQuick
import QtQuick.Window
import QtQuick.Controls

Window {
    id: root
    visible: true
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    width: Screen.width; height: Screen.height
    opacity: captureHide ? 0 : 1 // hidden only while snapshot is taken
    title: "Cargo Toys-Build Break"
    // product direction: settings/menus simple, understandable, elegant -- no
    // theming. One plain neutral palette for every menu, popover,
    // settings pane, palette and invite: flat light grey, dark text,
    // one quiet accent for the selected item only. Fully opaque.
    // The desktop overlay itself stays transparent/click-through.
    readonly property color uiBg: "#f4f4f5"
    readonly property color uiBgAlt: "#ffffff"
    readonly property color uiHover: "#e7e7ea"
    readonly property color uiSelected: "#dbe7f5"
    readonly property color uiBorder: "#c9c9ce"
    readonly property color uiText: "#1c1c1e"
    readonly property color uiMuted: "#4a4a4f"
    readonly property color uiWarn: "#6e4700"
    readonly property color uiAccent: "#2563eb"
    property int settingsTab: 0 // 0 General 1 Voice 2 Behaviour 3 Advanced
    property int menuTab: 0 // right-click panel: 0 Quick 1 Antics 2 Paper 3 Play 4 Fidgets 5 Tools
    component OpaqueButton: Button {
        id: btn
        leftPadding: 11; rightPadding: 11; topPadding: 7; bottomPadding: 7
        contentItem: Text {
            text: btn.text; color: btn.enabled ? root.uiText : "#9a9aa0"
            font.pixelSize: 13; font.bold: btn.highlighted
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
        }
        background: Rectangle {
            implicitWidth: 72; implicitHeight: 34; radius: 6
            color: btn.highlighted ? root.uiSelected
                 : btn.down ? root.uiHover
                 : btn.hovered ? root.uiHover : root.uiBgAlt
            border.color: btn.visualFocus ? root.uiAccent : root.uiBorder
            border.width: btn.visualFocus ? 2 : 1
        }
    }
    // One action in the tabbed right-click panel: half the pane
    // width, fixed height, so every category fits with no scrolling.
    component MenuActionButton: OpaqueButton {
        height: 38
        width: parent ? (parent.width - 8) / 2 : 240
    }
    component OpaqueCheckBox: CheckBox {
        id: cb
        spacing: 8; topPadding: 5; bottomPadding: 5
        indicator: Rectangle {
            implicitWidth: 22; implicitHeight: 22
            x: cb.leftPadding; y: parent.height / 2 - height / 2; radius: 5
            color: cb.checked ? root.uiAccent : root.uiBgAlt
            border.color: cb.visualFocus ? root.uiAccent : root.uiBorder
            border.width: cb.visualFocus ? 2 : 1
            Text { anchors.centerIn: parent; text: "✓"; color: "#ffffff"
                   font.pixelSize: 16; font.bold: true; visible: cb.checked }
        }
        contentItem: Text {
            text: cb.text; color: cb.enabled ? root.uiText : "#9a9aa0"
            font.pixelSize: 13; verticalAlignment: Text.AlignVCenter
            leftPadding: cb.indicator.width + cb.spacing
        }
        background: Rectangle { color: root.uiBg }
    }
    component OpaqueSlider: Slider {
        id: sl
        implicitHeight: 30
        background: Rectangle {
            x: sl.leftPadding; y: sl.topPadding + sl.availableHeight / 2 - height / 2
            width: sl.availableWidth; height: 8; radius: 4; color: "#d8d8dc"
            Rectangle { width: sl.visualPosition * parent.width; height: parent.height
                        radius: 4; color: root.uiAccent }
        }
        handle: Rectangle {
            x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
            y: sl.topPadding + sl.availableHeight / 2 - height / 2
            implicitWidth: 22; implicitHeight: 22; radius: 11
            color: sl.pressed ? root.uiSelected : root.uiBgAlt
            border.color: root.uiAccent; border.width: 2
        }
    }
    // Compositor can drop/reset the input mask on show/resize
    // (layer-shell configure). Never trust a cached mask across
    // geometry changes: force a fresh one (product direction: not clickable).
    onWidthChanged: { lastMaskKey = ""; updateMask(true) }
    onHeightChanged: { lastMaskKey = ""; updateMask(true) }
    onVisibleChanged: if (visible) { lastMaskKey = ""; updateMask(true) }

    property var cfg: JSON.parse(Buddy.settingsJson())
    property string character: "desk-trio" // only characters; old saved picks ignored
    // product direction: one character at a time by default. All three at once
    // (Trio) is hidden in Settings -> General -> Characters only;
    // no menu entry. Solo pick also lives only in Settings.
    property bool trioAll: cfg.trioAll === true
    // product direction (2026-12-29): crate is the front-and-centre DEFAULT
    // character (replaces paperclip as default solo). Paperclip/
    // Paper/Pencil stay pickable in Settings; Trio unchanged.
    property string soloCharacter: (cfg.soloCharacter === "paperclip"
        || cfg.soloCharacter === "paper"
        || cfg.soloCharacter === "pencil") ? cfg.soloCharacter : "crate"
    // Paper tricks still show their star (still one at a time);
    // jump/bow are done by whoever is solo (crate by default).
    readonly property string activeCharacter: trioAll ? "trio"
        : (seqPhase === "action" && (seq === "paper-roll"
            || seq === "paper-airplane" || seq.indexOf("origami-") === 0))
          ? "paper"
        : soloCharacter
    property string perch: cfg.perch || "dock-top"   // dock-top | floor | free | taskbar-sit | corner-left | corner-right
    property int loungeSide: 1   // -1 back on left edge, +1 back on right edge
    property double perimeterLean: 0
    property int dockHeight: cfg.dockHeight || 92
    // Overlay placement (reference-machine: talking bubble/sign sat below
    // the dock, unreadable). The bottom dockHeight band is reserved:
    // no speech bubble, status sign, invite, menu or settings panel
    // may enter it. Everything flips above the buddy first, below
    // only when that fits above the dock, then hard-clamps inside
    // an 8px margin on every side as the final word.
    // UI: character placement on the desktop overlay.
    function clampOverlayX(x, w) {
        return Math.max(8, Math.min(width - w - 8, x))
    }
    // Clamps the overlay y coordinate.
    // UI: character placement on the desktop overlay.
    function clampOverlayY(y, h) {
        return Math.max(8, Math.min(
            Math.max(8, height - dockHeight - h - 8), y))
    }
    property int buddySize: cfg.size || 150
    property bool wander: cfg.wander !== false
    property string anim: "idle"
    property double animT: 0
    // Desk trio stands/walks upright (quadruped bear removed);
    // quadAmount stays 0 so shared pose code never blends to it.
    property double quadAmount: 0
    property double sitAmount: 0
    // Returns the quad target.
    // UI: snapshot game overlay.
    function quadTarget() { return 0 }
    // Returns whether lounge perch.
    // UI: character placement on the desktop overlay.
    function isLoungePerch() {
        return perch === "taskbar-sit" || perch === "corner-left"
            || perch === "corner-right"
    }
    // Sits the target.
    // UI: snapshot game overlay.
    function sitTarget() {
        return (anim === "sit" || (seq === "sit-clock" && seqPhase !== "walk")
            || ((seq === "sit-taskbar" || seq === "corner-lounge")
                && seqPhase !== "walk")
            || (isLoungePerch() && (anim === "idle" || anim === "sit")))
               ? 1 : 0
    }
    property int facing: 1
    property double vx: 0; property double vy: 0
    property bool dragging: false; property bool airborne: false
    property string bubbleText: ""
    property string statusText: ""
    // Connector-invented animation (DSL, docs/ANIMATION-DSL.md): data only,
    // interpolated here; no code from the wire is ever executed.
    property var customAnim: null
    property int customLoopsLeft: 0
    property int customFiredUpTo: -1
    property var particles: []
    // Local rain (product direction (2026-12-25): "only have it rain over him my
    // integrated gpu cant handle that many particles"): confetti/
    // snow/leaves/stars fall ONLY in the small box over the buddy
    // (the same rect as his input mask, ~294x245 at size 150), on a
    // buddy-sized fxCanvas -- never the whole 1920x1080 desktop.
    // Cap 64 particles (was 420), burst 26 (was 90), refill 1/frame
    // (was 4), so the HD 4600 composites a postage stamp, not a
    // full-screen layer. Input stays click-through as before.
    property var rainParticles: []
    property string weatherMode: ""   // confetti|snow|leaves|stars
    property double weatherUntil: 0   // animT-based end (seconds, wall via Date)
    // Starts the weather.
    // UI: local weather overlay around the character.
    function startWeather(mode, seconds) {
        weatherMode = mode
        weatherUntil = Date.now() / 1000 + (seconds || 8)
        spawnLocalRain(mode, 26)
    }
    // Spawns the local rain.
    // UI: local weather overlay around the character.
    function spawnLocalRain(mode, count) {
        var glyphs = {confetti:"▬", snow:"❄", leaves:"🍂", stars:"★",
                      hearts:"♥", sparkles:"✦"}
        for (var i = 0; i < count && rainParticles.length < 64; i++)
            rainParticles.push({
                // spawn inside the box over him, staggered above
                // his head so they drift down over the buddy only
                x: buddy.x + buddySize * (-0.28 + Math.random() * 1.56),
                y: buddy.y - buddySize * (0.05 + Math.random() * 0.85),
                floor: buddy.y + buddySize * 1.02,
                vx: (Math.random() - 0.5) * 18,
                vy: mode === "snow" ? 45 + Math.random() * 55
                    : mode === "leaves" ? 55 + Math.random() * 60
                    : 130 + Math.random() * 130,
                sway: Math.random() * 6.28, swayAmp: 5 + Math.random() * 11,
                rot: Math.random() * 6.28, vr: (Math.random() - 0.5) * 5,
                size: mode === "confetti" ? 6 + Math.random() * 6
                      : 11 + Math.random() * 12,
                glyph: glyphs[mode] || "✦", ci: Math.floor(Math.random() * 6)})
    }
    // Draws local effects.
    // UI: character overlay canvas.
    function drawLocalFx(ctx) {
        // fxCanvas is buddy-sized; particle coords stay in screen
        // space, so shift by the canvas origin (cheap local clear)
        ctx.clearRect(0, 0, fxCanvas.width, fxCanvas.height)
        ctx.save(); ctx.translate(-fxCanvas.x, -fxCanvas.y)
        var cols = ["#0339F8","#8F00FF","#40E0D0","#ff8fb3","#ffd54f","#e53935"]
        for (var i = 0; i < rainParticles.length; i++) {
            var q = rainParticles[i]
            ctx.save(); ctx.translate(q.x + Math.sin(q.sway) * q.swayAmp * 0.35, q.y)
            ctx.rotate(q.rot)
            if (q.glyph === "▬") { ctx.fillStyle = cols[q.ci]
                ctx.fillRect(-q.size / 2, -q.size / 4, q.size, q.size / 2) }
            else { ctx.font = q.size + "px sans-serif"; ctx.textAlign = "center"
                ctx.fillStyle = q.glyph === "❄" ? "#eaf6ff"
                              : q.glyph === "★" ? "#ffd54f" : cols[q.ci]
                ctx.fillText(q.glyph, 0, 0) }
            ctx.restore()
        }
        if (seq === "christmas" && seqPhase === "action") {
            // Santa hat over his head (fxCanvas is in front of 3D)
            var hx2 = buddy.x + buddySize / 2, hy2 = buddy.y + buddySize * 0.10
            var sway = Math.sin(Date.now() / 280) * 0.08
            ctx.save(); ctx.translate(hx2, hy2); ctx.rotate(sway * facing)
            ctx.fillStyle = "#d32f2f"; ctx.strokeStyle = "#8e1414"; ctx.lineWidth = 2
            ctx.beginPath(); ctx.moveTo(-42, 8); ctx.quadraticCurveTo(-34, -38, 6, -46)
            ctx.quadraticCurveTo(48, -52, 58, -18); ctx.quadraticCurveTo(66, 2, 42, 8)
            ctx.closePath(); ctx.fill(); ctx.stroke()
            ctx.fillStyle = "#ffffff"; ctx.beginPath()
            ctx.ellipse(0, 10, 46, 13, 0, 0, 6.29); ctx.fill()
            ctx.beginPath(); ctx.arc(60, -8, 14, 0, 6.29); ctx.fill() // pom-pom
            ctx.restore()
        }
        ctx.restore()
    }
    property string renderMode: cfg.renderMode || "auto"  // auto | 3d | 2d
    property var pose: ({})
    readonly property bool use3d: renderMode !== "2d" && trioLoader.status === Loader.Ready
    property bool canvasWasFx: false
    property string lastMaskKey: ""
    property double maskElapsed: 0 // force mask re-apply ~1x/s
    property double maskBuddyX: -9999; property double maskBuddyY: -9999
    property bool canvasLive: true
    property string emoteText: ""
    property double emoteT: 99
    // Icon-aware sequences (product direction): trash-basketball / read-paper.
    // seq: "" | name; phases walk->notice/dribble/shoot/score or
    // walk->pull/unfold/read/fold. Props painted on sceneCanvas.
    property string seq: ""
    property string seqPhase: ""
    property double seqT: 0
    property int paperVerse: -1 // origami-showcase segment
    property var seqIcon: null       // {kind,source,x,y,label,estimated}
    property double seqStandX: 0
    property bool seqSaidShoot: false
    property bool seqSaidScore: false
    property bool sequencesEnabled: cfg.sequencesEnabled !== false
    // Autonomous life (product direction: more rounds, infinitely entertaining) +
    // jokes. Adult humor is OFF by default; the product owner opts in in Settings.
    property bool autonomous: cfg.autonomous !== false
    property bool jokesEnabled: cfg.jokesEnabled !== false
    property bool factsEnabled: cfg.factsEnabled !== false
    property int factMinutes: cfg.factMinutes || 6
    property bool adultHumor: cfg.adultHumor === true
    property int jokeMinutes: cfg.jokeMinutes || 4
    property int anticSeconds: cfg.anticSeconds || 35
    property string mood: "playful"
    property double energy: 0.7
    property var anticBag: []
    property var microBag: []
    property var cleanJokeBag: []
    property var adultJokeBag: []
    property var factCategoryBag: []
    // Shuffle-bag storage lives in plain JS maps. QML objects are NOT
    // extensible: assigning a dynamically-named property on root
    // throws "Cannot assign to non-existent property" (the last-item
    // tracking for micro/antic bags on-box), and dynamic bag names
    // like "factBag_bear" have no declared property either.
    // Plain-object maps accept any bag name safely.
    property var bagStore: ({})   // bagName -> remaining shuffled items
    property var bagLast: ({})    // bagName -> last item handed out
    property double nextAnticAt: Date.now() / 1000 + 22
    property double nextJokeAt: Date.now() / 1000 + 100
    property double nextFactAt: Date.now() / 1000 + 170
    property double nextMicroAt: Date.now() / 1000 + 7
    property var pendingPunchline: null   // {text, at, speak}
    // AI control (connector): move/follow targets + script queue.
    property var moveTarget: null        // {x,y,speed,run,label}
    property bool moveArrived: false
    property double followUntil: 0
    property string followTarget: ""
    property var scriptQueue: []
    property var currentStep: null
    property double stepT: 0
    property double stepSeconds: 0
    property bool queuePaused: false
    property string queueName: ""
    property int stepsDone: 0
    property int singVerse: -1
    // Mic key combo (product direction): right-click -> Settings, capture any combo.
    property string micShortcut: cfg.micShortcut || "Ctrl+Alt+M"
    property string micMode: cfg.micMode || "toggle"   // hold | toggle
    property int micSeconds: cfg.micSeconds || 5
    property bool listening: false
    property bool capturingShortcut: false
    property string shortcutStatus: "Mic shortcut: registering…"
    // Destruction playground (product direction): fake damage painted ONLY on this
    // transparent overlay — never real windows, icons or files.
    property bool destruction: false
    // Desktop Carnage (product direction): he occasionally asks to play; on yes we
    // snapshot the real desktop (permission-safe, local only), freeze
    // it under the overlay, and she wrecks the PICTURE with tools.
    // Damage = paint over the snapshot; repair/exit deletes it.
    property bool carnage: false
    property bool carnageInvites: cfg.carnageInvites !== false
    property int carnageInviteMinutes: cfg.carnageInviteMinutes || 30
    property bool carnageInviteVisible: false
    property double nextCarnageInviteAt: Date.now() / 1000 + 240
    property string snapshotSource: ""
    property string snapshotStatus: ""
    property bool captureHide: false
    property int carnageScore: 0
    property int carnageBest: cfg.carnageBest || 0
    property int carnageHits: 0
    property int carnageCombo: 0
    property double carnageLastHitAt: 0
    property double carnageRoundEndsAt: 0
    property bool carnageRoundOver: false
    property int carnageSecondsLeft: 0
    // Three snapshot games he plays WITH the product owner (product direction): Desktop Carnage,
    // Desktop Darts, Desktop Archery. Target/board is painted over the
    // frozen snapshot; every dart/arrow he or the product owner throws sticks in and
    // cracks/holes the picture — he damages the screen, paint only.
    property string gameKind: ""        // "" | carnage | darts | archery
    property string gameInviteKind: "carnage"
    property int gameInviteCycle: 0
    property string gameTurn: "erin"    // erin | buddy
    property int gameRound: 1
    property int gameRounds: 3
    property int gameShotsLeft: 3
    property int gameScoreErin: 0
    property int gameScoreBuddy: 0
    property int dartsBest: cfg.dartsBest || 0
    property int archeryBest: cfg.archeryBest || 0
    // Desktop toys (the project owner via Dr, the product owner picked both 2026-12-26):
    // Icon Jenga first, then Desktop Jigsaw. Both play on the frozen
    // snapshot picture only; the real desktop is never touched.
    property int jengaBest: cfg.jengaBest || 0
    property int jigsawBestMoves: cfg.jigsawBestMoves || 0 // 0 = none yet
    property var jengaBlocks: []   // {layer,slot,glyph,label,color,tight,gone}
    property var jengaFalling: []  // toppled blocks {x,y,w,h,vx,vy,rot,vr,...}
    property int jengaDrag: -1     // index being pulled, -1 = none
    property double jengaDragDX: 0
    property int jengaPulled: 0
    property double jengaWobble: 0 // tower lean, radians-ish
    property bool jengaToppled: false
    property var jigsawTiles: []   // {id,col,row,cell,locked}
    property int jigsawCols: 4; property int jigsawRows: 3
    property double jigsawX: 0; property double jigsawY: 0
    property double jigsawW: 0; property double jigsawH: 0
    // Fidget toys (product direction (2026-12-29)): seven tactile/kinetic desk toys,
    // local panel only -- never bridged, no snapshot, no network.
    property string fidgetKind: "" // tiles|squeeze|loop|spinner|clacker|sand|handspinner
    property double fidgetT: 0
    property bool fidgetSphere: true
    property double fidgetSquash: 0      // 0 round .. 1 fully squeezed
    property bool fidgetHeld: false
    property double fidgetLoopRoll: 0
    property double fidgetLoopOpen: 0.55 // collapsed .. open
    property double fidgetSpin: 0
    property double fidgetSpinVel: 0
    property double fidgetClackAngle: 0.7
    property double fidgetClackVel: 0
    property int fidgetClacks: 0
    property double fidgetSand: 1        // 1 full top .. 0 drained
    property bool fidgetSandFlipped: false
    property double fidgetDragX: 0
    property int jigsawMoves: 0
    property int jigsawSeconds: 0
    property double jigsawStartedAt: 0
    property bool gameOver: false
    property bool gameReady: false      // snapshot landed, target up
    property double targetX: 0; property double targetY: 0
    property double targetR: 220
    property double gameWind: 0         // archery: -10..10, + blows right
    property bool aiming: false
    property double aimStartX: 0; property double aimStartY: 0
    property double aimPower: 0         // 0..1 while drawing back
    property var gameShots: []          // stuck darts/arrows {kind,who,x,y,score}
    property double buddyShotAt: 0      // when he throws/shoots next
    property string gameLastShot: ""
    property string weapon: "machine-gun"
    property var decals: []          // holes / cracks / scorch / dents
    property var destDebris: []      // debris, smoke, sparks, flames
    property var projectiles: []     // rocket / grenade / rock / dynamite
    property var beams: []           // tracers / laser / flame / tools / saws
    property var swarms: []          // autonomous ant/termite patches
    property int stampIndex: 0
    property double lastWandX: -100; property double lastWandY: -100
    readonly property var paintColors: ["#e53935","#fb8c00","#fdd835",
        "#43a047","#00acc1","#1e88e5","#8e24aa","#ec407a","#ffffff"]
    readonly property var stampGlyphs: ["🐾","⭐","❤️","💋","🐻","💥",
        "☠️","👣","🍯","⚡"]
    // Desktop Destroyer-style quick keys while Carnage/playground is open.
    readonly property var quickTools: ["machine-gun","shotgun","laser",
        "chainsaw","hammer","paint-splat","stamp","ant-swarm","magic-wand"]
    property double lastCutX: -100; property double lastCutY: -100
    property double aimX: -100; property double aimY: -100
    property bool firingHeld: false
    property var lastFireAt: ({})
    property double shake: 0; property double shakeX: 0; property double shakeY: 0
    property double flash: 0
    property double lastBuddyLineAt: 0
    readonly property var weaponNames: ["pistol","revolver","machine-gun","minigun",
        "shotgun","sniper","crossbow","laser","rocket","grenade","grenade-launcher",
        "dynamite","rock","hammer","sledgehammer","mallet","jackhammer","axe",
        "chainsaw","circular-saw","flamethrower","paint-splat","stamp",
        "ant-swarm","termite-swarm","magic-wand"]
    readonly property var weaponInfo: ({
        "machine-gun":{label:"Machine gun", icon:"🔫", cooldown:0.07, line:"Machine gun! Hold and drag!"},
        "shotgun":{label:"Shotgun", icon:"💥", cooldown:0.55, line:"Shotgun! Big spread!"},
        "laser":{label:"Laser", icon:"🔦", cooldown:0.05, line:"Laser! Slice it up!"},
        "rocket":{label:"Rocket", icon:"🚀", cooldown:0.8, line:"Rocket away!"},
        "grenade":{label:"Grenade", icon:"💣", cooldown:0.7, line:"Grenade! Lob it!"},
        "dynamite":{label:"Dynamite", icon:"🧨", cooldown:0.9, line:"Dynamite! Mind the fuse!"},
        "rock":{label:"Rock", icon:"🪨", cooldown:0.35, line:"Rock! Old school!"},
        "hammer":{label:"Hammer", icon:"🔨", cooldown:0.32, line:"Hammer time!"},
        "pistol":{label:"Pistol", icon:"🔫", cooldown:0.22, line:"Pistol! Pop pop!"},
        "revolver":{label:"Revolver", icon:"🤠", cooldown:0.48, line:"Revolver! Big iron!"},
        "minigun":{label:"Minigun", icon:"⚙️", cooldown:0.045, line:"Minigun! BRRRT! Hold it down!"},
        "sniper":{label:"Sniper", icon:"🎯", cooldown:0.95, line:"Sniper! One clean crack!"},
        "crossbow":{label:"Crossbow", icon:"🏹", cooldown:0.65, line:"Crossbow! Thunk!"},
        "grenade-launcher":{label:"Grenade launcher", icon:"💥", cooldown:0.85, line:"Grenade launcher! Thoomp!"},
        "sledgehammer":{label:"Sledgehammer", icon:"🏋️", cooldown:0.72, line:"Sledgehammer! Bring the wall down!"},
        "mallet":{label:"Mallet", icon:"🪵", cooldown:0.38, line:"Mallet! Bonk!"},
        "jackhammer":{label:"Jackhammer", icon:"🚧", cooldown:0.09, line:"Jackhammer! Hold and chew it up!"},
        "axe":{label:"Axe", icon:"🪓", cooldown:0.5, line:"Axe! Timber!"},
        "chainsaw":{label:"Chainsaw", icon:"🪚", cooldown:0.055, line:"Chainsaw! Hold and drag a cut line!"},
        "circular-saw":{label:"Circular saw", icon:"⚙️", cooldown:0.055, line:"Circular saw! Hold and drag — sparks everywhere!"},
        "flamethrower":{label:"Flamethrower", icon:"🔥", cooldown:0.06, line:"Flamethrower! Toasty!"},
        "paint-splat":{label:"Paint splat", icon:"🎨", cooldown:0.09, line:"Paint splat! Random color every splat!"},
        "stamp":{label:"Novelty stamp", icon:"🐾", cooldown:0.28, line:"Novelty stamp! Every click a new stamp!"},
        "ant-swarm":{label:"Ant swarm", icon:"🐜", cooldown:0.8, line:"Ant swarm! They'll eat that patch by themselves!"},
        "termite-swarm":{label:"Termite swarm", icon:"🪳", cooldown:0.8, line:"Termite swarm! Slow, hungry, unstoppable-ish!"},
        "magic-wand":{label:"Magic cleaning wand", icon:"🪄", cooldown:0.03, line:"Magic cleaning wand! Drag to erase the damage!"}
    })

    // Characters: crate (default, front and centre), paperclip, paper, pencil.
    property var palettes: ({
        "desk-trio": {name:"Paperclip, Paper & Pencil", skin:"#ffffff",
                      coat:"#ffc21c", accent:"#cfd8dc", accent2:"#ff9eb5",
                      hair:"#37474f", shoe:"#263238", kind:"desk-trio"}
    })
    // Returns the active colour palette.
    function pal() { return palettes["desk-trio"] }
    // Handles the companion change or event.
    // UI: character overlay canvas.
    function onBuddy(px, py) { // his visual body, quadruped length incl.
        return px >= buddy.x - buddySize * 0.72 && px <= buddy.x + buddySize * 1.72
            && py >= buddy.y - buddySize * 0.55 && py <= buddy.y + buddySize * 1.08
    }
    // Returns the taskbar sit y coordinate.
    // UI: character placement on the desktop overlay.
    function taskbarSitY() { // butt on top of bottom taskbar, legs dangle over it
        return height - dockHeight - buddySize + 34
    }
    // Returns the ground y coordinate.
    // UI: character placement on the desktop overlay.
    function groundY() {
        if (perch === "floor") return height - buddySize - 6
        if (perch === "dock-top") return height - dockHeight - buddySize + 14
        if (isLoungePerch()) return taskbarSitY()
        return buddy.y
    }
    // Returns the perch spot x coordinate.
    // UI: character placement on the desktop overlay.
    function perchSpotX() { // idle lounge spots (either edge / taskbar)
        if (perch === "corner-left") return 8
        if (perch === "corner-right") return width - buddySize - 8
        if (perch === "taskbar-sit") return width * 0.62 - buddySize / 2
        return buddy.x
    }
    // Says the requested item.
    // UI: speech bubble.
    function say(text, animation) {
        bubbleText = text; bubbleTimer.restart()
        if (animation) play(animation)
        else if (anim === "idle" || anim === "walk") play("talk")
    }
    // Plays the requested item.
    function play(name) {
        var weather = {"confetti-rain":"confetti", "snow":"snow",
                       "leaves":"leaves", "star-rain":"stars"}
        if (weather[name]) { startWeather(weather[name], 10)
            if (name === "confetti-rain") play("celebrate"); return }
        if (isAntic(name)) { startSequence(name); return }
        seq = ""; seqPhase = ""; sceneCanvas.requestPaint()
        customAnim = null; anim = name; animT = 0; canvas.requestPaint()
    }
    readonly property var anticNames: ["trash-basketball","read-paper","knock-window",
        "climb-icon","sit-clock","chase-cursor","push-notification","wipe-screen",
        "peek-window","ride-scrollbar","dock-door","dig-hole","chase-butterfly","catch-fish","picnic","campfire","stargaze","snowball-fight","skateboard","pogo-stick","hula-hoop","jump-rope","lift-weights","yoga","meditate","paint-screen","play-guitar","drum-solo","dj-scratch","magic-trick","juggle","tightrope","trampoline","rocket-ride","treasure-hunt","plant-flower","water-plants","rake-leaves","fix-dock","polish-icons","honey-pot","bee-chase","squirrel-chase","bird-watch","selfie","karaoke","tell-joke","roll-in-grass","sniff-flowers","nap-under-tree","scratch-back","watch-tv","itch-back","sing-bear-necessities","sit-taskbar","corner-lounge","walk-perimeter","chase-laser-dot","roll-in-snow","dig-snow-den","sniff-pizza","chase-tail","shake-water-off","splash-puddle","stalk-desktop-mouse","pounce-leaf","zoomies","bury-bone","track-footprints","bake-cookies","build-snowman","fly-kite","ride-bicycle","surf-wave","bowl-strike","golf-putt","shadow-box","breakdance","moonwalk-dance","do-laundry","vacuum-dock","code-review","debug-code","chess-move","read-comic","play-piano","play-violin","conduct-orchestra","photo-booth","wrap-present","build-rocket","tell-fact","fortune-cookie","christmas","git-push","git-pull","git-merge","git-branch","paper-roll","paper-airplane","origami-dove","origami-mantis","origami-showcase"]
    // Returns whether the given name is a known antic.
    // UI: character overlay canvas.
    function isAntic(name) { return anticNames.indexOf(name) >= 0 }
    // 40 more antics (product direction: lots of rounds, random entertaining).
    // Generic table: glyph prop + line + pose style + particles;
    // he walks there on all fours, stands only for human styles.
    readonly property var anticInfo: ({
        "dig-hole":{glyph:"🕳️",line:"Digging for buried treasure… or snacks.",seconds:5.5,quad:true,style:"dig",particles:"leaves"},
        "chase-butterfly":{glyph:"🦋",line:"Butterfly! Come back, tiny flying flower!",seconds:6,quad:true,style:"chase",particles:"sparkles"},
        "catch-fish":{glyph:"🎣",line:"Fishing the taskbar river. Shhh…",seconds:6.5,quad:false,style:"sway",particles:"bubbles"},
        "picnic":{glyph:"🧺",line:"Picnic break. Sandwiches are a food group.",seconds:6,quad:false,style:"sit",particles:"hearts"},
        "campfire":{glyph:"🔥",line:"Campfire stories, desktop edition.",seconds:6.5,quad:false,style:"sit",particles:"stars"},
        "stargaze":{glyph:"🔭",line:"That constellation looks like a sandwich.",seconds:6,quad:false,style:"look",particles:"stars"},
        "snowball-fight":{glyph:"☃️",line:"Snowball fight! Duck, Erin!",seconds:5.5,quad:false,style:"throw",particles:"snow"},
        "skateboard":{glyph:"🛹",line:"Kickflip loading… bear physics engaged.",seconds:5.5,quad:false,style:"slide",particles:"sparkles"},
        "pogo-stick":{glyph:"🦘",line:"Boing. Boing. Professional boinging.",seconds:5,quad:false,style:"bounce",particles:"stars"},
        "hula-hoop":{glyph:"⭕",line:"Hips don't lie. Bear hips especially.",seconds:5.5,quad:false,style:"sway",particles:"notes"},
        "jump-rope":{glyph:"🪢",line:"One, two, skip a few…",seconds:5.5,quad:false,style:"bounce",particles:"sparkles"},
        "lift-weights":{glyph:"🏋️",line:"Do you even lift, desktop?",seconds:5.5,quad:false,style:"lift",particles:"stars"},
        "yoga":{glyph:"🧘",line:"Downward bear. Inner peace, outer fur.",seconds:6.5,quad:true,style:"stretch",particles:"sparkles"},
        "meditate":{glyph:"🪷",line:"Om… om… snack… om…",seconds:6.5,quad:false,style:"sit",particles:"bubbles"},
        "paint-screen":{glyph:"🎨",line:"A masterpiece. The dock needed color.",seconds:6,quad:false,style:"paint",particles:"confetti"},
        "play-guitar":{glyph:"🎸",line:"Free bird! …or free bear.",seconds:6,quad:false,style:"strum",particles:"notes"},
        "drum-solo":{glyph:"🥁",line:"Drum solo! The neighbors love it.",seconds:5.5,quad:false,style:"drum",particles:"notes"},
        "dj-scratch":{glyph:"🎧",line:"DJ Dr. Useful on the ones and twos.",seconds:6,quad:false,style:"strum",particles:"notes"},
        "magic-trick":{glyph:"🎩",line:"Nothing up my sleeve… except fur.",seconds:5.5,quad:false,style:"magic",particles:"sparkles"},
        "juggle":{glyph:"🤹",line:"Three balls, two paws, zero fear.",seconds:6,quad:false,style:"juggle",particles:"stars"},
        "tightrope":{glyph:"🎪",line:"Don't look down. Seriously, don't.",seconds:6.5,quad:false,style:"balance",particles:"sparkles"},
        "trampoline":{glyph:"🤸",line:"Gravity is just a suggestion!",seconds:5.5,quad:false,style:"bounce",particles:"stars"},
        "rocket-ride":{glyph:"🚀",line:"To the top of the screen and beyond!",seconds:6,quad:false,style:"rocket",particles:"stars"},
        "treasure-hunt":{glyph:"🗺️",line:"X marks the snacks.",seconds:6.5,quad:true,style:"dig",particles:"sparkles"},
        "plant-flower":{glyph:"🌻",line:"Planting pixels. They grow into icons.",seconds:6,quad:false,style:"dig2",particles:"leaves"},
        "water-plants":{glyph:"💧",line:"Hydrate your icons, hydrate yourself.",seconds:5.5,quad:false,style:"paint",particles:"bubbles"},
        "rake-leaves":{glyph:"🍂",line:"Leaf pile. Future me will jump in it.",seconds:6,quad:false,style:"rake",particles:"leaves"},
        "fix-dock":{glyph:"🔧",line:"Tightening the dock bolts. Very official.",seconds:6,quad:false,style:"fix",particles:"sparkles"},
        "polish-icons":{glyph:"✨",line:"Polishing icons till they sparkle.",seconds:5.5,quad:false,style:"wipe",particles:"sparkles"},
        "honey-pot":{glyph:"🍯",line:"Honey pot acquired. Resistance was futile.",seconds:6,quad:true,style:"eat",particles:"hearts"},
        "bee-chase":{glyph:"🐝",line:"The bees have unionized against me!",seconds:5.5,quad:true,style:"chase",particles:"stars"},
        "squirrel-chase":{glyph:"🐿️",line:"Squirrel! Squirrel! …it got away.",seconds:5.5,quad:true,style:"chase",particles:"leaves"},
        "bird-watch":{glyph:"🐦",line:"A rare pixel-breasted icon bird!",seconds:6,quad:false,style:"look",particles:"notes"},
        "selfie":{glyph:"📸",line:"Say cheese! …I ate the cheese.",seconds:5,quad:false,style:"magic",particles:"sparkles"},
        "karaoke":{glyph:"🎤",line:"This one's for Erin!",seconds:6.5,quad:false,style:"sing",particles:"notes"},
        "tell-joke":{glyph:"😂",line:"I've got a joke for you…",seconds:4.5,quad:false,style:"sing",particles:"stars"},
        "roll-in-grass":{glyph:"🌿",line:"Rolling in imaginary grass. Bliss.",seconds:5.5,quad:true,style:"roll",particles:"leaves"},
        "sniff-flowers":{glyph:"🌸",line:"Smells like spring and good decisions.",seconds:5.5,quad:true,style:"sniff",particles:"hearts"},
        "nap-under-tree":{glyph:"🌳",line:"Five more minutes under the tree…",seconds:7,quad:true,style:"nap",particles:"zzz"},
        "scratch-back":{glyph:"🌲",line:"Back scratch tree. Nature's best invention.",seconds:5.5,quad:true,style:"scratch",particles:"leaves"},
        "watch-tv":{glyph:"📺",line:"Netflix and chill, bear edition. Popcorn's mine.",seconds:9,quad:false,style:"tv",particles:"notes"},
        "itch-back":{glyph:"🧱",line:"Ooh, right there… screen edge back scratch. Relief!",seconds:6.5,quad:true,style:"itch",particles:"leaves"},
        "sing-bear-necessities":{glyph:"🎵",line:"The bear necessities of desktop life!",seconds:10,quad:false,style:"singbear",particles:"notes"},
        "sit-taskbar":{glyph:"🪑",line:"Sitting on the taskbar, legs dangling. Best seat in the house.",seconds:9,quad:false,style:"taskbar-sit",particles:"hearts"},
        "corner-lounge":{glyph:"🛋️",line:"Corner lounge: back against the screen edge, feet up on the taskbar.",seconds:10,quad:false,style:"corner-lounge",particles:"zzz"},
        "walk-perimeter":{glyph:"🧭",line:"Perimeter patrol: taskbar, up the edge, across the top, down the other side.",seconds:16,quad:true,style:"perimeter",particles:"sparkles"},
        "chase-laser-dot":{glyph:"🔴",line:"The red dot! It mocks me!",seconds:5.5,quad:true,style:"chase",particles:"sparkles"},
        "roll-in-snow":{glyph:"❄️",line:"Snow angel? Snow bear. Superior.",seconds:6,quad:true,style:"roll",particles:"snow"},
        "dig-snow-den":{glyph:"🏔️",line:"Building a den. Rent is snacks.",seconds:6,quad:true,style:"dig",particles:"snow"},
        "sniff-pizza":{glyph:"🍕",line:"I smell pizza. Investigation required.",seconds:5.5,quad:true,style:"sniff",particles:"hearts"},
        "chase-tail":{glyph:"🌀",line:"My tail started it!",seconds:5.5,quad:true,style:"roll",particles:"stars"},
        "shake-water-off":{glyph:"💦",line:"Shake shake shake… sorry, desktop.",seconds:5,quad:true,style:"scratch",particles:"bubbles"},
        "splash-puddle":{glyph:"🌧️",line:"Puddle quality control. Splash approved.",seconds:5.5,quad:true,style:"bounce",particles:"bubbles"},
        "stalk-desktop-mouse":{glyph:"🖱️",line:"Stalking the desktop mouse. Very stealthy.",seconds:6,quad:true,style:"sniff",particles:"sparkles"},
        "pounce-leaf":{glyph:"🍃",line:"Pounce! The leaf never stood a chance.",seconds:5,quad:true,style:"chase",particles:"leaves"},
        "zoomies":{glyph:"💨",line:"ZOOMIES! No thoughts, only speed!",seconds:6,quad:true,style:"chase",particles:"stars"},
        "bury-bone":{glyph:"🦴",line:"Burying this for future bear. He'll thank me.",seconds:6,quad:true,style:"dig",particles:"leaves"},
        "track-footprints":{glyph:"🐾",line:"Footprints… they lead to the snack drawer.",seconds:6,quad:true,style:"sniff",particles:"sparkles"},
        "bake-cookies":{glyph:"🍪",line:"Baking cookies. Quality control is my job.",seconds:6.5,quad:false,style:"fix",particles:"hearts"},
        "build-snowman":{glyph:"⛄",line:"He needs a carrot nose and a bowtie.",seconds:6.5,quad:false,style:"paint",particles:"snow"},
        "fly-kite":{glyph:"🪁",line:"Kite's up! Bear is not. Yet.",seconds:6,quad:false,style:"look",particles:"notes"},
        "ride-bicycle":{glyph:"🚲",line:"Tour de Desktop, bear division!",seconds:6,quad:false,style:"slide",particles:"sparkles"},
        "surf-wave":{glyph:"🏄",line:"Cowabunga, taskbar tide!",seconds:6,quad:false,style:"balance",particles:"bubbles"},
        "bowl-strike":{glyph:"🎳",line:"Strike! The pins feared me.",seconds:5.5,quad:false,style:"throw",particles:"stars"},
        "golf-putt":{glyph:"⛳",line:"Quiet please. Bear putting.",seconds:6,quad:false,style:"fix",particles:"sparkles"},
        "shadow-box":{glyph:"🥊",line:"Shadow boxing. Shadow is winning on points.",seconds:5.5,quad:false,style:"juggle",particles:"stars"},
        "breakdance":{glyph:"🕺",line:"Breakdance bear. Floor is lava-adjacent.",seconds:6,quad:false,style:"roll",particles:"notes"},
        "moonwalk-dance":{glyph:"🌙",line:"Moonwalking across your desktop.",seconds:6,quad:false,style:"slide",particles:"stars"},
        "do-laundry":{glyph:"🧺",line:"Laundry day. Fur everywhere, obviously.",seconds:6,quad:false,style:"wipe",particles:"bubbles"},
        "vacuum-dock":{glyph:"🧹",line:"Vacuuming crumbs from the dock.",seconds:6,quad:false,style:"rake",particles:"sparkles"},
        "code-review":{glyph:"💻",line:"Code review: needs more snacks, fewer bugs.",seconds:6.5,quad:false,style:"fix",particles:"sparkles"},
        "debug-code":{glyph:"🐛",line:"Found the bug. It was hiding in plain sight.",seconds:6.5,quad:false,style:"magic",particles:"stars"},
        "chess-move":{glyph:"♟️",line:"Checkmate in twelve. Trust the bear.",seconds:6,quad:false,style:"look",particles:"stars"},
        "read-comic":{glyph:"📚",line:"This comic has a bear hero. Finally.",seconds:6.5,quad:false,style:"sit",particles:"notes"},
        "play-piano":{glyph:"🎹",line:"Piano bear. Requests cost honey.",seconds:6.5,quad:false,style:"drum",particles:"notes"},
        "play-violin":{glyph:"🎻",line:"Tiny violin for tiny desktop dramas.",seconds:6,quad:false,style:"strum",particles:"notes"},
        "conduct-orchestra":{glyph:"🎼",line:"And… the icons crescendo!",seconds:6,quad:false,style:"magic",particles:"notes"},
        "photo-booth":{glyph:"📷",line:"Photo booth! Silly face, serious bear.",seconds:5.5,quad:false,style:"magic",particles:"sparkles"},
        "wrap-present":{glyph:"🎁",line:"Wrapping a present. No peeking, Erin.",seconds:6,quad:false,style:"fix",particles:"confetti"},
        "build-rocket":{glyph:"🛠️",line:"Building a rocket. Warranty void.",seconds:6.5,quad:false,style:"fix",particles:"stars"},
        "tell-fact":{glyph:"🧠",line:"Random fact incoming…",seconds:5,quad:false,style:"look",particles:"sparkles"},
        "fortune-cookie":{glyph:"🥠",line:"Fortune says: snacks are in your future.",seconds:5.5,quad:false,style:"eat",particles:"hearts"},
        "christmas":{glyph:"🎄",line:"Merry Christmas, Erin! Desk trio reporting for present duty! 🎅",seconds:12,quad:false,style:"christmas",particles:"snow"},
        "git-push":{glyph:"⬆️",line:"Pencil: pushing our commits up! Paperclip: you got this!",seconds:6,quad:false,style:"lift",particles:"stars"},
        "git-pull":{glyph:"⬇️",line:"Paper: pulling fresh changes down! Pencil: ooh, new stuff!",seconds:6,quad:false,style:"slide",particles:"sparkles"},
        "git-merge":{glyph:"💜",line:"Merge hug! Paperclip holds it all together.",seconds:6,quad:false,style:"magic",particles:"hearts"},
        "git-branch":{glyph:"🌱",line:"New branch sprouting! Tiny leaves, big dreams.",seconds:6,quad:false,style:"bounce",particles:"leaves"},
        "paper-roll":{glyph:"📜",line:"Paper: rolling up… and unrolling! Ta-da!",seconds:8,quad:false,style:"paper",particles:"sparkles"},
        "paper-airplane":{glyph:"✈️",line:"Paper: folding into an airplane — clear the runway!",seconds:11,quad:false,style:"paper",particles:"sparkles"},
        "origami-dove":{glyph:"🕊️",line:"Paper: folding… a dove! Peace, desktop.",seconds:9,quad:false,style:"paper",particles:"sparkles"},
        "origami-mantis":{glyph:"🦗",line:"Paper: folding… a mantis! Very still. Very sneaky.",seconds:9,quad:false,style:"paper",particles:"leaves"},
        "origami-showcase":{glyph:"🎎",line:"Paper: origami showcase — dove, mantis, crane, frog, boat, jet!",seconds:19,quad:false,style:"paper",particles:"confetti"}
    })
    // Returns the antic duration.
    // UI: character overlay canvas.
    function anticDuration(name) {
        if (anticInfo[name]) return anticInfo[name].seconds
        return {"knock-window":4.2,"climb-icon":5.5,"sit-clock":6,"chase-cursor":5,
                "push-notification":4.5,"wipe-screen":5,"peek-window":4.5,
                "ride-scrollbar":6,"dock-door":5.5}[name] || 4
    }
    // Returns the antic line.
    // UI: speech bubble.
    function anticLine(name) {
        return {"knock-window":"Knock knock! Anyone home? 🚪",
                "climb-icon":"Up we go… don't look down!",
                "sit-clock":"Just watching the time go by 🕐",
                "chase-cursor":"Gotcha! …almost. 🖱️",
                "push-notification":"There. Notification delivered. 🔔",
                "wipe-screen":"Squeaky clean! ✨",
                "peek-window":"Peek-a-boo! 👀",
                "ride-scrollbar":"Wheee! Scrolling in style!",
                "dock-door":"Secret door. Shhh. 🚪✨"}[name]
               || (anticInfo[name] ? anticInfo[name].line : "")
    }
    // ---- Jokes: bear/tech clean by default; dirty ass jokes only
    // when the product owner turns Adult humor ON in Settings (off by default).
    readonly property var cleanJokes: [["Why did the bear bring a ladder to the bar?", "He heard the drinks were on the house."], ["What do you call a bear with no teeth?", "A gummy bear."], ["Why did the computer go to the doctor?", "It had a virus and too many cookies."], ["What is a bear's favorite programming language?", "Paw-thon."], ["Why don't bears use smartphones in the woods?", "No signal, and the trees keep leaf-ing them on read."], ["What did the grizzly say to the picnic basket?", "You complete my lunch."], ["Why did the developer go broke?", "He used up all his cache."], ["What do bears call a fast computer?", "A grizzly-fast processor."], ["Why did the bear sit on the keyboard?", "He wanted to keep an eye on the mouse."], ["How does a bear start a letter?", "Honey, I'm home."], ["Why was the JavaScript developer sad?", "He didn't Node how to Express himself."], ["What is a polar bear's favorite snack?", "Ice cream, obviously. Extra chill."], ["Why did the bear cross the road?", "The chicken was on vacation and someone had to commit."], ["What do you call a bear in the rain?", "A drizzly bear."], ["Why don't skeletons fight each other?", "They don't have the guts."], ["What did one wall say to the other wall?", "I'll meet you at the corner."], ["Why did the scarecrow win an award?", "He was outstanding in his field."], ["What does a bear do when it rains?", "It gets wet. Bears are honest like that."], ["Why did the function break up with the loop?", "Too many cycles, no closure."], ["What is a bear's favorite type of music?", "Anything with a good bear-itone."], ["Why did the tomato blush?", "It saw the salad dressing."], ["What do you call cheese that isn't yours?", "Nacho cheese."], ["Why did the programmer quit his job?", "He didn't get arrays."], ["What did the ocean say to the beach?", "Nothing, it just waved."], ["Why do bears hibernate all winter?", "Because the Wi-Fi in the den is terrible."], ["What is a computer's favorite snack?", "Microchips."], ["Why did the bear wear a bowtie to dinner?", "He wanted to look bear-y formal."], ["How many programmers does it take to change a light bulb?", "None. That's a hardware problem."], ["What do you call a sleeping bull?", "A bulldozer."], ["Why did the cookie go to the doctor?", "It was feeling crumby."], ["What does a bear call his dad?", "Paw."], ["Why was the math book sad?", "Too many problems."], ["What did the bear say when he finished his honey?", "That was un-bear-lievably good."], ["Why don't programmers like nature?", "Too many bugs."], ["What do you call a bear who loves tech support?", "A help-desk grizzly. He fixes it by sitting on it."], ["Why did the bear bring a flashlight to bed?", "He wanted to read his honey-do list."], ["Why did the bear bring string to the picnic?", "To tie up loose ends."], ["What do bears wear to bed?", "Paw-jamas."], ["Why did the bear fail art class?", "He kept drawing outside the den."], ["What is a bear's favorite sandwich?", "Peanut butter and jellyfish."], ["Why did the grizzly go to school?", "To improve his bear-abulary."], ["What do you call a bear who sells socks?", "A grizzly merchant."], ["Why did the computer sneeze?", "It had too many open windows."], ["What did the keyboard say to the monitor?", "You look screen-tastic today."], ["Why do programmers prefer dark mode?", "Light attracts bugs."], ["What did the router say to the laptop?", "I feel a strong connection."], ["Why did the smartphone go to therapy?", "Too many notifications, not enough boundaries."], ["What do you call a fish with no eyes?", "A fsh."], ["Why did the cookie apply for a job?", "It wanted a batter future."], ["What did the left eye say to the right eye?", "Between us, something smells."], ["Why don't eggs tell jokes?", "They'd crack each other up."], ["What do you call a can opener that doesn't work?", "A can't opener."], ["Why did the bicycle fall over?", "It was two-tired."], ["What did the janitor say when he jumped out of the closet?", "Supplies!"], ["Why did the math teacher break up with the calculator?", "Too many problems, not enough spark."], ["What do you call a bear in a suit of armor?", "Sir Bearington."], ["Why did the bear bring a map to the forest?", "He didn't want to wing it."], ["What is a polar bear's favorite school subject?", "Ice-ology."], ["Why did the teddy bear say no to dessert?", "He was stuffed."], ["What do bears call a group of tourists?", "A buffet with cameras."], ["Why did the developer install a doorbell?", "For better entry points."], ["What did the cloud say to the server?", "I'm feeling a little overloaded."], ["Why did the password go to the gym?", "To become stronger."], ["What do you call a bug that writes poetry?", "A verse-atile insect."], ["Why did the bear sit by the fire?", "He wanted to be a little more bearable."], ["What did the honey say to the bee?", "Thanks for sticking around."], ["Why don't bears play hide and seek in the snow?", "They always leave a bear trail."], ["What do you call a bear with a compass?", "A bear-ing expert."], ["Why did the laptop bring sunglasses?", "Its future was too bright."], ["What did the USB stick say to the computer?", "I'm just trying to connect."], ["Why did the bear become a gardener?", "He had a green paw."], ["What do you call a bear who loves astronomy?", "Ursa Major fan."]]
    readonly property var adultJokes: [["Why did the bear blush at the picnic?", "He saw the honey pot with its lid off."], ["What did the grizzly say to his date?", "You're un-bear-ably sexy. Now where's dinner?"], ["Why don't bears wear underwear?", "Because going commando is a bear necessity."], ["What is a bear's idea of foreplay?", "Sniffing around and growling sweet nothings."], ["Why did the programmer's girlfriend leave him?", "He kept talking about his hard drive but never delivered."], ["What do you call a bear who talks dirty?", "A grizzly with a filthy mouth and clean paws."], ["Why did the bear get kicked out of the sauna?", "Too much bare bear."], ["How do bears flirt?", "They show off their bear bottoms and hope for the best."], ["Why did the laptop get turned on?", "Someone finally pressed all the right keys."], ["What did the honey jar say to the bear?", "Stop licking me like that in public."], ["Why is a bear like a bad boyfriend?", "He hibernates for months, then shows up hungry and horny."], ["What do you call a sexy bear in a bowtie?", "Dr. Useful on a Friday night."], ["Why did the bear bring whipped cream to bed?", "Dessert is a bear necessity too."], ["How does a bear ask for consent?", "Growl once for yes, twice for 'feed me first.'"], ["Why don't programmers last long?", "They finish, roll over, and go into sleep mode."], ["What did the mama bear say about the porridge?", "Too hot, too cold. Goldilocks had better taste in beds."], ["Why did the bear stare at the moon?", "He was mooning back. Bare ass and all."], ["What is a bear's favorite position?", "On all fours, obviously. He invented it."], ["Why did the keyboard get jealous?", "The mouse got all the touching."], ["What do bears call a one-night stand?", "A den-and-dash."], ["Why did the grizzly wear cologne?", "To smell less like a dirty ass bear and more like a date."], ["How do you know a bear is into you?", "He shares his honey and doesn't eat you. Romance."], ["Why did the developer name his dog Null?", "So when he calls him, nothing happens. Like his love life."], ["What did the bear say after a long winter?", "I'm up, I'm hungry, and somebody better be impressed."], ["Why don't bears do missionary?", "They prefer it bear-back."], ["What is a bear's pickup line?", "Nice den. Want to hibernate together?"], ["Why did the computer moan?", "Too many ports, not enough privacy."], ["What do you call a bear with a dirty mind?", "A grizzly little pervert. My kind of bear."], ["Why did the bear lick his lips at the campsite?", "The campers brought marshmallows and poor decisions."], ["How does a bear end a date?", "With a growl, a cuddle, and stealing your snacks."], ["Why did the bear bring candles to the den?", "Mood lighting. Romance is a bear necessity."], ["What did the grizzly whisper to the honey jar?", "You make me sticky in the best way."], ["Why don't bears use dating apps?", "Too many catfish, not enough salmon."], ["What is a bear's favorite pickup line?", "Is that honey, or are you just sweet?"], ["Why did the programmer blush at the keyboard?", "Someone typed all the right keys."], ["What do you call a bear in silk pajamas?", "Dangerously cuddly."], ["Why did the bear wink at the moon?", "He was feeling bare and bold."], ["What did the laptop say after midnight?", "Close my lid gently."], ["Why do bears make great lovers?", "They cuddle first and ask about snacks second."], ["What did the bowtie say to the bear?", "You clean up dirty."], ["Why did the grizzly bring strawberries to bed?", "Dessert first, hibernation later."], ["What do bears call pillow talk?", "Growls with subtitles."], ["Why did the developer keep a spare charger by the bed?", "For when things get intense."], ["What did the honey pot say to the spoon?", "Stop teasing and dive in."], ["Why is a bear's hug so dangerous?", "It starts wholesome and ends with snack theft."], ["What do you call a bear who flirts with campers?", "A smooth operator with claws."], ["Why did the bear put on cologne?", "Eau de sexy forest."], ["What did the keyboard say to the mouse?", "You always know where to click."], ["Why don't bears kiss and tell?", "The den has a strict privacy policy."], ["What is a grizzly's idea of a hot date?", "Warm den, cold drinks, no interruptions."], ["Why did the bear stare at the picnic blanket?", "He had plans for that blanket."], ["What did the server say to the client?", "You had me at request."], ["Why do bears love whipped cream?", "It makes everything feel like a celebration."], ["What did the bear say with a wink?", "I'm not just a pretty muzzle."]]
    // Returns the shuffled bag.
    function shuffledBag(items) {
        var bag = items.slice()
        for (var i = bag.length - 1; i > 0; i--) {
            var j = Math.floor(Math.random() * (i + 1))
            var tmp = bag[i]; bag[i] = bag[j]; bag[j] = tmp
        }
        return bag
    }
    // No-repeat shuffle bag: everything plays once before repeats,
    // and never the same thing twice in a row across reshuffles.
    function nextFromBag(bagName, items) {
        var bag = bagStore[bagName]
        if (!bag || bag.length === 0) {
            bag = shuffledBag(items)
            if (bag.length > 1 && bagLast[bagName] !== undefined
                && JSON.stringify(bag[0]) === JSON.stringify(bagLast[bagName]))
                bag.push(bag.shift())
        }
        var item = bag.shift()
        bagStore[bagName] = bag
        bagLast[bagName] = item
        // Keep the declared mirror properties in sync by name;
        // dynamic names (factBag_<cat>) live only in bagStore and
        // must never be assigned on root.
        if (bagName === "anticBag") anticBag = bag
        else if (bagName === "microBag") microBag = bag
        else if (bagName === "cleanJokeBag") cleanJokeBag = bag
        else if (bagName === "adultJokeBag") adultJokeBag = bag
        else if (bagName === "factCategoryBag") factCategoryBag = bag
        return item
    }
    // Tells the joke.
    // UI: speech bubble.
    function tellJoke(adult, speakIt) {
        if (adult && !adultHumor) return 0 // gated: Settings opt-in only
        var joke = adult ? nextFromBag("adultJokeBag", adultJokes)
                         : nextFromBag("cleanJokeBag", cleanJokes)
        play("talk")
        bubbleText = joke[0]; bubbleTimer.restart()
        if (speakIt !== false) Buddy.speak(joke[0])
        pendingPunchline = {text: joke[1], at: Date.now() / 1000 + 3.0,
                            speak: speakIt !== false, adult: !!adult}
        reportEvent("joke", adult ? "adult" : "clean")
        return 6.5
    }
    readonly property var randomFacts: {"bear": ["Bears can run up to about 35 miles per hour in short bursts.", "A grizzly bear's shoulder hump is mostly muscle for digging.", "Polar bears have black skin under their translucent-looking fur.", "Black bears can climb trees surprisingly well.", "Brown bears have an excellent sense of smell, far keener than a bloodhound's.", "Bears can stand upright to get a better view or smell.", "A bear's claws help it dig, climb, and tear into food sources.", "Giant pandas are bears, even though bamboo dominates their diet.", "Sun bears are the smallest bear species.", "Bears can lower their heart rate dramatically during winter sleep.", "Polar bear fur helps scatter light, which is why it can look white or yellowish.", "A group of bears is sometimes called a sleuth.", "Bears are plantigrade, meaning they walk with much of the foot on the ground.", "Cubs are born tiny compared with their mother.", "Bears can remember productive food places from year to year."], "tech": ["The first computer bug story famously involved a real moth found in a relay.", "QWERTY keyboards were arranged partly to reduce typewriter jams.", "The World Wide Web was invented by Tim Berners-Lee at CERN.", "A byte is usually eight bits.", "Linux began as Linus Torvalds' hobby operating-system kernel in 1991.", "The first video game console was the Magnavox Odyssey.", "Email existed before the World Wide Web became popular.", "USB stands for Universal Serial Bus.", "Wi-Fi is a brand name, not short for wireless fidelity.", "The first domain name registered was Symbolics.com.", "Git was created by Linus Torvalds for Linux kernel development.", "An SSD has no spinning platters, unlike a traditional hard drive.", "ASCII originally used seven bits per character.", "The @ symbol was used in email addresses by Ray Tomlinson.", "Open-source software can be studied and modified under its licence terms."], "space": ["Neutron stars are so dense that a teaspoon of one would weigh billions of tons.", "Venus spins backwards compared with most planets.", "Jupiter's Great Red Spot is a giant storm larger than Earth.", "The Moon is slowly drifting away from Earth.", "Saturn would float in a big enough bathtub because its average density is low.", "Light from the Sun takes about eight minutes to reach Earth.", "Olympus Mons on Mars is one of the tallest volcanoes known.", "There are more stars in the universe than grains of sand on Earth's beaches, by many estimates.", "The International Space Station orbits Earth roughly every 90 minutes.", "A day on Venus lasts longer than its year.", "Mercury has water ice in permanently shadowed polar craters.", "The Milky Way is a barred spiral galaxy.", "Black holes can distort time near their event horizons.", "Europa, a moon of Jupiter, likely hides a salty ocean under ice.", "The footprints left on the Moon could remain for a very long time because there is little weather there."], "nature": ["Octopuses have three hearts.", "Sea otters hold hands while sleeping so they do not drift apart.", "Honey never spoils when stored properly; archaeologists have found edible ancient honey.", "Bananas are berries botanically, while strawberries are not.", "Trees can communicate through fungal networks in the soil.", "A group of flamingos is called a flamboyance.", "Sharks existed before trees.", "Some turtles can breathe through their rear ends.", "Sunflowers can help remove toxins from soil.", "Cows have best friends and can get stressed when separated.", "Sea stars have no brain or blood.", "The fingerprints of a koala are remarkably similar to human fingerprints.", "Axolotls can regenerate parts of their heart and brain.", "Peanuts are legumes, not true nuts.", "Rain has a smell called petrichor, caused partly by plant oils and soil bacteria."]}
    // Tells the fact.
    // UI: speech bubble.
    function tellFact(category, speakIt) {
        var cats = Object.keys(randomFacts)
        var cat = cats.indexOf(category) >= 0 ? category
                : nextFromBag("factCategoryBag", cats)
        var fact = nextFromBag("factBag_" + cat, randomFacts[cat])
        play("think")
        var text = "🧠 Random " + cat + " fact: " + fact
        bubbleText = text; bubbleTimer.restart()
        if (speakIt !== false) Buddy.speak(text)
        reportEvent("fact", cat)
        return 7
    }
    // ---- AI control: where he walks + what he does (connector API)
    // UI: companion API state shown in the right-click panel.
    function reportEvent(kind, detail) {
        try { Buddy.reportEvent(JSON.stringify(
            {type: kind, detail: detail || "", anim: anim, seq: seq,
             x: Math.round(buddy.x), y: Math.round(buddy.y)})) } catch (e) {}
    }
    // Reports the state.
    // UI: companion API state shown in the right-click panel.
    function reportState() {
        try { Buddy.reportState(JSON.stringify({
            character: character, perch: perch, anim: anim, seq: seq,
            seqPhase: seqPhase, x: Math.round(buddy.x),
            y: Math.round(buddy.y), facing: facing, mood: mood,
            energy: Math.round(energy * 100) / 100,
            screen: {width: width, height: height},
            size: buddySize, listening: listening,
            destruction: destruction, weapon: weapon, swarms: swarms.length,
            decals: decals.length, carnage: carnage, carnageScore: carnageScore,
            game: gameKind, gameTurn: gameTurn, gameRound: gameRound,
            gameScoreErin: gameScoreErin, gameScoreBuddy: gameScoreBuddy,
            gameShotsLeft: gameShotsLeft, gameOver: gameOver,
            gameWind: Math.round(gameWind * 10) / 10,
            jengaPulled: jengaPulled, jengaToppled: jengaToppled,
            jigsawMoves: jigsawMoves,
            jigsawPlaced: jigsawTiles.filter(function(t){return t.locked}).length,
            carnageBest: carnageBest, snapshot: snapshotSource !== "",
            adultHumor: adultHumor,
            jokesEnabled: jokesEnabled, factsEnabled: factsEnabled,
            factMinutes: factMinutes, autonomous: autonomous,
            follow: followUntil > Date.now() / 1000 ? followTarget : "",
            moveTarget: moveTarget ? moveTarget.label : "",
            queue: {name: queueName, paused: queuePaused,
                    current: currentStep ? currentStep.type : "",
                    pending: scriptQueue.length, stepsDone: stepsDone}
        })) } catch (e) {}
    }
    // Clamps the x coordinate.
    // UI: character placement on the desktop overlay.
    function clampX(x) { return Math.max(8, Math.min(width - buddySize - 8, x)) }
    // Clamps the y coordinate.
    // UI: character placement on the desktop overlay.
    function clampY(y) { return Math.max(8, Math.min(height - buddySize - 8, y)) }
    // Resolves the target.
    // UI: snapshot game overlay.
    function resolveTarget(step) {
        var t = step.target || ""
        var icons = {}
        try { icons = JSON.parse(Buddy.desktopIconsJson(width, height, dockHeight)) } catch (e) {}
        if (t === "left") return {x: 30, y: groundY(), label: "left"}
        if (t === "right") return {x: width - buddySize - 30, y: groundY(), label: "right"}
        if (t === "center") return {x: width / 2 - buddySize / 2, y: groundY(), label: "center"}
        if (t === "dock" || t === "dock-top")
            return {x: buddy.x, y: height - dockHeight - buddySize + 14, label: "dock"}
        if (t === "floor") return {x: buddy.x, y: height - buddySize - 6, label: "floor"}
        if (t === "trash" && icons.trash)
            return {x: icons.trash.x - buddySize - 30, y: groundY(), label: "trash"}
        if (t === "text" && icons.text)
            return {x: icons.text.x - buddySize - 30, y: groundY(), label: "text"}
        if (t === "random") return {x: 30 + Math.random() * (width - buddySize - 60),
                                     y: groundY(), label: "random"}
        if (t === "cursor") {
            var cp = {x: width * 0.6, y: groundY()}
            try { cp = JSON.parse(Buddy.cursorPosJson()) } catch (e) {}
            return {x: cp.x - buddySize / 2, y: groundY(), label: "cursor"}
        }
        return {x: step.x !== undefined ? step.x : buddy.x,
                y: step.y !== undefined ? step.y : groundY(),
                label: t || "point"}
    }
    // Starts the move.
    // UI: character placement on the desktop overlay.
    function startMove(step) {
        if (dragging) return false
        var dest = resolveTarget(step)
        seq = ""; seqPhase = ""; customAnim = null; airborne = false
        if (step.y !== undefined || step.target === "dock"
            || step.target === "dock-top" || step.target === "floor")
            perch = "free"
        moveTarget = {x: clampX(dest.x), y: clampY(dest.y),
                      speed: Math.max(30, Math.min(420,
                          step.speed || (step.type === "runTo" ? 210 : 105))),
                      run: step.type === "runTo" || step.run === true,
                      label: dest.label}
        moveArrived = false
        anim = moveTarget.run ? "run" : "walk"; animT = 0
        reportEvent("move-start", dest.label)
        return true
    }
    // Stops the control.
    // UI: character placement on the desktop overlay.
    function stopControl(clearQueue) {
        moveTarget = null; followUntil = 0; followTarget = ""
        if (clearQueue) { scriptQueue = []; currentStep = null; queueName = "" }
        if (seq) { seq = ""; seqPhase = ""; sceneCanvas.requestPaint() }
        play("idle"); reportEvent("stop", clearQueue ? "queue cleared" : "")
    }
    // Returns the animation seconds.
    // UI: character overlay canvas.
    function animSeconds(name) {
        return {"wave":2.2,"dance":5,"celebrate":4,"sleep":8,"talk":3,
                "think":3.5,"type":4,"jump":1.6,"spin":2.4,"bow":2,
                "shrug":2,"clap":3,"peek":2.6,"sit":5,"laugh":2.6,
                "love":3,"angry":2.4,"surprised":1.8,"yawn":2.6,
                "stretch":3,"stumble":1.8,"hide":3,"point":2.2,
                "listen":3,"idle":2,"walk":3,"run":3}[name] || 3
    }
    // Enqueues the script.
    // UI: character overlay canvas.
    function enqueueScript(steps, replace, name) {
        if (replace) { scriptQueue = []; currentStep = null
                       moveTarget = null; followUntil = 0; seq = ""; seqPhase = "" }
        for (var i = 0; i < steps.length; i++) scriptQueue.push(steps[i])
        if (name) queueName = name
        queuePaused = false
        reportEvent("script-queued", (name || "") + " +" + steps.length)
        if (!currentStep) runNextStep()
        reportState()
    }
    // Runs the next step.
    // UI: character overlay canvas.
    function runNextStep() {
        currentStep = scriptQueue.length ? scriptQueue.shift() : null
        stepT = 0; stepSeconds = 0
        if (!currentStep) { queueName = ""; reportEvent("script-done", "")
                            reportState(); return }
        var st = currentStep
        reportEvent("step-start", st.type)
        if (st.type === "say") {
            say(st.text || "", st.animation || "talk")
            if (st.speak !== false && st.text) Buddy.speak(st.text)
            stepSeconds = st.seconds || Math.min(9, 1.4 + (st.text || "").length / 13)
        } else if (st.type === "animate" || st.type === "emote") {
            play(st.animation || st.emote || "wave")
            stepSeconds = st.seconds || animSeconds(st.animation || "")
        } else if (st.type === "antic") {
            play(st.antic || "trash-basketball")
            stepSeconds = st.seconds || 30 // ends when seq clears
        } else if (st.type === "walkTo" || st.type === "moveTo"
                   || st.type === "runTo") {
            startMove(st); stepSeconds = st.seconds || 45
        } else if (st.type === "follow") {
            followTarget = st.target || "cursor"
            followUntil = Date.now() / 1000 + (st.seconds || 20)
            stepSeconds = st.seconds || 20
        } else if (st.type === "patrol") {
            var pts = st.points || [{target: "left"}, {target: "right"}]
            var expanded = []
            for (var pi = 0; pi < pts.length; pi++) {
                var pt = pts[pi]
                expanded.push({type: st.run ? "runTo" : "walkTo",
                               x: pt.x, y: pt.y, target: pt.target,
                               speed: st.speed})
                if (st.pauseSeconds)
                    expanded.push({type: "wait", seconds: st.pauseSeconds})
            }
            scriptQueue = expanded.concat(scriptQueue)
            stepSeconds = 0.05
        } else if (st.type === "wait") {
            play(st.animation || "idle"); stepSeconds = st.seconds || 2
        } else if (st.type === "weather") {
            play(st.mode || "confetti-rain"); stepSeconds = st.seconds || 4
        } else if (st.type === "joke") {
            stepSeconds = tellJoke(st.adult === true, st.speak !== false) || 0.2
        } else if (st.type === "fact") {
            stepSeconds = tellFact(st.category || "", st.speak !== false) || 0.2
        } else if (st.type === "face") {
            facing = st.facing === -1 ? -1 : 1; stepSeconds = 0.4
        } else if (st.type === "jump") {
            vy = -620; vx = facing * 60; airborne = true; play("jump")
            stepSeconds = 1.6
        } else if (st.type === "stop") {
            stopControl(false); stepSeconds = 0.2
        } else stepSeconds = 0.2
        reportState()
    }
    // Finishes the step.
    function finishStep() {
        if (currentStep) reportEvent("step-done", currentStep.type)
        stepsDone++; currentStep = null; runNextStep()
    }
    // Updates the control.
    // UI: character placement on the desktop overlay.
    function updateControl(dt) {
        var now = Date.now() / 1000
        if (pendingPunchline && now >= pendingPunchline.at) {
            var pl = pendingPunchline; pendingPunchline = null
            bubbleText = pl.text; bubbleTimer.restart()
            if (pl.speak) Buddy.speak(pl.text)
            play("laugh"); spawnParticles("stars", 14)
        }
        // follow the real cursor (or stay near a named spot)
        if (followUntil > now && !dragging && !airborne) {
            var dest = resolveTarget({target: followTarget})
            var fdx = clampX(dest.x) - buddy.x
            if (Math.abs(fdx) > 95) {
                facing = fdx >= 0 ? 1 : -1
                anim = Math.abs(fdx) > 420 ? "run" : "walk"
                buddy.x += Math.sign(fdx) * Math.min(Math.abs(fdx),
                    (anim === "run" ? 205 : 112) * dt)
            } else if (anim === "walk" || anim === "run") play("sit")
        } else if (followUntil && followUntil <= now) {
            followUntil = 0; followTarget = ""; reportEvent("follow-done", "")
        }
        // walk/run to an AI-chosen point, paws on the ground
        if (moveTarget && !dragging && !airborne) {
            var dx = moveTarget.x - buddy.x, dy = moveTarget.y - buddy.y
            var dist = Math.sqrt(dx * dx + dy * dy)
            if (dist < 6) {
                buddy.x = moveTarget.x; buddy.y = moveTarget.y
                moveTarget = null; moveArrived = true
                play("idle"); reportEvent("move-arrived", "")
            } else {
                facing = dx >= 0 ? 1 : -1
                anim = moveTarget.run ? "run" : "walk"
                var stepLen = Math.min(dist, moveTarget.speed * dt)
                buddy.x += dx / dist * stepLen
                buddy.y += dy / dist * stepLen
            }
        }
        if (currentStep && !queuePaused) {
            stepT += dt
            var done = stepT >= stepSeconds
            if (currentStep.type === "antic" && stepT > 0.6 && !seq) done = true
            if ((currentStep.type === "walkTo" || currentStep.type === "moveTo"
                 || currentStep.type === "runTo") && moveArrived) done = true
            if (done) finishStep()
        }
    }
    // Handles seq say.
    // UI: speech bubble.
    function seqSay(text) {
        bubbleText = text; bubbleTimer.restart(); Buddy.speak(text)
    }
    // Starts the sequence.
    // UI: character overlay canvas.
    function startSequence(name) {
        if (dragging) return // never steal an active drag
        var icons = {}
        try { icons = JSON.parse(Buddy.desktopIconsJson(width, height, dockHeight)) } catch (e) {}
        seqIcon = name === "trash-basketball" ? icons.trash : icons.text
        if (!seqIcon) seqIcon = name === "trash-basketball"
            ? {kind:"trash", source:"staged", x:width-90, y:height-dockHeight/2, label:"Trash"}
            : {kind:"text", source:"staged", x:150, y:height-dockHeight/2, label:"notes.txt"}
        // GUI antics: staged GUI props at believable desktop spots
        // (real cursor for chase-cursor; clock/door/scrollbar on the dock).
        var dockCy = height - dockHeight/2
        if (name === "knock-window" || name === "peek-window")
            seqIcon = {kind:"window", source:"staged", x:width*0.64, y:height-dockHeight-150, label:"window"}
        else if (name === "climb-icon")
            seqIcon = icons.text && icons.text.source !== "staged" ? icons.text
                : {kind:"text", source:"staged", x:width*0.3, y:dockCy, label:"notes.txt"}
        else if (name === "sit-clock")
            seqIcon = {kind:"clock", source:"staged", x:width-150, y:dockCy, label:"clock"}
        else if (name === "chase-cursor") {
            var cp = {x:width*0.6, y:dockCy}
            try { cp = JSON.parse(Buddy.cursorPosJson()) } catch (e) {}
            seqIcon = {kind:"cursor", source:"real", x:cp.x, y:cp.y, label:"cursor"}
        }
        else if (name === "push-notification")
            seqIcon = {kind:"notification", source:"staged", x:width-230, y:height-dockHeight-120, label:"notification"}
        else if (name === "wipe-screen")
            seqIcon = {kind:"smudge", source:"staged", x:width*0.45, y:height-dockHeight-170, label:"smudge"}
        else if (name === "ride-scrollbar")
            seqIcon = {kind:"scrollbar", source:"staged", x:width-46, y:height-dockHeight-190, label:"scrollbar"}
        else if (name === "dock-door")
            seqIcon = {kind:"door", source:"staged", x:width*0.52, y:dockCy, label:"door"}
        else if (name === "itch-back")
            // nearest side edge of the screen is his scratching post
            seqIcon = {kind:"edge", source:"staged",
                       x:buddy.x + buddySize / 2 < width / 2 ? 6 : width - 6,
                       y:dockCy, label:"screen edge"}
        else if (name === "sit-taskbar")
            seqIcon = {kind:"taskbar", source:"staged",
                       x:width * (0.25 + Math.random() * 0.5),
                       y:height - dockHeight, label:"taskbar top"}
        else if (name === "corner-lounge") {
            // either edge: lounge in whichever bottom corner is nearer
            loungeSide = buddy.x + buddySize / 2 < width / 2 ? -1 : 1
            seqIcon = {kind:"corner", source:"staged",
                       x:loungeSide < 0 ? 0 : width, y:height - dockHeight,
                       label:loungeSide < 0 ? "left corner" : "right corner"}
        }
        else if (name === "walk-perimeter")
            seqIcon = {kind:"perimeter", source:"staged",
                       x:buddy.x + buddySize / 2, y:height - dockHeight,
                       label:"screen perimeter"}
        else if (anticInfo[name])
            seqIcon = {kind:"antic", source:"staged",
                       x:width * (0.22 + Math.random() * 0.56), y:dockCy,
                       label:name}
        seq = name; seqPhase = "walk"; seqT = 0; anim = name; animT = 0
        customAnim = null; airborne = false; dragging = false
        seqSaidShoot = false; seqSaidScore = false; singVerse = -1; paperVerse = -1
        // Stand beside the icon on the dock top / taskbar, facing it.
        var gap = buddySize * 0.95
        seqStandX = seqIcon.x > buddy.x + buddySize/2
            ? seqIcon.x - gap - buddySize/2 : seqIcon.x + gap - buddySize/2
        seqStandX = Math.max(8, Math.min(width - buddySize - 8, seqStandX))
        if (name === "itch-back")
            seqStandX = seqIcon.x < width / 2 ? 10 : width - buddySize - 10
        if (name === "sit-taskbar" || name === "walk-perimeter")
            seqStandX = Math.max(8, Math.min(width - buddySize - 8,
                                             seqIcon.x - buddySize / 2))
        if (name === "corner-lounge")
            seqStandX = loungeSide < 0 ? 8 : width - buddySize - 8
        facing = seqIcon.x >= buddy.x + buddySize/2 ? 1 : -1
        sceneCanvas.requestPaint()
    }
    // Ends the sequence.
    // UI: character overlay canvas.
    function endSequence(next) {
        seq = ""; seqPhase = ""; sceneCanvas.requestPaint(); play(next || "idle")
    }
    // Updates the sequence.
    // UI: character overlay canvas.
    function updateSequence(dt) {
        if (!seq) return
        seqT += dt
        if (seqPhase === "walk") {
            if (seq === "chase-cursor") { // live cursor, he really chases it
                try { var cp2 = JSON.parse(Buddy.cursorPosJson())
                      seqIcon.x = cp2.x; seqIcon.y = cp2.y
                      seqStandX = Math.max(8, Math.min(width-buddySize-8, cp2.x-buddySize/2))
                } catch (e) {}
            }
            var dx = seqStandX - buddy.x
            facing = dx >= 0 ? 1 : -1
            if (Math.abs(dx) < 5) {
                buddy.x = seqStandX
                facing = seq === "corner-lounge" ? -loungeSide
                       : seqIcon.x >= buddy.x + buddySize/2 ? 1 : -1
                seqPhase = seq === "trash-basketball" ? "notice"
                         : seq === "read-paper" ? "pull" : "action"; seqT = 0
                if (seqPhase === "notice") seqSay("Ooh — the trash can! 🏀")
                if (seqPhase === "action" && anticLine(seq)) seqSay(anticLine(seq))
            } else buddy.x += Math.sign(dx) * Math.min(Math.abs(dx), 125 * dt)
            return
        }
        if (seq === "trash-basketball") {
            if (seqPhase === "notice" && seqT > 1.0) { seqPhase = "dribble"; seqT = 0 }
            else if (seqPhase === "dribble" && seqT > 1.7) {
                seqPhase = "shoot"; seqT = 0
                if (!seqSaidShoot) { seqSaidShoot = true; seqSay("He shoots…") }
            } else if (seqPhase === "shoot" && seqT > 1.15) {
                seqPhase = "score"; seqT = 0
                spawnParticles("confetti", 34); startWeather("confetti", 6)
                if (!seqSaidScore) { seqSaidScore = true; seqSay("He scores! 🏀🎉") }
            } else if (seqPhase === "score" && seqT > 2.4) endSequence("celebrate")
        } else if (seq !== "read-paper") { // GUI antics: timed action
            // vertical antics move the buddy himself
            var gy2 = groundY()
            var info = anticInfo[seq]
            if (info && seqT < 0.05) spawnParticles(info.particles, 16)
            if (seq === "itch-back" && seqPhase === "action") {
                // rub his back up/down + side to side against the edge
                buddy.x = seqStandX + Math.sin(seqT * 7.5) * 7
                buddy.y = gy2 - Math.abs(Math.sin(seqT * 3.8)) * 16
                if (seqT > anticDuration(seq) - 1.6 && !seqSaidScore) {
                    seqSaidScore = true; seqSay("Ahhh… that's the spot. 😌")
                }
            }
            if (seq === "sing-bear-necessities" && seqPhase === "action") {
                // Original desktop-bear verses (inspired by the title
                // phrase only; no copyrighted lyrics reproduced).
                var verse = Math.floor(seqT / 2.5)
                if (verse !== (root.singVerse || 0)) {
                    root.singVerse = verse
                    var lines = ["🎵 The bear necessities of desktop life…",
                        "🎵 A honey pot, a cozy dock, a nap at night…",
                        "🎵 Scratch my back and let the icons glow…",
                        "🎵 That's all a desktop bear needs to know! 🎶"]
                    if (lines[verse]) seqSay(lines[verse])
                }
                if (seqT % 0.9 < 0.05) spawnParticles("notes", 5)
            }
            if ((seq === "sit-taskbar" || seq === "corner-lounge")
                    && seqPhase === "action") {
                // settle onto the taskbar top; corner = back to either
                // side edge, feet stretched along the taskbar top
                buddy.x = seqStandX
                buddy.y += (taskbarSitY() - buddy.y) * Math.min(1, dt * 6)
                facing = seq === "corner-lounge" ? -loungeSide : facing
            }
            if (seq === "walk-perimeter" && seqPhase === "action") {
                // walk the whole screen perimeter on all fours:
                // taskbar top -> up right edge -> across top ->
                // down left edge -> back along the taskbar
                var px0 = 8, px1 = width - buddySize - 8
                var py0 = 14, py1 = height - dockHeight - buddySize + 14
                var pw = Math.max(1, px1 - px0), ph2 = Math.max(1, py1 - py0)
                var per = 2 * (pw + ph2)
                var startD = Math.max(0, Math.min(pw, seqStandX - px0))
                var d = (startD + (seqT / anticDuration(seq)) * per) % per
                if (d < pw) { buddy.x = px0 + d; buddy.y = py1
                    facing = 1; perimeterLean = 0 }
                else if (d < pw + ph2) { buddy.x = px1
                    buddy.y = py1 - (d - pw); facing = 1
                    perimeterLean = -Math.PI / 2 }
                else if (d < 2 * pw + ph2) {
                    buddy.x = px1 - (d - pw - ph2); buddy.y = py0
                    facing = -1; perimeterLean = Math.PI }
                else { buddy.x = px0
                    buddy.y = py0 + (d - 2 * pw - ph2); facing = -1
                    perimeterLean = Math.PI / 2 }
            }
            if (seq === "christmas" && seqPhase === "action") {
                if (seqT < 0.05) startWeather("snow", anticDuration(seq) + 4)
                var xverse = Math.floor(seqT / 3)
                if (xverse !== (root.singVerse || 0)) {
                    root.singVerse = xverse
                    var xlines = ["🎄 Decorating the desktop tree…",
                        "🎁 Presents under the tree — no peeking, Erin!",
                        "❄️ Snow over me!",
                        "🎅 Merry Christmas, Erin! Ho ho ho!"]
                    if (xlines[xverse]) seqSay(xlines[xverse])
                }
                if (seqT % 1.1 < 0.05) spawnParticles("sparkles", 6)
                buddy.x = seqStandX + Math.sin(seqT * 1.6) * 34
            }
            if ((seq === "origami-showcase" || seq === "paper-airplane"
                 || seq === "paper-roll") && seqPhase === "action") {
                var pseg = seq === "origami-showcase" ? Math.floor(seqT / 3.2)
                         : seq === "paper-airplane" ? (seqT < 2 ? 0 : seqT < 8.5 ? 1 : 2)
                         : (seqT < 2.2 ? 0 : seqT < 4.8 ? 1 : 2)
                if (pseg !== paperVerse) { paperVerse = pseg
                    var plines = seq === "origami-showcase"
                        ? ["🕊️ Origami dove!", "🦗 Origami mantis!",
                           "🦢 Origami crane!", "🐸 Origami frog — boing!",
                           "⛵ Origami boat — smooth sailing!",
                           "🛩️ Origami jet — complex folds!"]
                        : seq === "paper-airplane"
                        ? ["✈️ Folding my wings…", "✈️ Wheee! Flying around the desktop!",
                           "🛬 Landing… and unfolding. Phew!"]
                        : ["📜 Rolling up…", "📜 I'm a scroll now!",
                           "📄 …and unrolling! Ta-da!"]
                    if (plines[pseg]) seqSay(plines[pseg]) }
                if (seqT % 0.8 < 0.05) spawnParticles("sparkles", 4)
            }
            if (seq === "tell-fact" && seqT < 0.05 && factsEnabled) tellFact("", true)
                if (seq === "tell-joke" && seqT < 0.05 && jokesEnabled)
                tellJoke(adultHumor && Math.random() < 0.5, true)
            if (info && (info.style === "bounce" || info.style === "rocket"))
                buddy.y = gy2 - Math.abs(Math.sin(seqT * 4.2)) *
                          (info.style === "rocket" ? 210 : 85)
            else if (info && info.style === "slide")
                buddy.x = seqStandX + Math.sin(seqT * 1.5) * 130
            else if (info && info.style === "chase")
                buddy.x = seqStandX + Math.sin(seqT * 2.1) * 105
            else if (info && info.style === "roll")
                buddy.x = seqStandX + Math.sin(seqT * 1.8) * 70
            if (seq === "climb-icon")
                buddy.y = gy2 - Math.sin(Math.min(1, seqT/anticDuration(seq))*Math.PI) * 120
            else if (seq === "ride-scrollbar")
                buddy.y = gy2 - (0.5 - 0.5*Math.cos(seqT/anticDuration(seq)*Math.PI*2)) * 190
            else if (seq === "sit-clock")
                buddy.y = gy2 - 26
            if (seqT > anticDuration(seq)) { buddy.y = gy2; perimeterLean = 0
                endSequence(seq === "christmas" ? "celebrate"
                            : seq === "tell-joke" ? "laugh"
                            : (seq === "sit-taskbar" || seq === "corner-lounge")
                              ? "sit" : "wave") }
        } else { // read-paper
            if (seqPhase === "pull" && seqT > 1.3) { seqPhase = "unfold"; seqT = 0 }
            else if (seqPhase === "unfold" && seqT > 1.1) {
                seqPhase = "read"; seqT = 0; seqSay("Hmm, interesting… 📄")
            } else if (seqPhase === "read" && seqT > 6.5) { seqPhase = "fold"; seqT = 0 }
            else if (seqPhase === "fold" && seqT > 1.0) endSequence("wave")
        }
    }
    // Plays the custom.
    // UI: character overlay canvas.
    function playCustom(def) {
        customAnim = def; anim = "custom:" + def.name; animT = 0
        customFiredUpTo = -1
        customLoopsLeft = def.loop === true ? -1 : (typeof def.loop === "number" ? def.loop - 1 : 0)
        canvas.requestPaint()
    }
    // Returns the eased value for the given animation progress.
    function easeVal(name, x) {
        x = Math.max(0, Math.min(1, x))
        if (name === "linear") return x
        if (name === "step") return x < 1 ? 0 : 1
        if (name === "easeIn") return x*x
        if (name === "easeOut") return 1-(1-x)*(1-x)
        if (name === "bounce") {
            if (x < 1/2.75) return 7.5625*x*x
            if (x < 2/2.75) { x -= 1.5/2.75; return 7.5625*x*x + .75 }
            if (x < 2.5/2.75) { x -= 2.25/2.75; return 7.5625*x*x + .9375 }
            x -= 2.625/2.75; return 7.5625*x*x + .984375
        }
        if (name === "elastic")
            return x === 0 ? 0 : x === 1 ? 1 :
                Math.pow(2,-10*x)*Math.sin((x*10-0.75)*(2*Math.PI/3)) + 1
        return x*x*(3-2*x) // easeInOut
    }
    // Interpolated pose at animT, defaults filled (mirrors tools/animdsl.py)
    // UI: character overlay canvas.
    function sampleCustom() {
        var pose = {body:{x:0,y:0,z:0,rotate:0,rotateX:0,rotateY:0,rotateZ:0,
                          scaleX:1,scaleY:1,scaleZ:1,squash:1},
                    head:{x:0,y:0,z:0,rotate:0,rotateX:0,rotateY:0,rotateZ:0},
                    armL:{rotate:.25,rotateX:0,rotateY:0,rotateZ:.25},
                    armR:{rotate:-.25,rotateX:0,rotateY:0,rotateZ:-.25},
                    legL:{rotate:0,rotateX:0,rotateY:0,rotateZ:0},
                    legR:{rotate:0,rotateX:0,rotateY:0,rotateZ:0},
                    earL:{rotate:0,rotateX:0,rotateY:0,rotateZ:0},
                    earR:{rotate:0,rotateX:0,rotateY:0,rotateZ:0},
                    eyes:{open:1,lookX:0,lookY:0,shape:"normal"}, mouth:{shape:"smile"}}
        // rotate is the 2D name for rotateZ; normalize keyframes once
        if (customAnim) for (var ni = 0; ni < customAnim.keyframes.length; ni++) {
            var np = customAnim.keyframes[ni].pose || {}
            for (var part2 in np)
                if (np[part2] && typeof np[part2] === "object"
                    && np[part2].rotate !== undefined && np[part2].rotateZ === undefined)
                    np[part2].rotateZ = np[part2].rotate
        }
        if (!customAnim) return pose
        var kfs = customAnim.keyframes, a = kfs[0], b = kfs[0], frac = 1
        if (animT >= kfs[kfs.length-1].t) { a = b = kfs[kfs.length-1] }
        else for (var i = 0; i + 1 < kfs.length; i++)
            if (animT >= kfs[i].t && animT <= kfs[i+1].t) {
                a = kfs[i]; b = kfs[i+1]
                frac = easeVal(b.ease || "easeInOut",
                               (animT - a.t) / Math.max(0.0001, b.t - a.t))
                break
            }
        var parts = ["body","head","armL","armR","legL","legR","earL","earR","eyes"]
        for (var pi = 0; pi < parts.length; pi++) {
            var part = parts[pi]
            for (var f in pose[part]) {
                if (f === "shape") continue
                var va = (a.pose && a.pose[part] && a.pose[part][f] !== undefined)
                         ? a.pose[part][f] : pose[part][f]
                var vb = (b.pose && b.pose[part] && b.pose[part][f] !== undefined)
                         ? b.pose[part][f] : va
                pose[part][f] = va + (vb - va) * frac
            }
        }
        var ms = (b.pose && b.pose.mouth && b.pose.mouth.shape) ||
                 (a.pose && a.pose.mouth && a.pose.mouth.shape)
        if (ms) pose.mouth.shape = ms
        var es = (b.pose && b.pose.eyes && b.pose.eyes.shape) ||
                 (a.pose && a.pose.eyes && a.pose.eyes.shape)
        if (es) pose.eyes.shape = es
        return pose
    }
    // Spawns particles.
    function spawnParticles(type, count) {
        var glyphs = {stars:"★",hearts:"♥",notes:"♪",confetti:"▬",sparkles:"✦",
                      zzz:"z",bubbles:"○",leaves:"🍂",snow:"❄"}
        for (var i = 0; i < count && particles.length < 56; i++)
            particles.push({x:(Math.random()-0.5)*90, y:-95-Math.random()*35,
                vx:(Math.random()-0.5)*90, vy:-35-Math.random()*75,
                life:0, max:1.4+Math.random()*1.2, glyph:glyphs[type] || "✦",
                size:11+Math.random()*13, rot:(Math.random()-0.5)*2})
    }
    // Fires the keyframe.
    // UI: talk controls and speech bubble.
    function fireKeyframe(kf) {
        if (kf.facing) facing = kf.facing
        if (kf.emote) { emoteText = kf.emote; emoteT = 0 }
        if (kf.particles) spawnParticles(kf.particles.type, kf.particles.count || 12)
        if (kf.say) {
            bubbleText = kf.say; bubbleTimer.restart()
            if (kf.speak !== false) Buddy.speak(kf.say)
        }
    }
    // Saves the configuration.
    // UI: settings section of the right-click panel.
    function saveCfg() {
        cfg.character = character; cfg.perch = perch; cfg.dockHeight = dockHeight
        cfg.trioAll = trioAll; cfg.soloCharacter = soloCharacter
        cfg.size = buddySize; cfg.wander = wander; cfg.renderMode = renderMode
        cfg.sequencesEnabled = sequencesEnabled
        cfg.autonomous = autonomous; cfg.jokesEnabled = jokesEnabled
        cfg.adultHumor = adultHumor; cfg.jokeMinutes = jokeMinutes
        cfg.factsEnabled = factsEnabled; cfg.factMinutes = factMinutes
        cfg.anticSeconds = anticSeconds
        cfg.micShortcut = micShortcut; cfg.micMode = micMode
        cfg.micSeconds = micSeconds
        cfg.carnageInvites = carnageInvites
        cfg.carnageInviteMinutes = carnageInviteMinutes
        cfg.carnageBest = carnageBest
        cfg.dartsBest = dartsBest; cfg.archeryBest = archeryBest
        cfg.jengaBest = jengaBest; cfg.jigsawBestMoves = jigsawBestMoves
        // Debounced: sliders fire onMoved continuously and each save
        // was a synchronous settings.json write on the GUI thread.
        saveTimer.restart()
    }
    // Handles flush save configuration.
    // UI: settings section of the right-click panel.
    function flushSaveCfg() {
        if (saveTimer.running) { saveTimer.stop()
            Buddy.saveSettings(JSON.stringify(cfg)) }
    }
    Timer { id: saveTimer; interval: 350; repeat: false
            onTriggered: Buddy.saveSettings(JSON.stringify(root.cfg)) }

    // Opens settings.
    // UI: settings section of the right-click panel.
    function openSettings() {
        menuPanel.visible = false
        panel.visible = true; updateMask()
        captureItem.forceActiveFocus()
    }
    // Right-click panel (product direction (2026-12-27)): the old right-click menu
    // was one huge scrolling list. Now it is a plain tabbed,
    // categorized panel like Settings -- Quick / Antics / Paper /
    // Play / Tools, one pane at a time, Talk/Settings/Quit pinned
    // at the bottom, and every pane fits without scrolling.
    // UI: right-click control panel.
    function openMenu() {
        panel.visible = false
        menuPanel.visible = true; updateMask()
        menuPanel.forceActiveFocus()
    }
    // Closes the menu.
    // UI: right-click control panel.
    function closeMenu() {
        menuPanel.visible = false; updateMask()
    }
    // Returns the talk toggle.
    // UI: talk controls and speech bubble.
    function talkToggle() {
        if (cfg.micEnabled === false) { say("Mic is off — right-click me, Settings, tick Mic.", "wave"); return }
        Buddy.toggleListening()
    }
    // Returns the key name.
    // UI: talk controls and speech bubble.
    function keyName(event) {
        var k = event.key
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k)
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k)
        if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "F" + (k - Qt.Key_F1 + 1)
        var names = {}
        names[Qt.Key_Space] = "Space"; names[Qt.Key_Return] = "Return"
        names[Qt.Key_Enter] = "Enter"; names[Qt.Key_Tab] = "Tab"
        names[Qt.Key_Backspace] = "Backspace"; names[Qt.Key_Delete] = "Delete"
        names[Qt.Key_Insert] = "Insert"; names[Qt.Key_Home] = "Home"
        names[Qt.Key_End] = "End"; names[Qt.Key_PageUp] = "PgUp"
        names[Qt.Key_PageDown] = "PgDown"; names[Qt.Key_Left] = "Left"
        names[Qt.Key_Right] = "Right"; names[Qt.Key_Up] = "Up"
        names[Qt.Key_Down] = "Down"; names[Qt.Key_Period] = "."
        names[Qt.Key_Comma] = ","; names[Qt.Key_Slash] = "/"
        names[Qt.Key_Backslash] = "\\"; names[Qt.Key_Semicolon] = ";"
        names[Qt.Key_Apostrophe] = "'"; names[Qt.Key_Minus] = "-"
        names[Qt.Key_Equal] = "="; names[Qt.Key_BracketLeft] = "["
        names[Qt.Key_BracketRight] = "]"; names[Qt.Key_QuoteLeft] = "`"
        return names[k] || ""
    }
    // Captures the key.
    // UI: talk controls and speech bubble.
    function captureKey(event) {
        if (event.key === Qt.Key_Escape) { capturingShortcut = false; return }
        // Ignore bare modifiers: wait for the real key.
        if ([Qt.Key_Control, Qt.Key_Alt, Qt.Key_Shift, Qt.Key_Meta,
             Qt.Key_Super_L, Qt.Key_Super_R].indexOf(event.key) >= 0) return
        var name = keyName(event)
        if (!name) return
        var parts = []
        if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl")
        if (event.modifiers & Qt.AltModifier) parts.push("Alt")
        if (event.modifiers & Qt.ShiftModifier) parts.push("Shift")
        if (event.modifiers & Qt.MetaModifier) parts.push("Super")
        parts.push(name)
        micShortcut = parts.join("+")
        capturingShortcut = false
        saveCfg()   // host re-registers the portal shortcut on change
        shortcutStatus = Buddy.registerMicShortcut(false)
        say("Mic key is now " + micShortcut + ". Click Apply global shortcut if it doesn't work everywhere yet.", "point")
    }

    // ---- Destruction playground: overlay paint only, always repairable ----
    // UI: destruction playground overlay.
    function normalizeWeapon(text) {
        var s = " " + String(text || "").toLowerCase().replace(/[-_]/g, " ") + " "
        var aliases = [["magic cleaning wand","magic-wand"],
            ["cleaning wand","magic-wand"],["magic wand","magic-wand"],
            ["paint splat","paint-splat"],["paint","paint-splat"],
            ["splat","paint-splat"],["novelty stamp","stamp"],
            ["stamp","stamp"],["termite swarm","termite-swarm"],
            ["termites","termite-swarm"],["termite","termite-swarm"],
            ["ant swarm","ant-swarm"],["ants","ant-swarm"],["ant","ant-swarm"],
            ["circular saw","circular-saw"],["circle saw","circular-saw"],
            ["chain saw","chainsaw"],["chainsaw","chainsaw"],["saw","chainsaw"],
            ["sledge hammer","sledgehammer"],["sledgehammer","sledgehammer"],["sledge","sledgehammer"],
            ["jack hammer","jackhammer"],["jackhammer","jackhammer"],["mallet","mallet"],
            ["grenade launcher","grenade-launcher"],["machine gun","machine-gun"],
            ["machinegun","machine-gun"],["mini gun","minigun"],["minigun","minigun"],
            ["sniper rifle","sniper"],["sniper","sniper"],["rifle","sniper"],
            ["crossbow","crossbow"],["revolver","revolver"],["pistol","pistol"],
            ["hatchet","axe"],["axe","axe"],
            ["flame thrower","flamethrower"],["flamethrower","flamethrower"],
            ["shotgun","shotgun"],["shot gun","shotgun"],["laser","laser"],
            ["rocket","rocket"],["grenade","grenade"],["dynamite","dynamite"],
            ["tnt","dynamite"],["hammer","hammer"],["rock","rock"],["stone","rock"]]
        for (var i = 0; i < aliases.length; i++)
            if (s.indexOf(" " + aliases[i][0] + " ") >= 0
                || s.indexOf(" " + aliases[i][0] + "!") >= 0) return aliases[i][1]
        return ""
    }
    // Returns the companion line.
    // UI: speech bubble.
    function buddyLine(text, animation) {
        var now = Date.now()
        if (now - lastBuddyLineAt < 1600) { if (animation) play(animation); return }
        lastBuddyLineAt = now; bubbleText = text; bubbleTimer.restart()
        Buddy.speak(text); if (animation) play(animation)
    }

    // Returns the fidget name.
    // UI: fidget toy panel.
    function fidgetName(kind) {
        return kind === "tiles" ? "Magnetic pentagonal tiles"
             : kind === "squeeze" ? "Slow-rebound squeeze ball"
             : kind === "loop" ? "Collapsible metal loop"
             : kind === "spinner" ? "Spinning magnetic illusion"
             : kind === "clacker" ? "Momentum clacker"
             : kind === "handspinner" ? "Fidget spinner"
             : "Magnetic sand timer"
    }
    // Opens the fidget.
    // UI: fidget toy panel.
    function openFidget(kind) {
        fidgetKind = kind; fidgetT = 0; fidgetHeld = false
        if (kind === "clacker") { fidgetClackAngle = 0.85; fidgetClackVel = 0; fidgetClacks = 0 }
        if (kind === "sand") { fidgetSand = 1; fidgetSandFlipped = false }
        if (kind === "spinner" || kind === "handspinner") fidgetSpinVel = 0.12
        menuPanel.visible = false; panel.visible = false
        fidgetPanel.visible = true; fidgetCanvas.requestPaint(); updateMask()
        buddyLine(fidgetName(kind) + " — drag, press or flick it. Esc closes. 📎", "point")
    }
    // Closes the fidget.
    // UI: fidget toy panel.
    function closeFidget() {
        fidgetPanel.visible = false; fidgetKind = ""; fidgetHeld = false; updateMask()
    }
    // Handles fidget primary.
    // UI: fidget toy panel.
    function fidgetPrimary() { // main button under the toy
        if (fidgetKind === "tiles") fidgetSphere = !fidgetSphere
        else if (fidgetKind === "loop") fidgetLoopOpen = fidgetLoopOpen > 0.5 ? 0.18 : 0.9
        else if (fidgetKind === "spinner" || fidgetKind === "handspinner") fidgetSpinVel += 0.35
        else if (fidgetKind === "clacker") { fidgetClackAngle = 0.9; fidgetClackVel = 0 }
        else if (fidgetKind === "sand") { fidgetSand = 1 - fidgetSand; fidgetSandFlipped = !fidgetSandFlipped }
        else if (fidgetKind === "squeeze") fidgetSquash = 1
        fidgetCanvas.requestPaint()
    }
    // Returns the fidget primary label.
    // UI: fidget toy panel.
    function fidgetPrimaryLabel() {
        return fidgetKind === "tiles" ? (fidgetSphere ? "Stack them" : "Snap into sphere")
             : fidgetKind === "loop" ? (fidgetLoopOpen > 0.5 ? "Collapse loop" : "Open loop")
             : fidgetKind === "spinner" ? "Tap to spin"
             : fidgetKind === "handspinner" ? "Flick to spin"
             : fidgetKind === "clacker" ? "Lift & release"
             : fidgetKind === "sand" ? "Flip timer"
             : "Squeeze"
    }
    // Returns the fidget tick.
    // UI: fidget toy panel.
    function fidgetTick() {
        if (!fidgetPanel.visible) return
        fidgetT += 0.033
        // Slow rebound: squeeze fast, recover over ~2.5 seconds.
        if (fidgetHeld) fidgetSquash = Math.min(1, fidgetSquash + 0.09)
        else fidgetSquash = Math.max(0, fidgetSquash - 0.013)
        fidgetSpin += fidgetSpinVel; fidgetSpinVel *= 0.992
        if (fidgetKind === "clacker") {
            fidgetClackVel -= Math.sin(fidgetClackAngle) * 0.045
            fidgetClackAngle += fidgetClackVel; fidgetClackVel *= 0.998
            if (Math.abs(fidgetClackAngle) < 0.03 && Math.abs(fidgetClackVel) > 0.02)
                fidgetClacks++
        }
        if (fidgetKind === "sand" && fidgetSand > 0)
            fidgetSand = Math.max(0, fidgetSand - 0.0016) // ~20s visual timer
        fidgetCanvas.requestPaint()
    }
    // Draws the pentagon.
    // UI: character overlay canvas.
    function drawPentagon(ctx, cx, cy, r, rot, fill) {
        ctx.beginPath()
        for (var i = 0; i < 5; i++) {
            var a = rot + i * Math.PI * 2 / 5 - Math.PI / 2
            var x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
        }
        ctx.closePath(); ctx.fillStyle = fill; ctx.fill()
        ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 2; ctx.stroke()
    }
    // Draws the fidget.
    // UI: fidget toy panel.
    function drawFidget(ctx) {
        var w = fidgetCanvas.width, h = fidgetCanvas.height
        ctx.clearRect(0, 0, w, h)
        ctx.fillStyle = "#ffffff"; ctx.fillRect(0, 0, w, h)
        var cx = w / 2, cy = h / 2, i, a
        var cols = ["#2563eb","#7c3aed","#0891b2","#db2777","#059669","#d97706"]
        if (fidgetKind === "tiles") {
            if (fidgetSphere) {
                for (i = 0; i < 12; i++) {
                    a = i * Math.PI * 2 / 12 + fidgetT * 0.25
                    drawPentagon(ctx, cx + Math.cos(a) * 92, cy + Math.sin(a) * 78,
                                 38, a, cols[i % cols.length])
                }
                drawPentagon(ctx, cx, cy, 44, fidgetT * 0.25, "#40e0d0")
            } else {
                for (i = 0; i < 6; i++)
                    drawPentagon(ctx, cx, cy + 105 - i * 38, 52 - i * 3,
                                 i * 0.32, cols[i % cols.length])
            }
        } else if (fidgetKind === "squeeze") {
            var rx = 105 + fidgetSquash * 48, ry = 105 - fidgetSquash * 52
            ctx.beginPath(); ctx.ellipse(cx - rx, cy - ry, rx * 2, ry * 2)
            ctx.fillStyle = "#7c3aed"; ctx.fill()
            ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 3; ctx.stroke()
            ctx.beginPath(); ctx.ellipse(cx - rx * 0.45, cy - ry * 0.62, rx * 0.55, ry * 0.28)
            ctx.fillStyle = "rgba(255,255,255,0.35)"; ctx.fill()
        } else if (fidgetKind === "loop") {
            for (i = 0; i < 14; i++) {
                a = i * Math.PI * 2 / 14 + fidgetLoopRoll
                var rr = 45 + fidgetLoopOpen * 75
                ctx.beginPath()
                ctx.ellipse(cx + Math.cos(a) * rr - 34, cy + Math.sin(a) * rr * 0.72 - 34, 68, 68)
                ctx.strokeStyle = i % 2 ? "#6b7280" : "#d1d5db"; ctx.lineWidth = 7; ctx.stroke()
            }
        } else if (fidgetKind === "spinner") {
            for (var ring = 5; ring >= 1; ring--) {
                for (i = 0; i < ring * 6; i++) {
                    a = i * Math.PI * 2 / (ring * 6)
                        + fidgetSpin * (ring % 2 ? 1 : -1)
                    ctx.beginPath()
                    ctx.arc(cx + Math.cos(a) * ring * 27, cy + Math.sin(a) * ring * 27,
                            9, 0, Math.PI * 2)
                    ctx.fillStyle = cols[(i + ring) % cols.length]; ctx.fill()
                }
            }
            ctx.beginPath(); ctx.arc(cx, cy, 17, 0, Math.PI * 2)
            ctx.fillStyle = "#1c1c1e"; ctx.fill()
        } else if (fidgetKind === "handspinner") {
            // Actual three-lobe fidget spinner: centre bearing + lobes.
            for (i = 0; i < 3; i++) {
                a = fidgetSpin + i * Math.PI * 2 / 3
                var lx = cx + Math.cos(a) * 92, ly = cy + Math.sin(a) * 92
                ctx.strokeStyle = "#2563eb"; ctx.lineWidth = 34
                ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(lx, ly); ctx.stroke()
                ctx.beginPath(); ctx.arc(lx, ly, 46, 0, Math.PI * 2)
                ctx.fillStyle = "#7c3aed"; ctx.fill()
                ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 3; ctx.stroke()
                ctx.beginPath(); ctx.arc(lx, ly, 24, 0, Math.PI * 2)
                ctx.fillStyle = "#d1d5db"; ctx.fill(); ctx.stroke()
                ctx.beginPath(); ctx.arc(lx, ly, 9, 0, Math.PI * 2)
                ctx.fillStyle = "#1c1c1e"; ctx.fill()
            }
            ctx.beginPath(); ctx.arc(cx, cy, 34, 0, Math.PI * 2)
            ctx.fillStyle = "#40e0d0"; ctx.fill()
            ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 3; ctx.stroke()
            ctx.beginPath(); ctx.arc(cx, cy, 13, 0, Math.PI * 2)
            ctx.fillStyle = "#ffffff"; ctx.fill(); ctx.stroke()
        } else if (fidgetKind === "clacker") {
            ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 5
            ctx.beginPath(); ctx.moveTo(cx - 150, 42); ctx.lineTo(cx + 150, 42); ctx.stroke()
            for (i = 0; i < 5; i++) {
                var swing = (i === 0 || i === 4) ? fidgetClackAngle * (i === 0 ? -1 : 1) : 0
                var px = cx + (i - 2) * 58, py = 42
                var bx = px + Math.sin(swing) * 190, by = py + Math.cos(swing) * 190
                ctx.strokeStyle = "#4a4a4f"; ctx.lineWidth = 2
                ctx.beginPath(); ctx.moveTo(px, py); ctx.lineTo(bx, by); ctx.stroke()
                ctx.beginPath(); ctx.arc(bx, by, 27, 0, Math.PI * 2)
                ctx.fillStyle = cols[i % cols.length]; ctx.fill()
                ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 2; ctx.stroke()
            }
            ctx.fillStyle = "#1c1c1e"; ctx.font = "bold 18px sans-serif"
            ctx.textAlign = "center"; ctx.fillText("clacks: " + fidgetClacks, cx, h - 18)
        } else if (fidgetKind === "sand") {
            ctx.strokeStyle = "#1c1c1e"; ctx.lineWidth = 4
            ctx.strokeRect(cx - 72, 28, 144, 250)
            // Magnetic sand: spiky mound grows as the stream drains.
            var drained = 1 - fidgetSand
            ctx.fillStyle = "#111827"
            ctx.fillRect(cx - 62, 38, 124, fidgetSand * 72)
            if (fidgetSand > 0) ctx.fillRect(cx - 2, 110, 4, 92)
            ctx.beginPath(); ctx.moveTo(cx - 62, 268)
            for (i = 0; i <= 10; i++)
                ctx.lineTo(cx - 62 + i * 12.4,
                           268 - drained * (34 + (i % 2) * 30))
            ctx.lineTo(cx + 62, 268); ctx.closePath(); ctx.fill()
            ctx.fillStyle = "#1c1c1e"; ctx.font = "bold 18px sans-serif"
            ctx.textAlign = "center"
            ctx.fillText(fidgetSand > 0 ? Math.ceil(fidgetSand * 20) + "s" : "done — flip it",
                         cx, h - 14)
        }
    }
    // Returns the game name.
    // UI: snapshot game overlay.
    function gameName(kind) {
        return kind === "darts" ? "Desktop Darts 🎯"
             : kind === "archery" ? "Desktop Archery 🏹"
             : kind === "jenga" ? "Icon Jenga 🗼"
             : kind === "jigsaw" ? "Desktop Jigsaw 🧩"
             : "Desktop Carnage 🎮"
    }
    // Returns whether toy game.
    // UI: fidget toy panel.
    function isToyGame() { return gameKind === "jenga" || gameKind === "jigsaw" }
    // Invites the game.
    // UI: snapshot game overlay.
    function inviteGame(force, kind) {
        if (destruction || carnageInviteVisible) return false
        if (!force && !carnageInvites) return false
        // Occasional invites rotate all five games.
        gameInviteKind = kind || ["carnage","darts","archery","jenga","jigsaw"][gameInviteCycle++ % 5]
        carnageInviteVisible = true
        nextCarnageInviteAt = Date.now() / 1000
            + Math.max(5, carnageInviteMinutes) * 60
        buddyLine("Erin… want to play " + gameName(gameInviteKind)
            + "? I'll snapshot your desktop — "
            + (gameInviteKind === "darts"
               ? "dartboard goes on the picture, we take turns throwing, loser watches me damage the screen. 🎯"
               : gameInviteKind === "archery"
               ? "target on the picture, bow, wind, arrows sticking in your desktop. 🏹"
               : gameInviteKind === "jenga"
               ? "a tower of app-icon blocks on the picture — pull them out till it wobbles and topples. 🗼"
               : gameInviteKind === "jigsaw"
               ? "your desktop picture gets shuffled into tiles — drag them home till they snap. 🧩"
               : "you wreck the picture with guns, saws, hammers, an axe. Repair undoes everything!"), "point")
        updateMask(); reportEvent("game-invite", gameInviteKind); return true
    }
    // Invites the carnage.
    // UI: snapshot game overlay.
    function inviteCarnage(force) { return inviteGame(force, "carnage") }
    // Declines the carnage.
    // UI: speech bubble.
    function declineCarnage(never) {
        carnageInviteVisible = false
        if (never) { carnageInvites = false; saveCfg() }
        nextCarnageInviteAt = Date.now() / 1000
            + Math.max(5, carnageInviteMinutes) * 60
        buddyLine(never ? "Okay, no more game invites. Right-click me if you change your mind."
                        : "No worries — maybe later! 🐻", "wave")
        updateMask()
    }
    // Starts the game.
    // UI: snapshot game overlay.
    function startGame(kind) {
        if (["carnage","darts","archery","jenga","jigsaw"].indexOf(kind) < 0) kind = "carnage"
        carnageInviteVisible = false; gameKind = kind; carnage = true
        carnageScore = 0; carnageHits = 0; carnageCombo = 0
        carnageRoundOver = false; carnageRoundEndsAt = 0
        gameScoreErin = 0; gameScoreBuddy = 0; gameRound = 1
        gameTurn = "erin"; gameOver = false; gameReady = false
        gameShots = []; gameLastShot = ""; buddyShotAt = 0; aiming = false
        gameShotsLeft = kind === "archery" ? 2 : 3
        gameWind = Math.round((Math.random() * 16 - 8) * 10) / 10
        snapshotSource = ""; snapshotStatus = "📸 Taking snapshot…"
        if (kind === "jenga") setupJenga()
        if (kind === "jigsaw") setupJigsaw()
        setDestruction(true, true)
        if (kind !== "carnage") { // he stands left, target on the right
            buddy.x = Math.max(20, width * 0.16); facing = 1; play("point")
        }
        buddyLine(gameName(kind) + "! Hiding a sec for the snapshot… 📸", "celebrate")
        captureHide = true; captureTimer.restart(); updateMask()
        reportEvent("game-start", kind)
    }
    // Starts the carnage.
    // UI: snapshot game overlay.
    function startCarnage() { startGame("carnage") }
    // Ends the game.
    // UI: snapshot game overlay.
    function endGame(quiet) {
        var kind = gameKind
        carnage = false; gameKind = ""; gameReady = false; aiming = false
        carnageRoundEndsAt = 0; carnageRoundOver = false; buddyShotAt = 0
        snapshotSource = ""; snapshotStatus = ""; captureHide = false
        Buddy.clearDesktopSnapshot() // picture deleted, never kept
        if (!quiet && kind === "carnage" && carnageScore > 0)
            buddyLine("Carnage over! Score " + carnageScore
                + " (best " + carnageBest + "). Desktop untouched. 🐻", "celebrate")
        else if (!quiet && (kind === "jenga" || kind === "jigsaw"))
            buddyLine(gameName(kind) + " over. Desktop untouched. 📎", "celebrate")
        else if (!quiet && kind && kind !== "carnage")
            buddyLine(gameName(kind) + " over — Erin " + gameScoreErin
                + ", Trio " + gameScoreBuddy + ". Desktop untouched. 🐻", "celebrate")
    }
    // Ends the carnage.
    // UI: snapshot game overlay.
    function endCarnage(quiet) { endGame(quiet) }
    // Target geometry on the snapshot (1920x1080 friendly, any screen)
    // UI: snapshot game overlay.
    function layoutTarget() {
        targetR = Math.max(120, Math.min(240, height * 0.30, width * 0.20))
        targetX = width * 0.70; targetY = height * 0.47
    }
    // Returns the target score.
    // UI: snapshot game overlay.
    function targetScore(x, y) {
        var dx = x - targetX, dy = y - targetY
        var d = Math.sqrt(dx*dx + dy*dy), f = d / targetR
        if (gameKind === "darts") {
            if (f <= 0.07) return 50            // bullseye
            if (f <= 0.16) return 25            // outer bull
            if (f > 1) return 0                 // missed the board
            return Math.max(1, 20 - Math.floor(f * 20)) // 20..1 rings
        }
        if (f > 1) return 0
        return Math.max(1, 10 - Math.floor(f * 10))     // archery 10..1
    }
    // Returns a Gaussian-distributed random value for game throws.
    function gauss() { // approx normal, mean 0, sd ~0.58
        return (Math.random() + Math.random() + Math.random() - 1.5) / 1.5
    }
    // Throws the game shot.
    // UI: snapshot game overlay.
    function throwGameShot(who, tx, ty) {
        // Dart/arrow flies from the product owner side / from him, sticks in, and
        // cracks + holes the snapshot where it lands (screen damage).
        var sx = who === "buddy" ? buddy.x + buddySize * 0.85
                                 : width * 0.10
        var sy = who === "buddy" ? buddy.y + buddySize * 0.35
                                 : height * 0.72
        projectiles.push({kind: gameKind === "darts" ? "dart" : "arrow",
            who: who, sx: sx, sy: sy, x: sx, y: sy, tx: tx, ty: ty,
            t: 0, dur: gameKind === "darts" ? 0.38 : 0.62})
        if (who === "buddy") play(gameKind === "darts" ? "point" : "celebrate")
        destructionCanvas.requestPaint()
    }
    // Returns the companion game shot.
    // UI: snapshot game overlay.
    function buddyGameShot() {
        if (!gameReady || gameOver || gameTurn !== "buddy") return
        // He is good, not perfect: skill spread + occasional wild miss
        // that damages the desktop picture outside the board.
        var spread = targetR * (gameKind === "darts" ? 0.34 : 0.30)
        var tx = targetX + gauss() * spread
        var ty = targetY + gauss() * spread
        if (gameKind === "archery") tx += gameWind * 7 // wind pushes his too
        if (Math.random() < 0.10) { tx += (Math.random()-0.5) * targetR * 2.6
                                    ty += (Math.random()-0.5) * targetR * 2.2 }
        buddyLine(gameKind === "darts" ? "My throw! Watch the screen suffer… 🎯"
                                       : "My shot! Wind, be kind… 🏹", "point")
        throwGameShot("buddy", tx, ty)
    }
    // Returns the player game release.
    // UI: snapshot game overlay.
    function playerGameRelease(x, y) {
        if (!gameReady || gameOver || gameTurn !== "erin") return
        var drag = Math.sqrt(Math.pow(x - aimStartX, 2)
                           + Math.pow(y - aimStartY, 2))
        var power = Math.max(0.15, Math.min(1, drag / 260))
        // Hand sway at release + power effects: weak = drops short,
        // full power = scatter. Archery: wind drift on top.
        var sway = gameKind === "darts" ? 16 : 10
        var tx = x + Math.sin(Date.now() / 240) * sway
                   + gauss() * (power > 0.92 ? 26 : 8)
        var ty = y + Math.cos(Date.now() / 290) * sway * 0.7
                   + (1 - power) * (gameKind === "darts" ? 150 : 210)
        if (gameKind === "archery") tx += gameWind * 9 * (1.15 - power * 0.5)
        throwGameShot("erin", tx, ty)
    }
    // Lands the game shot.
    // UI: snapshot game overlay.
    function landGameShot(p) {
        var score = targetScore(p.tx, p.ty)
        gameShots.push({kind: p.kind, who: p.who, x: p.tx, y: p.ty, score: score})
        // Damage the screen picture where it sticks: hole + cracks,
        // even on the board — worse when it misses into the desktop.
        addDecal("hole", p.tx, p.ty, p.kind === "dart" ? 5 : 7)
        addDecal("crack", p.tx, p.ty, score > 0 ? 34 : 78)
        if (score === 0) { addDecal("dent", p.tx, p.ty, 46)
                           spawnDebris(p.tx, p.ty, 16, 190, false) }
        shake = Math.min(9, shake + (score === 0 ? 4 : 1.6))
        buddyReact(p.tx, p.ty, 40)
        if (p.who === "erin") gameScoreErin += score
        else gameScoreBuddy += score
        gameLastShot = (p.who === "erin" ? "Erin" : "Trio") + " +" + score
            + (score >= 50 ? " BULLSEYE! 🎯" : score === 0 ? " — missed, desktop damaged! 💥" : "")
        buddyLine(gameLastShot + "  (Erin " + gameScoreErin
                  + " · Trio " + gameScoreBuddy + ")",
                  score >= 25 || (gameKind === "archery" && score >= 9)
                      ? "celebrate" : "point")
        if (score >= 25 || (gameKind === "archery" && score >= 10))
            startWeather("confetti", 3)
        gameShotsLeft--
        reportEvent("game-shot", gameKind + " " + p.who + " " + score)
        if (gameShotsLeft > 0) {
            if (gameTurn === "buddy")
                buddyShotAt = Date.now() / 1000 + 1.5
            reportState(); return
        }
        // turn / round / match progression
        if (gameTurn === "erin") {
            gameTurn = "buddy"
            gameShotsLeft = gameKind === "archery" ? 2 : 3
            buddyShotAt = Date.now() / 1000 + 1.6
            buddyLine("My turn! Stand back, screen… 📎", "point")
        } else if (gameRound < gameRounds) {
            gameRound++; gameTurn = "erin"
            gameShotsLeft = gameKind === "archery" ? 2 : 3
            gameWind = Math.round((Math.random() * 16 - 8) * 10) / 10
            buddyLine("Round " + gameRound + " of " + gameRounds
                + " — your throw, Erin!", "wave")
        } else {
            gameOver = true; buddyShotAt = 0
            var won = gameScoreErin > gameScoreBuddy
            if (gameKind === "darts" && gameScoreErin > dartsBest) {
                dartsBest = gameScoreErin; saveCfg() }
            if (gameKind === "archery" && gameScoreErin > archeryBest) {
                archeryBest = gameScoreErin; saveCfg() }
            startWeather("confetti", 6)
            buddyLine((won ? "YOU WIN! 🏆 " : gameScoreErin === gameScoreBuddy
                        ? "A tie! 🤝 " : "I win this one! ✏️ ")
                + gameName(gameKind) + " final — Erin " + gameScoreErin
                + ", Trio " + gameScoreBuddy + ". Play again or repair the screen!",
                "celebrate")
            reportEvent("game-over", gameKind + " " + gameScoreErin
                        + "-" + gameScoreBuddy)
        }
        reportState(); destructionCanvas.requestPaint(); updateMask()
    }

    // ---- Icon Jenga: pull app-icon blocks out of the tower ----
    readonly property var jengaIcons: [
        ["🌐","Browser","#1e88e5"],["📁","Files","#fb8c00"],
        ["🎵","Music","#8e24aa"],["📷","Photos","#00acc1"],
        ["✉️","Mail","#43a047"],["🎮","Games","#e53935"],
        ["📝","Notes","#fdd835"],["⚙️","Settings","#78909c"],
        ["🛒","Store","#ec407a"],["💬","Chat","#26a69a"],
        ["📺","Video","#5e35b1"],["🗑️","Trash","#6d4c41"]]
    // Returns the jenga geometry.
    // UI: snapshot game overlay.
    function jengaGeom() {
        var bw = Math.max(120, Math.min(230, width * 0.17))
        var bh = Math.max(26, Math.min(38, height * 0.036))
        return {bw: bw, bh: bh, cx: width * 0.60,
                baseY: height * 0.90, layers: 10}
    }
    // Returns the jenga block rectangle.
    // UI: snapshot game overlay.
    function jengaBlockRect(b) {
        var g = jengaGeom()
        var side = b.layer % 2 === 1 // alternate orientation each layer
        return {x: g.cx - g.bw * 1.5 + b.slot * g.bw + (side ? 16 : 0),
                y: g.baseY - (b.layer + 1) * g.bh,
                w: g.bw - 4, h: g.bh - 4, side: side}
    }
    // Sets up the jenga.
    // UI: snapshot game overlay.
    function setupJenga() {
        var blocks = []
        for (var layer = 0; layer < 10; layer++)
            for (var slot = 0; slot < 3; slot++) {
                var ic = jengaIcons[(layer * 3 + slot) % jengaIcons.length]
                blocks.push({layer: layer, slot: slot, glyph: ic[0],
                    label: ic[1], color: ic[2],
                    tight: Math.random(), gone: false})
            }
        jengaBlocks = blocks; jengaFalling = []; jengaDrag = -1
        jengaDragDX = 0; jengaPulled = 0; jengaWobble = 0
        jengaToppled = false; gameScoreErin = 0; gameOver = false
    }
    // Returns the jenga hit.
    // UI: snapshot game overlay.
    function jengaHit(x, y) {
        for (var i = jengaBlocks.length - 1; i >= 0; i--) {
            var b = jengaBlocks[i]; if (b.gone) continue
            var r = jengaBlockRect(b)
            if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h)
                return i
        }
        return -1
    }
    // Returns the jenga press.
    // UI: snapshot game overlay.
    function jengaPress(x, y) {
        if (!gameReady || gameOver) return
        var i = jengaHit(x, y); if (i < 0) return
        if (jengaBlocks[i].layer >= 8) {
            buddyLine("Top two layers stay — pull from lower down! 🗼", "point")
            return
        }
        jengaDrag = i; jengaDragDX = 0; aimStartX = x
        destructionCanvas.requestPaint()
    }
    // Returns the jenga move.
    // UI: snapshot game overlay.
    function jengaMove(x) {
        if (jengaDrag < 0) return
        var g = jengaGeom()
        jengaDragDX = Math.max(-g.bw, Math.min(g.bw, x - aimStartX))
        var b = jengaBlocks[jengaDrag]
        // Tight blocks fight back: the tower leans while you pull.
        jengaWobble = jengaDragDX / g.bw * (0.02 + b.tight * 0.05)
                      * (1 + jengaPulled * 0.12)
        destructionCanvas.requestPaint()
    }
    // Returns the jenga release.
    // UI: snapshot game overlay.
    function jengaRelease() {
        if (jengaDrag < 0) return
        var g = jengaGeom(), b = jengaBlocks[jengaDrag]
        var pulledOut = Math.abs(jengaDragDX) > g.bw * 0.55
        jengaDrag = -1; jengaDragDX = 0
        if (!pulledOut) { // slid back in, tower settles
            destructionCanvas.requestPaint(); return
        }
        b.gone = true; jengaPulled++
        gameScoreErin += 100 + Math.round(b.tight * 100)
        var leftInLayer = jengaBlocks.filter(function(q) {
            return q.layer === b.layer && !q.gone }).length
        shake = Math.min(14, 3 + jengaPulled)
        play(jengaPulled % 3 === 0 ? "celebrate" : "point")
        // Topple: empty layer always falls; otherwise risk grows
        // with every pull and with how tight the block was.
        var risk = Math.max(0, jengaPulled - 6) * 0.06 + b.tight * 0.04
        if (leftInLayer === 0 || Math.random() < risk) {
            jengaTopple(); return
        }
        if (jengaPulled >= 12) { // steady hands win
            gameOver = true
            if (gameScoreErin > jengaBest) { jengaBest = gameScoreErin; saveCfg() }
            startWeather("confetti", 6)
            buddyLine("12 blocks and still standing! YOU WIN Icon Jenga — "
                + gameScoreErin + " pts (best " + jengaBest + ") 🏆", "celebrate")
            reportEvent("game-over", "jenga win " + gameScoreErin)
        } else {
            buddyLine("Out! " + jengaPulled + " pulled · " + gameScoreErin
                + " pts" + (leftInLayer === 1
                    ? " — careful, one block holds that layer… 🗼" : ""), "point")
        }
        reportState(); destructionCanvas.requestPaint()
    }
    // Handles jenga topple.
    // UI: snapshot game overlay.
    function jengaTopple() {
        jengaToppled = true; gameOver = true; shake = 22
        var fall = []
        for (var i = 0; i < jengaBlocks.length; i++) {
            var b = jengaBlocks[i]; if (b.gone) continue
            var r = jengaBlockRect(b)
            fall.push({x: r.x, y: r.y, w: r.w, h: r.h,
                vx: (Math.random() - 0.5) * 420 + (b.slot - 1) * 130,
                vy: -60 - Math.random() * 160, rot: 0,
                vr: (Math.random() - 0.5) * 7,
                glyph: b.glyph, label: b.label, color: b.color})
            b.gone = true
        }
        jengaFalling = fall
        if (gameScoreErin > jengaBest) { jengaBest = gameScoreErin; saveCfg() }
        buddyLine("TIMBER! 🗼💥 " + jengaPulled + " blocks pulled, "
            + gameScoreErin + " pts (best " + jengaBest
            + "). Play again for a fresh tower!", "surprised")
        reportEvent("game-over", "jenga topple " + gameScoreErin)
        reportState(); destructionCanvas.requestPaint()
    }
    // ---- Desktop Jigsaw: shuffled snapshot tiles, drag + snap ----
    // UI: snapshot game overlay.
    function setupJigsaw() {
        jigsawW = width * 0.84; jigsawH = height * 0.70
        jigsawX = width * 0.08; jigsawY = height * 0.17
        var n = jigsawCols * jigsawRows, cells = []
        for (var i = 0; i < n; i++) cells.push(i)
        // Shuffle until no tile starts home (a real puzzle).
        for (var tries = 0; tries < 40; tries++) {
            for (var j = n - 1; j > 0; j--) {
                var k = Math.floor(Math.random() * (j + 1))
                var tmp = cells[j]; cells[j] = cells[k]; cells[k] = tmp
            }
            if (cells.every(function(c, idx) { return c !== idx })) break
        }
        var tiles = []
        for (var t = 0; t < n; t++)
            tiles.push({id: t, col: t % jigsawCols,
                        row: Math.floor(t / jigsawCols),
                        cell: cells[t], locked: false})
        jigsawTiles = tiles; jigsawMoves = 0; jigsawSeconds = 0
        jigsawStartedAt = Date.now() / 1000; gameOver = false
        gameScoreErin = 0
    }
    // Returns the jigsaw placed.
    // UI: snapshot game overlay.
    function jigsawPlaced() {
        return jigsawTiles.filter(function(t) { return t.locked }).length
    }
    // Returns the jigsaw drop.
    // UI: snapshot game overlay.
    function jigsawDrop(index, px, py) {
        if (!gameReady || gameOver || index < 0
                || index >= jigsawTiles.length) return
        var piece = jigsawTiles[index]; if (piece.locked) return
        var cellW = jigsawW / jigsawCols, cellH = jigsawH / jigsawRows
        var cx = px + cellW / 2, cy = py + cellH / 2
        var col = Math.floor((cx - jigsawX) / cellW)
        var row = Math.floor((cy - jigsawY) / cellH)
        if (col < 0 || col >= jigsawCols || row < 0 || row >= jigsawRows) {
            jigsawTiles = jigsawTiles.slice(); return // dropped off-board: back it goes
        }
        var target = row * jigsawCols + col
        if (target === piece.cell) { jigsawTiles = jigsawTiles.slice(); return }
        var other = null
        for (var i = 0; i < jigsawTiles.length; i++)
            if (jigsawTiles[i].cell === target) other = jigsawTiles[i]
        if (other && other.locked) { // snapped tiles never move
            buddyLine("That one's snapped home already! 🧩", "point")
            jigsawTiles = jigsawTiles.slice(); return
        }
        jigsawMoves++
        if (other) other.cell = piece.cell // swap places
        piece.cell = target
        if (piece.cell === piece.id) { // snap home
            piece.locked = true; shake = Math.min(6, shake + 2)
            play("celebrate")
            buddyLine("Snap! " + jigsawPlaced() + "/" + jigsawTiles.length
                + " home · " + jigsawMoves + " moves 🧩", "celebrate")
        }
        jigsawTiles = jigsawTiles.slice()
        if (jigsawPlaced() === jigsawTiles.length) {
            gameOver = true
            gameScoreErin = Math.max(100, 2000 - jigsawMoves * 25
                                     - jigsawSeconds * 2)
            if (!jigsawBestMoves || jigsawMoves < jigsawBestMoves) {
                jigsawBestMoves = jigsawMoves; saveCfg() }
            startWeather("confetti", 6)
            buddyLine("PUZZLE COMPLETE! 🧩🏆 " + jigsawMoves + " moves in "
                + jigsawSeconds + "s (best " + jigsawBestMoves
                + " moves). Your desktop, back together!", "celebrate")
            reportEvent("game-over", "jigsaw " + jigsawMoves)
        }
        reportState(); destructionCanvas.requestPaint()
    }
    // Returns the carnage rank.
    // UI: snapshot game overlay.
    function carnageRank() {
        return carnageScore >= 12000 ? "🏆 Desktop Demolition Legend"
             : carnageScore >= 7000 ? "🥇 Carnage Champion"
             : carnageScore >= 3500 ? "🥈 GUI Wrecker"
             : carnageScore >= 1500 ? "🥉 Icon Menace" : "🐻 Warming up"
    }
    // Scores the impact.
    // UI: snapshot game overlay.
    function scoreImpact(power, kind) {
        if (!carnage || carnageRoundOver) return
        var now = Date.now() / 1000
        carnageCombo = (now - carnageLastHitAt < 1.6)
            ? Math.min(12, carnageCombo + 1) : 1
        carnageLastHitAt = now; carnageHits++
        carnageScore += Math.round(power * (1 + carnageCombo * 0.25))
        if (carnageScore > carnageBest) { carnageBest = carnageScore; saveCfg() }
    }
    // Sets the destruction.
    // UI: destruction playground overlay.
    function setDestruction(on, quiet) {
        destruction = !!on; firingHeld = false; lastCutX = -100; lastCutY = -100
        lastWandX = -100; lastWandY = -100; if (!destruction) swarms = []
        if (destruction) {
            seq = ""; seqPhase = ""; sceneCanvas.requestPaint()
            if (!quiet && !carnage) buddyLine("Destruction playground! Pick a weapon — it's only paint, repair fixes everything! 💥", "celebrate")
        } else {
            if (carnage) endGame(quiet)
            else if (!quiet) buddyLine("Playground closed. Repair button cleans the paint anytime.", "wave")
        }
        destructionCanvas.requestPaint(); updateMask()
    }
    // Selects the weapon.
    // UI: destruction playground overlay.
    function selectWeapon(name, shoutIt) {
        var w = normalizeWeapon(name) || (weaponNames.indexOf(name) >= 0 ? name : "")
        if (!w) return false
        weapon = w
        if (!destruction) setDestruction(true, true)
        buddyLine((shoutIt ? "You shouted: " : "") + weaponInfo[w].icon + " "
                  + weaponInfo[w].line, "point")
        destructionCanvas.requestPaint(); updateMask(); return true
    }
    // Selects the quick tool.
    function selectQuickTool(index) {
        if (!destruction || capturingShortcut || panel.visible || menuPanel.visible) return false
        if (index < 0 || index >= quickTools.length) return false
        return selectWeapon(quickTools[index], false)
    }
    // Escapes the destruction.
    // UI: destruction playground overlay.
    function escapeDestruction() {
        if (capturingShortcut) { capturingShortcut = false; return true }
        if (menuPanel.visible) { closeMenu(); return true }
        if (panel.visible) { panel.visible = false; updateMask(); return true }
        if (carnageInviteVisible) { declineCarnage(false); return true }
        if (destruction) { setDestruction(false); return true }
        return false
    }
    // Repairs the destruction.
    // UI: destruction playground overlay.
    function repairDestruction() {
        decals = []; destDebris = []; projectiles = []; beams = []; swarms = []
        lastCutX = -100; lastCutY = -100; lastWandX = -100; lastWandY = -100
        if (carnage && gameKind === "carnage") {
            carnageScore = 0; carnageHits = 0; carnageCombo = 0
            carnageRoundOver = false
            carnageRoundEndsAt = snapshotSource
                ? Date.now() / 1000 + 90 : 0 }
        if (gameKind === "jenga") setupJenga()
        if (gameKind === "jigsaw") setupJigsaw()
        if (gameKind === "darts" || gameKind === "archery") {
            gameScoreErin = 0; gameScoreBuddy = 0; gameRound = 1
            gameTurn = "erin"; gameOver = false; gameShots = []
            gameShotsLeft = gameKind === "archery" ? 2 : 3
            buddyShotAt = 0
            gameWind = Math.round((Math.random() * 16 - 8) * 10) / 10 }
        shake = 0; shakeX = 0; shakeY = 0; flash = 0; firingHeld = false
        spawnParticles("sparkles", 30); startWeather("sparkles", 4)
        buddyLine("All repaired! Squeaky clean GUI ✨", "celebrate")
        destructionCanvas.requestPaint(); updateMask()
    }
    // Parses the shout.
    // UI: speech bubble.
    function parseShout(text) {
        var s = String(text || "").toLowerCase()
        if (carnageInviteVisible && /\b(yes|yeah|yep|sure|play|lets go|let's go)\b/.test(s)) {
            startGame(gameInviteKind); return true }
        if (carnageInviteVisible && /\b(no|nope|not now|later)\b/.test(s)) {
            declineCarnage(false); return true }
        if (/\b(desktop carnage|carnage)\b/.test(s)) { startGame("carnage"); return true }
        if (/\b(darts|dartboard|throwing darts)\b/.test(s)) { startGame("darts"); return true }
        if (/\b(archery|bow and arrow|shoot arrows)\b/.test(s)) { startGame("archery"); return true }
        if (/\b(jenga|icon tower|block tower)\b/.test(s)) { startGame("jenga"); return true }
        if (/\b(jigsaw|puzzle)\b/.test(s)) { startGame("jigsaw"); return true }
        if (/\b(play a game|play game|game time)\b/.test(s)) { inviteGame(true); return true }
        if (/\b(magic wand|cleaning wand)\b/.test(s)) {
            selectWeapon("magic-wand", true); return true }
        if (/\b(repair|clean|fix it|fix the screen|reset)\b/.test(s)) {
            repairDestruction(); return true
        }
        if (/\b(stop destruction|exit destruction|close playground|put .* away)\b/.test(s)) {
            setDestruction(false); return true
        }
        var w = normalizeWeapon(s)
        var wantsFire = /\b(fire|shoot|boom|blast|throw|launch|smash|burn|cut|saw|chop|bonk|splat|stamp|erase|release)\b/.test(s)
        if (w) {
            selectWeapon(w, true)
            if (wantsFire) {
                var p = {x: width * 0.55, y: height * 0.42}
                try { p = JSON.parse(Buddy.cursorPosJson()) } catch (e) {}
                fireAt(p.x, p.y, w)
            }
            return true
        }
        if (/\b(destruction|playground|weapons?|guns?)\b/.test(s)) {
            setDestruction(true); return true
        }
        if (destruction && wantsFire) {
            var q = {x: width * 0.55, y: height * 0.42}
            try { q = JSON.parse(Buddy.cursorPosJson()) } catch (e) {}
            fireAt(q.x, q.y, weapon); return true
        }
        return false
    }
    // Adds the decal.
    // UI: destruction playground overlay.
    function addDecal(kind, x, y, r, x2, y2, extra) {
        var d = {kind:kind, x:x, y:y, r:r, x2:(x2 === undefined ? x : x2),
                 y2:(y2 === undefined ? y : y2), seed:Math.random()*1000}
        if (extra) for (var k in extra) d[k] = extra[k]
        decals.push(d)
        while (decals.length > 520) decals.shift()
    }
    // Paints the splat.
    // UI: destruction playground overlay.
    function paintSplat(x, y) {
        var color = paintColors[Math.floor(Math.random() * paintColors.length)]
        addDecal("paint-splat", x, y, 34 + Math.random() * 34, x, y,
                 {color:color})
        for (var i = 0; i < 16 && destDebris.length < 620; i++) {
            var a = Math.random() * 6.283, sp = 90 + Math.random() * 260
            destDebris.push({x:x, y:y, vx:Math.cos(a)*sp,
                vy:Math.sin(a)*sp - 90, life:0, max:0.35 + Math.random()*0.5,
                size:3 + Math.random()*6, color:color, shape:"chunk",
                rot:a, vr:(Math.random()-0.5)*12})
        }
        scoreImpact(34, "paint-splat"); buddyReact(x, y, 30)
    }
    // Handles novelty stamp.
    function noveltyStamp(x, y) {
        var glyph = stampGlyphs[stampIndex++ % stampGlyphs.length]
        var color = paintColors[Math.floor(Math.random() * paintColors.length)]
        addDecal("stamp", x, y, 42 + Math.random() * 18, x, y,
                 {color:color, glyph:glyph})
        scoreImpact(42, "stamp"); buddyReact(x, y, 34)
        buddyLine("Stamped! " + glyph, "clap")
    }
    // Spawns the swarm.
    // UI: destruction playground overlay.
    function spawnSwarm(x, y, kind) {
        var termites = kind === "termite-swarm"
        var agents = [], count = termites ? 34 : 46
        for (var i = 0; i < count; i++) {
            var a = Math.random() * 6.283, rr = Math.random() * 58
            agents.push({x:x + Math.cos(a)*rr, y:y + Math.sin(a)*rr*0.72,
                angle:Math.random()*6.283, phase:Math.random()*6.283,
                speed:(termites ? 22 : 38) + Math.random() * (termites ? 18 : 34)})
        }
        swarms.push({kind:kind, cx:x, cy:y, radius:termites ? 92 : 78,
                     agents:agents, age:0, life:termites ? 34 : 26,
                     eatAt:0, eaten:0})
        while (swarms.length > 4) swarms.shift()
        scoreImpact(55, kind)
        buddyLine(termites ? "Termites released! They eat on their own! 🪳"
                           : "Ants released! Watch that patch disappear! 🐜",
                  "celebrate")
    }
    // Updates swarms.
    // UI: destruction playground overlay.
    function updateSwarms(dt) {
        if (!destruction || !swarms.length) return
        var alive = []
        for (var si = 0; si < swarms.length; si++) {
            var sw = swarms[si]; sw.age += dt; sw.eatAt -= dt
            var spread = Math.min(1.75, 0.72 + sw.age * 0.045)
            for (var ai = 0; ai < sw.agents.length; ai++) {
                var ag = sw.agents[ai]
                ag.phase += dt * (5 + (ai % 5))
                ag.angle += Math.sin(ag.phase) * dt * 2.4
                    + (Math.random() - 0.5) * dt * 1.7
                // Wander the patch, steered back when reaching its edge.
                var dx = ag.x - sw.cx, dy = (ag.y - sw.cy) / 0.72
                if (Math.sqrt(dx*dx + dy*dy) > sw.radius * spread)
                    ag.angle = Math.atan2(sw.cy - ag.y, sw.cx - ag.x)
                        + Math.sin(ag.phase) * 0.65
                ag.x += Math.cos(ag.angle) * ag.speed * dt
                ag.y += Math.sin(ag.angle) * ag.speed * dt * 0.72
            }
            if (sw.eatAt <= 0 && sw.age < sw.life) {
                sw.eatAt = sw.kind === "termite-swarm" ? 0.34 : 0.24
                var eater = sw.agents[Math.floor(Math.random()
                                                 * sw.agents.length)]
                addDecal("eaten", eater.x, eater.y,
                         (sw.kind === "termite-swarm" ? 17 : 13)
                         + Math.random() * 13, eater.x, eater.y,
                         {color:sw.kind === "termite-swarm"
                                ? "#d7b98a" : "#3e2723"})
                sw.eaten++
                if (!carnageRoundOver) scoreImpact(7, sw.kind)
            }
            if (sw.age < sw.life + 3) alive.push(sw)
        }
        swarms = alive
    }
    // Points the segment distance.
    function pointSegmentDistance(px, py, x1, y1, x2, y2) {
        var dx = x2-x1, dy = y2-y1, len2 = dx*dx + dy*dy
        var t = len2 ? Math.max(0, Math.min(1,
            ((px-x1)*dx + (py-y1)*dy) / len2)) : 0
        var qx = x1 + dx*t, qy = y1 + dy*t
        return Math.sqrt((px-qx)*(px-qx) + (py-qy)*(py-qy))
    }
    // Handles magic wand erase.
    // UI: destruction playground overlay.
    function magicWandErase(x, y) {
        // Drag-erase: subdivide the stroke and remove every decal the
        // wand passes over (cuts are segment-tested, not just centres).
        if (lastWandX < 0) { lastWandX = x; lastWandY = y }
        var dx = x-lastWandX, dy = y-lastWandY
        var dist = Math.sqrt(dx*dx + dy*dy)
        var steps = Math.max(1, Math.ceil(dist / 26)), erased = 0
        for (var step = 1; step <= steps; step++) {
            var px = lastWandX + dx*(step-1)/steps
            var py = lastWandY + dy*(step-1)/steps
            var qx = lastWandX + dx*step/steps
            var qy = lastWandY + dy*step/steps
            var kept = []
            for (var i = 0; i < decals.length; i++) {
                var d = decals[i]
                var near = pointSegmentDistance(d.x, d.y, px, py, qx, qy)
                           < 58 + d.r * 0.35
                    || pointSegmentDistance(d.x2, d.y2, px, py, qx, qy)
                           < 58 + d.r * 0.35
                if (near) erased++; else kept.push(d)
            }
            decals = kept
            // The wand also shoos swarms out of the cleaned patch.
            for (var si = swarms.length - 1; si >= 0; si--)
                if (pointSegmentDistance(swarms[si].cx, swarms[si].cy,
                                         px, py, qx, qy) < 74)
                    swarms.splice(si, 1)
        }
        lastWandX = x; lastWandY = y
        spawnSparks(x, y, 7, 150)
        if (erased > 0 && Math.random() < 0.22)
            buddyLine("✨ Wand cleaned " + erased + " mark"
                      + (erased === 1 ? "" : "s") + "!", "wave")
        destructionCanvas.requestPaint()
        return erased
    }
    // Spawns sparks.
    // UI: destruction playground overlay.
    function spawnSparks(x, y, count, power) {
        var cols = ["#fff59d","#ffd54f","#ff8f00","#ffffff"]
        for (var i = 0; i < count && destDebris.length < 620; i++) {
            var a = Math.random() * Math.PI * 2, sp = (0.5 + Math.random()) * power
            destDebris.push({x:x, y:y, vx:Math.cos(a)*sp, vy:Math.sin(a)*sp - power*0.25,
                life:0, max:0.25 + Math.random()*0.55, size:2 + Math.random()*3,
                color:cols[i % cols.length], shape:"spark",
                rot:a, vr:0})
        }
    }
    // Cuts the impact.
    // UI: destruction playground overlay.
    function cutImpact(x, y, kind) {
        // Saws cut a LINE: drag and the groove follows the cursor,
        // subdivided so fast drags still leave a continuous cut.
        var circular = kind === "circular-saw"
        if (lastCutX < 0) { lastCutX = x; lastCutY = y }
        var dx = x - lastCutX, dy = y - lastCutY
        var dist = Math.sqrt(dx*dx + dy*dy), steps = Math.max(1, Math.ceil(dist / 34))
        for (var i = 1; i <= steps; i++) {
            var px = lastCutX + dx * (i-1) / steps, py = lastCutY + dy * (i-1) / steps
            var qx = lastCutX + dx * i / steps, qy = lastCutY + dy * i / steps
            if (dist < 3) { qx = x + (circular ? 13 : 18); qy = y + 4 }
            addDecal(circular ? "cut-round" : "cut", px, py,
                     circular ? 11 : 7, qx, qy)
            spawnSparks(qx, qy, circular ? 9 : 6, circular ? 330 : 250)
            spawnDebris(qx, qy, 3, 120, false) // pale chips / sawdust
        }
        lastCutX = x; lastCutY = y
        scoreImpact(Math.min(64, 18 + dist * 0.55), kind)
        shake = Math.min(10, shake + (circular ? 2.2 : 1.5))
        buddyReact(x, y, 42)
        destructionCanvas.requestPaint()
    }
    // Spawns debris.
    // UI: destruction playground overlay.
    function spawnDebris(x, y, count, power, fiery) {
        var cols = fiery ? ["#ffd54f","#ff8f00","#e53935","#5d4037"]
                         : ["#eceff1","#90a4ae","#455a64","#ffd54f"]
        for (var i = 0; i < count && destDebris.length < 520; i++) {
            var a = Math.random() * Math.PI * 2, sp = (0.25 + Math.random()) * power
            destDebris.push({x:x, y:y, vx:Math.cos(a)*sp, vy:Math.sin(a)*sp - power*0.35,
                life:0, max:0.7 + Math.random()*1.5, size:2 + Math.random()*6,
                color:cols[i % cols.length], shape: i % 5 === 0 ? "smoke" : (fiery && i % 3 === 0 ? "flame" : "chunk"),
                rot:Math.random()*6.28, vr:(Math.random()-0.5)*10})
        }
        // smoke puffs drift up after the bang
        for (var j = 0; j < Math.min(14, count/3) && destDebris.length < 520; j++)
            destDebris.push({x:x+(Math.random()-0.5)*36, y:y+(Math.random()-0.5)*24,
                vx:(Math.random()-0.5)*36, vy:-42-Math.random()*55, life:0,
                max:1.6+Math.random()*1.8, size:13+Math.random()*24,
                color:"#78909c", shape:"smoke", rot:0, vr:0})
    }
    // Handles companion react.
    // UI: character overlay canvas.
    function buddyReact(x, y, power) {
        var cx = buddy.x + buddySize/2, cy = buddy.y + buddySize/2
        var d = Math.sqrt((x-cx)*(x-cx) + (y-cy)*(y-cy))
        if (d < 270 && power >= 45) { // dodge the blast!
            facing = x >= cx ? -1 : 1
            vx = facing * (330 + power * 2); vy = -540; airborne = true
            buddyLine("Whoa! Dodge! 💨", "jump")
        } else if (power >= 90) buddyLine("BOOM! He shoots, he scores! 💥", "celebrate")
        else if (Math.random() < 0.16)
            buddyLine(["Ooh, nice crack!","The GUI feels that one!","Careful, that's my house! 🏠",
                       "Ha! Do another!"][Math.floor(Math.random()*4)],
                      ["laugh","point","surprised","clap"][Math.floor(Math.random()*4)])
    }
    // Impacts the requested item.
    // UI: destruction playground overlay.
    function impact(x, y, kind, power) {
        x = Math.max(0, Math.min(width, x)); y = Math.max(0, Math.min(height, y))
        if (kind === "bullet") { addDecal("hole", x, y, 7 + Math.random()*5); addDecal("crack", x, y, 26) }
        else if (kind === "pellet") { addDecal("hole", x, y, 5 + Math.random()*4) }
        else if (kind === "laser") { addDecal("scorch", x, y, 17); addDecal("crack", x, y, 20) }
        else if (kind === "rock") { addDecal("dent", x, y, 24); addDecal("crack", x, y, 58) }
        else if (kind === "hammer") { addDecal("dent", x, y, 30); addDecal("crack", x, y, 78) }
        else if (kind === "sledgehammer") { addDecal("dent", x, y, 50); addDecal("crack", x, y, 132); addDecal("crack", x, y, 88) }
        else if (kind === "mallet") { addDecal("dent", x, y, 44); addDecal("crack", x, y, 36) }
        else if (kind === "jackhammer") { addDecal("hole", x, y, 15); addDecal("crack", x, y, 48); spawnSparks(x, y, 5, 220) }
        else if (kind === "axe") { addDecal("chop", x, y, 54); addDecal("crack", x, y, 72) }
        else if (kind === "revolver") { addDecal("hole", x, y, 12); addDecal("crack", x, y, 44) }
        else if (kind === "sniper") { addDecal("hole", x, y, 9); addDecal("crack", x, y, 118); addDecal("crack", x, y, 70) }
        else if (kind === "bolt") { addDecal("bolt", x, y, 34); addDecal("crack", x, y, 34) }
        else if (kind === "flame") { addDecal("scorch", x, y, 34 + Math.random()*22)
            addDecal("fire", x, y, 26 + Math.random()*18) }
        else { // explosion: rocket / grenade / dynamite
            addDecal("scorch", x, y, power * 1.15); addDecal("hole", x, y, power * 0.42)
            addDecal("crack", x, y, power * 1.9); addDecal("crack", x, y, power * 1.25)
            addDecal("fire", x, y, power * 0.55)
            flash = Math.min(0.75, power / 150)
        }
        scoreImpact(power, kind)
        shake = Math.min(22, shake + power * 0.16)
        spawnDebris(x, y, Math.round(power * 0.75), 90 + power * 3.2,
                    kind === "flame" || power >= 70)
        buddyReact(x, y, power)
        destructionCanvas.requestPaint()
    }
    // Fires the at.
    function fireAt(x, y, name) {
        var w = name || weapon
        if (weaponNames.indexOf(w) < 0) return false
        if (!destruction) setDestruction(true, true)
        if (carnage && carnageRoundOver && w !== "magic-wand") {
            buddyLine("Round over! Score " + carnageScore + " — " + carnageRank()
                + ". Hit Play again for a fresh snapshot!", "celebrate")
            return false }
        weapon = w; aimX = x; aimY = y
        var now = Date.now() / 1000
        if (lastFireAt[w] && now - lastFireAt[w] < weaponInfo[w].cooldown) return false
        lastFireAt[w] = now
        var sx = width / 2, sy = height - 8 // shots come from bottom-centre
        if (w === "paint-splat" || w === "stamp" || w === "ant-swarm"
                || w === "termite-swarm" || w === "magic-wand") {
            beams.push({kind:w, x:x, y:y, sx:x, sy:y, t:0,
                        max:w === "magic-wand" ? 0.18 : 0.3})
            if (w === "paint-splat") paintSplat(x, y)
            else if (w === "stamp") noveltyStamp(x, y)
            else if (w === "magic-wand") magicWandErase(x, y)
            else spawnSwarm(x, y, w)
        } else if (w === "chainsaw" || w === "circular-saw") {
            beams.push({kind:w, x:x, y:y, sx:x, sy:y, t:0, max:0.14})
            cutImpact(x, y, w)
        } else if (w === "pistol" || w === "revolver" || w === "sniper") {
            beams.push({kind:w === "sniper" ? "sniper" : "tracer", x:x, y:y, sx:sx, sy:sy, t:0, max:w === "sniper" ? 0.22 : 0.1})
            impact(x, y, w === "pistol" ? "bullet" : w, w === "sniper" ? 78 : (w === "revolver" ? 54 : 34))
            if (w === "sniper") shake = Math.min(18, shake + 5)
        } else if (w === "minigun") {
            for (var mi = 0; mi < 3; mi++) {
                var mx = x + (Math.random()-0.5)*54, my = y + (Math.random()-0.5)*44
                beams.push({kind:"tracer", x:mx, y:my, sx:sx, sy:sy, t:0, max:0.08})
                impact(mx, my, "bullet", 17)
            }
        } else if (w === "crossbow" || w === "grenade-launcher") {
            projectiles.push({kind:w, sx:sx, sy:sy, x:sx, y:sy, tx:x, ty:y, t:0,
                              dur:w === "crossbow" ? 0.34 : 0.85})
        } else if (w === "machine-gun") {
            var jx = x + (Math.random()-0.5)*22, jy = y + (Math.random()-0.5)*22
            beams.push({kind:"tracer", x:jx, y:jy, sx:sx, sy:sy, t:0, max:0.09})
            impact(jx, jy, "bullet", 26)
        } else if (w === "shotgun") {
            for (var i = 0; i < 11; i++) {
                var px = x + (Math.random()-0.5)*150, py = y + (Math.random()-0.5)*120
                beams.push({kind:"tracer", x:px, y:py, sx:sx, sy:sy, t:0, max:0.13})
                impact(px, py, "pellet", 15)
            }
            shake = Math.min(24, shake + 9)
        } else if (w === "laser") {
            beams.push({kind:"laser", x:x, y:y, sx:sx, sy:sy, t:0, max:0.12})
            impact(x, y, "laser", 30)
        } else if (w === "flamethrower") {
            beams.push({kind:"flame", x:x, y:y, sx:sx, sy:sy, t:0, max:0.16})
            impact(x + (Math.random()-0.5)*46, y + (Math.random()-0.5)*46, "flame", 38)
        } else if (["hammer","sledgehammer","mallet","jackhammer","axe"].indexOf(w) >= 0) {
            beams.push({kind:w, x:x, y:y, sx:x, sy:y, t:0,
                        max:w === "jackhammer" ? 0.12 : (w === "sledgehammer" ? 0.46 : 0.34)})
            impact(x + (w === "jackhammer" ? (Math.random()-0.5)*22 : 0),
                   y + (w === "jackhammer" ? (Math.random()-0.5)*22 : 0), w,
                   w === "sledgehammer" ? 96 : w === "axe" ? 72
                   : w === "mallet" ? 44 : w === "jackhammer" ? 30 : 58)
        } else if (w === "dynamite") {
            projectiles.push({kind:w, sx:x, sy:y, x:x, y:y, tx:x, ty:y, t:0, dur:1.15})
            buddyLine("Fuse lit… run! 🧨", "surprised")
        } else { // rocket / grenade / rock travel to the target
            var dur = w === "rocket" ? 0.55 : 0.8
            projectiles.push({kind:w, sx:sx, sy:sy, x:sx, y:sy, tx:x, ty:y, t:0, dur:dur})
        }
        destructionCanvas.requestPaint(); updateMask(); return true
    }
    // Updates the destruction.
    // UI: destruction playground overlay.
    function updateDestruction(dt) {
        updateSwarms(dt)
        if (gameKind === "jenga" && jengaFalling.length) {
            var floorY = height * 0.94
            for (var fi = 0; fi < jengaFalling.length; fi++) {
                var fb = jengaFalling[fi]
                fb.vy += 1500 * dt; fb.x += fb.vx * dt; fb.y += fb.vy * dt
                fb.rot += fb.vr * dt
                if (fb.y > floorY - fb.h) { fb.y = floorY - fb.h
                    fb.vy *= -0.32; fb.vx *= 0.72; fb.vr *= 0.55 }
            }
            destructionCanvas.requestPaint()
        }
        if (gameKind === "jenga" && jengaDrag < 0 && !jengaToppled
                && Math.abs(jengaWobble) > 0.0005) {
            jengaWobble *= Math.pow(0.02, dt) // tower settles
            destructionCanvas.requestPaint()
        }
        if (gameKind === "jigsaw" && gameReady && !gameOver)
            jigsawSeconds = Math.floor(Date.now() / 1000 - jigsawStartedAt)
        if (buddyShotAt > 0 && Date.now() / 1000 >= buddyShotAt
                && gameTurn === "buddy" && !gameOver) {
            buddyShotAt = 0; buddyGameShot() }
        if (shake > 0.1) {
            shakeX = (Math.random()-0.5) * shake; shakeY = (Math.random()-0.5) * shake
            shake *= Math.pow(0.0015, dt) // fast decay
        } else { shake = 0; shakeX = 0; shakeY = 0 }
        flash = Math.max(0, flash - dt * 2.4)
        var aliveB = []
        for (var bi = 0; bi < beams.length; bi++) {
            beams[bi].t += dt; if (beams[bi].t < beams[bi].max) aliveB.push(beams[bi])
        }
        beams = aliveB
        var aliveP = []
        for (var pi = 0; pi < projectiles.length; pi++) {
            var p = projectiles[pi]; p.t += dt
            var f = Math.min(1, p.t / p.dur)
            p.x = p.sx + (p.tx - p.sx) * f
            p.y = p.sy + (p.ty - p.sy) * f
                  - (p.kind === "rocket" || p.kind === "dynamite" || p.kind === "crossbow" ? 0
                     : p.kind === "dart" ? Math.sin(f * Math.PI) * 26
                     : p.kind === "arrow" ? Math.sin(f * Math.PI) * 90
                     : Math.sin(f * Math.PI) * 170) // lobbed arc
            if (p.kind === "rocket" && destDebris.length < 500)
                destDebris.push({x:p.x, y:p.y+12, vx:(Math.random()-0.5)*30, vy:55,
                    life:0, max:0.9, size:9+Math.random()*10, color:"#90a4ae",
                    shape:"smoke", rot:0, vr:0})
            if (f >= 1) {
                if (p.kind === "dart" || p.kind === "arrow") landGameShot(p)
                else if (p.kind === "crossbow") impact(p.tx, p.ty, "bolt", 56)
                else if (p.kind === "grenade-launcher") impact(p.tx, p.ty, "explosion", 76)
                else if (p.kind === "rocket") impact(p.tx, p.ty, "explosion", 115)
                else if (p.kind === "grenade") impact(p.tx, p.ty, "explosion", 82)
                else if (p.kind === "dynamite") impact(p.tx, p.ty, "explosion", 96)
                else impact(p.tx, p.ty, "rock", 52)
            } else aliveP.push(p)
        }
        projectiles = aliveP
        var aliveD = []
        for (var di = 0; di < destDebris.length; di++) {
            var d = destDebris[di]; d.life += dt
            d.x += d.vx * dt; d.y += d.vy * dt; d.rot += d.vr * dt
            if (d.shape !== "smoke" && d.shape !== "flame") d.vy += 760 * dt
            if (d.shape === "flame") { d.vy -= 130 * dt; d.size *= (1 - dt*0.7) }
            if (d.life < d.max && d.y < height + 40) aliveD.push(d)
        }
        destDebris = aliveD
        if (destruction && firingHeld
            && ["machine-gun","minigun","laser","flamethrower","chainsaw",
                "circular-saw","jackhammer","paint-splat","magic-wand"]
                .indexOf(weapon) >= 0)
            fireAt(aimX, aimY, weapon)
        if (destruction || decals.length || destDebris.length || projectiles.length || beams.length || swarms.length)
            destructionCanvas.requestPaint()
    }
    // Returns a deterministic pseudo-random value for the given seed.
    function seeded(seed, n) { // stable pseudo-random per decal
        var v = Math.sin(seed * 127.1 + n * 311.7) * 43758.5453
        return v - Math.floor(v)
    }
    // Draws the game target.
    // UI: snapshot game overlay.
    function drawGameTarget(ctx) {
        // Dartboard / archery target painted ON the snapshot picture.
        var darts = gameKind === "darts"
        ctx.save()
        ctx.shadowColor = "rgba(0,0,0,0.65)"; ctx.shadowBlur = 24
        ctx.fillStyle = "#263238"; ctx.beginPath()
        ctx.arc(targetX, targetY, targetR + 16, 0, 6.29); ctx.fill()
        ctx.shadowBlur = 0
        var rings = darts
            ? [[1,"#37474f"],[0.92,"#eceff1"],[0.78,"#263238"],[0.64,"#e53935"],
               [0.50,"#eceff1"],[0.36,"#263238"],[0.24,"#e53935"],[0.16,"#43a047"],
               [0.07,"#e53935"]]
            : [[1,"#eceff1"],[0.8,"#263238"],[0.6,"#42a5f5"],[0.4,"#e53935"],
               [0.2,"#ffd54f"],[0.08,"#ff8f00"]]
        for (var i = 0; i < rings.length; i++) {
            ctx.fillStyle = rings[i][1]; ctx.beginPath()
            ctx.arc(targetX, targetY, targetR * rings[i][0], 0, 6.29); ctx.fill()
            ctx.strokeStyle = "rgba(0,0,0,0.35)"; ctx.lineWidth = 1.5; ctx.stroke()
        }
        if (darts) { // sector spokes + numbers feel
            ctx.strokeStyle = "rgba(236,239,241,0.5)"; ctx.lineWidth = 2
            for (var sp = 0; sp < 20; sp++) {
                var a = sp / 20 * 6.283
                ctx.beginPath()
                ctx.moveTo(targetX + Math.cos(a) * targetR * 0.16,
                           targetY + Math.sin(a) * targetR * 0.16)
                ctx.lineTo(targetX + Math.cos(a) * targetR,
                           targetY + Math.sin(a) * targetR); ctx.stroke()
            }
        }
        ctx.fillStyle = "#ffffff"; ctx.font = "bold 20px sans-serif"
        ctx.textAlign = "center"; ctx.shadowColor = "rgba(0,0,0,0.8)"
        ctx.shadowBlur = 5
        ctx.fillText(darts ? "🎯 DESKTOP DARTS" : "🏹 DESKTOP ARCHERY",
                     targetX, targetY - targetR - 28)
        ctx.font = "bold 16px sans-serif"
        ctx.fillText(gameOver ? "MATCH OVER"
            : gameTurn === "erin" ? "Erin to " + (darts ? "throw" : "shoot")
                + " · " + gameShotsLeft + " left"
            : "Trio to " + (darts ? "throw" : "shoot") + " · "
                + gameShotsLeft + " left",
            targetX, targetY + targetR + 40)
        if (!darts) {
            ctx.fillStyle = "#b3e5fc"
            ctx.fillText("wind " + (gameWind > 0 ? "→ " : gameWind < 0 ? "← " : "calm ")
                         + Math.abs(gameWind).toFixed(1),
                         targetX, targetY + targetR + 64)
        }
        ctx.shadowBlur = 0
        // stuck darts/arrows (his and the product owner's) in the board/desktop
        for (var si = 0; si < gameShots.length; si++) {
            var q = gameShots[si]
            ctx.save(); ctx.translate(q.x, q.y)
            ctx.rotate(q.kind === "dart" ? -0.55 : -0.28)
            ctx.strokeStyle = q.who === "buddy" ? "#8F00FF" : "#40E0D0"
            ctx.lineWidth = 4; ctx.lineCap = "round"
            var len = q.kind === "dart" ? 54 : 92
            ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(-len, 0); ctx.stroke()
            ctx.fillStyle = q.who === "buddy" ? "#e53935" : "#ffd54f"
            ctx.beginPath(); ctx.moveTo(-len, 0)
            ctx.lineTo(-len - 16, -11); ctx.lineTo(-len - 6, 0)
            ctx.lineTo(-len - 16, 11); ctx.closePath(); ctx.fill()
            ctx.restore()
        }
        // draw-back aim: power bar + bow/dart hand hint
        if (aiming && gameTurn === "erin" && !gameOver) {
            ctx.strokeStyle = "rgba(255,255,255,0.85)"; ctx.lineWidth = 2.5
            ctx.beginPath()
            ctx.moveTo(aimStartX, aimStartY); ctx.lineTo(aimX, aimY); ctx.stroke()
            ctx.fillStyle = "rgba(20,26,46,0.88)"
            ctx.fillRect(aimX - 55, aimY + 30, 110, 16)
            ctx.fillStyle = aimPower > 0.92 ? "#e53935"
                          : aimPower > 0.55 ? "#ffd54f" : "#40E0D0"
            ctx.fillRect(aimX - 52, aimY + 33, 104 * aimPower, 10)
            ctx.fillStyle = "#ffffff"; ctx.font = "bold 14px sans-serif"
            ctx.fillText((darts ? "🎯 power " : "🏹 draw ")
                         + Math.round(aimPower * 100) + "%"
                         + (aimPower > 0.92 ? " TOO HARD!" : ""),
                         aimX, aimY + 64)
        }
        ctx.restore()
    }

    // Draws the jenga.
    // UI: snapshot game overlay.
    function drawJenga(ctx) {
        var g = jengaGeom()
        ctx.save()
        ctx.fillStyle = "rgba(10,14,24,0.45)"
        ctx.fillRect(0, 0, width, height) // dim snapshot, tower pops
        // table line + shadow
        ctx.fillStyle = "rgba(0,0,0,0.5)"
        ctx.beginPath(); ctx.ellipse(g.cx, g.baseY + 16, g.bw * 1.9, 20, 0, 0, 6.29); ctx.fill()
        ctx.fillStyle = "#ffffff"; ctx.font = "bold 22px sans-serif"
        ctx.textAlign = "center"; ctx.shadowColor = "rgba(0,0,0,0.85)"
        ctx.shadowBlur = 6
        ctx.fillText("🗼 ICON JENGA", g.cx, g.baseY - g.layers * g.bh - 44)
        ctx.font = "bold 16px sans-serif"
        ctx.fillText(gameOver ? (jengaToppled ? "TIMBER! 💥" : "YOU WIN! 🏆")
                     : "drag a block sideways out · " + jengaPulled
                       + "/12 pulled · " + gameScoreErin + " pts",
                     g.cx, g.baseY - g.layers * g.bh - 18)
        ctx.shadowBlur = 0
        // tower leans around its base while wobbling
        ctx.translate(g.cx, g.baseY); ctx.rotate(jengaWobble)
        ctx.translate(-g.cx, -g.baseY)
        for (var i = 0; i < jengaBlocks.length; i++) {
            var b = jengaBlocks[i]; if (b.gone) continue
            var r = jengaBlockRect(b)
            var dx = i === jengaDrag ? jengaDragDX : 0
            drawJengaBlock(ctx, r.x + dx, r.y, r.w, r.h, b,
                           i === jengaDrag, r.side)
        }
        ctx.restore()
        // toppled blocks tumble outside the lean transform
        for (var fi = 0; fi < jengaFalling.length; fi++) {
            var fb = jengaFalling[fi]
            ctx.save(); ctx.translate(fb.x + fb.w / 2, fb.y + fb.h / 2)
            ctx.rotate(fb.rot)
            drawJengaBlock(ctx, -fb.w / 2, -fb.h / 2, fb.w, fb.h, fb, false, false)
            ctx.restore()
        }
    }
    // Handles jenga round path.
    // UI: snapshot game overlay.
    function jengaRoundPath(ctx, x, y, w, h, r) {
        ctx.beginPath()
        ctx.moveTo(x + r, y); ctx.lineTo(x + w - r, y)
        ctx.quadraticCurveTo(x + w, y, x + w, y + r)
        ctx.lineTo(x + w, y + h - r)
        ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
        ctx.lineTo(x + r, y + h)
        ctx.quadraticCurveTo(x, y + h, x, y + h - r)
        ctx.lineTo(x, y + r)
        ctx.quadraticCurveTo(x, y, x + r, y); ctx.closePath()
    }
    // Draws the jenga block.
    // UI: snapshot game overlay.
    function drawJengaBlock(ctx, x, y, w, h, b, hot, side) {
        ctx.save()
        ctx.shadowColor = "rgba(0,0,0,0.55)"; ctx.shadowBlur = hot ? 16 : 7
        ctx.shadowOffsetY = 3
        ctx.fillStyle = b.color
        jengaRoundPath(ctx, x, y, w, h, 7); ctx.fill()
        ctx.shadowBlur = 0; ctx.shadowOffsetY = 0
        // wood-ish top light + end grain on side layers
        ctx.fillStyle = "rgba(255,255,255,0.28)"
        ctx.fillRect(x + 3, y + 3, w - 6, Math.max(4, h * 0.24))
        if (side) { ctx.fillStyle = "rgba(0,0,0,0.20)"
                    ctx.fillRect(x + w - 20, y + 3, 15, h - 6) }
        ctx.strokeStyle = hot ? "#ffffff" : "rgba(0,0,0,0.45)"
        ctx.lineWidth = hot ? 3 : 1.6
        jengaRoundPath(ctx, x, y, w, h, 7); ctx.stroke()
        ctx.font = Math.round(h * 0.62) + "px sans-serif"
        ctx.textAlign = "left"; ctx.textBaseline = "middle"
        ctx.fillText(b.glyph, x + 9, y + h / 2 + 1)
        ctx.fillStyle = "#ffffff"; ctx.font = "bold "
            + Math.round(h * 0.42) + "px sans-serif"
        ctx.shadowColor = "rgba(0,0,0,0.6)"; ctx.shadowBlur = 3
        ctx.fillText(b.label, x + h * 0.95, y + h / 2 + 1)
        ctx.restore(); ctx.textBaseline = "alphabetic"
    }
    // Draws the jigsaw frame.
    // UI: snapshot game overlay.
    function drawJigsawFrame(ctx) {
        ctx.save()
        ctx.fillStyle = "rgba(10,14,24,0.55)"
        ctx.fillRect(0, 0, width, height) // dim desktop around board
        ctx.strokeStyle = "#ffffff"; ctx.lineWidth = 3
        ctx.strokeRect(jigsawX - 3, jigsawY - 3, jigsawW + 6, jigsawH + 6)
        ctx.fillStyle = "#ffffff"; ctx.font = "bold 20px sans-serif"
        ctx.textAlign = "center"; ctx.shadowColor = "rgba(0,0,0,0.85)"
        ctx.shadowBlur = 6
        ctx.fillText(gameOver ? "🧩 DESKTOP JIGSAW — COMPLETE! 🏆"
                     : "🧩 DESKTOP JIGSAW — drag tiles home, they snap · "
                       + jigsawPlaced() + "/" + jigsawTiles.length
                       + " · " + jigsawMoves + " moves · " + jigsawSeconds + "s",
                     width / 2, jigsawY - 16)
        ctx.restore()
    }
    // Draws the destruction.
    // UI: destruction playground overlay.
    function drawDestruction(ctx) {
        ctx.clearRect(0, 0, width, height)
        ctx.save(); ctx.translate(shakeX, shakeY)
        if ((gameKind === "darts" || gameKind === "archery") && gameReady)
            drawGameTarget(ctx)
        if (gameKind === "jenga" && gameReady) drawJenga(ctx)
        if (gameKind === "jigsaw" && gameReady) drawJigsawFrame(ctx)
        // decals: the fake GUI damage (paint on our overlay only)
        for (var i = 0; i < decals.length; i++) {
            var d = decals[i]
            if (d.kind === "paint-splat") {
                // Random-colour splat: blobby centre, satellite drops, drips.
                ctx.fillStyle = d.color || "#e53935"
                ctx.globalAlpha = 0.92
                ctx.beginPath()
                for (var pai = 0; pai < 14; pai++) {
                    var paa = pai / 14 * 6.283
                    var par = d.r * (0.58 + seeded(d.seed, pai) * 0.55)
                    var pax = d.x + Math.cos(paa) * par
                    var pay = d.y + Math.sin(paa) * par * 0.82
                    if (pai === 0) ctx.moveTo(pax, pay)
                    else ctx.quadraticCurveTo(
                        d.x + Math.cos(paa - 0.22) * d.r,
                        d.y + Math.sin(paa - 0.22) * d.r * 0.82, pax, pay)
                }
                ctx.closePath(); ctx.fill()
                for (var pdi = 0; pdi < 18; pdi++) {
                    var pda = seeded(d.seed, 30+pdi) * 6.283
                    var pdr = d.r * (1.05 + seeded(d.seed, 60+pdi) * 1.15)
                    ctx.beginPath()
                    ctx.arc(d.x + Math.cos(pda)*pdr,
                            d.y + Math.sin(pda)*pdr*0.82,
                            2 + seeded(d.seed, 90+pdi) * 7, 0, 6.29)
                    ctx.fill()
                }
                ctx.lineCap = "round"; ctx.strokeStyle = d.color || "#e53935"
                for (var dri = 0; dri < 4; dri++) {
                    var drx = d.x + (seeded(d.seed, 120+dri)-0.5) * d.r * 1.2
                    ctx.lineWidth = 4 + seeded(d.seed, 140+dri) * 5
                    ctx.beginPath(); ctx.moveTo(drx, d.y + d.r*0.35)
                    ctx.lineTo(drx, d.y + d.r*(0.8+seeded(d.seed,160+dri)*0.9))
                    ctx.stroke()
                    ctx.beginPath()
                    ctx.arc(drx, d.y + d.r*(0.85+seeded(d.seed,160+dri)*0.9),
                            ctx.lineWidth*0.72, 0, 6.29); ctx.fill()
                }
                ctx.globalAlpha = 1
            } else if (d.kind === "stamp") {
                // Novelty ink stamp, slightly rotated like a real thump.
                ctx.save(); ctx.translate(d.x, d.y)
                ctx.rotate(seeded(d.seed, 7) * 0.55 - 0.275)
                ctx.globalAlpha = 0.88
                ctx.strokeStyle = d.color || "#8e24aa"; ctx.lineWidth = 5
                ctx.setLineDash([9, 5])
                ctx.beginPath(); ctx.arc(0, 0, d.r, 0, 6.29); ctx.stroke()
                ctx.setLineDash([])
                ctx.font = Math.round(d.r * 1.15) + "px sans-serif"
                ctx.textAlign = "center"; ctx.textBaseline = "middle"
                ctx.fillText(d.glyph || "🐾", 0, 2)
                ctx.restore(); ctx.globalAlpha = 1; ctx.textBaseline = "alphabetic"
            } else if (d.kind === "eaten") {
                // Chewed patch: ragged dark bite with pale gnawed rim.
                ctx.fillStyle = "rgba(12,8,5,0.9)"
                ctx.strokeStyle = d.color || "#3e2723"; ctx.lineWidth = 3
                ctx.beginPath()
                for (var eai = 0; eai < 12; eai++) {
                    var eaa = eai / 12 * 6.283
                    var ear = d.r * (0.55 + seeded(d.seed, eai) * 0.65)
                    var eax = d.x + Math.cos(eaa)*ear
                    var eay = d.y + Math.sin(eaa)*ear*0.78
                    if (eai === 0) ctx.moveTo(eax, eay); else ctx.lineTo(eax, eay)
                }
                ctx.closePath(); ctx.fill(); ctx.stroke()
                ctx.fillStyle = "rgba(215,185,138,0.75)"
                for (var eci = 0; eci < 7; eci++) {
                    ctx.beginPath()
                    ctx.arc(d.x + (seeded(d.seed,40+eci)-0.5)*d.r*1.7,
                            d.y + (seeded(d.seed,60+eci)-0.5)*d.r*1.25,
                            1.5 + seeded(d.seed,80+eci)*2.5, 0, 6.29)
                    ctx.fill()
                }
            } else if (d.kind === "scorch") {
                var g = ctx.createRadialGradient(d.x, d.y, 2, d.x, d.y, d.r)
                g.addColorStop(0, "rgba(8,6,5,0.92)")
                g.addColorStop(0.55, "rgba(46,26,16,0.78)")
                g.addColorStop(1, "rgba(46,26,16,0)")
                ctx.fillStyle = g; ctx.beginPath(); ctx.arc(d.x, d.y, d.r, 0, 6.29); ctx.fill()
            } else if (d.kind === "hole") {
                ctx.fillStyle = "#050607"; ctx.strokeStyle = "rgba(236,239,241,0.8)"
                ctx.lineWidth = 1.6; ctx.beginPath()
                for (var hi = 0; hi < 9; hi++) {
                    var ha = hi / 9 * 6.283, hr = d.r * (0.65 + seeded(d.seed, hi) * 0.6)
                    var hx2 = d.x + Math.cos(ha) * hr, hy2 = d.y + Math.sin(ha) * hr
                    if (hi === 0) ctx.moveTo(hx2, hy2); else ctx.lineTo(hx2, hy2)
                }
                ctx.closePath(); ctx.fill(); ctx.stroke()
            } else if (d.kind === "fire") {
                // living flames over the snapshot, flickering
                var ft = Date.now() / 130 + d.seed
                for (var fj = 0; fj < 5; fj++) {
                    var fx2 = d.x + (seeded(d.seed, fj) - 0.5) * d.r * 1.5
                    var fh = d.r * (0.8 + 0.45 * Math.sin(ft + fj * 1.7))
                    var fg2 = ctx.createRadialGradient(fx2, d.y, 1, fx2, d.y - fh * 0.4, fh)
                    fg2.addColorStop(0, "rgba(255,213,79,0.95)")
                    fg2.addColorStop(0.5, "rgba(255,111,0,0.8)")
                    fg2.addColorStop(1, "rgba(229,57,53,0)")
                    ctx.fillStyle = fg2; ctx.beginPath()
                    ctx.ellipse(fx2, d.y - fh * 0.35, d.r * 0.34, fh * 0.62, 0, 0, 6.29)
                    ctx.fill()
                }
            } else if (d.kind === "dent") {
                var dg = ctx.createRadialGradient(d.x-d.r*0.3, d.y-d.r*0.3, 2, d.x, d.y, d.r)
                dg.addColorStop(0, "rgba(255,255,255,0.34)")
                dg.addColorStop(0.7, "rgba(30,34,40,0.42)")
                dg.addColorStop(1, "rgba(30,34,40,0)")
                ctx.fillStyle = dg; ctx.beginPath(); ctx.arc(d.x, d.y, d.r, 0, 6.29); ctx.fill()
            } else if (d.kind === "cut" || d.kind === "cut-round") {
                // saw groove: dark kerf, bright torn edges, tooth marks
                ctx.lineCap = "round"
                ctx.strokeStyle = "rgba(5,6,8,0.94)"; ctx.lineWidth = d.r
                ctx.beginPath(); ctx.moveTo(d.x, d.y); ctx.lineTo(d.x2, d.y2); ctx.stroke()
                ctx.strokeStyle = d.kind === "cut-round"
                    ? "rgba(255,183,77,0.85)" : "rgba(215,204,200,0.8)"
                ctx.lineWidth = 1.8
                var cdx = d.x2-d.x, cdy = d.y2-d.y
                var clen = Math.max(1, Math.sqrt(cdx*cdx+cdy*cdy))
                var cnx = -cdy/clen, cny = cdx/clen
                for (var side = -1; side <= 1; side += 2) {
                    ctx.beginPath()
                    ctx.moveTo(d.x + cnx*d.r*0.55*side, d.y + cny*d.r*0.55*side)
                    ctx.lineTo(d.x2 + cnx*d.r*0.55*side, d.y2 + cny*d.r*0.55*side)
                    ctx.stroke()
                }
                ctx.strokeStyle = "rgba(255,255,255,0.55)"; ctx.lineWidth = 1.2
                for (var ti = 0; ti < 5; ti++) {
                    var tf = (ti + seeded(d.seed, ti)) / 5
                    var txp = d.x + cdx*tf, typ = d.y + cdy*tf
                    ctx.beginPath(); ctx.moveTo(txp - cnx*d.r*0.7, typ - cny*d.r*0.7)
                    ctx.lineTo(txp + cnx*d.r*0.7, typ + cny*d.r*0.7); ctx.stroke()
                }
            } else if (d.kind === "chop") {
                // axe wedge bite with splintered lips
                ctx.save(); ctx.translate(d.x, d.y); ctx.rotate(seeded(d.seed, 3) * 1.2 - 0.6)
                ctx.fillStyle = "#050607"; ctx.beginPath()
                ctx.moveTo(-d.r, -d.r*0.22); ctx.lineTo(d.r*0.75, 0); ctx.lineTo(-d.r, d.r*0.22)
                ctx.closePath(); ctx.fill()
                ctx.strokeStyle = "rgba(255,213,170,0.9)"; ctx.lineWidth = 2.4; ctx.stroke()
                ctx.strokeStyle = "rgba(215,204,200,0.75)"; ctx.lineWidth = 1.6
                for (var spi = 0; spi < 7; spi++) {
                    var spa = -0.9 + spi * 0.3
                    ctx.beginPath(); ctx.moveTo(0, 0)
                    ctx.lineTo(Math.cos(spa)*d.r*(0.7+seeded(d.seed,spi)*0.6),
                               Math.sin(spa)*d.r*(0.7+seeded(d.seed,spi+9)*0.6)); ctx.stroke()
                }
                ctx.restore()
            } else if (d.kind === "bolt") {
                ctx.save(); ctx.translate(d.x, d.y); ctx.rotate(-0.7)
                ctx.strokeStyle = "#d7ccc8"; ctx.lineWidth = 4; ctx.lineCap = "round"
                ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(-d.r*1.7, 0); ctx.stroke()
                ctx.fillStyle = "#e53935"; ctx.beginPath()
                ctx.moveTo(-d.r*1.7, 0); ctx.lineTo(-d.r*2.05, -11); ctx.lineTo(-d.r*1.9, 0)
                ctx.lineTo(-d.r*2.05, 11); ctx.closePath(); ctx.fill(); ctx.restore()
            } else if (d.kind === "crack") {
                ctx.strokeStyle = "rgba(240,248,255,0.88)"; ctx.lineCap = "round"
                for (var ci = 0; ci < 8; ci++) {
                    var ca = seeded(d.seed, ci) * 6.283
                    var cx = d.x, cy = d.y, steps = 4
                    ctx.lineWidth = 2.1
                    ctx.beginPath(); ctx.moveTo(cx, cy)
                    for (var cs = 0; cs < steps; cs++) {
                        ca += (seeded(d.seed, ci*10+cs) - 0.5) * 0.85
                        var seg = d.r / steps * (0.65 + seeded(d.seed, ci*20+cs) * 0.7)
                        cx += Math.cos(ca) * seg; cy += Math.sin(ca) * seg
                        ctx.lineTo(cx, cy)
                    }
                    ctx.stroke()
                    // branch crack
                    ctx.lineWidth = 1.1; ctx.beginPath(); ctx.moveTo(cx, cy)
                    ctx.lineTo(cx + Math.cos(ca+0.8)*d.r*0.3, cy + Math.sin(ca+0.8)*d.r*0.3)
                    ctx.stroke()
                }
            }
        }
        // autonomous ant/termite swarms eating their patch
        for (var swi = 0; swi < swarms.length; swi++) {
            var swarm = swarms[swi]
            var fade = swarm.age > swarm.life
                ? Math.max(0, 1 - (swarm.age - swarm.life) / 3) : 1
            ctx.save(); ctx.globalAlpha = 0.16 * fade
            ctx.strokeStyle = swarm.kind === "termite-swarm"
                              ? "#d7b98a" : "#8d6e63"
            ctx.lineWidth = 2; ctx.setLineDash([7, 8])
            ctx.beginPath()
            ctx.ellipse(swarm.cx, swarm.cy,
                        swarm.radius * Math.min(1.75, 0.72 + swarm.age*0.045),
                        swarm.radius * 0.72
                            * Math.min(1.75, 0.72 + swarm.age*0.045),
                        0, 0, 6.29); ctx.stroke(); ctx.setLineDash([])
            ctx.restore()
            for (var agi = 0; agi < swarm.agents.length; agi++) {
                var agent = swarm.agents[agi]
                ctx.save(); ctx.translate(agent.x, agent.y)
                ctx.rotate(agent.angle); ctx.globalAlpha = fade
                var body = swarm.kind === "termite-swarm"
                           ? "#e8dcc3" : "#263238"
                var head = swarm.kind === "termite-swarm"
                           ? "#b08968" : "#4e342e"
                ctx.strokeStyle = head; ctx.lineWidth = 1.4; ctx.lineCap = "round"
                var wiggle = Math.sin(agent.phase * 3 + agi) * 3
                for (var leg = -1; leg <= 1; leg++) {
                    ctx.beginPath(); ctx.moveTo(leg*3.4, 0)
                    ctx.lineTo(leg*4.2 + wiggle, -6); ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(leg*3.4, 0)
                    ctx.lineTo(leg*4.2 - wiggle, 6); ctx.stroke()
                }
                ctx.fillStyle = body
                ctx.beginPath(); ctx.ellipse(-5, 0, 6.5, 4.2, 0, 0, 6.29); ctx.fill()
                ctx.beginPath(); ctx.ellipse(1.5, 0, 4.2, 3.2, 0, 0, 6.29); ctx.fill()
                ctx.fillStyle = head
                ctx.beginPath(); ctx.arc(7, 0, 3.4, 0, 6.29); ctx.fill()
                ctx.strokeStyle = head
                ctx.beginPath(); ctx.moveTo(9.5, -1.5)
                ctx.quadraticCurveTo(14, -6, 17, -5); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(9.5, 1.5)
                ctx.quadraticCurveTo(14, 6, 17, 5); ctx.stroke()
                ctx.restore()
            }
        }
        ctx.globalAlpha = 1
        // beams / tracers / flame cone / hammer swing
        for (var bi2 = 0; bi2 < beams.length; bi2++) {
            var b = beams[bi2], bf = 1 - b.t / b.max
            if (["paint-splat","stamp","ant-swarm","termite-swarm",
                 "magic-wand"].indexOf(b.kind) >= 0) {
                ctx.save(); ctx.translate(b.x, b.y)
                ctx.globalAlpha = Math.max(0.25, bf)
                if (b.kind === "magic-wand") {
                    ctx.strokeStyle = "rgba(64,224,208,0.9)"; ctx.lineWidth = 3
                    ctx.setLineDash([8, 7])
                    ctx.beginPath(); ctx.arc(0, 0, 58, 0, 6.29); ctx.stroke()
                    ctx.setLineDash([])
                    ctx.rotate(-0.65 + Math.sin(Date.now()/90) * 0.14)
                } else if (b.kind === "stamp") {
                    ctx.translate(0, -34 + (1-bf) * 34)
                } else if (b.kind === "paint-splat") {
                    ctx.rotate((1-bf) * 0.8)
                }
                ctx.font = "54px sans-serif"; ctx.textAlign = "center"
                ctx.fillText(weaponInfo[b.kind].icon, 0, -18)
                ctx.restore(); ctx.globalAlpha = 1
            } else if (b.kind === "tracer") {
                ctx.strokeStyle = "rgba(255,213,79," + (0.85*bf) + ")"; ctx.lineWidth = 2.4
                ctx.beginPath(); ctx.moveTo(b.sx, b.sy); ctx.lineTo(b.x, b.y); ctx.stroke()
            } else if (b.kind === "laser") {
                ctx.strokeStyle = "rgba(229,57,53," + (0.35*bf) + ")"; ctx.lineWidth = 11
                ctx.beginPath(); ctx.moveTo(b.sx, b.sy); ctx.lineTo(b.x, b.y); ctx.stroke()
                ctx.strokeStyle = "rgba(255,255,255," + bf + ")"; ctx.lineWidth = 3
                ctx.beginPath(); ctx.moveTo(b.sx, b.sy); ctx.lineTo(b.x, b.y); ctx.stroke()
            } else if (b.kind === "flame") {
                var fg = ctx.createLinearGradient(b.sx, b.sy, b.x, b.y)
                fg.addColorStop(0, "rgba(255,213,79,0.9)")
                fg.addColorStop(0.6, "rgba(255,111,0,0.75)")
                fg.addColorStop(1, "rgba(229,57,53,0.12)")
                ctx.fillStyle = fg; ctx.beginPath()
                var ang = Math.atan2(b.y-b.sy, b.x-b.sx), spread = 0.16
                ctx.moveTo(b.sx, b.sy)
                ctx.lineTo(b.x + Math.cos(ang+spread)*70, b.y + Math.sin(ang+spread)*70)
                ctx.lineTo(b.x + Math.cos(ang-spread)*70, b.y + Math.sin(ang-spread)*70)
                ctx.closePath(); ctx.fill()
            } else if (b.kind === "sniper") {
                ctx.strokeStyle = "rgba(255,255,255," + bf + ")"; ctx.lineWidth = 4
                ctx.beginPath(); ctx.moveTo(b.sx, b.sy); ctx.lineTo(b.x, b.y); ctx.stroke()
                ctx.strokeStyle = "rgba(255,213,79," + (0.7*bf) + ")"; ctx.lineWidth = 9
                ctx.beginPath(); ctx.moveTo(b.sx, b.sy); ctx.lineTo(b.x, b.y); ctx.stroke()
            } else if (b.kind === "chainsaw") {
                ctx.save(); ctx.translate(b.x, b.y)
                ctx.rotate(Math.sin(Date.now()/28) * 0.06) // engine judder
                ctx.fillStyle = "#37474f"; ctx.strokeStyle = "#eceff1"; ctx.lineWidth = 2
                ctx.beginPath(); ctx.ellipse(28, 0, 52, 11, 0, 0, 6.29); ctx.fill(); ctx.stroke()
                ctx.fillStyle = "#ffd54f"
                for (var cti = 0; cti < 11; cti++) {
                    var ctxp = -16 + cti * 9
                    ctx.beginPath(); ctx.moveTo(ctxp, -11); ctx.lineTo(ctxp+4, -17); ctx.lineTo(ctxp+8, -11)
                    ctx.closePath(); ctx.fill()
                    ctx.beginPath(); ctx.moveTo(ctxp, 11); ctx.lineTo(ctxp+4, 17); ctx.lineTo(ctxp+8, 11)
                    ctx.closePath(); ctx.fill()
                }
                ctx.fillStyle = "#e53935"; ctx.fillRect(-58, -20, 42, 40)
                ctx.fillStyle = "#263238"; ctx.fillRect(-70, -8, 14, 16)
                ctx.font = "24px sans-serif"; ctx.textAlign = "center"; ctx.fillText("🪚", -37, 8)
                ctx.restore()
            } else if (b.kind === "circular-saw") {
                ctx.save(); ctx.translate(b.x, b.y)
                var spin = Date.now() / 18
                ctx.fillStyle = "#b0bec5"; ctx.strokeStyle = "#eceff1"; ctx.lineWidth = 2.5
                ctx.beginPath()
                for (var sti = 0; sti < 28; sti++) {
                    var sta = spin + sti / 28 * 6.283, str = sti % 2 ? 34 : 42
                    var stx = Math.cos(sta)*str, sty = Math.sin(sta)*str
                    if (sti === 0) ctx.moveTo(stx, sty); else ctx.lineTo(stx, sty)
                }
                ctx.closePath(); ctx.fill(); ctx.stroke()
                ctx.fillStyle = "#37474f"; ctx.beginPath(); ctx.arc(0, 0, 9, 0, 6.29); ctx.fill()
                ctx.fillStyle = "#e53935"; ctx.fillRect(-14, -58, 28, 24)
                ctx.restore()
            } else if (["hammer","sledgehammer","mallet","jackhammer","axe"].indexOf(b.kind) >= 0) {
                ctx.save(); ctx.translate(b.x, b.y)
                var swing = b.kind === "jackhammer"
                    ? Math.sin(Date.now()/24) * 0.12
                    : -1.9 + (b.t / b.max) * 2.1
                ctx.rotate(swing)
                ctx.font = (b.kind === "sledgehammer" ? "86px" : b.kind === "axe" ? "72px" : "58px")
                           + " sans-serif"; ctx.textAlign = "center"
                ctx.fillText(b.kind === "axe" ? "🪓" : b.kind === "mallet" ? "🪵"
                             : b.kind === "jackhammer" ? "🚧" : "🔨", 0, -34)
                ctx.restore()
            }
        }
        // projectiles
        for (var pi2 = 0; pi2 < projectiles.length; pi2++) {
            var p2 = projectiles[pi2]
            ctx.save(); ctx.translate(p2.x, p2.y)
            if (p2.kind === "rocket") {
                ctx.rotate(Math.atan2(p2.ty-p2.sy, p2.tx-p2.sx) + Math.PI/2)
                ctx.font = "46px sans-serif"; ctx.textAlign = "center"; ctx.fillText("🚀", 0, 16)
            } else if (p2.kind === "dart" || p2.kind === "arrow") {
                ctx.rotate(Math.atan2(p2.ty-p2.sy, p2.tx-p2.sx))
                ctx.strokeStyle = p2.who === "buddy" ? "#8F00FF" : "#40E0D0"
                ctx.lineWidth = 4; ctx.lineCap = "round"
                var plen = p2.kind === "dart" ? 46 : 84
                ctx.beginPath(); ctx.moveTo(-plen/2, 0); ctx.lineTo(plen/2, 0); ctx.stroke()
                ctx.fillStyle = "#eceff1"; ctx.beginPath()
                ctx.moveTo(plen/2 + 12, 0); ctx.lineTo(plen/2 - 4, -6)
                ctx.lineTo(plen/2 - 4, 6); ctx.closePath(); ctx.fill()
                ctx.fillStyle = p2.who === "buddy" ? "#e53935" : "#ffd54f"
                ctx.beginPath(); ctx.moveTo(-plen/2, 0)
                ctx.lineTo(-plen/2 - 15, -11); ctx.lineTo(-plen/2 - 5, 0)
                ctx.lineTo(-plen/2 - 15, 11); ctx.closePath(); ctx.fill()
            } else if (p2.kind === "crossbow") {
                ctx.rotate(Math.atan2(p2.ty-p2.sy, p2.tx-p2.sx))
                ctx.strokeStyle = "#d7ccc8"; ctx.lineWidth = 4; ctx.lineCap = "round"
                ctx.beginPath(); ctx.moveTo(-26, 0); ctx.lineTo(18, 0); ctx.stroke()
                ctx.fillStyle = "#eceff1"; ctx.beginPath()
                ctx.moveTo(30, 0); ctx.lineTo(14, -7); ctx.lineTo(14, 7); ctx.closePath(); ctx.fill()
                ctx.fillStyle = "#e53935"; ctx.beginPath()
                ctx.moveTo(-26, 0); ctx.lineTo(-38, -10); ctx.lineTo(-34, 0); ctx.lineTo(-38, 10)
                ctx.closePath(); ctx.fill()
            } else if (p2.kind === "grenade" || p2.kind === "grenade-launcher") {
                ctx.rotate(p2.t * 9); ctx.font = "38px sans-serif"
                ctx.textAlign = "center"; ctx.fillText("💣", 0, 13)
            } else if (p2.kind === "dynamite") {
                ctx.font = "42px sans-serif"; ctx.textAlign = "center"; ctx.fillText("🧨", 0, 14)
                ctx.strokeStyle = "#ffd54f"; ctx.lineWidth = 2.4
                var sparkR = 7 + Math.sin(Date.now()/45) * 3
                ctx.beginPath(); ctx.arc(8, -24, sparkR, 0, 6.29); ctx.stroke()
                ctx.fillStyle = "#ffffff"; ctx.font = "bold 15px sans-serif"
                ctx.fillText(Math.max(0, p2.dur - p2.t).toFixed(1), 0, 38)
            } else { // rock
                ctx.rotate(p2.t * 7); ctx.fillStyle = "#78909c"
                ctx.strokeStyle = "#37474f"; ctx.lineWidth = 2.5; ctx.beginPath()
                var rp = [[-17,-8],[-6,-18],[13,-13],[19,4],[7,17],[-12,14]]
                for (var ri = 0; ri < rp.length; ri++)
                    if (ri === 0) ctx.moveTo(rp[ri][0], rp[ri][1]); else ctx.lineTo(rp[ri][0], rp[ri][1])
                ctx.closePath(); ctx.fill(); ctx.stroke()
            }
            ctx.restore()
        }
        // debris / smoke / flames
        for (var di2 = 0; di2 < destDebris.length; di2++) {
            var q = destDebris[di2], qa = Math.max(0, 1 - q.life / q.max)
            ctx.save(); ctx.translate(q.x, q.y); ctx.rotate(q.rot)
            if (q.shape === "smoke") {
                ctx.globalAlpha = qa * 0.34; ctx.fillStyle = q.color
                ctx.beginPath(); ctx.arc(0, 0, q.size * (1 + q.life*0.7), 0, 6.29); ctx.fill()
            } else if (q.shape === "spark") {
                ctx.globalAlpha = qa; ctx.strokeStyle = q.color; ctx.lineWidth = 2
                ctx.lineCap = "round"; ctx.beginPath(); ctx.moveTo(-9, 0); ctx.lineTo(4, 0); ctx.stroke()
            } else if (q.shape === "flame") {
                ctx.globalAlpha = qa * 0.9; ctx.fillStyle = q.color
                ctx.beginPath(); ctx.ellipse(0, 0, q.size*0.75, q.size*1.5, 0, 0, 6.29); ctx.fill()
            } else {
                ctx.globalAlpha = qa; ctx.fillStyle = q.color
                ctx.fillRect(-q.size/2, -q.size/2, q.size, q.size * 0.72)
            }
            ctx.restore()
        }
        ctx.globalAlpha = 1
        if (flash > 0.01) {
            ctx.fillStyle = "rgba(255,224,150," + flash + ")"
            ctx.fillRect(-30, -30, width + 60, height + 60)
        }
        // crosshair
        if (destruction && aimX >= 0) {
            ctx.strokeStyle = "#e53935"; ctx.lineWidth = 2.4
            ctx.beginPath(); ctx.arc(aimX, aimY, 17, 0, 6.29); ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(aimX-26, aimY); ctx.lineTo(aimX-8, aimY)
            ctx.moveTo(aimX+8, aimY); ctx.lineTo(aimX+26, aimY)
            ctx.moveTo(aimX, aimY-26); ctx.lineTo(aimX, aimY-8)
            ctx.moveTo(aimX, aimY+8); ctx.lineTo(aimX, aimY+26); ctx.stroke()
            ctx.fillStyle = "#ffffff"; ctx.font = "bold 14px sans-serif"; ctx.textAlign = "left"
            ctx.shadowColor = "rgba(0,0,0,0.85)"; ctx.shadowBlur = 4
            ctx.fillText(gameKind === "darts" ? "🎯 drag back, release to throw"
                         : gameKind === "archery" ? "🏹 drag back, release to shoot"
                         : gameKind === "jenga" ? "🗼 drag a block out sideways"
                         : gameKind === "jigsaw" ? "🧩 drag a tile home"
                         : weaponInfo[weapon].icon + " " + weaponInfo[weapon].label,
                         aimX + 24, aimY - 18)
            ctx.shadowBlur = 0
        }
        ctx.restore()
    }

    Connections {
        target: Buddy
        // Handles the command change or event.
        // UI: companion API state shown in the right-click panel.
        function onCommand(json) {
            var o = JSON.parse(json)
            if (o.type === "custom-animation") {
                root.playCustom(o.definition)
                if (o.text) { root.bubbleText = o.text; bubbleTimer.restart() }
            }
            else if (o.type === "say") root.say(o.text || "", o.animation || "")
            else if (o.type === "animate" || o.type === "emote") root.play(o.animation || o.emote || "wave")
            else if (o.type === "destruction") {
                var act = o.action || "on"
                if (act === "off") root.setDestruction(false)
                else if (act === "repair" || act === "clean") root.repairDestruction()
                else if (act === "select" || act === "weapon") root.selectWeapon(o.weapon || "", !!o.shout)
                else if (act === "fire" || act === "shoot")
                    root.fireAt(o.x !== undefined ? o.x : root.width*0.55,
                                o.y !== undefined ? o.y : root.height*0.42,
                                o.weapon || root.weapon)
                else if (act === "shout") root.parseShout(o.text || o.shout || "")
                else if (act === "carnage") root.startGame("carnage")
                else if (act === "darts") root.startGame("darts")
                else if (act === "archery") root.startGame("archery")
                else if (act === "jenga") root.startGame("jenga")
                else if (act === "jigsaw") root.startGame("jigsaw")
                else if (act === "invite") root.inviteGame(true, o.game || "")
                else root.setDestruction(true)
            }
            else if (o.type === "move") {
                if (o.perch) { root.perch = o.perch; root.saveCfg() }
                if (o.x !== undefined && !root.dragging) buddy.x = Math.max(0, Math.min(root.width - root.buddySize, o.x))
                root.play("walk")
            }
            else if (o.type === "control") {
                var act = o.action || "walkTo"
                if (act === "stop") root.stopControl(o.clearQueue === true)
                else if (act === "follow") {
                    root.followTarget = o.target || "cursor"
                    root.followUntil = Date.now() / 1000 + (o.seconds || 20)
                    root.reportEvent("follow-start", root.followTarget)
                } else if (act === "patrol") {
                    root.enqueueScript([{type: "patrol", points: o.points,
                        pauseSeconds: o.pauseSeconds, run: o.run,
                        speed: o.speed}], o.replace === true, "patrol")
                } else if (act === "face") {
                    root.facing = o.facing === -1 ? -1 : 1
                } else if (act === "jump") {
                    root.vy = -620; root.vx = root.facing * 60
                    root.airborne = true; root.play("jump")
                } else { // walkTo / moveTo / runTo: AI picks where he walks
                    o.type = act; root.startMove(o)
                }
                root.reportState()
            }
            else if (o.type === "script") {
                root.enqueueScript(o.steps || [], o.replace !== false,
                                   o.name || "script")
            }
            else if (o.type === "queue") {
                var qa = o.action || "clear"
                if (qa === "clear") root.stopControl(true)
                else if (qa === "pause") root.queuePaused = true
                else if (qa === "resume") root.queuePaused = false
                else if (qa === "skip") root.finishStep()
                root.reportState()
            }
            else if (o.type === "joke") {
                root.tellJoke(o.adult === true, o.speak !== false)
                root.reportState()
            }
            else if (o.type === "fact") {
                root.tellFact(o.category || "", o.speak !== false)
                root.reportState()
            }
        }
        // Handles the transcript change or event.
        // UI: talk controls and speech bubble.
        function onTranscript(text) {
            // Shout a weapon ("machine gun!", "laser!", "repair!") and
            // he equips / fires / cleans; anything else is conversation.
            if (!root.parseShout(text)) root.say("You said: " + text, "listen")
        }
        // Handles the voice status change or event.
        // UI: talk controls and speech bubble.
        function onVoiceStatus(text) { root.statusText = text; statusTimer.restart() }
        // Handles the listening changed change or event.
        // UI: talk controls and speech bubble.
        function onListeningChanged(on) {
            root.listening = on
            if (on) root.play("listen")
            else if (root.anim === "listen") root.play("think")
        }
        // Handles the shortcut status changed change or event.
        // UI: talk controls and speech bubble.
        function onShortcutStatusChanged(status) { root.shortcutStatus = status }
        // Handles the snapshot ready change or event.
        // UI: snapshot game overlay.
        function onSnapshotReady(json) {
            var o = JSON.parse(json)
            root.captureHide = false
            root.snapshotSource = o.url || ""
            root.snapshotStatus = o.source === "fake-fallback"
                ? "⚠ Snapshot denied/no tool — FAKE desktop, still wreckable"
                : "📸 Snapshot via " + o.source + " — damage is paint on the picture"
            if (root.gameKind === "jenga" || root.gameKind === "jigsaw") {
                if (root.gameKind === "jenga") root.setupJenga()
                else root.setupJigsaw()
                root.gameReady = true
                root.buddyLine(root.gameKind === "jenga"
                    ? "Icon tower's up! Drag a block sideways out — 12 pulled and standing wins, empty a layer and TIMBER. 🗼"
                    : "Your desktop, shuffled! Drag each tile home — right spot snaps and locks. 🧩",
                    "point")
                root.destructionCanvas.requestPaint()
            } else if (root.gameKind === "darts" || root.gameKind === "archery") {
                root.layoutTarget(); root.gameReady = true
                root.buddyLine(root.gameKind === "darts"
                    ? "Dartboard's on your desktop! Drag back + release to throw — 3 darts, then I throw and damage the screen too. 🎯"
                    : "Target's on your desktop! Drag back to draw the bow, mind the wind, release to shoot — then my arrows. 🏹",
                    "point")
            } else {
                root.carnageRoundEndsAt = Date.now() / 1000 + 90
                root.carnageRoundOver = false
                root.buddyLine("90 seconds! Wreck the picture, Erin! "
                    + "Combo hits score more! 💥", "celebrate")
            }
            root.updateMask(); root.reportState()
        }
    }
    Timer { id: bubbleTimer; interval: 6000; onTriggered: { root.bubbleText = ""; if (root.anim==="talk") root.play("idle") } }
    Timer { id: statusTimer; interval: 5000; onTriggered: root.statusText = "" }
    Timer { id: captureTimer; interval: 450
            onTriggered: Buddy.captureDesktopSnapshot() }

    // Behaviour brain (product direction: infinitely entertaining, not annoying):
    // shuffle-bag antics (all 93 before any repeat), jokes on a long
    // cooldown, micro-behaviors between, mood/energy drift. Never
    // interrupts the product owner (drag/mic/panel), an AI script, or destruction.
    Timer {
        interval: 2000; running: root.wander && root.autonomous
            && !root.dragging && !root.airborne; repeat: true
        onTriggered: {
            var now = Date.now() / 1000
            root.energy = 0.55 + 0.4 * Math.sin(now / 420)
            root.mood = root.energy > 0.8 ? "hyper"
                      : root.energy > 0.55 ? "playful"
                      : root.energy > 0.3 ? "chill" : "sleepy"
            if (root.destruction || root.seq || root.customAnim
                || root.currentStep || root.scriptQueue.length
                || root.moveTarget || root.followUntil > now
                || root.listening || panel.visible || menuPanel.visible
                || root.pendingPunchline
                || ["talk","listen","dance","celebrate"].indexOf(root.anim) >= 0)
                return
            if (root.anim === "sleep" && Math.random() < 0.8) return
            // Desktop Carnage invite: occasionally, never nagging
            if (root.carnageInvites && now >= root.nextCarnageInviteAt
                    && root.mood !== "sleepy") {
                root.inviteGame(false); return }
            // random facts: bear/tech/space/nature, spaced out
            if (root.factsEnabled && now >= root.nextFactAt) {
                root.nextFactAt = now + Math.max(120, root.factMinutes * 60
                    * (0.7 + Math.random() * 0.9))
                root.tellFact("", true); return
            }
            // jokes: spaced minutes apart, dirty only if the product owner opted in
            if (root.jokesEnabled && now >= root.nextJokeAt) {
                root.nextJokeAt = now + Math.max(90, root.jokeMinutes * 60
                    * (0.7 + Math.random() * 0.9))
                root.tellJoke(root.adultHumor && Math.random() < 0.55, true)
                return
            }
            // big antic from the no-repeat bag
            if (root.sequencesEnabled && now >= root.nextAnticAt) {
                root.nextAnticAt = now + root.anticSeconds
                    * (0.65 + Math.random() * 1.05)
                    * (root.mood === "sleepy" ? 1.8 : 1)
                root.play(root.nextFromBag("anticBag", root.anticNames))
                return
            }
            if (now < root.nextMicroAt) return
            root.nextMicroAt = now + 6 + Math.random() * 9
            var micro = root.nextFromBag("microBag",
                ["walk-random","walk-random","walk-random","wave","think",
                 "stretch","yawn","peek","sit","type","spin","bow","shrug",
                 "clap","laugh","love","surprised","hide","idle","point",
                 "dance","celebrate","jump","stumble","run-random",
                 "weather","look-cursor","look-cursor","idle","sit"])
            if (micro === "walk-random")
                root.startMove({type: "walkTo", target: "random"})
            else if (micro === "run-random" && root.mood !== "sleepy")
                root.startMove({type: "runTo", target: "random"})
            else if (micro === "weather")
                root.play(["confetti-rain","snow","leaves","star-rain"]
                          [Math.floor(Math.random() * 4)])
            else if (micro === "look-cursor") {
                var cp = {x: root.width / 2}
                try { cp = JSON.parse(Buddy.cursorPosJson()) } catch (e) {}
                root.facing = cp.x >= buddy.x + root.buddySize / 2 ? 1 : -1
                root.play("peek")
            } else root.play(micro)
        }
    }
    Timer { // AI state feed: GET /state is always fresh
        interval: 5000; running: true; repeat: true
        onTriggered: root.reportState()
    }
    // Perf (product direction: "unusably slow"): the old clock ran 30fps forever,
    // even asleep/idle, recomputing the pose and re-binding the whole
    // 3D rig each tick on a full-screen transparent window. Now the
    // frame rate follows activity: 30fps only while something is
    // actually moving/playing, 15fps idle, 8fps asleep. dt is real
    // elapsed time, so motion speed is unchanged at every rate.
    readonly property bool frameActive: root.dragging || root.airborne
        || root.destruction || root.seq !== "" || root.customAnim !== null
        || root.moveTarget !== null || root.currentStep !== null
        || root.particles.length > 0 || root.rainParticles.length > 0
        || root.weatherMode !== "" || root.listening
        || ["walk","run","dance","celebrate","jump","spin","talk",
            "listen","wave","type","stumble"].indexOf(root.anim) >= 0
    Timer { // physics + walk + anim clock, adaptive rate
        id: frameTimer
        interval: root.frameActive ? 33 : (root.anim === "sleep" ? 125 : 66)
        running: true; repeat: true
        onTriggered: {
            var dt = interval / 1000
            root.animT += dt
            root.emoteT += dt
            if (root.customAnim) {
                var kfs = root.customAnim.keyframes
                for (var ki = root.customFiredUpTo + 1; ki < kfs.length; ki++) {
                    if (kfs[ki].t <= root.animT) { root.fireKeyframe(kfs[ki]); root.customFiredUpTo = ki }
                    else break
                }
                // dx: travel over the current segment
                for (var si = 0; si + 1 < kfs.length; si++)
                    if (!root.dragging && root.animT >= kfs[si].t && root.animT < kfs[si+1].t && kfs[si+1].dx)
                        buddy.x = Math.max(0, Math.min(root.width - root.buddySize,
                            buddy.x + root.facing * kfs[si+1].dx * dt /
                                      Math.max(0.0001, kfs[si+1].t - kfs[si].t)))
                if (root.animT >= root.customAnim.duration) {
                    if (root.customLoopsLeft !== 0) {
                        if (root.customLoopsLeft > 0) root.customLoopsLeft--
                        root.animT = 0; root.customFiredUpTo = -1
                    } else root.play("idle")
                }
            }
            if (root.particles.length) {
                var alive = []
                for (var qi = 0; qi < root.particles.length; qi++) {
                    var q = root.particles[qi]; q.life += dt
                    q.x += q.vx * dt; q.y += q.vy * dt; q.vy += 55 * dt
                    if (q.life < q.max) alive.push(q)
                }
                root.particles = alive
            }
            if ((root.anim === "celebrate" || root.anim === "dance")
                    && Math.random() < 0.45 * dt * 30)
                root.spawnLocalRain("confetti", 1) // local rain over him
            if (root.weatherMode && Date.now() / 1000 < root.weatherUntil)
                root.spawnLocalRain(root.weatherMode, 1)
            else if (root.weatherMode) root.weatherMode = ""
            if (root.rainParticles.length) {
                var aliveFx = []
                for (var fi = 0; fi < root.rainParticles.length; fi++) {
                    var fq = root.rainParticles[fi]
                    fq.x += fq.vx * dt; fq.y += fq.vy * dt
                    fq.sway += dt * 2.2; fq.rot += fq.vr * dt
                    if (fq.y < (fq.floor || root.height + 40)) aliveFx.push(fq)
                }
                root.rainParticles = aliveFx
                fxCanvas.requestPaint()
            }
            var gy = root.groundY()
            if (root.airborne && !root.dragging) {
                root.vy += 1400 * dt
                buddy.x += root.vx * dt; buddy.y += root.vy * dt
                if (buddy.x < 0) { buddy.x = 0; root.vx = Math.abs(root.vx) * 0.7 }
                if (buddy.x > root.width - root.buddySize) { buddy.x = root.width - root.buddySize; root.vx = -Math.abs(root.vx) * 0.7 }
                if (buddy.y >= gy) {
                    buddy.y = gy
                    if (Math.abs(root.vy) > 320) { root.vy = -root.vy * 0.42; root.play("stumble") }
                    else { root.airborne = false; root.vx = 0; root.vy = 0; root.play("celebrate") }
                }
            } else if (!root.dragging) {
                if (root.perch !== "free" && !root.moveTarget && !(root.seq && root.seqPhase === "action"
                        && ["climb-icon","ride-scrollbar","sit-clock","sit-taskbar","corner-lounge","walk-perimeter"].indexOf(root.seq) >= 0))
                    buddy.y += (gy - buddy.y) * Math.min(1, dt * 9)
                if (root.isLoungePerch() && !root.seq && !root.moveTarget
                        && (root.anim === "idle" || root.anim === "sit")) {
                    buddy.x += (root.perchSpotX() - buddy.x) * Math.min(1, dt * 2.6)
                    root.loungeSide = root.perch === "corner-left" ? -1 : 1
                    if (root.perch !== "taskbar-sit")
                        root.facing = -root.loungeSide
                }
                if ((root.anim === "walk" || root.anim === "run")
                    && !root.moveTarget && !root.followUntil && !root.seq) {
                    var sp = root.anim === "run" ? 190 : 78
                    buddy.x += root.facing * sp * dt
                    if (buddy.x < 8) { buddy.x = 8; root.facing = 1 }
                    if (buddy.x > root.width - root.buddySize - 8) { buddy.x = root.width - root.buddySize - 8; root.facing = -1 }
                }
            }
            // smooth stand-up / drop-to-all-fours (~0.55s each way)
            var qStep = dt / 0.55
            root.quadAmount += Math.max(-qStep, Math.min(qStep,
                root.quadTarget() - root.quadAmount))
            root.sitAmount += Math.max(-qStep, Math.min(qStep,
                root.sitTarget() - root.sitAmount))
            if (!root.dragging) root.updateControl(dt)
            if (!root.dragging) root.updateSequence(dt)
            root.updateDestruction(dt)
            if (root.carnage && root.carnageRoundEndsAt > 0) {
                root.carnageSecondsLeft = Math.max(0,
                    Math.ceil(root.carnageRoundEndsAt - Date.now() / 1000))
                if (root.carnageSecondsLeft <= 0 && !root.carnageRoundOver) {
                    root.carnageRoundOver = true; root.firingHeld = false
                    root.startWeather("confetti", 6)
                    root.buddyLine("TIME! Score " + root.carnageScore
                        + " · " + root.carnageHits + " hits · "
                        + root.carnageRank() + " (best " + root.carnageBest
                        + ") 🎉", "celebrate")
                    root.reportEvent("carnage-round-over",
                                     String(root.carnageScore))
                }
                if (root.decals.length) destructionCanvas.requestPaint()
            }
            root.pose = root.computePose()
            // Perf (product direction: laggy): the buddy canvas is FULL-SCREEN.
            // In 3D it only paints overlay fx, so repainting it
            // 30x/s forever was pure waste. Paint only for the 2D
            // rig or while overlay fx are actually live (+1 clear).
            var fxLive = !root.use3d || root.particles.length > 0
                || (root.emoteText !== "" && root.emoteT < 2.2)
                || ["sleep","think","celebrate","dance"].indexOf(root.anim) >= 0
                || (root.pose.eyes && root.pose.eyes.shape
                    && root.pose.eyes.shape !== "normal")
                || (root.seq === "read-paper"
                    && (root.seqPhase === "read" || root.seqPhase === "unfold"))
            root.canvasLive = fxLive || root.canvasWasFx
            if (root.canvasLive) canvas.requestPaint()
            root.canvasWasFx = fxLive
            if (root.seq) sceneCanvas.requestPaint()
            // Force-reapply the input mask about once a second.
            // The v0.20 perf cache could lose the very first mask
            // (sent before C++ had the window / before layer-shell
            // show) and then never resend it while he sat still --
            // product direction: "hes not clickable now". 1x/s is cheap.
            // Mask: only rebuild when he actually moved, a panel is
            // up, or the 1x/s safety force is due (compositor can
            // drop it on show/resize -- product direction: not clickable). Building
            // the key string every tick was pure churn while idle.
            root.maskElapsed += dt
            var maskMoved = Math.abs(buddy.x - root.maskBuddyX) > 2
                         || Math.abs(buddy.y - root.maskBuddyY) > 2
            if (root.maskElapsed >= 1) {
                root.maskElapsed = 0; root.updateMask(true)
            } else if (maskMoved || root.dragging || root.destruction
                       || panel.visible || menuPanel.visible || bubble.visible
                       || palette.visible || carnageInvite.visible
                       || statusSign.visible)
                root.updateMask(false)
        }
    }
    // Updates the mask.
    // UI: character placement on the desktop overlay.
    function updateMask(force) {
        if (!buddy || !palette || !bubble || !panel || !menuPanel || !fidgetPanel) return // children not created yet (width/visible handlers fire early)
        // Destruction mode captures the whole screen for aiming (the
        // damage is still only paint on this overlay); otherwise the
        // overlay is click-through except buddy/bubble/panels.
        if (destruction || dragging) { if (force || root.lastMaskKey !== "full") { if (Buddy.setInputRegion(JSON.stringify([[0, 0, width, height]]), !!force)) root.lastMaskKey = "full" } return }
        // Mask must cover the visual overflow or the compositor clips
        // his head mid-hop (setMask clips painting, not just input).
        // Buddy rect covers the whole trio (paperclip to pencil);
        // everything else on the 1920x1080 overlay stays click-through.
        var rects = [[buddy.x - buddySize * 0.72, buddy.y - buddySize * 0.55,
                      buddySize * 2.44, buddySize * 1.63]]
        if (palette.visible) rects.push([palette.x, palette.y, palette.width, palette.height])
        if (carnageInvite.visible) rects.push([carnageInvite.x, carnageInvite.y, carnageInvite.width, carnageInvite.height])
        if (bubble.visible) rects.push([bubble.x - 2, bubble.y - 14, bubble.width + 4, bubble.height + 28])
        if (statusSign.visible) rects.push([statusSign.x, statusSign.y, statusSign.width, statusSign.height])
        if (panel.visible) rects.push([panel.x, panel.y, panel.width, panel.height])
        if (menuPanel.visible) rects.push([menuPanel.x, menuPanel.y, menuPanel.width, menuPanel.height])
        if (fidgetPanel.visible) rects.push([fidgetPanel.x, fidgetPanel.y, fidgetPanel.width, fidgetPanel.height])
        if (root.seq && root.seqIcon)
            rects.push([Math.min(buddy.x, root.seqIcon.x) - 90,
                        Math.min(buddy.y, root.seqIcon.y) - 190,
                        Math.abs(root.seqIcon.x - buddy.x) + root.buddySize + 180,
                        root.buddySize + 260])
        // Perf: this ran every frame (JSON + compositor setMask).
        // Round to whole px and skip when the region is unchanged.
        var key = ""
        for (var ri = 0; ri < rects.length; ri++)
            key += Math.round(rects[ri][0]) + "," + Math.round(rects[ri][1])
                 + "," + Math.round(rects[ri][2]) + ","
                 + Math.round(rects[ri][3]) + ";"
        if (!force && key === root.lastMaskKey) return
        // Only cache when C++ actually applied it to the window.
        // Before setWindow()/show it returns false and the next
        // frame retries instead of caching a mask nobody got.
        if (Buddy.setInputRegion(JSON.stringify(rects), !!force)) {
            root.lastMaskKey = key
            root.maskBuddyX = buddy.x; root.maskBuddyY = buddy.y
        }
    }

    Canvas { // sequence props: staged icon, basketball, paper (front)
        id: sceneCanvas; anchors.fill: parent; z: 5
        visible: root.seq !== "" // perf: no idle fullscreen layer
        onPaint: root.drawScene(getContext("2d"))
    }
    Canvas { // local rain over the buddy only (product direction: HD 4600):
        // buddy-mask-sized, follows him, never full-screen
        id: fxCanvas; z: 15
        x: buddy.x - root.buddySize * 0.72
        y: buddy.y - root.buddySize * 0.55
        width: root.buddySize * 2.44; height: root.buddySize * 1.63
        visible: root.rainParticles.length > 0
            || (root.seq === "christmas" && root.seqPhase === "action")
        onPaint: root.drawLocalFx(getContext("2d"))
    }
    Image { // frozen desktop snapshot under the damage paint
        id: snapshotImage; anchors.fill: parent; z: 8
        visible: root.gameKind !== "" && root.snapshotSource !== ""
        opacity: root.gameKind === "jigsaw" ? 0.35 : 1
        source: root.snapshotSource; cache: false
        fillMode: Image.Stretch; smooth: true
    }
    Canvas { // destruction decals/debris/projectiles (overlay paint only)
        id: destructionCanvas; anchors.fill: parent; z: 20
        visible: root.destruction || root.decals.length > 0
        onPaint: root.drawDestruction(getContext("2d"))
    }

    Item { // Desktop Jigsaw tiles: snapshot slices, drag + snap home
        id: jigsawLayer; z: 26
        visible: root.gameKind === "jigsaw" && root.gameReady
                 && root.snapshotSource !== ""
        anchors.fill: parent
        Repeater {
            model: root.jigsawTiles.length
            Item {
                id: tileItem
                required property int index
                readonly property var tile: root.jigsawTiles[index]
                readonly property double tileW: root.jigsawW / root.jigsawCols
                readonly property double tileH: root.jigsawH / root.jigsawRows
                x: root.jigsawX + (tile.cell % root.jigsawCols) * tileW + 2
                y: root.jigsawY + Math.floor(tile.cell / root.jigsawCols) * tileH + 2
                width: tileW - 4; height: tileH - 4
                clip: true
                z: tileMouse.drag.active ? 5 : (tile.locked ? 1 : 2)
                Image {
                    source: root.snapshotSource; cache: false
                    fillMode: Image.Stretch; smooth: true
                    width: root.jigsawW; height: root.jigsawH
                    x: -tileItem.tile.col * tileItem.tileW - 2
                    y: -tileItem.tile.row * tileItem.tileH - 2
                }
                Rectangle { anchors.fill: parent; color: "transparent"
                    border.width: tileItem.tile.locked ? 3 : 2
                    border.color: tileItem.tile.locked ? "#43a047"
                                : tileMouse.drag.active ? "#ffffff"
                                : "rgba(255,255,255,0.75)" }
                Text { visible: tileItem.tile.locked; text: "✓"
                       color: "#43a047"; font.pixelSize: 22; font.bold: true
                       x: parent.width - 28; y: 4 }
                MouseArea {
                    id: tileMouse; anchors.fill: parent
                    enabled: !tileItem.tile.locked && !root.gameOver
                    cursorShape: Qt.OpenHandCursor
                    drag.target: tileItem
                    drag.minimumX: 0; drag.maximumX: root.width - tileItem.width
                    drag.minimumY: 0; drag.maximumY: root.height - tileItem.height
                    onReleased: root.jigsawDrop(tileItem.index,
                                                 tileItem.x, tileItem.y)
                }
            }
        }
    }
    MouseArea { // aim + fire, only while the playground is open
        anchors.fill: parent; z: 24; enabled: root.destruction
        hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        onPositionChanged: (m) => { root.aimX = m.x; root.aimY = m.y
            if (root.gameKind === "jenga") root.jengaMove(m.x)
            if (root.aiming) root.aimPower = Math.max(0, Math.min(1,
                Math.sqrt(Math.pow(m.x-root.aimStartX,2)
                        + Math.pow(m.y-root.aimStartY,2)) / 260))
            destructionCanvas.requestPaint() }
        onPressed: (m) => {
            root.aimX = m.x; root.aimY = m.y
            if (m.button === Qt.RightButton) { root.openMenu(); return }
            if (root.gameKind === "jenga" && root.gameReady) {
                root.jengaPress(m.x, m.y); return }
            if (root.gameKind === "jigsaw") return // tiles handle drags
            if ((root.gameKind === "darts" || root.gameKind === "archery")
                    && root.gameReady && !root.gameOver) {
                if (root.gameTurn !== "erin") {
                    root.say("My turn, Erin — watch me damage the screen!", "point")
                    return }
                root.aiming = true; root.aimStartX = m.x; root.aimStartY = m.y
                root.aimPower = 0; destructionCanvas.requestPaint(); return }
            root.firingHeld = true; root.fireAt(m.x, m.y, root.weapon)
        }
        onReleased: (m) => { root.firingHeld = false
            if (root.gameKind === "jenga") root.jengaRelease()
            root.lastCutX = -100; root.lastCutY = -100
            root.lastWandX = -100; root.lastWandY = -100
            if (root.aiming) { root.aiming = false
                root.playerGameRelease(m.x, m.y); root.aimPower = 0 } }
        onExited: { root.firingHeld = false; root.aiming = false
                    root.lastCutX = -100; root.lastCutY = -100
                    root.lastWandX = -100; root.lastWandY = -100
                    root.aimX = -100; destructionCanvas.requestPaint() }
    }
    Rectangle { // weapons palette
        id: palette; visible: root.destruction; z: 30
        x: Math.max(8, (root.width - width) / 2); y: 10
        width: Math.min(root.width - 16, paletteFlow.implicitWidth + 24)
        height: paletteFlow.implicitHeight + 34
        radius: 10; color: root.uiBg; border.color: root.uiBorder; border.width: 1
        Column {
            anchors.fill: parent; anchors.margins: 10; spacing: 6
            Text { text: root.gameKind === "jenga"
                    ? "🗼 Icon Jenga — " + root.jengaPulled + "/12 pulled · "
                      + root.gameScoreErin + " pts · best " + root.jengaBest
                      + (root.gameOver ? (root.jengaToppled ? " · TIMBER!" : " · YOU WIN!") : "")
                    : root.gameKind === "jigsaw"
                    ? "🧩 Desktop Jigsaw — " + root.jigsawPlaced() + "/"
                      + root.jigsawTiles.length + " home · " + root.jigsawMoves
                      + " moves · " + root.jigsawSeconds + "s"
                      + (root.jigsawBestMoves ? " · best " + root.jigsawBestMoves + " moves" : "")
                      + (root.gameOver ? " · COMPLETE!" : "")
                    : root.gameKind === "darts" || root.gameKind === "archery"
                    ? root.gameName(root.gameKind) + " — Erin " + root.gameScoreErin
                      + " · Trio " + root.gameScoreBuddy + " · round "
                      + root.gameRound + "/" + root.gameRounds + " · "
                      + (root.gameOver ? "MATCH OVER"
                         : (root.gameTurn === "erin" ? "Erin" : "Trio")
                           + " to play · " + root.gameShotsLeft + " left")
                      + (root.gameKind === "archery"
                         ? " · wind " + root.gameWind.toFixed(1) : "")
                      + (root.gameLastShot ? " · " + root.gameLastShot : "")
                    : root.carnage
                    ? "🎮 Desktop Carnage — score " + root.carnageScore
                      + " · best " + root.carnageBest + " · hits "
                      + root.carnageHits + " · combo x" + root.carnageCombo
                      + (root.carnageRoundOver ? " · ROUND OVER"
                         : " · ⏱ " + root.carnageSecondsLeft + "s")
                    : "💥 Destruction playground — paint only, never real windows/files"
                   color: root.uiText; font.pixelSize: 14; font.bold: true }
            Text { visible: root.carnage; text: root.snapshotStatus
                   color: root.uiMuted; font.pixelSize: 12 }
            Text { visible: root.gameKind === "" || root.gameKind === "carnage"
                   text: "Keys 1–9: 1 machine gun · 2 shotgun · 3 laser · 4 chainsaw · 5 hammer · 6 paint · 7 stamp · 8 ants · 9 magic wand · right-click menu · Esc exit"
                   color: root.uiMuted; font.pixelSize: 12 }
            Flow {
                id: paletteFlow; spacing: 6
                width: Math.min(root.width - 44, 1240)
                Repeater {
                    model: root.gameKind !== "" && root.gameKind !== "carnage"
                           ? [] : root.weaponNames
                    OpaqueButton {
                        required property string modelData
                        text: (root.quickTools.indexOf(modelData) >= 0
                               ? "[" + (root.quickTools.indexOf(modelData)+1) + "] "
                               : "")
                              + root.weaponInfo[modelData].icon + " "
                              + root.weaponInfo[modelData].label
                        highlighted: root.weapon === modelData
                        onClicked: root.selectWeapon(modelData, false)
                    }
                }
                OpaqueButton { text: "🧹 Repair / clean"; onClicked: root.repairDestruction() }
                OpaqueButton { visible: root.carnage; text: "📸 Play again / new snapshot"
                         onClicked: { var k = root.gameKind || "carnage"
                                      root.repairDestruction(); root.startGame(k) } }
                OpaqueButton { visible: root.gameKind !== "darts"; text: "🎯 Darts"
                         onClicked: root.startGame("darts") }
                OpaqueButton { visible: root.gameKind !== "archery"; text: "🏹 Archery"
                         onClicked: root.startGame("archery") }
                OpaqueButton { visible: root.gameKind !== "carnage" && root.gameKind !== ""
                         text: "🎮 Carnage"; onClicked: root.startGame("carnage") }
                OpaqueButton { visible: root.gameKind !== "jenga"; text: "🗼 Jenga"
                         onClicked: root.startGame("jenga") }
                OpaqueButton { visible: root.gameKind !== "jigsaw"; text: "🧩 Jigsaw"
                         onClicked: root.startGame("jigsaw") }
                OpaqueButton { text: root.listening ? "⏹ Stop / send" : "🎤 Shout it"; onClicked: root.talkToggle() }
                OpaqueButton { text: "✖ Exit"; onClicked: root.setDestruction(false) }
            }
        }
    }
    Item {
        id: buddy; z: 10
        width: root.buddySize; height: root.buddySize
        x: root.width * 0.7; y: root.groundY()
        transform: Translate { x: root.shakeX; y: root.shakeY }
        Loader {
            id: trioLoader
            // Visual overflow: headroom above the logical buddy box so
            // hops/arms-up never clip at the View3D top (product direction).
            x: -root.buddySize * 0.62; y: -root.buddySize * 0.55
            width: root.buddySize * 2.24; height: root.buddySize * 1.63
            // Dynamic load: missing QtQuick3D must not kill the buddy.
            source: root.renderMode !== "2d" ? "DeskTrio3D.qml" : ""
            onLoaded: {
                item.pose = Qt.binding(function() { return root.pose })
                item.kind = Qt.binding(function() { return root.pal().kind })
                item.facing = Qt.binding(function() { return root.facing })
                item.anim = Qt.binding(function() { return root.anim })
                item.animT = Qt.binding(function() { return root.animT })
                item.seq = Qt.binding(function() { return root.seq })
                item.seqPhase = Qt.binding(function() { return root.seqPhase })
                item.seqT = Qt.binding(function() { return root.seqT })
                item.showAll = Qt.binding(function() { return root.trioAll })
                item.soloCharacter = Qt.binding(function() { return root.activeCharacter })
                Buddy.logRender("3D GPU buddy loaded (QtQuick3D crate/paperclip/paper/pencil)")
            }
            onStatusChanged: if (status === Loader.Error) {
                root.statusText = "⚠ 3D unavailable (QtQuick3D missing?) — 2D fallback"
                statusTimer.restart()
                Buddy.logRender("LOUD FALLBACK: QtQuick3D failed to load, using 2D canvas rig. "
                                + "Install qml6-module-qtquick3d for true 3D GPU.")
            }
        }
    }
    // Buddy-sized canvas (perf, product direction: unusably slow): the old canvas
    // was a full 1920x1080 texture composited over the desktop even
    // in 3D. Now it is the same small box as his input mask, follows
    // him, and is hidden entirely while the 3D rig shows with no
    // overlay fx. Drag stays full-screen screen coords below.
    Canvas {
        id: canvas; z: 9
        x: buddy.x - root.buddySize * 0.98
        y: buddy.y - root.buddySize * 0.98
        width: root.buddySize * 2.96; height: root.buddySize * 2.06
        visible: root.canvasLive
        onPaint: root.drawBuddy(getContext("2d"), width, height)
    }
    MouseArea {
        id: buddyMouse; anchors.fill: parent; z: 23
            // z23: above fxCanvas(15)/destructionCanvas(20) so no
            // paint layer can ever sit over his click area; below
            // aim(24)/palette(30)/panel(35)/bubble(40). Destruction
            // aim area owns clicks while the playground is open.
            enabled: !root.destruction
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // Drag in SCREEN coordinates (full-screen MouseArea):
            // buddy = cursor - grabDX/DY, absolute every event.
            // No item-local deltas, no overflow offset, no mapping
            // layer left to drift (product direction: still off in 0.9.4).
            property double grabDX: 0; property double grabDY: 0
            property double downRootX: 0; property double downRootY: 0
            property double movedMax: 0; property double downAt: 0
            property double lastMoveAt: 0
            onPressed: (m) => {
                if (!root.onBuddy(m.x, m.y)) { m.accepted = false; return }
                if (m.button === Qt.RightButton) { root.openMenu(); return }
                // Full-screen MouseArea at 0,0: m.x/m.y ARE screen
                // coords. Grab offset is exact, nothing to map.
                grabDX = m.x - buddy.x - root.shakeX
                grabDY = m.y - buddy.y - root.shakeY
                downRootX = m.x; downRootY = m.y; movedMax = 0
                downAt = Date.now(); lastMoveAt = downAt
                root.vx = 0; root.vy = 0; root.airborne = false
                root.shake = 0; root.shakeX = 0; root.shakeY = 0 // nothing shifts him while held
                root.dragging = true; root.seq = ""; root.seqPhase = ""
                sceneCanvas.requestPaint(); root.updateMask() // full-screen grab
                root.play("surprised") // constant pose: no bob while held
            }
            onPositionChanged: (m) => {
                if (!root.dragging || !(m.buttons & Qt.LeftButton)) return
                movedMax = Math.max(movedMax, Math.abs(m.x - downRootX),
                                    Math.abs(m.y - downRootY))
                // Clamp logical box on-screen; at an edge the cursor
                // separates on purpose and the absolute formula puts
                // the exact grab point back under it on return.
                var nx = Math.max(0, Math.min(root.width - root.buddySize,
                                              m.x - grabDX - root.shakeX))
                var ny = Math.max(0, Math.min(root.height - root.buddySize,
                                              m.y - grabDY - root.shakeY))
                var now = Date.now(), dt = Math.max(1, now - lastMoveAt) / 1000
                if (nx !== buddy.x || ny !== buddy.y) {
                    root.vx = Math.max(-1400, Math.min(1400, (nx - buddy.x) / dt))
                    root.vy = Math.max(-1400, Math.min(1400, (ny - buddy.y) / dt))
                    buddy.x = nx; buddy.y = ny
                }
                lastMoveAt = now
            }
            onReleased: (m) => {
                if (m.button !== Qt.LeftButton || !root.dragging) return
                root.dragging = false; root.updateMask()
                if (Date.now() - downAt < 220 && movedMax < 6) {
                    // click = talk / listen toggle
                    root.vx = 0; root.vy = 0
                    if (root.cfg.micEnabled !== false) root.talkToggle()
                    else root.say("Hi Erin! Right-click me for settings.", "wave")
                } else {
                    // Held still before release = drop, not a stale throw.
                    if (Date.now() - lastMoveAt > 120) { root.vx = 0; root.vy = 0 }
                    root.airborne = true; root.play("jump") // throw / drop him!
                }
            }
            onCanceled: {
                // Grab stolen (compositor/menu): never leave dragging
                // stuck true with a stale anchor for the next drag.
                if (!root.dragging) return
                root.dragging = false; root.vx = 0; root.vy = 0
                root.updateMask(); root.airborne = true; root.play("jump")
            }
            onDoubleClicked: (m) => { if (root.onBuddy(m.x, m.y)) root.play("dance") }
        }

    // Speech bubble / signs: NEVER off-screen (the product owner, buddy bottom-right
    // on 1920x1080). Flip to his left near the right edge, to his right
    // near the left edge, above normally / below near the top, then
    // hard-clamp inside an 8px screen margin as the final word.
    Rectangle {
        id: bubble; z: 40
        visible: root.bubbleText.length > 0
        readonly property real maxBubbleWidth: Math.max(120, Math.min(340, root.width - 16))
        readonly property bool flipLeft: buddy.x + root.buddySize / 2 > root.width - maxBubbleWidth / 2 - 8
        readonly property bool flipRight: buddy.x + root.buddySize / 2 < maxBubbleWidth / 2 + 8
        readonly property bool below: buddy.y - root.buddySize * 0.55 - height - 8 < 8
            && buddy.y + root.buddySize + 10 + height
               <= root.height - root.dockHeight - 8
        width: Math.min(maxBubbleWidth, Math.max(120, bubbleLabel.implicitWidth + 28))
        height: Math.min(Math.max(44, bubbleLabel.implicitHeight + 22), Math.max(44, root.height - 16))
        x: root.clampOverlayX(
                flipLeft ? buddy.x + root.buddySize * 0.72 - width
              : flipRight ? buddy.x + root.buddySize * 0.28
              : buddy.x + root.buddySize / 2 - width / 2, width)
        y: root.clampOverlayY(
                below ? buddy.y + root.buddySize + 10
                      : buddy.y - root.buddySize * 0.55 - height - 8, height)
        radius: 10; color: "#ffffff"; border.color: root.uiBorder; border.width: 1
        Text { id: bubbleLabel; anchors.centerIn: parent
               width: Math.min(parent.maxBubbleWidth - 24, Math.max(96, implicitWidth))
               wrapMode: Text.Wrap; text: root.bubbleText; color: "#17202a"
               font.pixelSize: 15; maximumLineCount: 8; elide: Text.ElideRight }
        // Tail points at him wherever the bubble flipped to; clamped
        // inside the bubble so the tail itself never leaves screen.
        Canvas {
            width: 22; height: 14; z: -1
            x: Math.max(14, Math.min(parent.width - 36,
                    buddy.x + root.buddySize / 2 - parent.x - 11))
            y: parent.below ? -12 : parent.height - 2
            onPaint: { var c = getContext("2d"); c.clearRect(0,0,width,height)
                c.fillStyle = "#ffffff"; c.strokeStyle = "#c9c9ce"; c.lineWidth = 1
                c.beginPath()
                if (parent.below) { c.moveTo(2,14); c.lineTo(11,1); c.lineTo(20,14) }
                else { c.moveTo(2,0); c.lineTo(11,13); c.lineTo(20,0) }
                c.closePath(); c.fill(); c.stroke() }
            Component.onCompleted: requestPaint()
        }
    }
    Rectangle { // voice/status sign, same clamp/flip/wrap rules
        id: statusSign; z: 39
        visible: root.statusText.length > 0
        readonly property real maxSignWidth: Math.max(110, Math.min(300, root.width - 16))
        width: Math.min(maxSignWidth, Math.max(110, statusLabel.implicitWidth + 22))
        height: Math.min(statusLabel.implicitHeight + 14, Math.max(32, root.height - 16))
        x: root.clampOverlayX(
                buddy.x + root.buddySize / 2 > root.width - maxSignWidth / 2 - 8
                    ? buddy.x + root.buddySize * 0.72 - width
                : buddy.x + root.buddySize / 2 < maxSignWidth / 2 + 8
                    ? buddy.x + root.buddySize * 0.28
                    : buddy.x + root.buddySize / 2 - width / 2, width)
        // Above his head, stacked clear of the speech bubble when
        // both show; below him only near the top AND only when it
        // still fits above the dock. Never in the dock band.
        y: root.clampOverlayY(
                bubble.visible && bubble.below ? bubble.y + bubble.height + 6
              : bubble.visible ? bubble.y - height - 6
              : buddy.y - root.buddySize * 0.55 - height - 8 >= 8
                    ? buddy.y - root.buddySize * 0.55 - height - 8
              : buddy.y + root.buddySize + 2, height)
        radius: 8; color: root.uiBg; border.color: root.uiBorder; border.width: 1
        Text { id: statusLabel; anchors.centerIn: parent
               width: Math.min(parent.maxSignWidth - 18, Math.max(92, implicitWidth))
               wrapMode: Text.Wrap; text: root.statusText; color: root.uiText
               font.pixelSize: 13; maximumLineCount: 4; elide: Text.ElideRight }
    }

    Rectangle { // Desktop Carnage invite card (Play / Not now / Never)
        id: carnageInvite; visible: root.carnageInviteVisible; z: 38
        width: Math.min(470, root.width - 16); height: 205
        x: root.clampOverlayX(buddy.x - 110, width)
        y: root.clampOverlayY(buddy.y - height - 24, height)
        radius: 10; color: root.uiBg; border.color: root.uiBorder; border.width: 1
        Column { anchors.fill: parent; anchors.margins: 12; spacing: 7
            Text { text: "🎮 Play a game with me, Erin?"; color: root.uiText
                   font.pixelSize: 17; font.bold: true }
            Text { text: "Five games on a snapshot of your desktop (local only, deleted after): Carnage, Darts, Archery, Icon Jenga, Desktop Jigsaw. Real desktop untouched — it's all paint on the picture."
                   color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width
                   font.pixelSize: 12 }
            Flow { spacing: 7; width: parent.width
                OpaqueButton { text: "🎮 Carnage"; highlighted: root.gameInviteKind === "carnage"
                         onClicked: root.startGame("carnage") }
                OpaqueButton { text: "🎯 Darts"; highlighted: root.gameInviteKind === "darts"
                         onClicked: root.startGame("darts") }
                OpaqueButton { text: "🏹 Archery"; highlighted: root.gameInviteKind === "archery"
                         onClicked: root.startGame("archery") }
                OpaqueButton { text: "🗼 Jenga"; highlighted: root.gameInviteKind === "jenga"
                         onClicked: root.startGame("jenga") }
                OpaqueButton { text: "🧩 Jigsaw"; highlighted: root.gameInviteKind === "jigsaw"
                         onClicked: root.startGame("jigsaw") }
            }
            Row { spacing: 7
                OpaqueButton { text: "Not now"; onClicked: root.declineCarnage(false) }
                OpaqueButton { text: "Don't ask again"
                         onClicked: root.declineCarnage(true) }
            }
        }
    }
    // Tabbed right-click panel (product direction (2026-12-27)): categorized
    // Quick / Antics / Paper / Play / Tools panes instead of the
    // old huge scrolling menu. Plain opaque, same look as the
    // tabbed Settings panel. No Flickable/ScrollView anywhere in
    // here: the tallest pane is 6 rows of 38px buttons, and the
    // panel is sized so header + tabs + pane + pinned footer all
    // fit at once. Talk / Settings / Quit stay pinned at the
    // bottom on every tab.
    Rectangle {
        id: menuPanel; visible: false; z: 36; focus: visible
        width: Math.min(560, root.width - 16)
        height: Math.min(488, root.height - 16)
        x: root.clampOverlayX(buddy.x + root.buddySize / 2 - width / 2, width)
        y: root.clampOverlayY(
                buddy.y - height - 16 >= 8 ? buddy.y - height - 16
                                            : buddy.y + root.buddySize + 12,
                height)
        radius: 10; color: root.uiBg; border.color: root.uiBorder; border.width: 1
        onVisibleChanged: root.updateMask()
        Column {
            anchors.fill: parent; anchors.margins: 14; spacing: 10
            Row { spacing: 8; width: parent.width
                Text { text: "Cargo Toys-Build Break"; color: root.uiText
                       font.pixelSize: 17; font.bold: true
                       width: parent.width - 84; height: 34
                       verticalAlignment: Text.AlignVCenter }
                OpaqueButton { text: "✖"; onClicked: root.closeMenu() }
            }
            // Category tabs: one pane at a time, no scrolling.
            Row { id: menuTabRow; spacing: 6; width: parent.width
                OpaqueButton { text: "Quick"; height: 38
                         width: (menuTabRow.width - 30) / 6
                         highlighted: root.menuTab === 0
                         onClicked: root.menuTab = 0 }
                OpaqueButton { text: "Antics"; height: 38
                         width: (menuTabRow.width - 30) / 6
                         highlighted: root.menuTab === 1
                         onClicked: root.menuTab = 1 }
                OpaqueButton { text: "Paper"; height: 38
                         width: (menuTabRow.width - 30) / 6
                         highlighted: root.menuTab === 2
                         onClicked: root.menuTab = 2 }
                OpaqueButton { text: "Play"; height: 38
                         width: (menuTabRow.width - 30) / 6
                         highlighted: root.menuTab === 3
                         onClicked: root.menuTab = 3 }
                OpaqueButton { text: "Fidgets"; height: 38
                         width: (menuTabRow.width - 30) / 6
                         highlighted: root.menuTab === 4
                         onClicked: root.menuTab = 4 }
                OpaqueButton { text: "Tools"; height: 38
                         width: (menuTabRow.width - 30) / 6
                         highlighted: root.menuTab === 5
                         onClicked: root.menuTab = 5 }
            }
            Rectangle { width: parent.width; height: 1; color: root.uiBorder }
            // Panes. Each Grid is 2 columns; tallest is 6 rows
            // (Antics/Tools) = 6*38 + 5*8 = 268px, inside the
            // 488px panel with header, tabs and footer.
            Item { width: parent.width; height: 292
                Grid { id: menuPaneQuick; columns: 2; spacing: 8
                       width: parent.width; visible: root.menuTab === 0
                    MenuActionButton { text: "👋 Wave"
                        onClicked: { root.closeMenu(); root.play("wave") } }
                    MenuActionButton { text: "💃 Dance"
                        onClicked: { root.closeMenu(); root.play("dance") } }
                    MenuActionButton { text: root.adultHumor
                            ? "😂 Tell me a joke (adult on)" : "😂 Tell me a joke"
                        onClicked: { root.closeMenu()
                            root.tellJoke(root.adultHumor && Math.random() < 0.5, true) } }
                    MenuActionButton { text: "🧠 Tell me a random fact"
                        onClicked: { root.closeMenu(); root.tellFact("", true) } }
                    MenuActionButton { text: "🎲 Random GUI antic"
                        onClicked: { root.closeMenu()
                            root.play(root.nextFromBag("anticBag", root.anticNames)) } }
                    MenuActionButton { text: "🖱️ Follow my cursor (30s)"
                        onClicked: { root.closeMenu(); root.followTarget = "cursor"
                            root.followUntil = Date.now() / 1000 + 30 } }
                    MenuActionButton { text: "😴 Sleep"
                        onClicked: { root.closeMenu(); root.play("sleep") } }
                    MenuActionButton { text: "🎄 Christmas"
                        onClicked: { root.closeMenu(); root.play("christmas") } }
                    MenuActionButton { text: "🩺 Check system / performance"
                        onClicked: { root.closeMenu(); Buddy.speakCheck("performance") } }
                    MenuActionButton { text: "⏹ Stop / clear AI queue"
                        onClicked: { root.closeMenu(); root.stopControl(true) } }
                }
                Grid { id: menuPaneAntics; columns: 2; spacing: 8
                       width: parent.width; visible: root.menuTab === 1
                    MenuActionButton { text: "🏀 Basketball into the trash"
                        onClicked: { root.closeMenu(); root.play("trash-basketball") } }
                    MenuActionButton { text: "📄 Read a paper"
                        onClicked: { root.closeMenu(); root.play("read-paper") } }
                    MenuActionButton { text: "🎉 Confetti rain (over me)"
                        onClicked: { root.closeMenu(); root.play("confetti-rain") } }
                    MenuActionButton { text: "❄ Snow"
                        onClicked: { root.closeMenu(); root.play("snow") } }
                    MenuActionButton { text: "🍂 Leaves"
                        onClicked: { root.closeMenu(); root.play("leaves") } }
                    MenuActionButton { text: "🪑 Sit on the taskbar"
                        onClicked: { root.closeMenu(); root.play("sit-taskbar") } }
                    MenuActionButton { text: "🛋️ Corner lounge (either edge)"
                        onClicked: { root.closeMenu(); root.play("corner-lounge") } }
                    MenuActionButton { text: "🧭 Walk the screen perimeter"
                        onClicked: { root.closeMenu(); root.play("walk-perimeter") } }
                    MenuActionButton { text: "⬆️ Git push"
                        onClicked: { root.closeMenu(); root.play("git-push") } }
                    MenuActionButton { text: "⬇️ Git pull"
                        onClicked: { root.closeMenu(); root.play("git-pull") } }
                    MenuActionButton { text: "💜 Merge hug"
                        onClicked: { root.closeMenu(); root.play("git-merge") } }
                }
                Grid { id: menuPanePaper; columns: 2; spacing: 8
                       width: parent.width; visible: root.menuTab === 2
                    MenuActionButton { text: "📎 Paperclip jump"
                        onClicked: { root.closeMenu(); root.play("jump") } }
                    MenuActionButton { text: "📎 Paperclip bow"
                        onClicked: { root.closeMenu(); root.play("bow") } }
                    MenuActionButton { text: "📜 Paper roll / unroll"
                        onClicked: { root.closeMenu(); root.play("paper-roll") } }
                    MenuActionButton { text: "✈️ Paper airplane"
                        onClicked: { root.closeMenu(); root.play("paper-airplane") } }
                    MenuActionButton { text: "🕊️ Origami dove"
                        onClicked: { root.closeMenu(); root.play("origami-dove") } }
                    MenuActionButton { text: "🦗 Origami mantis"
                        onClicked: { root.closeMenu(); root.play("origami-mantis") } }
                    MenuActionButton { text: "🎎 Origami showcase"
                        onClicked: { root.closeMenu(); root.play("origami-showcase") } }
                }
                Grid { id: menuPanePlay; columns: 2; spacing: 8
                       width: parent.width; visible: root.menuTab === 3
                    MenuActionButton { text: "🎮 Play Desktop Carnage (snapshot game)"
                        onClicked: { root.closeMenu(); root.startGame("carnage") } }
                    MenuActionButton { text: "🎯 Play Desktop Darts"
                        onClicked: { root.closeMenu(); root.startGame("darts") } }
                    MenuActionButton { text: "🏹 Play Desktop Archery"
                        onClicked: { root.closeMenu(); root.startGame("archery") } }
                    MenuActionButton { text: "🗼 Play Icon Jenga"
                        onClicked: { root.closeMenu(); root.startGame("jenga") } }
                    MenuActionButton { text: "🧩 Play Desktop Jigsaw"
                        onClicked: { root.closeMenu(); root.startGame("jigsaw") } }
                    MenuActionButton { text: root.destruction
                            ? "💥 Close destruction playground"
                            : "💥 Destruction playground"
                        onClicked: { root.closeMenu()
                            root.setDestruction(!root.destruction) } }
                    MenuActionButton { text: "🧹 Repair / clean screen"
                        onClicked: { root.closeMenu(); root.repairDestruction() } }
                }
                Grid { id: menuPaneFidgets; columns: 2; spacing: 8
                       width: parent.width; visible: root.menuTab === 4
                    MenuActionButton { text: "⬠ Magnetic pentagonal tiles"
                        onClicked: root.openFidget("tiles") }
                    MenuActionButton { text: "🟣 Slow-rebound squeeze ball"
                        onClicked: root.openFidget("squeeze") }
                    MenuActionButton { text: "⭕ Collapsible metal loop"
                        onClicked: root.openFidget("loop") }
                    MenuActionButton { text: "🌀 Spinning magnetic illusion"
                        onClicked: root.openFidget("spinner") }
                    MenuActionButton { text: "⚪ Momentum clacker"
                        onClicked: root.openFidget("clacker") }
                    MenuActionButton { text: "⏳ Magnetic sand timer"
                        onClicked: root.openFidget("sand") }
                    MenuActionButton { text: "✳️ Fidget spinner"
                        onClicked: root.openFidget("handspinner") }
                }
                Column { id: menuPaneTools; width: parent.width; spacing: 8
                         visible: root.menuTab === 5
                    Text { text: "Carnage tools (keys 1–9, Esc exits)"
                           color: root.uiMuted; font.pixelSize: 12 }
                    Grid { columns: 2; spacing: 8; width: parent.width
                        MenuActionButton { text: "[1] 🔫 Machine gun"
                            onClicked: { root.closeMenu(); root.selectWeapon("machine-gun", false) } }
                        MenuActionButton { text: "[2] 💥 Shotgun"
                            onClicked: { root.closeMenu(); root.selectWeapon("shotgun", false) } }
                        MenuActionButton { text: "[3] 🔦 Laser"
                            onClicked: { root.closeMenu(); root.selectWeapon("laser", false) } }
                        MenuActionButton { text: "[4] 🪚 Chainsaw"
                            onClicked: { root.closeMenu(); root.selectWeapon("chainsaw", false) } }
                        MenuActionButton { text: "[5] 🔨 Hammer"
                            onClicked: { root.closeMenu(); root.selectWeapon("hammer", false) } }
                        MenuActionButton { text: "[6] 🎨 Paint splat (random colors)"
                            onClicked: { root.closeMenu(); root.selectWeapon("paint-splat", false) } }
                        MenuActionButton { text: "[7] 🐾 Novelty stamp"
                            onClicked: { root.closeMenu(); root.selectWeapon("stamp", false) } }
                        MenuActionButton { text: "[8] 🐜 Ant swarm"
                            onClicked: { root.closeMenu(); root.selectWeapon("ant-swarm", false) } }
                        MenuActionButton { text: "🪳 Termite swarm"
                            onClicked: { root.closeMenu(); root.selectWeapon("termite-swarm", false) } }
                        MenuActionButton { text: "[9] 🪄 Magic cleaning wand (drag erase)"
                            onClicked: { root.closeMenu(); root.selectWeapon("magic-wand", false) } }
                        MenuActionButton { text: "🧹 Repair / clean all"
                            onClicked: { root.closeMenu(); root.repairDestruction() } }
                        MenuActionButton { text: "✖ Exit destruction (Esc)"
                            onClicked: { root.closeMenu(); root.setDestruction(false) } }
                    }
                }
            }
            Rectangle { width: parent.width; height: 1; color: root.uiBorder }
            // Pinned footer: the three things the product owner reaches for most,
            // visible on every tab.
            Row { id: menuFooter; spacing: 8; width: parent.width
                OpaqueButton { height: 38; width: (menuFooter.width - 16) * 0.46
                    text: root.listening ? "⏹ Stop listening / send"
                        : "🎤 Talk to me (" + root.micShortcut + ", " + root.micMode + ")"
                    onClicked: { root.closeMenu(); root.talkToggle() } }
                OpaqueButton { height: 38; width: (menuFooter.width - 16) * 0.27
                    text: "⚙ Settings"
                    onClicked: { root.closeMenu(); root.openSettings() } }
                OpaqueButton { height: 38; width: (menuFooter.width - 16) * 0.27
                    text: "✖ Quit buddy"
                    onClicked: { root.closeMenu(); root.flushSaveCfg(); Buddy.quitBuddy() } }
            }
        }
    }


    // Fidget toy panel: plain opaque, local only (never bridged).
    Rectangle {
        id: fidgetPanel; visible: false; z: 37; focus: visible
        width: Math.min(520, root.width - 16)
        height: Math.min(470, root.height - 16)
        x: root.clampOverlayX(buddy.x + root.buddySize / 2 - width / 2, width)
        y: root.clampOverlayY(buddy.y - height - 16, height)
        radius: 10; color: root.uiBg; border.color: root.uiBorder; border.width: 1
        onVisibleChanged: root.updateMask()
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) { root.closeFidget(); event.accepted = true }
        }
        Column {
            anchors.fill: parent; anchors.margins: 14; spacing: 10
            Row { spacing: 8; width: parent.width
                Text { text: root.fidgetName(root.fidgetKind); color: root.uiText
                       font.pixelSize: 17; font.bold: true
                       width: parent.width - 84; height: 34
                       verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
                OpaqueButton { text: "✖"; onClicked: root.closeFidget() }
            }
            // UI area: fidget toy painting surface.
            Canvas {
                id: fidgetCanvas; width: parent.width; height: parent.height - 108
                onPaint: root.drawFidget(getContext("2d"))
                MouseArea {
                    anchors.fill: parent
                    onPressed: (mouse) => {
                        root.fidgetHeld = true; root.fidgetDragX = mouse.x
                        if (root.fidgetKind === "spinner" || root.fidgetKind === "handspinner") root.fidgetSpinVel += 0.18
                        if (root.fidgetKind === "tiles") root.fidgetPrimary()
                    }
                    onPositionChanged: (mouse) => {
                        var dx = mouse.x - root.fidgetDragX; root.fidgetDragX = mouse.x
                        if (root.fidgetKind === "loop") root.fidgetLoopRoll += dx * 0.02
                        if (root.fidgetKind === "spinner" || root.fidgetKind === "handspinner") root.fidgetSpinVel += dx * 0.002
                    }
                    onReleased: root.fidgetHeld = false
                    onCanceled: root.fidgetHeld = false
                }
            }
            Row { spacing: 8; width: parent.width
                OpaqueButton { height: 38; width: (parent.width - 8) / 2
                    text: root.fidgetPrimaryLabel()
                    onClicked: root.fidgetPrimary() }
                OpaqueButton { height: 38; width: (parent.width - 8) / 2
                    text: "Close (Esc)"; onClicked: root.closeFidget() }
            }
        }
        Timer { interval: 33; repeat: true; running: fidgetPanel.visible
                onTriggered: root.fidgetTick() }
    }

    // Settings panel (right-click buddy -> Settings). Full controls:
    // mic key combo capture + hold/toggle, voice, perch,
    // size, wander, antics, bridge, destruction, checks. Persisted
    // to ~/.config/desktop-buddy/settings.json via saveCfg().
    Rectangle {
        id: panel; visible: false; z: 35
        x: root.clampOverlayX(buddy.x - 160, width)
        y: root.clampOverlayY(buddy.y - height - 20, height)
        width: Math.min(520, root.width - 16)
        height: Math.min(700, root.height - 16)
        radius: 10; color: root.uiBg; border.color: root.uiBorder; border.width: 1
        Item { // key capture target
            id: captureItem; anchors.fill: parent; focus: panel.visible
            Keys.onPressed: (event) => {
                if (root.capturingShortcut) { root.captureKey(event); event.accepted = true }
            }
            Keys.onReleased: (event) => { if (root.capturingShortcut) event.accepted = true }
        }
        Column {
            anchors.fill: parent; anchors.margins: 16; spacing: 10
            Row { spacing: 8; width: parent.width
                Text { text: "Cargo Toys-Build Break settings"; color: root.uiText
                       font.pixelSize: 17; font.bold: true
                       width: parent.width - 52 }
                OpaqueButton { text: "✖"; onClicked: { panel.visible = false; root.capturingShortcut = false; root.flushSaveCfg(); root.updateMask() } }
            }
            // Plain tab bar: General / Voice / Behaviour / Advanced.
            // One pane at a time, no long scroll through everything.
            Row { spacing: 6
                OpaqueButton { text: "General"; highlighted: root.settingsTab === 0
                         onClicked: root.settingsTab = 0 }
                OpaqueButton { text: "Voice"; highlighted: root.settingsTab === 1
                         onClicked: root.settingsTab = 1 }
                OpaqueButton { text: "Behaviour"; highlighted: root.settingsTab === 2
                         onClicked: root.settingsTab = 2 }
                OpaqueButton { text: "Advanced"; highlighted: root.settingsTab === 3
                         onClicked: root.settingsTab = 3 }
            }
            Rectangle { width: parent.width; height: 1; color: root.uiBorder }
            Flickable {
                width: parent.width
                height: parent.height - 108
                clip: true
                contentWidth: width; contentHeight: settingsCol.implicitHeight
            Column {
                id: settingsCol; width: parent.width; spacing: 8
                Column { id: paneVoice; width: parent.width; spacing: 8
                         visible: root.settingsTab === 1
                Text { text: "Microphone"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Row { spacing: 8
                    OpaqueCheckBox { text: "Mic on"; checked: root.cfg.micEnabled !== false
                               onToggled: { root.cfg.micEnabled = checked; root.saveCfg() } }
                    OpaqueButton { text: root.listening ? "⏹ Stop / send" : "🎤 Test mic"
                             onClicked: root.talkToggle() }
                }
                Text { text: "Key combo: " + root.micShortcut; color: root.uiText; font.pixelSize: 16; font.bold: true }
                Row { spacing: 8
                    OpaqueButton { text: root.capturingShortcut ? "Press keys now… (Esc cancels)"
                                                          : "⌨ Capture key combo"
                             highlighted: root.capturingShortcut
                             onClicked: { root.capturingShortcut = true; captureItem.forceActiveFocus() } }
                    OpaqueButton { text: "None"; onClicked: { root.micShortcut = "None"; root.saveCfg()
                                                         root.shortcutStatus = Buddy.registerMicShortcut(false) } }
                }
                Row { spacing: 6
                    OpaqueButton { text: "Ctrl+Alt+M"; onClicked: { root.micShortcut = text; root.saveCfg(); root.shortcutStatus = Buddy.registerMicShortcut(false) } }
                    OpaqueButton { text: "Ctrl+Shift+Space"; onClicked: { root.micShortcut = text; root.saveCfg(); root.shortcutStatus = Buddy.registerMicShortcut(false) } }
                    OpaqueButton { text: "Super+B"; onClicked: { root.micShortcut = text; root.saveCfg(); root.shortcutStatus = Buddy.registerMicShortcut(false) } }
                }
                Row { spacing: 8
                    Text { text: "Mode:"; color: root.uiMuted; height: 34; verticalAlignment: Text.AlignVCenter }
                    OpaqueButton { text: "Hold to talk"; highlighted: root.micMode === "hold"
                             onClicked: { root.micMode = "hold"; root.saveCfg() } }
                    OpaqueButton { text: "Toggle"; highlighted: root.micMode === "toggle"
                             onClicked: { root.micMode = "toggle"; root.saveCfg() } }
                }
                Text { text: "Hold = press starts, release sends (portal). Toggle = press starts, press again sends. KDE fallback shortcut is press-only, so it toggles even in Hold mode."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                Text { text: "Max listen " + root.micSeconds + "s"; color: root.uiMuted }
                OpaqueSlider { from: 2; to: 30; stepSize: 1; value: root.micSeconds; width: parent.width - 8
                         onMoved: { root.micSeconds = Math.round(value); root.saveCfg() } }
                OpaqueButton { text: "🌐 Apply global shortcut (KDE)"
                         onClicked: root.shortcutStatus = Buddy.registerMicShortcut(true) }
                Text { text: root.shortcutStatus; color: root.uiMuted; wrapMode: Text.WordWrap
                       width: parent.width - 4; font.pixelSize: 12 }
                Text { text: Buddy.voiceInfo(); color: root.uiMuted; wrapMode: Text.WordWrap
                       width: parent.width - 4; font.pixelSize: 12 }

                Text { text: "Voice"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Row { spacing: 8
                    OpaqueCheckBox { text: "Voice on"; checked: root.cfg.voiceEnabled !== false
                               onToggled: { root.cfg.voiceEnabled = checked; root.saveCfg() } }
                    OpaqueButton { text: "Test voice"; onClicked: Buddy.speak("Hi Erin! Dr. Useful at your service.") }
                }
                Text { text: "Voice picker — Kokoro natural first (am_michael), then piper / RHVoice, espeak robotic last"; color: root.uiMuted; font.pixelSize: 12; wrapMode: Text.WordWrap; width: parent.width - 4 }
                ComboBox { id: voicePicker; width: parent.width - 8
                           model: Buddy.voiceChoices()
                           contentItem: Text { text: voicePicker.displayText
                                               color: root.uiText; font.pixelSize: 13
                                               verticalAlignment: Text.AlignVCenter
                                               leftPadding: 10; rightPadding: 34
                                               elide: Text.ElideRight }
                           background: Rectangle { implicitHeight: 36; radius: 6
                                                   color: root.uiBgAlt
                                                   border.color: voicePicker.visualFocus
                                                       ? root.uiAccent : root.uiBorder
                                                   border.width: voicePicker.visualFocus ? 2 : 1 }
                           delegate: ItemDelegate {
                               id: voiceDelegate
                               required property var modelData
                               required property int index
                               width: voicePicker.width; height: 34
                               highlighted: voicePicker.highlightedIndex === index
                               contentItem: Text { text: voiceDelegate.modelData
                                                   color: root.uiText; font.pixelSize: 13
                                                   verticalAlignment: Text.AlignVCenter
                                                   leftPadding: 10; elide: Text.ElideRight }
                               background: Rectangle { color: voiceDelegate.highlighted
                                                           ? root.uiSelected : root.uiBg }
                           }
                           popup: Popup {
                               y: voicePicker.height + 2; width: voicePicker.width
                               implicitHeight: Math.min(contentItem.implicitHeight + 4, 320)
                               padding: 2
                               background: Rectangle { radius: 8; color: root.uiBg
                                                       border.color: root.uiBorder
                                                       border.width: 1 }
                               contentItem: ListView {
                                   clip: true; implicitHeight: contentHeight
                                   model: voicePicker.delegateModel
                                   currentIndex: voicePicker.highlightedIndex
                                   ScrollIndicator.vertical: ScrollIndicator {}
                               }
                           }
                           Component.onCompleted: {
                               var cur = root.cfg.ttsVoice || ""
                               var i = model.indexOf(cur)
                               if (i < 0) for (var j = 0; j < model.length; ++j)
                                   if (model[j].indexOf(cur) === 0 && cur !== "") { i = j; break }
                               currentIndex = i >= 0 ? i : 0
                           }
                           onActivated: { root.cfg.ttsVoice = currentText; root.saveCfg()
                                          Buddy.speak("Hi Erin! How does this voice sound?") } }
                Row { spacing: 6
                    OpaqueButton { text: "Natural"; onClicked: { root.cfg.voiceRate = 1.08; root.cfg.voicePitch = 2; root.cfg.voicePreset = "natural-dr"; root.saveCfg(); Buddy.speak("Hi Erin! Natural as can be.") } }
                    OpaqueButton { text: "Warm"; onClicked: { root.cfg.voiceRate = 1.0; root.cfg.voicePitch = -4; root.cfg.voicePreset = "warm"; root.saveCfg(); Buddy.speak("Hi Erin! Warm and clear.") } }
                    OpaqueButton { text: "Bright"; onClicked: { root.cfg.voiceRate = 1.18; root.cfg.voicePitch = 10; root.cfg.voicePreset = "bright"; root.saveCfg(); Buddy.speak("Hi Erin! Bright and chipper!") } }
                }
                Text { text: "Speed " + Number(root.cfg.voiceRate || 1.08).toFixed(2) + "x · pitch " + (root.cfg.voicePitch === undefined ? 2 : root.cfg.voicePitch); color: root.uiMuted }
                OpaqueSlider { from: 0.6; to: 1.4; stepSize: 0.01; width: parent.width - 8
                         value: root.cfg.voiceRate || 1.08
                         onMoved: { root.cfg.voiceRate = Math.round(value * 100) / 100; root.saveCfg() } }
                OpaqueSlider { from: -50; to: 50; stepSize: 1; width: parent.width - 8
                         value: root.cfg.voicePitch === undefined ? 2 : root.cfg.voicePitch
                         onMoved: { root.cfg.voicePitch = Math.round(value); root.saveCfg() } }
                Text { text: "Robotic? That's espeak fallback. Install a natural voice (no sudo, opens a terminal so you see it download): Kokoro is best quality (~142 MB), Piper is the small engine (~63 MB one voice). Preview hears every installed natural voice. Then restart me."; color: root.uiWarn; font.pixelSize: 12; wrapMode: Text.WordWrap; width: parent.width - 4 }
                Row { spacing: 6
                    OpaqueButton { text: "⬇ Kokoro natural voice"
                             onClicked: voiceInstallStatus.text = Buddy.installVoice("kokoro") }
                    OpaqueButton { text: "⬇ Piper small voice"
                             onClicked: voiceInstallStatus.text = Buddy.installVoice("piper") }
                    OpaqueButton { text: "▶ Preview voices"
                             onClicked: voiceInstallStatus.text = Buddy.installVoice("preview") }
                }
                Text { id: voiceInstallStatus; text: ""; color: root.uiMuted; font.pixelSize: 12
                       wrapMode: Text.WordWrap; width: parent.width - 4 }
                // Explicit Row width: sizing the field from parent
                // (this Row) while the Row sized itself from the
                // field was a polish() feedback loop — endless
                // "Row called polish() inside updatePolish()" spam
                // and a pegged CPU even with settings closed.
                Row { id: installVoiceRow; spacing: 6; width: paneVoice.width
                    TextField { text: "desktop-buddy-install-voice"; readOnly: true; selectByMouse: true; width: installVoiceRow.width - 90
                                color: root.uiText; selectionColor: root.uiSelected
                                selectedTextColor: root.uiText; placeholderTextColor: root.uiMuted
                                background: Rectangle { implicitHeight: 36; radius: 6
                                                        color: root.uiBgAlt
                                                        border.color: root.uiBorder
                                                        border.width: 1 } }
                    OpaqueButton { text: "Copy"; onClicked: Buddy.copyText("desktop-buddy-install-voice") }
                }

                }
                Column { id: paneGeneral; width: parent.width; spacing: 8
                         visible: root.settingsTab === 0
                Text { text: "Characters"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Text { text: "One character at a time by default. Pick who, or show all three at once. Crate is default, front and centre."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                Row { spacing: 8
                    OpaqueButton { text: "📦 Crate"; highlighted: !root.trioAll && root.soloCharacter === "crate"
                             onClicked: { root.soloCharacter = "crate"; root.trioAll = false; root.saveCfg() } }
                    OpaqueButton { text: "📎 Paperclip"; highlighted: !root.trioAll && root.soloCharacter === "paperclip"
                             onClicked: { root.soloCharacter = "paperclip"; root.trioAll = false; root.saveCfg() } }
                    OpaqueButton { text: "📄 Paper"; highlighted: !root.trioAll && root.soloCharacter === "paper"
                             onClicked: { root.soloCharacter = "paper"; root.trioAll = false; root.saveCfg() } }
                    OpaqueButton { text: "✏️ Pencil"; highlighted: !root.trioAll && root.soloCharacter === "pencil"
                             onClicked: { root.soloCharacter = "pencil"; root.trioAll = false; root.saveCfg() } }
                }
                OpaqueCheckBox { text: "Show all three at once (Trio)"; checked: root.trioAll
                           onToggled: { root.trioAll = checked; root.saveCfg() } }
                Row { spacing: 8
                    OpaqueButton { text: "Paperclip jump"; onClicked: root.play("jump") }
                    OpaqueButton { text: "Paperclip bow"; onClicked: root.play("bow") }
                    OpaqueButton { text: "Wave"; onClicked: root.play("wave") }
                }
                Row { spacing: 8
                    OpaqueButton { text: "Paper roll"; onClicked: root.play("paper-roll") }
                    OpaqueButton { text: "Paper airplane"; onClicked: root.play("paper-airplane") }
                    OpaqueButton { text: "Origami dove"; onClicked: root.play("origami-dove") }
                }
                Row { spacing: 8
                    OpaqueButton { text: "Origami mantis"; onClicked: root.play("origami-mantis") }
                    OpaqueButton { text: "Origami showcase"; onClicked: root.play("origami-showcase") }
                }
                Text { text: "Where they perch"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Row { spacing: 8
                    OpaqueButton { text: "Top of dock"; highlighted: root.perch === "dock-top"
                             onClicked: { root.perch = "dock-top"; root.saveCfg() } }
                    OpaqueButton { text: "Floor"; highlighted: root.perch === "floor"
                             onClicked: { root.perch = "floor"; root.saveCfg() } }
                    OpaqueButton { text: "Free"; highlighted: root.perch === "free"
                             onClicked: { root.perch = "free"; root.saveCfg() } }
                }
                Row { spacing: 8
                    OpaqueButton { text: "🪑 Sit taskbar"; highlighted: root.perch === "taskbar-sit"
                             onClicked: { root.perch = "taskbar-sit"; root.saveCfg(); root.play("sit") } }
                    OpaqueButton { text: "🛋️ Corner ◀"; highlighted: root.perch === "corner-left"
                             onClicked: { root.perch = "corner-left"; root.loungeSide = -1; root.saveCfg(); root.play("sit") } }
                    OpaqueButton { text: "Corner ▶ 🛋️"; highlighted: root.perch === "corner-right"
                             onClicked: { root.perch = "corner-right"; root.loungeSide = 1; root.saveCfg(); root.play("sit") } }
                }
                Text { text: "Lounge perches: he sits on top of the bottom taskbar, or leans back against either side edge in the corner with his feet up on the taskbar."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                Text { text: "Size " + root.buddySize + "px · dock height " + root.dockHeight + "px"; color: root.uiMuted }
                OpaqueSlider { from: 90; to: 240; value: root.buddySize; width: parent.width - 8
                         onMoved: { root.buddySize = Math.round(value); root.saveCfg() } }
                OpaqueSlider { from: 0; to: 220; value: root.dockHeight; width: parent.width - 8
                         onMoved: { root.dockHeight = Math.round(value); root.saveCfg() } }
                Row { spacing: 8
                    OpaqueCheckBox { text: "Wander"; checked: root.wander
                               onToggled: { root.wander = checked; root.saveCfg() } }
                    OpaqueCheckBox { text: "Icon antics"; checked: root.sequencesEnabled
                               onToggled: { root.sequencesEnabled = checked; root.saveCfg() } }
                }
                }
                Column { id: paneBehaviour; width: parent.width; spacing: 8
                         visible: root.settingsTab === 2
                Text { text: "Antics, jokes and facts"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Row { spacing: 8
                    OpaqueCheckBox { text: "Autonomous antics"; checked: root.autonomous
                               onToggled: { root.autonomous = checked; root.saveCfg() } }
                    OpaqueCheckBox { text: "Jokes"; checked: root.jokesEnabled
                               onToggled: { root.jokesEnabled = checked; root.saveCfg() } }
                    OpaqueCheckBox { text: "Random facts"; checked: root.factsEnabled
                               onToggled: { root.factsEnabled = checked; root.saveCfg() } }
                }
                OpaqueCheckBox { text: "🔞 Adult humor (dirty jokes, 18+)"; checked: root.adultHumor
                           onToggled: { root.adultHumor = checked; root.saveCfg()
                                        if (checked) root.say("Adult humor ON. Dirty ass jokes unlocked. 🔞", "laugh") } }
                Text { text: "Off by default. On: about half his jokes go dirty (bear/tech innuendo). Clean jokes otherwise. Jokes are spaced out so he isn't annoying."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                Text { text: "Joke every ~" + root.jokeMinutes + " min · antic every ~" + root.anticSeconds + "s (103 antics, no repeats till all played) · fact every ~" + root.factMinutes + " min (60 facts)"; color: root.uiMuted; font.pixelSize: 12; wrapMode: Text.WordWrap; width: parent.width - 4 }
                OpaqueSlider { from: 1; to: 15; stepSize: 1; value: root.jokeMinutes; width: parent.width - 8
                         onMoved: { root.jokeMinutes = Math.round(value); root.saveCfg() } }
                OpaqueSlider { from: 12; to: 120; stepSize: 1; value: root.anticSeconds; width: parent.width - 8
                         onMoved: { root.anticSeconds = Math.round(value); root.saveCfg() } }
                OpaqueSlider { from: 1; to: 20; stepSize: 1; value: root.factMinutes; width: parent.width - 8
                         onMoved: { root.factMinutes = Math.round(value); root.saveCfg() } }
                Row { spacing: 6
                    OpaqueButton { text: "😂 Joke now"; onClicked: root.tellJoke(root.adultHumor && Math.random() < 0.5, true) }
                    OpaqueButton { text: "🧠 Fact now"; onClicked: root.tellFact("", true) }
                    OpaqueButton { text: "🎲 Antic now"; onClicked: root.play(root.nextFromBag("anticBag", root.anticNames)) }
                    OpaqueButton { text: "⏹ Stop AI queue"; onClicked: root.stopControl(true) }
                }
                Text { text: "Angel/Dr control them via buddyctl walk-to / follow / script / joke / fact (docs/CONNECTOR.md); bridge allowlist in docs/BRIDGE.md."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                }
                Column { id: paneAdvanced; width: parent.width; spacing: 8
                         visible: root.settingsTab === 3
                Text { text: "Display"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Text { text: "Render: " + (root.use3d ? "true 3D GPU (crate/paperclip/paper/pencil)" : "2D fallback")
                              + " (" + root.renderMode + ")"; color: root.uiMuted }
                Row { spacing: 8
                    OpaqueButton { text: "Auto 3D"; highlighted: root.renderMode === "auto"
                             onClicked: { root.renderMode = "auto"; root.saveCfg() } }
                    OpaqueButton { text: "Force 3D"; highlighted: root.renderMode === "3d"
                             onClicked: { root.renderMode = "3d"; root.saveCfg() } }
                    OpaqueButton { text: "2D only"; highlighted: root.renderMode === "2d"
                             onClicked: { root.renderMode = "2d"; root.saveCfg() } }
                }
                Text { text: Buddy.gpuInfo(); color: root.uiMuted; wrapMode: Text.WordWrap
                       width: parent.width - 4; font.pixelSize: 12 }

                Text { text: "Clubhouse bridge"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                OpaqueCheckBox { text: "Clubhouse bridge on"; checked: root.cfg.bridgeEnabled === true
                           onToggled: { root.cfg.bridgeEnabled = checked; root.saveCfg() } }
                OpaqueCheckBox { text: "Bridge posts mic transcripts"; checked: root.cfg.bridgePostInbox === true
                           onToggled: { root.cfg.bridgePostInbox = checked; root.saveCfg() } }
                OpaqueCheckBox { text: "Bridge voice clips"; checked: root.cfg.bridgeVoiceEnabled === true
                           onToggled: { root.cfg.bridgeVoiceEnabled = checked; root.saveCfg() } }
                Text { text: "Off by default. On: buddy-bridge polls clubhouse #buddy outbound; Dr/Angel can say/animate/antic/check/walk/follow/stop/joke/state, plus voice clips if that toggle is on. Setup: docs/BRIDGE.md"
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }

                Text { text: "Games, destruction and checks"; color: root.uiText; font.pixelSize: 15; font.bold: true }
                Row { spacing: 6
                    OpaqueButton { text: "🎮 Carnage"; onClicked: { panel.visible = false; root.startGame("carnage") } }
                    OpaqueButton { text: "🎯 Darts"; onClicked: { panel.visible = false; root.startGame("darts") } }
                    OpaqueButton { text: "🏹 Archery"; onClicked: { panel.visible = false; root.startGame("archery") } }
                    OpaqueButton { text: "🗼 Jenga"; onClicked: { panel.visible = false; root.startGame("jenga") } }
                    OpaqueButton { text: "🧩 Jigsaw"; onClicked: { panel.visible = false; root.startGame("jigsaw") } }
                    OpaqueButton { text: "Ask me now"; onClicked: { panel.visible = false; root.inviteGame(true) } }
                }
                Text { text: "Darts best " + root.dartsBest + " · Archery best " + root.archeryBest + " · Jenga best " + root.jengaBest + " pts · Jigsaw best " + (root.jigsawBestMoves || "—") + " moves. Darts/archery: 3 rounds vs the trio. Jenga: pull 12 icon blocks without toppling. Jigsaw: drag snapshot tiles home, they snap."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                OpaqueCheckBox { text: "He may invite me to a game occasionally"
                           checked: root.carnageInvites
                           onToggled: { root.carnageInvites = checked; root.saveCfg() } }
                Text { text: "Invite about every " + root.carnageInviteMinutes + " min · best score " + root.carnageBest + ". Snapshot is local-only (0600), deleted on exit; denied/no tool = labelled fake desktop."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                OpaqueSlider { from: 5; to: 120; stepSize: 5; value: root.carnageInviteMinutes
                         width: parent.width - 8
                         onMoved: { root.carnageInviteMinutes = Math.round(value); root.saveCfg() } }
                Row { spacing: 8
                    OpaqueButton { text: "💥 Destruction"; onClicked: { panel.visible = false; root.setDestruction(true) } }
                    OpaqueButton { text: "🧹 Repair"; onClicked: root.repairDestruction() }
                    OpaqueButton { text: "🩺 Check performance"; onClicked: Buddy.speakCheck("performance") }
                }
                OpaqueCheckBox { text: "Read-only checks (buddyctl check)"; checked: root.cfg.checksEnabled !== false
                           onToggled: { root.cfg.checksEnabled = checked; root.saveCfg() } }
                OpaqueCheckBox { text: "Check audit (memory only)"; checked: root.cfg.checkAuditEnabled === true
                           onToggled: { root.cfg.checkAuditEnabled = checked; root.saveCfg() } }
                Text { text: "Checks: read-only whitelist, no shell/writes. Audit off by default, in-memory only."
                       color: root.uiMuted; wrapMode: Text.WordWrap; width: parent.width - 4; font.pixelSize: 12 }
                Text { text: "Hook-in: " + Buddy.apiInfo(); color: root.uiMuted; wrapMode: Text.WordWrap
                       width: parent.width - 4; font.pixelSize: 12 }
                }
                OpaqueButton { text: "Close settings"; onClicked: { panel.visible = false; root.capturingShortcut = false; root.flushSaveCfg(); root.updateMask() } }
            }
            }
        }
        onVisibleChanged: root.updateMask()
    }
    // In-app fallback: combo works while buddy/panel has focus even if
    // the global registration hasn't gone live yet.
    Shortcut {
        sequence: root.micShortcut === "None" ? "" : root.micShortcut
        context: Qt.ApplicationShortcut
        onActivated: if (!root.capturingShortcut) Buddy.micShortcutPressed()
    }
    // Desktop Destroyer-style tool hotkeys + Esc, only in the playground.
    Shortcut { sequence: "1"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(0) }
    Shortcut { sequence: "2"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(1) }
    Shortcut { sequence: "3"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(2) }
    Shortcut { sequence: "4"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(3) }
    Shortcut { sequence: "5"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(4) }
    Shortcut { sequence: "6"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(5) }
    Shortcut { sequence: "7"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(6) }
    Shortcut { sequence: "8"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(7) }
    Shortcut { sequence: "9"; context: Qt.ApplicationShortcut
               enabled: root.destruction && !root.capturingShortcut && !panel.visible && !menuPanel.visible
               onActivated: root.selectQuickTool(8) }
    Shortcut { sequence: "Escape"; context: Qt.ApplicationShortcut
               enabled: root.destruction || panel.visible || menuPanel.visible
                        || root.carnageInviteVisible || root.capturingShortcut
               onActivated: root.escapeDestruction() }

    // ---- Shared pose: built-ins + DSL -> one pose object for 3D + 2D ----
    // UI: character overlay canvas.
    function computePose() {
        var t = animT, a = anim
        var bob = 0, lean = 0, armL = 0.25, armR = -0.25, legSwing = 0
        var eyeOpen = 1, mouth = "smile", headTilt = 0, crouch = 0
        var bodyX = 0, bodyY = 0, bodyZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1
        var rotX = 0, rotY = 0, headRotX = 0, headRotY = 0
        var armLX = 0, armRX = 0, legLX = 0, legRX = 0
        var earL = 0, earR = 0, headX = 0, headY = 0, headZ = 0
        var eyeShape = "normal", lookX = 0, lookY = 0, legL = null, legR = null
        var s = Math.sin, c = Math.cos
        // Quadruped blend (smoothstepped) + per-limb gait. Arms become
        // front legs, legs stay hind legs; swing = forward angle (rad),
        // lift = paw off the ground 0..1 (0 = planted, ground contact).
        var qRaw = Math.max(0, Math.min(1, quadAmount))
        var quad = qRaw * qRaw * (3 - 2 * qRaw)
        var sit = Math.max(0, Math.min(1, sitAmount))
        sit = sit * sit * (3 - 2 * sit)
        var swingFL = 0, swingFR = 0, swingHL = 0, swingHR = 0
        var liftFL = 0, liftFR = 0, liftHL = 0, liftHR = 0
        var quadPitch = 0, quadRoll = 0, tailWag = s(t*2.2)*0.25
        // Returns the gait.
        // UI: character overlay canvas.
        function gait(p, amp, off) {
            return {swing: s(p + off) * amp,
                    lift: Math.pow(Math.max(0, c(p + off)), 1.5)}
        }
        // Walks the gait.
        // UI: character overlay canvas.
        function walkGait(tt) { // bear pacing walk: same-side pairs,
            var p = tt * 5.6    // hind a beat behind front, body rolls
            var fl = gait(p, .55, 0), hl = gait(p, .55, .35)
            var fr = gait(p, .55, Math.PI), hr = gait(p, .55, Math.PI + .35)
            swingFL = fl.swing; liftFL = fl.lift; swingHL = hl.swing; liftHL = hl.lift
            swingFR = fr.swing; liftFR = fr.lift; swingHR = hr.swing; liftHR = hr.lift
            quadRoll = s(p) * .07; bob = Math.abs(s(p)) * 2.5
            quadPitch = s(p * 2) * .02; tailWag = s(p) * .4
        }
        // Runs the gait.
        // UI: character overlay canvas.
        function runGait(tt) { // bound: front pair, then hind pair,
            var p = tt * 9.5   // spine pitches, suspension between
            var fl = gait(p, .85, 0), fr = gait(p, .85, .25)
            var hl = gait(p, .9, Math.PI), hr = gait(p, .9, Math.PI + .25)
            swingFL = fl.swing; liftFL = fl.lift; swingFR = fr.swing; liftFR = fr.lift
            swingHL = hl.swing; liftHL = hl.lift; swingHR = hr.swing; liftHR = hr.lift
            quadPitch = s(p) * .13; bob = 4 + s(p) * 5; tailWag = s(p) * .5
        }
        if (a === "idle") { bob = s(t*2)*2; armL = .25+s(t*2)*.06; armR = -.25-s(t*2)*.06
            // quadruped idle, subtle + natural (product direction): breathing,
            // blinking, looking around, ear twitches, weight shift,
            // sniffing, a scratch, a tiny yawn, paw lift, tail sway.
            // A slow variant cycle keeps it alive, never twitchy.
            quadRoll = s(t*.6)*.03; headRotY = s(t*.45)*.35
            earL = Math.pow(Math.max(0,s(t*1.3)),8)*.5
            earR = Math.pow(Math.max(0,c(t*1.1)),8)*.5
            liftFL = Math.pow(Math.max(0,s(t*.55+2)),10)*.7
            swingFL = liftFL*.35; tailWag = s(t*1.8)*.35
            eyeOpen = Math.pow(Math.max(0,s(t*1.9+1)),24) > .6 ? .08 : 1
            lookX = s(t*.45)*.7; lookY = s(t*.31+2)*.3
            var iv = Math.floor(t / 7) % 6, iph = (t % 7) / 7
            var ienv = Math.sin(Math.min(1, iph * 1.15) * Math.PI)
            if (iv === 1) { // sniff the air, nose up
                headY = -7 * ienv * quad; headRotX = -.18 * ienv
                earL += .2 * ienv; earR -= .2 * ienv
            } else if (iv === 2) { // scratch behind one ear
                liftFR = .8 * ienv; swingFR = -.5 * ienv
                headTilt = .16 * ienv * s(t*9)
            } else if (iv === 3) { // tiny yawn, eyes squeeze
                mouth = ienv > .35 ? "o" : "smile"; eyeOpen = 1 - .75 * ienv
                headY = 5 * ienv * quad
            } else if (iv === 4) { // weight shift + tail thump
                quadRoll += .05 * ienv; tailWag = s(t*5)*.55*ienv
                liftHL = .35 * ienv
            } else if (iv === 5) { // look at the product owner, head tilt, soft blink
                headRotY = .45 * ienv; headTilt = .14 * ienv
                lookX = .8 * ienv; eyeOpen = 1 - .5 * Math.pow(ienv, 6)
            }
        }
        else if (a === "walk" || a === "run") { var f = a==="run"?11:7; legSwing = s(t*f)*.75*(1-quad); bob = Math.abs(c(t*f))*4; armL = s(t*f)*.8*(1-quad); armR = -s(t*f)*.8*(1-quad); lean = (a==="run"?.22:.08)*(1-quad)
            if (a === "run") runGait(t); else walkGait(t)
            headRotY = s(t*(a==="run"?9.5:5.6))*.06 }
        else if (a === "wave") { armR = -2.6 + s(t*9)*.45; armL = .2; bob = s(t*4)*2 }
        else if (a === "think") { armR = -2.2; headTilt = .18; eyeOpen = .6; mouth="flat" }
        else if (a === "type") { armL = -1.15+s(t*13)*.18; armR = -1.15+c(t*13)*.18; bob = s(t*13)*1; headTilt=.12 }
        else if (a === "sleep") { eyeOpen = 0; bob = s(t*1.4)*2.5; headTilt = .25; mouth="o"; crouch=8
            headY = 20*quad; quadPitch = -.06; tailWag = s(t*.8)*.15 }
        else if (a === "jump") { crouch = -Math.abs(s(t*5))*16; armL=2.6; armR=-2.6; legSwing=.5; mouth="open" }
        else if (a === "dance") { bob = Math.abs(s(t*6))*9; lean = s(t*6)*.22; armL = 2.4+s(t*6)*.7; armR = -2.4+c(t*6)*.7; legSwing = s(t*6)*.6; mouth="open" }
        else if (a === "point") { armR = -1.57; armL=.2; headTilt=-.08 }
        else if (a === "celebrate" || a === "clap") { bob=Math.abs(s(t*7))*8; armL=2.7+s(t*10)*.3; armR=-2.7-s(t*10)*.3; mouth="open" }
        else if (a === "sad") { headTilt=.3; crouch=7; armL=.1; armR=-.1; mouth="frown"; eyeOpen=.55
            headY = 14*quad; quadPitch = -.08; tailWag = 0 }
        else if (a === "talk") { mouth = s(t*11)>0 ? "open" : "smile"; armR=-.9+s(t*5)*.35; bob=s(t*5)*1.6 }
        else if (a === "listen") { headTilt=-.16; armR=-2.35; eyeOpen=1 }
        else if (a === "spin") { rotY = t*7; scaleX = c(t*7); armL=1.57; armR=-1.57 }
        else if (a === "bow") { armL=.5; armR=-.5 } // bend forward in bodies, no rigid lean
        else if (a === "shrug") { armL=1.9; armR=-1.9; bob=s(t*3)*2; mouth="flat" }
        else if (a === "peek") { lean=.3; armL=-1.8; armR=-1.8; eyeOpen=1 }
        else if (a === "sit") { crouch=30*(1-quad); legSwing=1.25*(1-quad); bob=s(t*2)*1.4
            // bear sit: haunches down, hind paws forward, front legs
            // straight, head up looking around
            swingHL = swingHR = .95; liftHL = liftHR = .25
            headRotY = s(t*.5)*.4; tailWag = s(t*2.6)*.45 }
        else if (a === "laugh") { bob=Math.abs(s(t*9))*5; eyeOpen=.15; mouth="open"; headTilt=-.14 }
        else if (a === "love") { bob=s(t*4)*3; armL=2.5; armR=-2.5; mouth="open" }
        else if (a === "angry") { lean=.16; armL=-.7; armR=.7; mouth="frown"; bob=s(t*16)*1 }
        else if (a === "surprised") { crouch=-6; armL=2.8; armR=-2.8; mouth="o"; eyeOpen=1.3 }
        else if (a === "yawn" || a === "stretch") { armL=2.9*(1-quad); armR=-2.9*(1-quad); mouth="o"; eyeOpen=.3; crouch=-5
            // bear stretch: front paws far forward, hind back, spine dips
            swingFL = swingFR = .95; liftFL = liftFR = .15
            swingHL = swingHR = -.8; quadPitch = -.16; headY = 12*quad }
        else if (a === "stumble") { lean=s(t*12)*.4; armL=2.2; armR=-1.2; legSwing=s(t*12)*.8 }
        else if (a === "hide") { crouch=44; eyeOpen=.4 }
        // built-ins get real 3D motion too (2D rig approximates it)
        if (a === "dance") rotY = s(t*3)*0.7
        else if (a === "walk" || a === "run") { rotY = s(t*(a==="run"?9.5:5.6))*0.05 }
        else if (a === "peek") headRotY = 0.7
        else if (a === "think") headRotY = 0.45
        else if (a === "wave") armRX = s(t*9)*0.3
        else if (a === "celebrate" || a === "clap") rotY = s(t*7)*0.35
        else if (a === "stumble") rotY = s(t*12)*0.5
        if (seq) { // icon-sequence poses (3D rig + 2D fallback share these)
            var ph = seqPhase, st = seqT
            if (ph === "walk") { legSwing = 0; armL = armR = 0; lean = 0
                walkGait(t) } // on all fours to the icon, stands for the antic
            else if (seq === "trash-basketball") {
                if (ph === "notice") { armR = -1.57; headTilt = -.1; eyeOpen = 1.25; mouth = "o"; bob = Math.abs(s(st*6))*3 }
                else if (ph === "dribble") { crouch = 10 + s(st*10)*5; lean = .18
                    armR = -.9 + s(st*10)*.55; armL = .45; legSwing = .35; mouth = "grin"; headTilt = .22 }
                else if (ph === "shoot") { crouch = st < .25 ? 14 : -12
                    armR = -2.9; armL = -1.4; legSwing = .45; mouth = "open"; headTilt = -.2; rotX = -.12 }
                else if (ph === "score") { bob = Math.abs(s(st*7))*9; armL = 2.7; armR = -2.7
                    mouth = "open"; rotY = s(st*7)*0.4; legSwing = s(st*7)*.5 }
            } else if (seq !== "read-paper") {
                var af = Math.min(1, st / Math.max(0.1, anticDuration(seq)))
                if (seq === "knock-window") { armR = -1.9 + Math.max(0,s(st*7))*.5; lean=.14; headTilt=-.08; mouth="o" }
                else if (seq === "climb-icon") { mouth="grin"; quadPitch=.5
                    var cg = gait(st*7,.7,0), cg2 = gait(st*7,.7,Math.PI)
                    swingFL=cg.swing; liftFL=cg.lift; swingHR=cg.swing; liftHR=cg.lift
                    swingFR=cg2.swing; liftFR=cg2.lift; swingHL=cg2.swing; liftHL=cg2.lift }
                else if (seq === "sit-clock") { bob=s(st*3.2)*2; headTilt=s(st*1.6)*.14
                    swingHL = swingHR = .95; liftHL = liftHR = .25; headRotY = s(st*.8)*.4 }
                else if (seq === "chase-cursor") { mouth="open"; eyeOpen=1.25; runGait(st) }
                else if (seq === "push-notification") { lean=.38; armL=-1.57; armR=-1.57; legSwing=s(st*8)*.55; crouch=6; mouth="flat" }
                else if (seq === "wipe-screen") { armR=-2.1+c(st*9)*.55; armL=.3; lean=s(st*9)*.08; mouth="grin"; headTilt=s(st*4.5)*.12 }
                else if (seq === "peek-window") { lean=.42*s(Math.min(1,st*1.4)*Math.PI); armL=-1.7; armR=-1.7; eyeOpen=1.3; mouth="o"; headRotY=.5 }
                else if (seq === "ride-scrollbar") { armL=2.6; armR=-2.6; legSwing=.5; mouth="open"; bob=Math.abs(s(st*5))*5; rotY=s(st*2.5)*.3 }
                else if (seq === "dock-door") { armR=-1.57; lean=.16; eyeOpen=1.2; mouth="o"
                    scaleX=scaleY=1-Math.sin(af*Math.PI)*0.45 }
                else if (anticInfo[seq]) {
                    var style = anticInfo[seq].style
                    mouth = "grin"
                    if (style === "dig" || style === "dig2" || style === "rake") {
                        crouch = 14; lean = .3; headTilt = .3
                        armL = -1.2 + s(st*9)*.6; armR = -1.2 - s(st*9)*.6
                        swingFL = swingFR = .6 + s(st*9)*.4
                        liftFL = liftFR = Math.abs(s(st*9))*.6; quadPitch = -.12
                    } else if (style === "chase") {
                        mouth = "open"; eyeOpen = 1.25; runGait(st)
                    } else if (style === "bounce" || style === "rocket") {
                        armL = 2.6; armR = -2.6; legSwing = .5; mouth = "open"
                        rotY = s(st*3)*.4
                    } else if (style === "slide" || style === "balance") {
                        armL = 1.57 + s(st*5)*.35; armR = -1.57 - s(st*5)*.35
                        lean = s(st*5)*.14; legSwing = .3
                    } else if (style === "sway" || style === "sing") {
                        bob = Math.abs(s(st*5))*7; lean = s(st*5)*.18
                        armL = 2.2 + s(st*5)*.6; armR = -1.4
                        mouth = s(st*8) > 0 ? "open" : "grin"; rotY = s(st*2.5)*.35
                    } else if (style === "strum" || style === "drum") {
                        bob = Math.abs(s(st*7))*5
                        armL = -1.1; armR = -1.1 + s(st*11)*.55; headTilt = s(st*3.5)*.15
                    } else if (style === "lift") {
                        crouch = 10 + s(st*3.4)*8; armL = 2.9; armR = -2.9
                        mouth = s(st*3.4) > 0 ? "flat" : "open"; legSwing = .45
                    } else if (style === "throw" || style === "paint"
                               || style === "wipe" || style === "fix") {
                        lean = .16; armR = -1.9 + c(st*7)*.6; armL = .4
                        headTilt = s(st*3.5)*.1
                    } else if (style === "magic" || style === "juggle") {
                        armL = -1.6 + s(st*8)*.5; armR = -1.6 - s(st*8)*.5
                        bob = Math.abs(s(st*4))*4; eyeOpen = 1.2; mouth = "o"
                    } else if (style === "sit" || style === "eat") {
                        crouch = 26; legSwing = 1.1; bob = s(st*2.4)*2
                        armR = -1.7 + Math.max(0, s(st*2.2))*.7; armL = -.6
                        headTilt = .18
                    } else if (style === "look") {
                        armR = -2.3; headTilt = -.2; headRotY = s(st*1.4)*.4
                        eyeOpen = 1.15; mouth = "o"
                    } else if (style === "stretch") {
                        swingFL = swingFR = .95; liftFL = liftFR = .15
                        swingHL = swingHR = -.8; quadPitch = -.16
                        headY = 12; eyeOpen = .4; mouth = "o"
                    } else if (style === "roll") {
                        rotY = st * 4.5; crouch = 18; mouth = "open"
                        swingFL = swingFR = swingHL = swingHR = .5
                    } else if (style === "sniff" || style === "scratch") {
                        headY = 16; quadPitch = -.1; tailWag = s(st*7)*.6
                        swingFL = .4 + s(st*6)*.3; liftFL = Math.abs(s(st*6))*.5
                    } else if (style === "tv") {
                        // sitting chilling, watching his TV: popcorn
                        // paw to mouth, remote paw clicks, laugh bursts
                        crouch = 30; legSwing = 1.25; lean = -.06
                        var laughBurst = Math.pow(Math.max(0, s(st*.9+1)), 6)
                        bob = s(st*1.8)*1.6 + laughBurst*Math.abs(s(st*10))*4
                        armR = -1.55 + Math.max(0, s(st*1.7))*.75 // popcorn
                        armL = -.85 + Math.pow(Math.max(0,c(st*.7)),8)*.3 // remote click
                        headTilt = -.07 + laughBurst*s(st*10)*.06
                        headRotY = .18; lookX = .55; lookY = .1
                        eyeOpen = 1 - laughBurst*.8
                        mouth = laughBurst > .35 ? "open"
                              : (s(st*1.7) > .75 ? "o" : "grin")
                    } else if (style === "itch") {
                        // back pressed to the screen edge, rubbing:
                        // wiggle roll, bliss eyes, relief grin
                        quadRoll = s(st*7.5)*.13; quadPitch = s(st*3.8)*.07
                        bob = Math.abs(s(st*7.5))*3
                        headTilt = s(st*7.5)*.1; headY = 8
                        eyeOpen = .25; mouth = "grin"
                        tailWag = s(st*11)*.7
                        swingFL = swingFR = .3; liftFL = liftFR = .1
                        swingHL = .5 + s(st*7.5)*.25
                        swingHR = .5 - s(st*7.5)*.25
                    } else if (style === "singbear") {
                        // musical sway-dance; every few seconds he
                        // drops and scratches his back, still singing
                        var scratching = (st % 3.4) > 2.5
                        bob = Math.abs(s(st*4.6))*8
                        lean = s(st*4.6)*.2; rotY = s(st*2.3)*.45
                        legSwing = s(st*4.6)*.55
                        armL = 2.3 + s(st*4.6)*.65
                        armR = scratching ? -2.75 + s(st*11)*.3
                                          : -2.3 - s(st*4.6)*.65
                        headTilt = s(st*2.3)*.16 + (scratching ? s(st*11)*.07 : 0)
                        mouth = s(st*7) > -0.2 ? "open" : "grin"
                        eyeOpen = scratching ? .3 : .85
                        tailWag = s(st*6)*.6
                        if (scratching) quadRoll = s(st*11)*.08
                    } else if (style === "taskbar-sit") {
                        // sitting on the taskbar top, legs dangling
                        // and swinging over the edge, paws braced
                        crouch = 34; lean = -.05 + s(st*1.3)*.03
                        legSwing = s(st*2.6)*.55 // dangling swing
                        armL = .55; armR = -.55 // braced either side
                        bob = s(st*1.8)*1.4; headTilt = s(st*.7)*.12
                        headRotY = s(st*.45)*.4; lookX = s(st*.45)*.7
                        eyeOpen = .85; mouth = "grin"; tailWag = s(st*2.2)*.5
                    } else if (style === "corner-lounge") {
                        // back against either side edge, feet up along
                        // the taskbar top, one paw behind his head
                        crouch = 36; lean = loungeSide * .24
                        rotY = -loungeSide * .35
                        legSwing = 1.05 + s(st*1.1)*.08 // feet up, crossed-ish
                        armR = loungeSide > 0 ? -2.85 : -.55
                        armL = loungeSide > 0 ? .55 : 2.85 // paw behind head
                        bob = s(st*1.2)*1.2 // slow chill breathing
                        headTilt = loungeSide * .14; headRotY = -loungeSide * .2
                        eyeOpen = .45; mouth = "grin"; tailWag = s(st*1.6)*.35
                    } else if (style === "perimeter") {
                        // all-fours perimeter patrol, body turned to
                        // the edge he is walking (taskbar/edges/top)
                        walkGait(st); lean = perimeterLean
                        mouth = "grin"; eyeOpen = 1
                        headRotY = s(st*2)*.15
                    } else if (style === "paper") {
                        // paper performs; pencil cheers, trio watches
                        bob = Math.abs(s(st*4.5))*5; lean = s(st*2.2)*.08
                        armL = 2.5 + s(st*6)*.45; armR = -2.5 - s(st*6)*.45
                        headTilt = s(st*1.8)*.14; eyeOpen = 1.2
                        mouth = s(st*3) > 0 ? "o" : "grin"; legSwing = .3
                    } else if (style === "christmas") {
                        // Santa bear: reach up decorating, then happy
                        // present dance under the falling snow
                        var decorate = af < 0.45
                        bob = Math.abs(s(st*4.8)) * (decorate ? 3 : 9)
                        lean = s(st*2.4)*.16; rotY = s(st*2.4)*.4
                        legSwing = s(st*4.8)*.5
                        armR = decorate ? -2.85 + s(st*5.5)*.35 : -2.55 + s(st*4.8)*.55
                        armL = decorate ? -1.15 : 2.55 - s(st*4.8)*.55
                        headTilt = decorate ? -.18 : s(st*2.4)*.14
                        eyeOpen = .9; mouth = s(st*6) > 0 ? "open" : "grin"
                        tailWag = s(st*7)*.7
                    } else if (style === "nap") {
                        eyeOpen = 0; headY = 22; quadPitch = -.06
                        bob = s(st*1.4)*2.5; mouth = "o"; tailWag = s(st*.8)*.15
                    }
                }
            } else {
                if (ph === "pull") { lean = .3; armR = -1.57 + s(st*5)*.18; armL = -.6
                    headTilt = .12; mouth = "flat"; crouch = 5 }
                else if (ph === "unfold") { armL = -1.25; armR = -1.25; headTilt = .2; eyeOpen = 1.15; mouth = "o" }
                else if (ph === "read") { armL = -1.2; armR = -1.2; crouch = 6
                    headTilt = .26; headRotY = s(st*1.7)*0.32; lookX = s(st*1.7)*0.8; lookY = .55
                    eyeOpen = .82; mouth = st > 3 && st < 3.7 ? "o" : "flat"
                    bob = s(t*2)*1.2 }
                else if (ph === "fold") { armL = -.8; armR = -.8; headTilt = .1; mouth = "smile" }
            }
        }
        if (!seq && isLoungePerch() && (a === "idle" || a === "sit")) {
            // lounge perch idle spot: same poses as the antics
            if (perch === "taskbar-sit") {
                crouch = 34; lean = -.05 + s(t*1.3)*.03
                legSwing = s(t*2.6)*.55; armL = .55; armR = -.55
                headRotY = s(t*.45)*.4; eyeOpen = .85; mouth = "grin"
            } else {
                crouch = 36; lean = loungeSide * .24; rotY = -loungeSide * .35
                legSwing = 1.05; armR = loungeSide > 0 ? -2.85 : -.55
                armL = loungeSide > 0 ? .55 : 2.85
                headTilt = loungeSide * .14; eyeOpen = .45; mouth = "grin"
            }
            bob = s(t*1.4)*1.3; tailWag = s(t*1.8)*.4
        }
        if (customAnim) { // connector-invented pose overrides the rig
            var cp = sampleCustom()
            bodyX = cp.body.x; bodyY = cp.body.y; bodyZ = cp.body.z
            lean = cp.body.rotateZ; rotX = cp.body.rotateX; rotY = cp.body.rotateY
            scaleX = cp.body.scaleX; scaleY = cp.body.scaleY * cp.body.squash
            scaleZ = cp.body.scaleZ
            headTilt = cp.head.rotateZ; headX = cp.head.x; headY = cp.head.y
            headZ = cp.head.z; headRotX = cp.head.rotateX; headRotY = cp.head.rotateY
            armL = cp.armL.rotateZ; armR = cp.armR.rotateZ
            armLX = cp.armL.rotateX; armRX = cp.armR.rotateX
            legL = cp.legL.rotateZ; legR = cp.legR.rotateZ
            legLX = cp.legL.rotateX; legRX = cp.legR.rotateX
            earL = cp.earL.rotateZ; earR = cp.earR.rotateZ
            eyeOpen = cp.eyes.open; lookX = cp.eyes.lookX; lookY = cp.eyes.lookY
            eyeShape = cp.eyes.shape; mouth = cp.mouth.shape; bob = 0; crouch = 0
        }
        return {body:{x:bodyX, y:bodyY - bob + crouch, z:bodyZ, rotate:lean,
                      rotateX:rotX, rotateY:rotY, rotateZ:lean,
                      scaleX:scaleX, scaleY:scaleY, scaleZ:scaleZ, squash:1,
                      quad:quad, sit:sit, quadPitch:quadPitch,
                      quadRoll:quadRoll, tailWag:tailWag},
                head:{x:headX, y:headY, z:headZ, rotate:headTilt,
                      rotateX:headRotX, rotateY:headRotY, rotateZ:headTilt},
                armL:{rotate:armL, rotateX:armLX, rotateY:0, rotateZ:armL,
                      quadSwing:swingFL, quadLift:liftFL},
                armR:{rotate:armR, rotateX:armRX, rotateY:0, rotateZ:armR,
                      quadSwing:swingFR, quadLift:liftFR},
                legL:{rotate:legL !== null ? legL : legSwing, rotateX:legLX,
                      rotateY:0, rotateZ:legL !== null ? legL : legSwing,
                      quadSwing:swingHL, quadLift:liftHL},
                legR:{rotate:legR !== null ? legR : -legSwing, rotateX:legRX,
                      rotateY:0, rotateZ:legR !== null ? legR : -legSwing,
                      quadSwing:swingHR, quadLift:liftHR},
                earL:{rotate:earL, rotateX:0, rotateY:0, rotateZ:earL},
                earR:{rotate:earR, rotateX:0, rotateY:0, rotateZ:earR},
                eyes:{open:eyeOpen, lookX:lookX, lookY:lookY, shape:eyeShape},
                mouth:{shape:mouth}}
    }

    // 2D fallback trio (loud fallback only if QtQuick3D/GPU is
    // missing; the real characters are the 3D DeskTrio3D.qml).
    // Same cartoon: crate (default, front and centre; eyes/brows/
    // mouth, stick arms/legs), paperclip (stick arms/legs, jumps + bows),
    // sheet of paper (normal stick arms, very small stubby stick
    // legs; arms hidden while folding/rolling/transforming),
    // pencil with stick arms/legs; faces; shadows.
    // UI: character overlay canvas.
    function drawDeskTrio2D(ctx, cp, t) {
        var jump = anim === "jump" ? Math.abs(Math.sin(t * 5)) * 52
            : (anim === "celebrate" || anim === "clap" || anim === "dance")
              ? Math.abs(Math.sin(t * 6)) * 30
            : anim === "idle" ? Math.pow(Math.max(0, Math.sin(t * 0.9)), 18) * 20 : 0
        var bowA = anim === "bow"
            ? Math.abs(Math.sin(Math.min(t * 1.8, Math.PI))) * 0.75 : 0
        // product direction: bow bends FORWARD for all characters (2D fallback
        // too): below the waist (58) upright, above it the body
        // flexes progressively - top drops/foreshortens most.
        // UI: character overlay canvas.
        function bendPt(x, y) {
            var e = Math.max(0, -y - 58)
            return [x * (1 - bowA * e / 280), y + bowA * e * e / 92]
        }
        // Traces a path bent by the current character pose.
        // UI: character overlay canvas.
        function bentPath(pts) {
            ctx.beginPath()
            for (var i = 0; i < pts.length; i++) {
                var a = pts[i], b = pts[(i + 1) % pts.length]
                for (var j = (i === 0 ? 0 : 1); j <= 8; j++) {
                    var q = bendPt(a[0] + (b[0]-a[0]) * j / 8,
                                   a[1] + (b[1]-a[1]) * j / 8)
                    if (i === 0 && j === 0) ctx.moveTo(q[0], q[1])
                    else ctx.lineTo(q[0], q[1])
                }
            }
            ctx.closePath()
        }
        // Draws a rectangle bent by the current character pose.
        // UI: character overlay canvas.
        function bentRect(x, y, w, h, fill) {
            ctx.fillStyle = fill
            bentPath([[x,y],[x+w,y],[x+w,y+h],[x,y+h]]); ctx.fill()
        }
        // Draws a line bent by the current character pose.
        // UI: speech bubble.
        function bentLine(x1, y1, x2, y2) {
            ctx.beginPath()
            for (var j = 0; j <= 10; j++) {
                var q = bendPt(x1 + (x2-x1) * j / 10, y1 + (y2-y1) * j / 10)
                if (j === 0) ctx.moveTo(q[0], q[1]); else ctx.lineTo(q[0], q[1])
            }
            ctx.stroke()
        }
        // Draws the crate 2 d.
        // UI: character overlay canvas.
        function drawCrate2D() {
            // crate: wooden shipping crate, plank front, frame
            // battens, eyes/eyebrows/mouth, stick arms + legs;
            // bow bends forward (bentRect/bendPt), legs upright.
            ctx.save(); ctx.translate(0, -jump)
            stick(-24, -40, 38, cp.legL.rotateZ) // crate stick legs
            stick(24, -40, 38, cp.legR.rotateZ)
            bentRect(-46, -132, 92, 94, "#8d5a2b") // crate body
            var plankCols = ["#c98a4b", "#d69a58", "#c98a4b", "#d69a58"]
            for (var pi = 0; pi < 4; pi++)
                bentRect(-43, -129 + pi * 23, 86, 20, plankCols[pi]) // crate planks
            bentRect(-46, -132, 10, 94, "#a66a33") // crate frame battens
            bentRect(36, -132, 10, 94, "#a66a33")
            bentRect(-46, -132, 92, 10, "#a66a33")
            bentRect(-46, -48, 92, 10, "#a66a33")
            ctx.strokeStyle = "#7a4a21"; ctx.lineWidth = 3
            bentLine(-43, -106, 43, -106); bentLine(-43, -83, 43, -83)
            bentLine(-43, -60, 43, -60) // plank seams
            var cfp2 = bendPt(0, -102); face(cfp2[0], cfp2[1], 15, 9) // crate eyes eyebrows mouth
            var cal2 = bendPt(-47, -104), car2 = bendPt(47, -104)
            stick(cal2[0], cal2[1], 46, cp.armL.rotateZ + 0.35) // crate stick arms
            stick(car2[0], car2[1], 46, cp.armR.rotateZ - 0.35)
            ctx.restore()
        }
        // Draws the pencil 2 d.
        // UI: character overlay canvas.
        function drawPencil2D() {
            ctx.save(); ctx.translate(trioAll ? 92 : 0, 0)
            stick(-11, -44, 40, cp.legL.rotateZ); stick(11, -44, 40, cp.legR.rotateZ)
            bentRect(-17, -62, 34, 20, "#ff9eb5") // eraser
            bentRect(-18, -74, 36, 13, "#b0bec5") // ferrule
            bentRect(-17, -156, 34, 82, "#ffc21c") // body bends
            bentRect(7, -156, 7, 82, "#f59e0b")
            ctx.fillStyle = "#f3d9ae"
            bentPath([[-17,-156],[17,-156],[0,-188]]); ctx.fill()
            ctx.fillStyle = "#37474f"
            bentPath([[-6,-176],[6,-176],[0,-188]]); ctx.fill()
            var fp = bendPt(0, -124); face(fp[0], fp[1], 10, 7.5)
            var al = bendPt(-18, -118), ar = bendPt(18, -118)
            stick(al[0], al[1], 42, cp.armL.rotateZ + 0.3)
            stick(ar[0], ar[1], 42, cp.armR.rotateZ - 0.3)
            ctx.restore()
        }
        // Draws the soft shadow under the character.
        // UI: character overlay canvas.
        function shadow(x, w) { ctx.fillStyle = "rgba(0,0,0,0.28)"; ctx.beginPath()
            ctx.ellipse(x, 3, w, 7, 0, 0, 6.29); ctx.fill() }
        // Draws the character face for the current pose and expression.
        // UI: character overlay canvas.
        function face(x, y, gap, r) {
            for (var e = -1; e <= 1; e += 2) {
                ctx.fillStyle = "#ffffff"; ctx.beginPath()
                ctx.ellipse(x + e * gap, y, r, r * 1.15 * Math.max(0.1, cp.eyes.open), 0, 0, 6.29); ctx.fill()
                ctx.strokeStyle = "rgba(0,0,0,0.25)"; ctx.lineWidth = 1.4; ctx.stroke()
                if (cp.eyes.open > 0.2) { ctx.fillStyle = "#17202a"; ctx.beginPath()
                    ctx.arc(x + e * gap + cp.eyes.lookX * 3, y + cp.eyes.lookY * 2.5, r * 0.42, 0, 6.29); ctx.fill() }
                ctx.strokeStyle = "#263238"; ctx.lineWidth = 3.4; ctx.lineCap = "round"
                ctx.beginPath(); ctx.moveTo(x + e * gap - r, y - r - 7)
                ctx.lineTo(x + e * gap + r, y - r - 10); ctx.stroke() // brow
            }
            ctx.strokeStyle = "#263238"; ctx.lineWidth = 3; ctx.beginPath()
            if (cp.mouth.shape === "open" || cp.mouth.shape === "o") {
                ctx.fillStyle = "#7b1f2a"; ctx.beginPath()
                ctx.ellipse(x, y + r + 13, 6, 7, 0, 0, 6.29); ctx.fill(); ctx.beginPath()
            } else if (cp.mouth.shape === "frown")
                ctx.arc(x, y + r + 20, 10, 1.15 * Math.PI, 1.85 * Math.PI)
            else ctx.arc(x, y + r + 5, 11, 0.15 * Math.PI, 0.85 * Math.PI)
            ctx.stroke()
            ctx.fillStyle = "rgba(255,138,171,0.55)"
            ctx.beginPath(); ctx.ellipse(x - gap - 11, y + r + 3, 7, 4.5, 0, 0, 6.29); ctx.fill()
            ctx.beginPath(); ctx.ellipse(x + gap + 11, y + r + 3, 7, 4.5, 0, 0, 6.29); ctx.fill()
        }
        // Draws one stick-figure limb segment.
        // UI: character overlay canvas.
        function stick(x, y, len, ang) {
            ctx.save(); ctx.translate(x, y); ctx.rotate(ang)
            ctx.strokeStyle = "#263238"; ctx.lineWidth = 5; ctx.lineCap = "round"
            ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(0, len); ctx.stroke()
            ctx.fillStyle = "#263238"; ctx.beginPath()
            ctx.ellipse(0, len + 2, 6.5, 5, 0, 0, 6.29); ctx.fill(); ctx.restore()
        }
        var showCrate = trioAll || activeCharacter === "crate"
        var showClip = trioAll || activeCharacter === "paperclip"
        var showPaper = trioAll || activeCharacter === "paper"
        var showPencil = trioAll || activeCharacter === "pencil"
        if (showClip) shadow(trioAll ? -92 : 0, 34 - jump * 0.25)
        if (showCrate) shadow(0, 52 - jump * 0.25) // crate front and centre
        if (showPaper) shadow(0, 56)
        if (showPencil) shadow(trioAll ? 92 : 0, 32)
        // paperclip (left): wire double loop, stick arms + legs,
        // jumps + bows (limbs from the shared pose, like pencil;
        // 2D arm signs mirror 3D euler z so arms point outward)
        if (showClip) { ctx.save(); ctx.translate(trioAll ? -92 : 0, -jump)
        stick(-13, -40, 38, cp.legL.rotateZ) // legs upright
        stick(13, -40, 38, cp.legR.rotateZ)
        ctx.strokeStyle = "#90a4ae"; ctx.lineWidth = 9; ctx.lineCap = "round"
        ctx.beginPath()
        var wirePts = [[-24,-16],[-24,-112],[-17,-132],[0,-140],[17,-132],
                       [24,-112],[24,-44],[17,-30],[2,-22],[-9,-30],
                       [-11,-44],[-11,-96],[-5,-114],[6,-118],[12,-104],[12,-62]]
        for (var wi = 0; wi < wirePts.length - 1; wi++) {
            var wa = wirePts[wi], wb = wirePts[wi + 1]
            for (var wj = (wi === 0 ? 0 : 1); wj <= 8; wj++) {
                var wq = bendPt(wa[0] + (wb[0]-wa[0]) * wj / 8,
                                wa[1] + (wb[1]-wa[1]) * wj / 8)
                if (wi === 0 && wj === 0) ctx.moveTo(wq[0], wq[1])
                else ctx.lineTo(wq[0], wq[1])
            }
        }
        ctx.stroke()
        ctx.strokeStyle = "rgba(255,255,255,0.65)"; ctx.lineWidth = 3
        bentLine(-27, -30, -27, -108)
        var cal = bendPt(-25, -86), car = bendPt(25, -86)
        stick(cal[0], cal[1], 42, cp.armL.rotateZ + 0.3)
        stick(car[0], car[1], 42, cp.armR.rotateZ - 0.3)
        var cfp = bendPt(0, -88); face(cfp[0], cfp[1], 11, 8); ctx.restore() }
        // sheet of paper (centre) — rolls / airplane / origami
        // in 2D fallback too (same timings as DeskTrio3D.qml)
        var pm = seqPhase === "action" ? seq : "", pt = seqT
        // paper transforming (folding/rolling/turning into
        // anything): NO eyes/brows/mouth, NO stick arms, NO stick legs
        // at all (product direction) - plain paper until flat sheet again
        var paperTransform = pm === "paper-roll" || pm === "paper-airplane"
                             || pm.indexOf("origami-") === 0
        // Returns a smoothed value for character motion.
        function sm(x) { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x) }
        var rollA = pm !== "paper-roll" ? 0 : pt < 2.2 ? sm(pt / 2.2)
                  : pt < 4.8 ? 1 : 1 - sm((pt - 4.8) / 2.2)
        var planeA = pm !== "paper-airplane" ? 0 : pt < 2 ? sm(pt / 2)
                   : pt < 8.5 ? 1 : 1 - sm((pt - 8.5) / 2)
        var flyA = pm !== "paper-airplane" ? 0
                 : sm((pt - 2) / 1.2) * (1 - sm((pt - 7.6) / 1.4))
        var okind = pm === "origami-dove" ? "dove" : pm === "origami-mantis" ? "mantis"
                  : pm === "origami-showcase"
                    ? ["dove","mantis","crane","frog","boat","jet"][Math.min(5, Math.floor(pt / 3.2))] : ""
        var odur = pm === "origami-showcase" ? 3.2 : 9
        var olt = pm === "origami-showcase" ? pt - Math.min(5, Math.floor(pt / 3.2)) * 3.2 : pt
        var origA = okind === "" ? 0 : sm(olt / (odur * 0.28))
                  * (1 - sm((olt - odur * 0.78) / (odur * 0.2)))
        var morphA = Math.max(planeA, origA)
        // Draws a filled polygon from the given points.
        function poly(pts, fill) { ctx.fillStyle = fill; ctx.strokeStyle = "#90a4ae"
            ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(pts[0][0], pts[0][1])
            for (var i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1])
            ctx.closePath(); ctx.fill(); ctx.stroke() }
        if (showPaper && morphA > 0.03) { // airplane / origami shapes (2D)
            ctx.save()
            var fx = planeA > 0 ? Math.sin(Math.max(0, pt - 2) / 6.5 * 6.283) * 150 * flyA
                   : (okind === "dove" || okind === "crane" || okind === "jet") ? Math.sin(t * 1.4) * 46 * origA : 0
            var fy = planeA > 0 ? -(95 + Math.sin(Math.max(0, pt - 2) / 6.5 * 12.566) * 42) * flyA
                   : (okind === "dove" || okind === "crane" || okind === "jet") ? -(52 + Math.sin(t * 2.8) * 14) * origA
                   : okind === "frog" ? -Math.abs(Math.sin(t * 4.2)) * 34 * origA : 0
            ctx.translate(fx, fy - 86); ctx.scale(morphA, morphA)
            var flap = Math.sin(t * 7) * 22
            if (planeA > 0.03) { // classic dart airplane, plain paper
                ctx.rotate(-Math.cos(Math.max(0, pt - 2) / 6.5 * 6.283) * 0.4 * flyA)
                poly([[92, 0], [-74, -40], [-62, -4]], "#ffffff") // dart wing far
                poly([[92, 0], [-62, -4], [-74, 34]], "#e8eef7") // dart wing near
                poly([[92, 0], [-62, -4], [-46, 30]], "#c9d6e8") // deep keel
                ctx.strokeStyle = "#9fb4cc"; ctx.lineWidth = 2; ctx.beginPath()
                ctx.moveTo(92, 0); ctx.lineTo(-62, -4); ctx.stroke() // centre fold
            } else if (okind === "dove") { // origami dove, wings flap
                poly([[-58, -6 - flap], [0, 6], [58, -6 - flap], [18, 20], [-18, 20]], "#f4f8fd")
                ctx.fillStyle = "#ffffff"; ctx.beginPath()
                ctx.ellipse(0, 12, 38, 27, 0, 0, 6.29); ctx.fill(); ctx.stroke()
                ctx.beginPath(); ctx.arc(30, -14, 17, 0, 6.29); ctx.fill(); ctx.stroke()
                poly([[44, -16], [62, -10], [44, -4]], "#ffb74d") // beak
                poly([[-34, 22], [-62, 40], [-16, 36]], "#e8edf5") // tail fan
            } else if (okind === "mantis") { // origami mantis, swaying
                ctx.rotate(Math.sin(t * 1.9) * 0.12); ctx.translate(0, 24)
                poly([[-72, 18], [-8, -8], [6, 8], [-40, 34]], "#a5d6a7") // abdomen
                poly([[-8, -8], [26, -46], [40, -34], [8, 10]], "#81c784") // thorax
                poly([[24, -62], [62, -62], [43, -30]], "#66bb6a") // triangle head
                poly([[-8, -8], [30, -40], [42, -28], [8, 10]], "#66bb6a") // wing case
                ctx.strokeStyle = "#388e3c"; ctx.lineWidth = 3
                ctx.beginPath(); ctx.moveTo(36, -60); ctx.lineTo(20, -96)
                ctx.moveTo(50, -60); ctx.lineTo(66, -96); ctx.stroke() // antennae
            } else if (okind === "crane") { // origami crane
                poly([[-82, -10 - flap], [0, 8], [82, -10 - flap], [16, 24], [-16, 24]], "#f4f8fd")
                ctx.fillStyle = "#ffffff"; ctx.beginPath()
                ctx.ellipse(0, 14, 30, 22, 0, 0, 6.29); ctx.fill(); ctx.stroke()
                ctx.strokeStyle = "#ffffff"; ctx.lineWidth = 11; ctx.beginPath()
                ctx.moveTo(20, 4); ctx.lineTo(42, -42); ctx.stroke()
                ctx.fillStyle = "#ffffff"; ctx.beginPath()
                ctx.arc(46, -48, 11, 0, 6.29); ctx.fill(); ctx.stroke()
                poly([[54, -50], [78, -44], [54, -38]], "#ffb74d")
                poly([[-26, 20], [-64, 44], [-10, 34]], "#e8edf5")
            } else if (okind === "frog") { // origami frog hops
                ctx.translate(0, 44)
                ctx.fillStyle = "#81c784"; ctx.beginPath()
                ctx.ellipse(0, 0, 46, 30, 0, 0, 6.29); ctx.fill(); ctx.stroke()
                ctx.fillStyle = "#66bb6a"
                ctx.beginPath(); ctx.ellipse(-48, 20, 18, 12, 0, 0, 6.29); ctx.fill()
                ctx.beginPath(); ctx.ellipse(48, 20, 18, 12, 0, 0, 6.29); ctx.fill()
            } else if (okind === "boat") { // origami boat bobs
                ctx.rotate(Math.sin(t * 2.4) * 0.1); ctx.translate(0, 34)
                poly([[0, -72], [34, -8], [-34, -8]], "#ffffff") // sail
                poly([[-62, -2], [62, -2], [38, 30], [-38, 30]], "#eef3fa") // hull
            } else if (okind === "jet") { // complex origami jet, plain blue paper
                ctx.rotate(Math.sin(t * 1.4) * 0.28)
                poly([[96, 0], [-30, -14], [-78, -52], [-52, -6]], "#2f6fd0") // delta wing far
                poly([[96, 0], [-52, 8], [-78, 48], [-28, 14]], "#3b7fe0") // delta wing near
                poly([[96, 0], [-58, -10], [-58, 12]], "#2a63bd") // fuselage
                poly([[58, -8], [30, -34], [18, -10]], "#3574d6") // canard far
                poly([[58, 10], [30, 34], [18, 12]], "#3574d6") // canard near
                poly([[-52, -8], [-78, -34], [-66, -2]], "#255aa9") // tail fin far
                poly([[-52, 10], [-78, 34], [-66, 4]], "#255aa9") // tail fin near
            }
            ctx.restore()
        }
        if (showPaper) { ctx.save(); ctx.rotate(Math.sin(t * 1.7) * 0.045)
        if (morphA > 0.97) ctx.scale(0.001, 0.001) // fully folded: sheet gone
        else if (morphA > 0.03) ctx.scale(1 - morphA * 0.55, 1 - morphA * 0.75)
        if (rollA > 0.03) { // scroll tube + shrinking sheet above it
            var tubeY = -22 - rollA * 96, tubeR = 14 + rollA * 30
            ctx.fillStyle = "#ffffff"; ctx.strokeStyle = "#b0bec5"; ctx.lineWidth = 2
            if (rollA < 0.97) { ctx.beginPath()
                ctx.rect(-49, tubeY - (1 - rollA) * 140, 98, (1 - rollA) * 140)
                ctx.fill(); ctx.stroke() }
            ctx.beginPath(); ctx.ellipse(0, tubeY, 54, tubeR, 0, 0, 6.29)
            ctx.fill(); ctx.stroke() // rolled-up scroll
            ctx.strokeStyle = "#b9d2f2"; ctx.beginPath()
            ctx.ellipse(0, tubeY, 54, tubeR * 0.55, 0, 0, 6.29); ctx.stroke()
            ctx.strokeStyle = "#f2a9a9"; ctx.beginPath()
            ctx.moveTo(-46, tubeY - tubeR * 0.4); ctx.lineTo(46, tubeY - tubeR * 0.4); ctx.stroke()
            // plain scroll: no face while rolled (product direction)
            ctx.restore()
            // pencil still drawn below; skip flat sheet
            if (showPencil) drawPencil2D()
            if (showCrate) drawCrate2D() // front and centre, drawn last
            return
        }
        // paper legs: very small and stubby (product direction)
        if (!paperTransform) { // no legs while transforming
            stick(-24, -18, 16, cp.legL.rotateZ); stick(24, -18, 16, cp.legR.rotateZ)
        }
        ctx.fillStyle = "#ffffff"; ctx.strokeStyle = "#b0bec5"; ctx.lineWidth = 2
        bentPath([[-49,-168],[49,-168],[49,-4],[-49,-4]]); ctx.fill(); ctx.stroke()
        ctx.strokeStyle = "#b9d2f2"; ctx.lineWidth = 2.4
        for (var li = 0; li < 6; li++)
            bentLine(-38, -52 - li * 17, 40, -52 - li * 17)
        ctx.strokeStyle = "#f2a9a9"; bentLine(-36, -164, -36, -8)
        ctx.fillStyle = "#e8edf5"
        bentPath([[49,-168],[49,-146],[27,-168]]); ctx.fill(); ctx.stroke()
        if (!paperTransform) { var pfp = bendPt(0, -122)
            face(pfp[0], pfp[1], 15, 9.5) }
        if (!paperTransform) {
            var pal2 = bendPt(-50, -112), par2 = bendPt(50, -112)
            stick(pal2[0], pal2[1], 44, cp.armL.rotateZ + 0.3)
            stick(par2[0], par2[1], 44, cp.armR.rotateZ - 0.3)
        }
        ctx.restore() }
        // pencil (right): stick arms + legs, bow bends forward
        if (showPencil) drawPencil2D()
        // crate front and centre (drawn last, in front of Trio)
        if (showCrate) drawCrate2D()
    }

    // Draws the companion.
    // UI: character overlay canvas.
    function drawBuddy(ctx, w, h) {
        ctx.clearRect(0, 0, w, h)
        // canvas is buddy-sized; drawing stays in screen coords
        ctx.save(); ctx.translate(-canvas.x, -canvas.y)
        var p = pal(), t = animT, a = anim, u = root.buddySize / 150.0
        var cp = pose && pose.body ? pose : computePose()
        var bob = 0, crouch = 0, lean = cp.body.rotateZ
        var armL = cp.armL.rotateZ, armR = cp.armR.rotateZ
        var legSwing = cp.legL.rotateZ, legL = cp.legL.rotateZ, legR = cp.legR.rotateZ
        var eyeOpen = cp.eyes.open, mouth = cp.mouth.shape, headTilt = cp.head.rotateZ
        var bodyX = cp.body.x, bodyY = cp.body.y
        var scaleX = cp.body.scaleX * Math.cos(cp.body.rotateY || 0)
        var scaleY = cp.body.scaleY
        var earL = cp.earL.rotateZ, earR = cp.earR.rotateZ
        var headX = cp.head.x, headY = cp.head.y
        var eyeShape = cp.eyes.shape, lookX = cp.eyes.lookX, lookY = cp.eyes.lookY
        var s = Math.sin, c = Math.cos
        // Feet at the logical buddy bottom (visual canvas overflows
        // 0.55*size above, 0.08*size below). Extreme lifts (DSL
        // superhero y=-90 and beyond) shift the rig down just enough
        // that the head/ears/halo never clip the canvas top.
        var lift2d = Math.max(0, -bodyY) + Math.max(0, -headY)
            + Math.max(0, scaleY - 1) * 175
        // Full-screen canvas: origin = his ground point in screen
        // coords (+ shake, matching the 3D item transform).
        var groundScreenY = buddy.y + root.buddySize + root.shakeY
        var headroomShift = Math.max(0, 6 - (groundScreenY - (178 + lift2d) * u))
        ctx.save(); ctx.translate(buddy.x + root.buddySize / 2 + root.shakeX
            - (bodyX + headX) * u * 0.85,
            groundScreenY + headroomShift)
        ctx.scale(facing * u, u)
        if (use3d) { // 3D trio underneath; canvas only does overlay fx
            drawOverlayFx(ctx, t, a, eyeShape)
            ctx.restore(); ctx.restore(); return
        }
        ctx.translate(bodyX, bodyY); ctx.rotate(lean); ctx.scale(scaleX, scaleY)
        drawDeskTrio2D(ctx, cp, t)
        drawOverlayFx(ctx, t, a, eyeShape)
        ctx.restore()
        ctx.restore() // canvas-origin shift
    }

    // ---- Sequence props (screen coords) ----
    // UI: character overlay canvas.
    function drawScene(ctx) {
        ctx.clearRect(0, 0, width, height)
        if (!seq || !seqIcon) return
        var ix = seqIcon.x, iy = seqIcon.y, t = seqT
        var hx = buddy.x + buddySize/2 + facing * buddySize * 0.34  // hand-ish
        var hy = buddy.y + buddySize * 0.42
        // noticed-icon highlight ring (real icon) / staged prop icon
        ctx.save()
        ctx.strokeStyle = "rgba(64,224,208,0.9)"; ctx.lineWidth = 3
        ctx.setLineDash([7, 6]); ctx.lineDashOffset = -Date.now()/60
        if (seq === "trash-basketball" || seq === "read-paper" || seq === "climb-icon") {
            ctx.beginPath(); ctx.arc(ix, iy, 40 + Math.sin(Date.now()/220)*3, 0, 6.29); ctx.stroke()
        }
        ctx.setLineDash([])
        if (seqIcon.source === "staged") {
            if (seqIcon.kind === "trash") drawTrashCan(ctx, ix, iy, 1)
            else drawTextIcon(ctx, ix, iy, seqIcon.label || "notes.txt")
        }
        ctx.restore()
        if (seq === "trash-basketball") {
            var bx, by, br = 21
            if (seqPhase === "notice") { bx = hx; by = hy + 16 }
            else if (seqPhase === "dribble") {
                bx = hx + facing * 14
                by = buddy.y + buddySize - 8 - Math.abs(Math.sin(t * 10)) * 52
            } else if (seqPhase === "shoot") {
                var f = Math.min(1, t / 1.05)
                bx = hx + (ix - hx) * f
                by = (hy - 30) + (iy - 34 - (hy - 30)) * f - Math.sin(f * Math.PI) * 150
                // motion trail
                ctx.strokeStyle = "rgba(255,138,60,0.45)"; ctx.lineWidth = 3
                ctx.beginPath()
                for (var ti = 0; ti <= 12; ti++) {
                    var tf = f * ti / 12
                    var tx = hx + (ix - hx) * tf
                    var ty = (hy - 30) + (iy - 34 - (hy - 30)) * tf - Math.sin(tf * Math.PI) * 150
                    if (ti === 0) ctx.moveTo(tx, ty); else ctx.lineTo(tx, ty)
                }
                ctx.stroke()
            } else if (seqPhase === "score") { // swish: drops through the can
                bx = ix; by = iy - 30 + Math.min(1, t / 0.45) * 34
                br = 21 * (1 - Math.min(1, t / 0.45) * 0.55)
                // net/can wiggle lines
                ctx.strokeStyle = "rgba(255,255,255,0.85)"; ctx.lineWidth = 2
                for (var ni = -2; ni <= 2; ni++) {
                    ctx.beginPath(); ctx.moveTo(ix + ni * 11, iy - 26)
                    ctx.lineTo(ix + ni * 7 + Math.sin(t * 22 + ni) * 3, iy + 2); ctx.stroke()
                }
            } else return
            if (seqPhase !== "score" || t < 0.5) drawBasketball(ctx, bx, by, br, t * 6)
        } else if (seq !== "read-paper") {
            drawAntic(ctx, ix, iy, t)
        } else { // read-paper: paper pulled from icon, unfolded, read
            var px, py, pw, ph2, fold = 0
            if (seqPhase === "walk") return
            if (seqPhase === "pull") {
                var pf = Math.min(1, t / 1.25)
                px = ix + (hx - ix) * pf; py = iy + (hy - iy) * pf
                pw = 26 + pf * 34; ph2 = 34 + pf * 44; fold = 1 - pf
            } else if (seqPhase === "unfold") {
                var uf = Math.min(1, t / 1.05)
                px = buddy.x + buddySize/2; py = hy + 12
                pw = 60 + uf * 58; ph2 = 78 + uf * 42; fold = (1 - uf) * 0.7
            } else if (seqPhase === "read") {
                px = buddy.x + buddySize/2; py = hy + 16 + Math.sin(t * 2) * 2
                pw = 118; ph2 = 120
                fold = (t > 3 && t < 3.7) ? Math.sin((t - 3) / 0.7 * Math.PI) : 0 // page turn
            } else { // fold away
                var ff = Math.min(1, t / 0.95)
                px = buddy.x + buddySize/2 + (ix - (buddy.x + buddySize/2)) * ff
                py = hy + 16 + (iy - hy) * ff
                pw = 118 - ff * 88; ph2 = 120 - ff * 84; fold = ff
            }
            drawPaper(ctx, px, py, pw, ph2, fold)
        }
    }

    // Draws the antic.
    // UI: character overlay canvas.
    function drawAntic(ctx, ix, iy, t) {
        var hx = buddy.x + buddySize/2 + facing * buddySize * 0.36
        var hy = buddy.y + buddySize * 0.4
        var f = Math.min(1, t / Math.max(0.1, anticDuration(seq)))
        ctx.save()
        if (seq === "knock-window" || seq === "peek-window") {
            // staged window he knocks on / peeks around
            var wx = ix, wy = iy - 70, ww = 230, wh = 170
            ctx.shadowColor = "rgba(0,0,0,0.35)"; ctx.shadowBlur = 14
            ctx.fillStyle = "#101827"; ctx.strokeStyle = "#3c40c6"; ctx.lineWidth = 3
            ctx.beginPath(); ctx.rect(wx, wy, ww, wh); ctx.fill(); ctx.stroke()
            ctx.shadowBlur = 0
            ctx.fillStyle = "#1d2a44"; ctx.fillRect(wx, wy, ww, 30)
            var cols = ["#e53935","#ffd54f","#40e0d0"]
            for (var ci = 0; ci < 3; ci++) { ctx.fillStyle = cols[ci]
                ctx.beginPath(); ctx.arc(wx+20+ci*22, wy+15, 6, 0, 6.29); ctx.fill() }
            ctx.strokeStyle = "rgba(140,170,255,0.5)"; ctx.lineWidth = 4
            for (var li = 0; li < 4; li++) { ctx.beginPath()
                ctx.moveTo(wx+22, wy+58+li*26); ctx.lineTo(wx+ww-30-(li%2)*46, wy+58+li*26); ctx.stroke() }
            if (seq === "knock-window" && seqPhase === "action") {
                ctx.strokeStyle = "rgba(255,213,79,0.95)"; ctx.lineWidth = 3
                for (var ri = 0; ri < 3; ri++) {
                    var rr = 12 + ((t*46 + ri*17) % 48)
                    ctx.globalAlpha = Math.max(0, 1 - rr/60)
                    ctx.beginPath(); ctx.arc(wx+6, hy, rr, -1.1, 1.1); ctx.stroke()
                }
                ctx.globalAlpha = 1
                ctx.fillStyle = "#ffd54f"; ctx.font = "bold 19px sans-serif"
                ctx.fillText("knock knock!", wx+16, wy-12)
            }
        } else if (seq === "climb-icon") {
            if (seqIcon.source === "staged") drawTextIcon(ctx, ix, iy, seqIcon.label)
            ctx.strokeStyle = "rgba(255,255,255,0.75)"; ctx.setLineDash([4,6]); ctx.lineWidth = 2.5
            ctx.beginPath(); ctx.moveTo(ix, iy-34); ctx.lineTo(ix, iy-170); ctx.stroke(); ctx.setLineDash([])
        } else if (seq === "sit-clock") {
            ctx.fillStyle = "#141a2e"; ctx.strokeStyle = "#40e0d0"; ctx.lineWidth = 3
            ctx.beginPath(); ctx.arc(ix, iy+8, 42, 0, 6.29); ctx.fill(); ctx.stroke()
            ctx.strokeStyle = "#ffffff"; ctx.lineWidth = 3.4; ctx.lineCap = "round"
            var now = new Date()
            var ma = now.getMinutes()/60*Math.PI*2 - Math.PI/2
            var ha = (now.getHours()%12 + now.getMinutes()/60)/12*Math.PI*2 - Math.PI/2
            var sa = (now.getSeconds() + t)/60*Math.PI*2 - Math.PI/2
            ctx.beginPath(); ctx.moveTo(ix,iy+8); ctx.lineTo(ix+Math.cos(ha)*20, iy+8+Math.sin(ha)*20); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(ix,iy+8); ctx.lineTo(ix+Math.cos(ma)*30, iy+8+Math.sin(ma)*30); ctx.stroke()
            ctx.strokeStyle = "#ff8fb3"; ctx.lineWidth = 2
            ctx.beginPath(); ctx.moveTo(ix,iy+8); ctx.lineTo(ix+Math.cos(sa)*34, iy+8+Math.sin(sa)*34); ctx.stroke()
        } else if (seq === "chase-cursor") {
            ctx.fillStyle = "#ffd54f"; ctx.font = "bold 17px sans-serif"
            if (seqPhase === "action") ctx.fillText("pounce!", hx, hy-64)
            ctx.strokeStyle = "rgba(255,213,79,0.8)"; ctx.lineWidth = 3
            ctx.beginPath(); ctx.arc(ix, iy, 17+Math.sin(t*9)*4, 0, 6.29); ctx.stroke()
        } else if (seq === "push-notification") {
            var slide = seqPhase === "action" ? Math.sin(Math.min(1,f*1.15)*Math.PI*0.5) : 0
            var nx = ix + slide*120, ny = iy
            ctx.shadowColor = "rgba(0,0,0,0.4)"; ctx.shadowBlur = 12
            ctx.fillStyle = "#f7f9fb"; ctx.strokeStyle = "#0339f8"; ctx.lineWidth = 2.5
            ctx.beginPath(); ctx.rect(nx-105, ny-42, 210, 84); ctx.fill(); ctx.stroke()
            ctx.shadowBlur = 0
            ctx.fillStyle = "#ffd54f"; ctx.beginPath(); ctx.arc(nx-74, ny-8, 17, 0, 6.29); ctx.fill()
            ctx.fillStyle = "#8d6e00"; ctx.font = "bold 19px sans-serif"; ctx.textAlign = "center"
            ctx.fillText("🔔", nx-74, ny-1)
            ctx.fillStyle = "#17202a"; ctx.font = "bold 15px sans-serif"; ctx.textAlign = "left"
            ctx.fillText("Cargo Toys-Build Break", nx-46, ny-14)
            ctx.font = "13px sans-serif"; ctx.fillStyle = "#455a64"
            ctx.fillText("Dr. Useful says hi, Erin!", nx-46, ny+10)
            ctx.fillText("just now", nx-46, ny+29)
        } else if (seq === "wipe-screen") {
            var clean = seqPhase === "action" ? f : 0
            ctx.fillStyle = "rgba(180,190,200," + (0.5*(1-clean)) + ")"
            for (var si = 0; si < 7; si++) { ctx.beginPath()
                ctx.ellipse(ix-60+si*19, iy-30+(si%3)*30, 30, 17, si, 0, 6.29); ctx.fill() }
            // cloth in his paw
            ctx.fillStyle = "#40e0d0"; ctx.strokeStyle = "#00897b"; ctx.lineWidth = 2
            ctx.beginPath(); ctx.ellipse(hx + Math.cos(t*9)*26, hy-46+Math.sin(t*9)*18, 21, 14, t*2, 0, 6.29)
            ctx.fill(); ctx.stroke()
            if (clean > 0.55) { ctx.fillStyle = "#ffd54f"; ctx.font = "bold 20px sans-serif"
                ctx.fillText("✦ ✦", ix-24, iy-58) }
        } else if (seq === "ride-scrollbar") {
            var top = iy-150, bot = height - dockHeight - 16
            ctx.fillStyle = "rgba(20,26,46,0.82)"; ctx.strokeStyle = "#3c40c6"; ctx.lineWidth = 2.5
            ctx.beginPath(); ctx.rect(ix-13, top, 26, bot-top); ctx.fill(); ctx.stroke()
            var thumbY = buddy.y + buddySize*0.55
            ctx.fillStyle = "#8f00ff"
            ctx.beginPath(); ctx.rect(ix-10, thumbY-42, 20, 84); ctx.fill()
            ctx.fillStyle = "#ffffff"; ctx.font = "bold 15px sans-serif"; ctx.textAlign = "center"
            ctx.fillText("▲", ix, top+22); ctx.fillText("▼", ix, bot-10)
        } else if (seq === "dock-door") {
            var open = seqPhase === "action" ? Math.sin(f*Math.PI) : 0
            var dx0 = ix-34, dy0 = height - dockHeight - 6
            var glow = ctx.createRadialGradient(ix, dy0-52, 4, ix, dy0-52, 95)
            glow.addColorStop(0, "rgba(255,213,79," + (0.75*open) + ")")
            glow.addColorStop(1, "rgba(255,213,79,0)")
            ctx.fillStyle = glow; ctx.beginPath(); ctx.arc(ix, dy0-52, 95, 0, 6.29); ctx.fill()
            ctx.fillStyle = "#2a1a12"; ctx.strokeStyle = "#ffd54f"; ctx.lineWidth = 3
            ctx.beginPath(); ctx.rect(dx0, dy0-104, 68, 104); ctx.fill(); ctx.stroke()
            // door leaf swings open (foreshortens)
            ctx.fillStyle = "#6d4c2f"
            ctx.beginPath(); ctx.rect(dx0+4, dy0-100, 60*(1-open*0.82), 100); ctx.fill()
            ctx.strokeStyle = "rgba(0,0,0,0.35)"; ctx.lineWidth = 2
            ctx.strokeRect(dx0+13, dy0-88, Math.max(4,42*(1-open*0.82)), 34)
            ctx.fillStyle = "#ffd54f"; ctx.beginPath()
            ctx.arc(dx0+54*(1-open*0.82), dy0-50, 4.5, 0, 6.29); ctx.fill()
        } else if (seq === "git-push" || seq === "git-pull" || seq === "git-merge" || seq === "git-branch") {
            // Git antic props: commit box + arrow / rope / branch
            var gx = buddy.x + buddySize/2, gy = buddy.y + buddySize*0.18
            var bounce = seqPhase === "action" ? Math.abs(Math.sin(t*5))*14 : 0
            ctx.save(); ctx.translate(gx, gy - bounce)
            if (seq === "git-branch") {
                ctx.strokeStyle = "#2ec4b6"; ctx.lineWidth = 6; ctx.lineCap = "round"
                ctx.beginPath(); ctx.moveTo(0,34); ctx.quadraticCurveTo(2,0,0,-30); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(0,2); ctx.quadraticCurveTo(26,-8,38,-30); ctx.stroke()
                ctx.fillStyle = "#7be495"
                for (var li2 = 0; li2 < 5; li2++) { ctx.beginPath()
                    ctx.ellipse(-14+li2*13, -34-(li2%2)*12, 12, 7, li2*0.7, 0, 6.29); ctx.fill() }
            } else {
                // commit box
                ctx.fillStyle = "#fff3d6"; ctx.strokeStyle = "#5b4a8a"; ctx.lineWidth = 3
                ctx.beginPath(); ctx.rect(-30,-28,60,52); ctx.fill(); ctx.stroke()
                ctx.strokeStyle = "#ff8a70"; ctx.lineWidth = 4
                ctx.beginPath(); ctx.moveTo(-30,-28); ctx.lineTo(0,-8); ctx.lineTo(30,-28); ctx.stroke()
                ctx.fillStyle = "#5b4a8a"; ctx.font = "bold 13px sans-serif"; ctx.textAlign = "center"
                ctx.fillText("commit", 0, 16)
                ctx.font = "bold 30px sans-serif"
                ctx.fillStyle = seq === "git-push" ? "#2ec4b6" : seq === "git-pull" ? "#8f7bff" : "#ff6b9d"
                ctx.fillText(seq === "git-push" ? "⬆" : seq === "git-pull" ? "⬇" : "♥", 0, -42)
                if (seq === "git-pull") { ctx.strokeStyle = "#c9a86a"; ctx.lineWidth = 4
                    ctx.setLineDash([7,5]); ctx.beginPath(); ctx.moveTo(0,24); ctx.lineTo(0,58); ctx.stroke(); ctx.setLineDash([]) }
            }
            ctx.restore()
        } else if (seq === "christmas") {
            // Christmas tree beside him: layered branches, twinkling
            // lights, garland, star, presents, snowy ground
            var tx = ix, ground = height - dockHeight + 8
            var grow = seqPhase === "action" ? Math.min(1, t / 1.4) : 0.35
            var th = 300 * grow, tw = 150 * grow
            ctx.fillStyle = "rgba(234,246,255,0.92)"
            ctx.beginPath(); ctx.ellipse(tx, ground + 8, 170, 24, 0, 0, 6.29); ctx.fill()
            ctx.fillStyle = "#6d4c2f"; ctx.fillRect(tx - 13, ground - 34, 26, 38)
            var greens = ["#14532d", "#166534", "#15803d", "#16a34a"]
            for (var tier = 0; tier < 4; tier++) {
                var ty = ground - 28 - tier * th * 0.21
                var half = tw * (1 - tier * 0.20)
                ctx.fillStyle = greens[tier]
                ctx.beginPath(); ctx.moveTo(tx - half, ty)
                ctx.lineTo(tx, ty - th * 0.34); ctx.lineTo(tx + half, ty)
                ctx.quadraticCurveTo(tx, ty + 18, tx - half, ty)
                ctx.closePath(); ctx.fill()
            }
            // garland + twinkling bauble lights
            var cols = ["#e53935","#ffd54f","#40e0d0","#ff8fb3",root.uiAccent,"#ffffff"]
            ctx.strokeStyle = "rgba(255,213,79,0.85)"; ctx.lineWidth = 3
            for (var gline = 0; gline < 3; gline++) {
                ctx.beginPath()
                for (var gx = -1; gx <= 1; gx += 0.1) {
                    var gy = ground - 62 - gline * th * 0.22 + Math.abs(gx) * 20
                    if (gx === -1) ctx.moveTo(tx + gx * tw * (0.92 - gline * .18), gy)
                    else ctx.lineTo(tx + gx * tw * (0.92 - gline * .18), gy)
                }
                ctx.stroke()
            }
            for (var li2 = 0; li2 < 34; li2++) {
                var frac = (li2 % 9) / 8 - 0.5, row = Math.floor(li2 / 9)
                var lx = tx + frac * tw * 1.55 * (1 - row * 0.18)
                var ly = ground - 52 - row * th * 0.20 + Math.abs(frac) * 34
                var twinkle = 0.55 + 0.45 * Math.sin(Date.now() / 180 + li2 * 1.7)
                ctx.globalAlpha = twinkle; ctx.fillStyle = cols[li2 % cols.length]
                ctx.shadowColor = cols[li2 % cols.length]; ctx.shadowBlur = 12
                ctx.beginPath(); ctx.arc(lx, ly, 5.5, 0, 6.29); ctx.fill()
            }
            ctx.globalAlpha = 1; ctx.shadowBlur = 0
            // star on top
            var starY = ground - 28 - th * 0.97
            ctx.fillStyle = "#ffd54f"; ctx.font = "bold 44px sans-serif"
            ctx.textAlign = "center"; ctx.shadowColor = "#ffd54f"; ctx.shadowBlur = 18
            ctx.fillText("★", tx, starY); ctx.shadowBlur = 0
            // presents under the tree
            var gifts = [[-92,"#e53935","#ffd54f"],[-38,"#0339f8","#40e0d0"],
                         [24,"#8f00ff","#ff8fb3"],[82,"#16a34a","#ffd54f"]]
            for (var gi = 0; gi < gifts.length; gi++) {
                var px2 = tx + gifts[gi][0], py2 = ground - 8 - (gi % 2) * 8
                var pw2 = 44 - (gi % 2) * 8, ph3 = 34 - (gi % 2) * 6
                ctx.fillStyle = gifts[gi][1]; ctx.fillRect(px2 - pw2/2, py2 - ph3, pw2, ph3)
                ctx.fillStyle = gifts[gi][2]
                ctx.fillRect(px2 - 4, py2 - ph3, 8, ph3)
                ctx.fillRect(px2 - pw2/2, py2 - ph3/2 - 4, pw2, 8)
                ctx.font = "18px sans-serif"; ctx.fillText("🎀", px2, py2 - ph3 - 2)
            }
            ctx.fillStyle = "#ffffff"; ctx.font = "bold 19px sans-serif"
            ctx.shadowColor = "rgba(0,0,0,0.7)"; ctx.shadowBlur = 6
            ctx.fillText("🎄 Merry Christmas, Erin! 🎅", tx, starY - 42)
            ctx.shadowBlur = 0; ctx.textAlign = "left"
        } else if (seq === "sing-bear-necessities") {
            // little stage: spotlight cone, floor disc, notes staff
            var cone = ctx.createLinearGradient(buddy.x + buddySize/2,
                                                buddy.y - 190, buddy.x + buddySize/2,
                                                buddy.y + buddySize)
            cone.addColorStop(0, "rgba(255,213,79,0.34)")
            cone.addColorStop(1, "rgba(255,213,79,0.03)")
            ctx.fillStyle = cone
            ctx.beginPath()
            ctx.moveTo(buddy.x + buddySize/2 - 22, buddy.y - 190)
            ctx.lineTo(buddy.x + buddySize/2 + 22, buddy.y - 190)
            ctx.lineTo(buddy.x + buddySize + 62, buddy.y + buddySize + 16)
            ctx.lineTo(buddy.x - 62, buddy.y + buddySize + 16)
            ctx.closePath(); ctx.fill()
            ctx.fillStyle = "rgba(10,14,30,0.55)"
            ctx.beginPath()
            ctx.ellipse(buddy.x + buddySize/2, buddy.y + buddySize + 10,
                        118, 17, 0, 0, 6.29); ctx.fill()
            ctx.strokeStyle = "rgba(255,213,79,0.8)"; ctx.lineWidth = 2.5
            ctx.beginPath()
            ctx.ellipse(buddy.x + buddySize/2, buddy.y + buddySize + 10,
                        118, 17, 0, 0, 6.29); ctx.stroke()
            // floating notes on a wavy staff, both sides of him
            var glyphs = ["♪","♫","♬","♪","♩"]
            ctx.textAlign = "center"
            for (var ni = 0; ni < 9; ni++) {
                var nx = buddy.x - 96 + ni * 42
                var ny = buddy.y - 96 + Math.sin(t * 2.6 + ni * 1.1) * 20
                         - (ni % 3) * 16
                ctx.fillStyle = ["#ffd54f","#40e0d0","#ff8fb3",root.uiAccent][ni % 4]
                ctx.font = "bold " + (24 + (ni % 3) * 7) + "px sans-serif"
                ctx.fillText(glyphs[ni % glyphs.length], nx, ny)
            }
            ctx.fillStyle = "#ffffff"; ctx.font = "bold 16px sans-serif"
            ctx.fillText("🎤 Bear Necessities (desktop remix)",
                         buddy.x + buddySize/2, buddy.y - 148)
            ctx.textAlign = "left"
        } else if (seq === "itch-back") {
            var edgeX = ix < width / 2 ? 0 : width
            var dir = ix < width / 2 ? 1 : -1
            var rub = seqPhase === "action" ? Math.sin(t * 7.5) : 0
            var strip = ctx.createLinearGradient(edgeX, 0,
                                                 edgeX + dir * 54, 0)
            strip.addColorStop(0, "rgba(64,224,208,0.55)")
            strip.addColorStop(1, "rgba(64,224,208,0)")
            ctx.fillStyle = strip
            ctx.fillRect(Math.min(edgeX, edgeX + dir * 54), buddy.y - 90,
                         54, buddySize + 150)
            ctx.strokeStyle = "rgba(255,213,79,0.95)"; ctx.lineWidth = 3
            ctx.lineCap = "round"
            for (var mk = 0; mk < 5; mk++) {
                var my = buddy.y + 18 + mk * 24 + rub * 5
                ctx.beginPath()
                ctx.moveTo(edgeX + dir * 4, my)
                ctx.lineTo(edgeX + dir * (22 + (mk % 3) * 7), my - 9)
                ctx.stroke()
            }
            if (seqPhase === "action") {
                ctx.fillStyle = "#ffd54f"; ctx.font = "bold 18px sans-serif"
                ctx.fillText("✦", edgeX + dir * 34, buddy.y - 24 + rub * 8)
                ctx.fillText("✦", edgeX + dir * 48, buddy.y + 44 - rub * 8)
                ctx.font = "22px sans-serif"
                ctx.fillText("😌", buddy.x + buddySize * 0.55, buddy.y - 34)
            }
        } else if (seq === "watch-tv") {
            // his TV prop: screen glow, a show playing, popcorn +
            // remote in his paws, laugh marks when the joke lands
            var tvx = ix, tvy = iy - 88, tvw = 238, tvh = 138
            var glow3 = ctx.createRadialGradient(tvx, tvy + tvh/2, 10,
                                                 tvx, tvy + tvh/2, 190)
            glow3.addColorStop(0, "rgba(140,170,255,0.42)")
            glow3.addColorStop(1, "rgba(140,170,255,0)")
            ctx.fillStyle = glow3
            ctx.beginPath(); ctx.arc(tvx, tvy + tvh/2, 190, 0, 6.29); ctx.fill()
            ctx.shadowColor = "rgba(0,0,0,0.5)"; ctx.shadowBlur = 16
            ctx.fillStyle = "#0b0e18"; ctx.strokeStyle = "#2b3350"; ctx.lineWidth = 4
            ctx.beginPath(); ctx.rect(tvx - tvw/2, tvy, tvw, tvh); ctx.fill(); ctx.stroke()
            ctx.shadowBlur = 0
            // the show: gradient scene, moon, hills, a tiny bear star
            var show = ctx.createLinearGradient(0, tvy, 0, tvy + tvh)
            var hue = ["#1b2a6b","#3c40c6","#8f00ff","#0339f8"][Math.floor(t/2.4)%4]
            show.addColorStop(0, hue); show.addColorStop(1, "#0a1030")
            ctx.fillStyle = show
            ctx.fillRect(tvx - tvw/2 + 7, tvy + 7, tvw - 14, tvh - 14)
            ctx.fillStyle = "#ffe9a8"
            ctx.beginPath(); ctx.arc(tvx + 72, tvy + 34, 15, 0, 6.29); ctx.fill()
            ctx.fillStyle = "#123524"
            ctx.beginPath(); ctx.ellipse(tvx - 60, tvy + tvh - 6, 110, 34, 0, 0, 6.29); ctx.fill()
            ctx.beginPath(); ctx.ellipse(tvx + 78, tvy + tvh - 2, 96, 28, 0, 0, 6.29); ctx.fill()
            ctx.font = "40px sans-serif"; ctx.textAlign = "center"
            ctx.fillText("🐻", tvx + Math.sin(t*1.3)*46, tvy + tvh - 34)
            ctx.fillStyle = "#e50914"; ctx.font = "bold 21px sans-serif"
            ctx.textAlign = "left"; ctx.fillText("N", tvx - tvw/2 + 14, tvy + 30)
            ctx.fillStyle = "rgba(255,255,255,0.92)"; ctx.font = "bold 13px sans-serif"
            ctx.fillText("BEARFLIX", tvx - tvw/2 + 34, tvy + 30)
            // progress bar + stand
            ctx.fillStyle = "rgba(255,255,255,0.3)"
            ctx.fillRect(tvx - tvw/2 + 10, tvy + tvh - 16, tvw - 20, 4)
            ctx.fillStyle = "#e50914"
            ctx.fillRect(tvx - tvw/2 + 10, tvy + tvh - 16,
                         (tvw - 20) * ((t % 9) / 9), 4)
            ctx.fillStyle = "#2b3350"
            ctx.fillRect(tvx - 7, tvy + tvh, 14, 16)
            ctx.fillRect(tvx - 52, tvy + tvh + 16, 104, 7)
            // popcorn bucket by his paw + kernels flying on laughs
            var px2 = buddy.x + buddySize * 0.86, py2 = buddy.y + buddySize * 0.78
            ctx.fillStyle = "#e53935"
            ctx.beginPath(); ctx.moveTo(px2 - 20, py2); ctx.lineTo(px2 + 20, py2)
            ctx.lineTo(px2 + 14, py2 + 34); ctx.lineTo(px2 - 14, py2 + 34)
            ctx.closePath(); ctx.fill()
            ctx.fillStyle = "#ffffff"
            for (var stripe = -1; stripe <= 1; stripe++)
                ctx.fillRect(px2 + stripe * 13 - 3, py2 + 3, 6, 28)
            ctx.fillStyle = "#fff3c4"
            for (var kern = 0; kern < 7; kern++) {
                ctx.beginPath()
                ctx.arc(px2 - 15 + kern * 5, py2 - 4 - (kern % 3) * 4, 5.5, 0, 6.29)
                ctx.fill()
            }
            var laugh2 = Math.pow(Math.max(0, Math.sin(t*.9+1)), 6)
            if (laugh2 > .35) {
                ctx.fillStyle = "#ffd54f"; ctx.font = "bold 19px sans-serif"
                ctx.fillText("HA!", buddy.x + buddySize * 0.72,
                             buddy.y - 18 - laugh2 * 12)
                ctx.fillStyle = "#fff3c4"
                for (var fly = 0; fly < 4; fly++) {
                    ctx.beginPath()
                    ctx.arc(px2 + Math.sin(t*7 + fly*1.7) * 26,
                            py2 - 18 - laugh2 * (22 + fly * 9), 4, 0, 6.29)
                    ctx.fill()
                }
            }
            // remote in the other paw
            var rx = buddy.x + buddySize * 0.16, ry = buddy.y + buddySize * 0.72
            ctx.save(); ctx.translate(rx, ry); ctx.rotate(-.5)
            ctx.fillStyle = "#151a2c"; ctx.strokeStyle = "#3c40c6"; ctx.lineWidth = 2
            ctx.beginPath(); ctx.rect(-8, -26, 16, 52); ctx.fill(); ctx.stroke()
            ctx.fillStyle = "#e50914"
            ctx.beginPath(); ctx.arc(0, -18, 4, 0, 6.29); ctx.fill()
            ctx.fillStyle = root.uiAccent
            for (var btn = 0; btn < 3; btn++) {
                ctx.beginPath(); ctx.arc(0, -6 + btn * 11, 3.2, 0, 6.29); ctx.fill()
            }
            ctx.restore(); ctx.textAlign = "left"
        } else if (seq === "sit-taskbar" || seq === "corner-lounge") {
            // taskbar-top seat: glowing top edge under his butt,
            // soft shadow, coffee for the lounge
            var seatY = height - dockHeight
            ctx.strokeStyle = "rgba(64,224,208,0.9)"; ctx.lineWidth = 3
            ctx.beginPath(); ctx.moveTo(buddy.x - 46, seatY)
            ctx.lineTo(buddy.x + buddySize + 46, seatY); ctx.stroke()
            ctx.fillStyle = "rgba(10,14,30,0.45)"
            ctx.beginPath(); ctx.ellipse(buddy.x + buddySize/2, seatY + 8,
                                         74, 10, 0, 0, 6.29); ctx.fill()
            if (seq === "corner-lounge") {
                var edgeX2 = loungeSide < 0 ? 0 : width
                var cushion = ctx.createLinearGradient(edgeX2, 0,
                    edgeX2 - loungeSide * 64, 0)
                cushion.addColorStop(0, "rgba(143,0,255,0.5)")
                cushion.addColorStop(1, "rgba(143,0,255,0)")
                ctx.fillStyle = cushion
                ctx.fillRect(Math.min(edgeX2, edgeX2 - loungeSide * 64),
                             buddy.y - 70, 64, buddySize + 110)
                ctx.font = "24px sans-serif"; ctx.textAlign = "center"
                ctx.fillText("☕", buddy.x + (loungeSide < 0
                             ? buddySize + 34 : -34), seatY - 8)
                if (seqPhase === "action")
                    ctx.fillText("😌", buddy.x + buddySize/2, buddy.y - 30)
                ctx.textAlign = "left"
            }
        } else if (seq === "walk-perimeter") {
            // dotted perimeter path he patrols: taskbar/edges/top
            ctx.strokeStyle = "rgba(64,224,208,0.55)"; ctx.lineWidth = 2.5
            ctx.setLineDash([7, 9]); ctx.lineDashOffset = -t * 30
            ctx.strokeRect(8 + buddySize/2, 14 + buddySize/2,
                           width - buddySize - 16,
                           height - dockHeight - buddySize + 14 - 14)
            ctx.fillStyle = "#ffd54f"; ctx.font = "bold 17px sans-serif"
            ctx.textAlign = "center"
            ctx.fillText("🧭 perimeter patrol", width / 2, 34)
            ctx.textAlign = "left"
        } else if (anticInfo[seq]) {
            // staged prop: big glyph on a little stage disc + sparkle
            // ring, bobbing; readable at dock distance, honest prop.
            var info2 = anticInfo[seq]
            var bobY = Math.sin(t * 3.2) * 7
            ctx.fillStyle = "rgba(10,14,30,0.55)"
            ctx.beginPath(); ctx.ellipse(ix, iy + 34, 58, 13, 0, 0, 6.29); ctx.fill()
            var glow2 = ctx.createRadialGradient(ix, iy - 26 + bobY, 4,
                                                 ix, iy - 26 + bobY, 72)
            glow2.addColorStop(0, "rgba(255,213,79,0.5)")
            glow2.addColorStop(1, "rgba(255,213,79,0)")
            ctx.fillStyle = glow2
            ctx.beginPath(); ctx.arc(ix, iy - 26 + bobY, 72, 0, 6.29); ctx.fill()
            ctx.strokeStyle = "rgba(64,224,208,0.8)"; ctx.lineWidth = 2.5
            ctx.setLineDash([5, 7]); ctx.lineDashOffset = -t * 26
            ctx.beginPath(); ctx.arc(ix, iy - 26 + bobY, 50, 0, 6.29); ctx.stroke()
            ctx.font = "64px sans-serif"; ctx.textAlign = "center"
            ctx.shadowColor = "rgba(0,0,0,0.55)"; ctx.shadowBlur = 8
            ctx.fillText(info2.glyph, ix, iy - 2 + bobY)
            ctx.shadowBlur = 0
            if (seqPhase === "action") {
                ctx.fillStyle = "#ffd54f"; ctx.font = "bold 17px sans-serif"
                for (var spi = 0; spi < 5; spi++) {
                    var ang = t * 2.4 + spi * 1.257
                    ctx.fillText("✦", ix + Math.cos(ang) * 66,
                                 iy - 26 + bobY + Math.sin(ang) * 44)
                }
            }
            ctx.textAlign = "left"
        }
        ctx.restore()
    }
    // Draws the trash can.
    // UI: character overlay canvas.
    function drawTrashCan(ctx, x, y, sc) {
        ctx.save(); ctx.translate(x, y); ctx.scale(sc, sc)
        ctx.fillStyle = "#90a4ae"; ctx.strokeStyle = "#455a64"; ctx.lineWidth = 3
        ctx.beginPath(); ctx.moveTo(-24,-26); ctx.lineTo(24,-26); ctx.lineTo(19,30)
        ctx.lineTo(-19,30); ctx.closePath(); ctx.fill(); ctx.stroke()
        ctx.strokeStyle = "rgba(69,90,100,0.65)"; ctx.lineWidth = 2.5
        for (var i = -1; i <= 1; i++) { ctx.beginPath()
            ctx.moveTo(i*13,-20); ctx.lineTo(i*10,24); ctx.stroke() }
        ctx.fillStyle = "#607d8b"; ctx.fillRect(-28,-34,56,9) // rim
        ctx.fillStyle = "#37474f"; ctx.beginPath(); ctx.ellipse(0,-34,24,5,0,0,6.29); ctx.fill()
        ctx.restore()
    }
    // Draws the text icon.
    // UI: character overlay canvas.
    function drawTextIcon(ctx, x, y, label) {
        ctx.save(); ctx.translate(x, y)
        ctx.fillStyle = "#ffffff"; ctx.strokeStyle = "#90a4ae"; ctx.lineWidth = 2.5
        ctx.beginPath(); ctx.moveTo(-20,-30); ctx.lineTo(9,-30); ctx.lineTo(21,-18)
        ctx.lineTo(21,30); ctx.lineTo(-20,30); ctx.closePath(); ctx.fill(); ctx.stroke()
        ctx.fillStyle = "#cfd8dc"; ctx.beginPath(); ctx.moveTo(9,-30); ctx.lineTo(9,-18)
        ctx.lineTo(21,-18); ctx.closePath(); ctx.fill()
        ctx.strokeStyle = "#78909c"; ctx.lineWidth = 2
        for (var i = 0; i < 5; i++) { ctx.beginPath()
            ctx.moveTo(-13,-12+i*9); ctx.lineTo(13-(i%2)*7,-12+i*9); ctx.stroke() }
        ctx.fillStyle = "#ffffff"; ctx.font = "bold 12px sans-serif"; ctx.textAlign = "center"
        ctx.shadowColor = "rgba(0,0,0,0.8)"; ctx.shadowBlur = 4
        ctx.fillText(label, 0, 48); ctx.restore()
    }
    // Draws the basketball.
    // UI: character overlay canvas.
    function drawBasketball(ctx, x, y, r, rot) {
        ctx.save(); ctx.translate(x, y); ctx.rotate(rot)
        var g = ctx.createRadialGradient(-r*.35,-r*.35,r*.15,0,0,r)
        g.addColorStop(0,"#ffb26b"); g.addColorStop(1,"#e65100")
        ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0,0,r,0,6.29); ctx.fill()
        ctx.strokeStyle = "#4e2600"; ctx.lineWidth = 2.2
        ctx.beginPath(); ctx.arc(0,0,r-1,0,6.29); ctx.stroke()
        ctx.beginPath(); ctx.moveTo(-r,0); ctx.lineTo(r,0); ctx.stroke()
        ctx.beginPath(); ctx.moveTo(0,-r); ctx.lineTo(0,r); ctx.stroke()
        ctx.beginPath(); ctx.ellipse(-r*.95,0,r*.55,r*.95,0,0,6.29); ctx.stroke()
        ctx.beginPath(); ctx.ellipse(r*.95,0,r*.55,r*.95,0,0,6.29); ctx.stroke()
        ctx.restore()
    }
    // Draws the paper.
    // UI: character overlay canvas.
    function drawPaper(ctx, x, y, w, h, fold) {
        ctx.save(); ctx.translate(x, y); ctx.rotate(-0.04)
        ctx.shadowColor = "rgba(0,0,0,0.35)"; ctx.shadowBlur = 9; ctx.shadowOffsetY = 4
        ctx.fillStyle = "#fffdf4"; ctx.strokeStyle = "#b0a98f"; ctx.lineWidth = 1.6
        ctx.fillRect(-w/2,-h/2,w,h); ctx.strokeRect(-w/2,-h/2,w,h)
        ctx.shadowBlur = 0; ctx.shadowOffsetY = 0
        if (fold > 0.03) { // turning / folded flap
            ctx.fillStyle = "rgba(210,200,170,0.85)"
            ctx.beginPath(); ctx.moveTo(w/2,-h/2)
            ctx.lineTo(w/2 - fold*w*0.75, 0); ctx.lineTo(w/2,h/2); ctx.closePath(); ctx.fill()
        }
        ctx.strokeStyle = "#8d99ae"; ctx.lineWidth = 2
        var lines = Math.max(3, Math.floor(h/13))
        for (var i = 0; i < lines; i++) {
            var ly = -h/2 + 14 + i*13
            ctx.beginPath(); ctx.moveTo(-w/2+10, ly)
            ctx.lineTo(w/2-10-((i*29)%23), ly); ctx.stroke()
        }
        ctx.fillStyle = "#e53935"; ctx.fillRect(-w/2+8,-h/2+6,3,h-12) // margin
        ctx.restore()
    }
    // Draws overlay effects.
    // UI: character overlay canvas.
    function drawOverlayFx(ctx, t, a, eyeShape) {
        // sleep Zzz / think dots / celebrate confetti
        ctx.fillStyle = "#3c40c6"; ctx.font = "bold 20px sans-serif"
        if (seq === "read-paper" && (seqPhase === "read" || seqPhase === "unfold")) {
            // reading glasses over the eyes (works over the 3D bear too)
            ctx.strokeStyle = "#263238"; ctx.lineWidth = 3.4
            ctx.beginPath(); ctx.arc(-14,-128,13,0,6.29); ctx.stroke()
            ctx.beginPath(); ctx.arc(14,-128,13,0,6.29); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(-1,-130); ctx.lineTo(1,-130); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(-27,-131); ctx.lineTo(-38,-136); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(27,-131); ctx.lineTo(38,-136); ctx.stroke()
        }
        if (a === "sleep") ctx.fillText("Z z z", buddy.x > root.width - root.buddySize - 70 ? -58 : 34, -150 - (t*8 % 22))
        if (a === "think") ctx.fillText("…", 36, -152)
        if (a === "celebrate" || a === "dance") {
            var cols=["#0339F8","#8F00FF","#40E0D0","#ff8fb3","#ffd54f"]
            for (var i=0;i<12;i++){ ctx.fillStyle=cols[i%5]
                ctx.fillRect(-62+((i*37+t*46)%124), -168+((i*53+t*72)%120), 5, 8) }
        }
        if (eyeShape !== "normal") {
            ctx.font = "bold 16px sans-serif"; ctx.textAlign = "center"
            var glyph = {heart:"♥",star:"★",dizzy:"✖",happy:"◠",wink:"◠"}[eyeShape] || ""
            ctx.fillStyle = eyeShape === "heart" ? "#e91e63" : "#ffd54f"
            if (glyph) { ctx.fillText(glyph, -13, -150); if (eyeShape !== "wink") ctx.fillText(glyph, 13, -150) }
            ctx.textAlign = "left"
        }
        // DSL particles + emote float (buddy-local coords, 150px rig)
        var pcols = ["#0339F8","#8F00FF","#40E0D0","#ff8fb3","#ffd54f","#e53935"]
        for (var pi2 = 0; pi2 < particles.length; pi2++) {
            var q = particles[pi2]
            ctx.save(); ctx.translate(q.x, q.y); ctx.rotate(q.rot * q.life)
            ctx.globalAlpha = Math.max(0, 1 - q.life / q.max)
            ctx.fillStyle = pcols[pi2 % pcols.length]
            ctx.font = "bold " + q.size + "px sans-serif"; ctx.textAlign = "center"
            ctx.fillText(q.glyph, 0, 0); ctx.restore()
        }
        ctx.globalAlpha = 1; ctx.textAlign = "left"
        if (emoteText && emoteT < 2.2) {
            ctx.save(); ctx.globalAlpha = Math.max(0, 1 - emoteT / 2.2)
            ctx.font = "26px sans-serif"; ctx.textAlign = "center"
            ctx.fillText(emoteText, buddy.x > root.width - root.buddySize - 70 ? -42 : 42, -158 - emoteT * 16); ctx.restore()
            ctx.globalAlpha = 1; ctx.textAlign = "left"
        }
    }
    Component.onCompleted: { pose = computePose(); play("wave"); say("Hi Erin! We're Paperclip, Paper & Pencil, your desktop buddies. Click us to talk, drag and throw us, right-click for settings.", "wave") }
}
