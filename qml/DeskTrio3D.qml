// ------------------------------------------------------------
// Purpose: 3D character rig for the paperclip, paper, and pencil set.
// UI links: loaded by the character area in qml/Main.qml; pose values
// arrive from the root window animation state.

// Cargo Toys-Build Break 3D — Crate (default), Paperclip, Paper & Pencil (true GPU).
// Copyright (C) 2026 Swirlbase Software and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
//
// product direction (2026-12-26): "a paperclip a sheet of paper and a pencil
// cartoon (with eyes, eyebrows, mouths, stick figure arms and legs
// for the pencil, have the paperclip jump, bow) but 3d rendered
// give them shadows or something. remove all other characters"
// product direction (2026-12-26): "give the paper clip stick figure arms and
// legs as well" — same stick limbs as the pencil, driven by the
// shared pose (wave/jump/dance arms up, walk legs swing, bow).
// product direction (2026-12-26): "no eyes arms legs or mouth or eyebrows when
// while folding or flying around" (reference photos: classic
// long-nosed dart + complex blue origami jet) - while Paper is
// folding/rolling/flying/origami he is plain paper: NO face
// (eyes/brows/mouth/cheeks), NO stick arms, NO stick legs, in
// every transformed shape too. Face/limbs return only when he is
// a flat sheet again. Airplane = classic dart; showcase adds jet.
// product direction (2026-12-26): "do very small stubby stick figure legs for
// the paper he can have normal length stick figure arms but when
// hes folding or rolling or turning into anything dont show the
// arms in those animations" — paper arms hide for the whole
// paper-roll / paper-airplane / origami transformation.
//
// Loaded dynamically by Main.qml (Loader) so missing QtQuick3D falls
// back LOUDLY to the 2D canvas trio instead of not loading.
// Original cartoon design, procedural QtQuick3D meshes only.
import QtQuick
import QtQuick3D

Item {
    id: view
    property var pose: ({})
    property string kind: "desk-trio"
    property string anim: "idle"
    property real animT: 0
    property string seq: ""
    property string seqPhase: ""
    property real seqT: 0
    property int facing: 1
    // product direction: one at a time by default; showAll (Trio) only from
    // Settings. Solo character is centred (x 0), trio spreads out.
    property bool showAll: false
    property string soloCharacter: "crate"
    readonly property bool showCrate: showAll || soloCharacter === "crate"
    readonly property bool showClip: showAll || soloCharacter === "paperclip"
    readonly property bool showPaper: showAll || soloCharacter === "paper"
    readonly property bool showPencil: showAll || soloCharacter === "pencil"
    // Returns the degrees.
    function deg(r) { return (r || 0) * 180 / Math.PI }
    // Returns the pose value.
    // UI: character overlay canvas.
    function poseVal(part, field, dflt) {
        return (pose && pose[part] && pose[part][field] !== undefined)
               ? pose[part][field] : dflt
    }
    readonly property real eyeOpen: Math.max(0.08, poseVal("eyes", "open", 1))
    readonly property real lookX: poseVal("eyes", "lookX", 0)
    readonly property real lookY: poseVal("eyes", "lookY", 0)
    readonly property string mouth: (pose && pose.mouth && pose.mouth.shape)
                                    ? pose.mouth.shape : "smile"
    // Paperclip jump: big hops on jump/celebrate/dance, a happy
    // little hop now and then while idle. Bow: paperclip bows.
    readonly property real clipJump:
        anim === "jump" ? Math.abs(Math.sin(animT * 5)) * 52
        : (anim === "celebrate" || anim === "clap" || anim === "dance")
          ? Math.abs(Math.sin(animT * 6)) * 30
        : anim === "idle"
          ? Math.pow(Math.max(0, Math.sin(animT * 0.9)), 18) * 20
          : view.paperMode !== "" ? Math.abs(Math.sin(animT * 5)) * 26
          : 0
    // product direction (2026-12-29): bow = BEND forward, for ALL characters.
    // Not a rigid whole-body tilt: legs/lower body stay upright,
    // the body flexes at the waist (mid) and flexes further in
    // the upper body (top), so the top curls toward the viewer.
    readonly property real clipBow:
        anim === "bow" ? Math.abs(Math.sin(Math.min(animT * 1.8, Math.PI))) * 42 : 0
    readonly property real bowBendMid: clipBow * 0.55
    readonly property real bowBendTop: clipBow * 0.65
    readonly property real bob: Math.sin(animT * 2.2) * 2

    // ---- Paper tricks (product direction (2026-12-26)): the sheet rolls up and
    // unrolls, folds into a paper airplane and flies around, and
    // origami-folds itself into dove / mantis / crane / frog / boat.
    // UI: character placement on the desktop overlay.
    function clamp01(x) { return Math.max(0, Math.min(1, x)) }
    // Returns a smoothed value for the given progress.
    function smooth(x) { x = clamp01(x); return x * x * (3 - 2 * x) }
    readonly property string paperMode:
        seqPhase === "action" && (seq === "paper-roll"
            || seq === "paper-airplane" || seq.indexOf("origami-") === 0)
        ? seq : ""
    // roll up 0-2.2s, hold as a scroll, unroll 4.8-7s (8s antic)
    readonly property real rollAmt: paperMode !== "paper-roll" ? 0
        : seqT < 2.2 ? smooth(seqT / 2.2)
        : seqT < 4.8 ? 1 : 1 - smooth((seqT - 4.8) / 2.2)
    // fold 0-2s, fly 2-8.5s, land + unfold 8.5-10.5s (11s antic)
    readonly property real planeAmt: paperMode !== "paper-airplane" ? 0
        : seqT < 2 ? smooth(seqT / 2)
        : seqT < 8.5 ? 1 : 1 - smooth((seqT - 8.5) / 2)
    readonly property real flyAmt: paperMode !== "paper-airplane" ? 0
        : smooth((seqT - 2) / 1.2) * (1 - smooth((seqT - 7.6) / 1.4))
    readonly property real flyPhase: Math.max(0, seqT - 2) / 6.5
    // origami: fold in, perform, unfold. Showcase cycles 6 shapes.
    readonly property var origamiKinds: ["dove", "mantis", "crane", "frog", "boat", "jet"]
    readonly property int origamiSeg: paperMode === "origami-showcase"
        ? Math.min(5, Math.floor(seqT / 3.2)) : 0
    readonly property string origamiKind:
        paperMode === "origami-dove" ? "dove"
        : paperMode === "origami-mantis" ? "mantis"
        : paperMode === "origami-showcase" ? origamiKinds[origamiSeg] : ""
    readonly property real origamiLocalT: paperMode === "origami-showcase"
        ? seqT - origamiSeg * 3.2 : seqT
    readonly property real origamiDur: paperMode === "origami-showcase" ? 3.2 : 9
    readonly property real origamiAmt: origamiKind === "" ? 0
        : smooth(origamiLocalT / (origamiDur * 0.28))
          * (1 - smooth((origamiLocalT - origamiDur * 0.78)
                        / (origamiDur * 0.2)))
    readonly property real morphAmt:
        Math.max(planeAmt, origamiAmt)
    readonly property real flap: Math.sin(animT * 7) // wings
    // airplane loop around the trio + dove/crane gentle circle
    readonly property real paperFlyX: planeAmt > 0
        ? Math.sin(flyPhase * Math.PI * 2) * 150 * flyAmt
        : (origamiKind === "dove" || origamiKind === "crane" || origamiKind === "jet")
          ? Math.sin(animT * 1.4) * 46 * origamiAmt : 0
    readonly property real paperFlyY: planeAmt > 0
        ? (95 + Math.sin(flyPhase * Math.PI * 4) * 42) * flyAmt
        : (origamiKind === "dove" || origamiKind === "crane" || origamiKind === "jet")
          ? (52 + Math.sin(animT * 2.8) * 14) * origamiAmt
          : origamiKind === "frog"
            ? Math.abs(Math.sin(animT * 4.2)) * 34 * origamiAmt
            : origamiKind === "boat"
              ? Math.sin(animT * 2.4) * 7 * origamiAmt : 0

    // ---- generic opaque cartoon parts (explicitly opaque: the product owner
    // had see-through parts before; only contact shadows blend) ----
    component Ball: Model {
        property color col: "#ffffff"
        property real alpha: 1
        property real rough: 0.55
        property real metal: 0
        opacity: alpha
        source: "#Sphere"
        castShadows: alpha >= 1
        receiveShadows: true
        materials: PrincipledMaterial {
            baseColor: Qt.rgba(col.r, col.g, col.b, 1)
            roughness: rough; metalness: metal
            specularAmount: 0.35
            opacity: alpha
            alphaMode: alpha < 1 ? PrincipledMaterial.Blend
                                 : PrincipledMaterial.Opaque
            blendMode: PrincipledMaterial.SourceOver
            depthDrawMode: alpha < 1 ? Material.NeverDepthDraw
                                     : Material.AlwaysDepthDraw
            cullMode: Material.NoCulling
        }
    }
    component Box3: Model {
        property color col: "#ffffff"
        property real rough: 0.7
        opacity: 1
        source: "#Cube"
        castShadows: true; receiveShadows: true
        materials: PrincipledMaterial {
            baseColor: Qt.rgba(col.r, col.g, col.b, 1)
            roughness: rough; metalness: 0; specularAmount: 0.2
            opacity: 1; alphaMode: PrincipledMaterial.Opaque
            blendMode: PrincipledMaterial.SourceOver
            depthDrawMode: Material.AlwaysDepthDraw
            cullMode: Material.NoCulling
        }
    }
    component Cyl: Model {
        property color col: "#ffffff"
        property real rough: 0.5
        property real metal: 0
        opacity: 1
        source: "#Cylinder"
        castShadows: true; receiveShadows: true
        materials: PrincipledMaterial {
            baseColor: Qt.rgba(col.r, col.g, col.b, 1)
            roughness: rough; metalness: metal; specularAmount: 0.4
            opacity: 1; alphaMode: PrincipledMaterial.Opaque
            blendMode: PrincipledMaterial.SourceOver
            depthDrawMode: Material.AlwaysDepthDraw
            cullMode: Material.NoCulling
        }
    }
    component Cone3: Model {
        property color col: "#ffffff"
        opacity: 1
        source: "#Cone"
        castShadows: true; receiveShadows: true
        materials: PrincipledMaterial {
            baseColor: Qt.rgba(col.r, col.g, col.b, 1)
            roughness: 0.65; metalness: 0; specularAmount: 0.2
            opacity: 1; alphaMode: PrincipledMaterial.Opaque
            blendMode: PrincipledMaterial.SourceOver
            depthDrawMode: Material.AlwaysDepthDraw
            cullMode: Material.NoCulling
        }
    }
    // Cartoon face: white eyes + pupils + brows + mouth, shared by
    // all three. Local origin between the eyes, facing +z.
    component Face: Node {
        property real eyeGap: 13
        property real eyeR: 8
        property color browCol: "#263238"
        Ball { col: "#ffffff"; rough: 0.25
               position: Qt.vector3d(-eyeGap, 0, 0)
               scale: Qt.vector3d(eyeR * 2 / 100, eyeR * 2.3 * view.eyeOpen / 100, eyeR / 100) }
        Ball { col: "#ffffff"; rough: 0.25
               position: Qt.vector3d(eyeGap, 0, 0)
               scale: Qt.vector3d(eyeR * 2 / 100, eyeR * 2.3 * view.eyeOpen / 100, eyeR / 100) }
        Ball { col: "#17202a"; rough: 0.2
               position: Qt.vector3d(-eyeGap + view.lookX * 3, view.lookY * 2.5, eyeR * 0.55)
               scale: Qt.vector3d(0.07, 0.09 * view.eyeOpen, 0.05) }
        Ball { col: "#17202a"; rough: 0.2
               position: Qt.vector3d(eyeGap + view.lookX * 3, view.lookY * 2.5, eyeR * 0.55)
               scale: Qt.vector3d(0.07, 0.09 * view.eyeOpen, 0.05) }
        // eyebrows (angled a touch, cartoon style)
        Box3 { col: browCol; position: Qt.vector3d(-eyeGap, eyeR + 6, 2)
               eulerRotation.z: 10; scale: Qt.vector3d(0.2, 0.035, 0.03) }
        Box3 { col: browCol; position: Qt.vector3d(eyeGap, eyeR + 6, 2)
               eulerRotation.z: -10; scale: Qt.vector3d(0.2, 0.035, 0.03) }
        // mouth: arc of small dark beads; open mouth is a dark oval
        Ball { visible: view.mouth === "open" || view.mouth === "o"
               col: "#7b1f2a"; position: Qt.vector3d(0, -eyeR - 12, 1)
               scale: Qt.vector3d(0.11, 0.13, 0.05) }
        Repeater {
            model: 7
            Ball {
                required property int index
                visible: view.mouth !== "open" && view.mouth !== "o"
                col: "#263238"
                readonly property real a: Math.PI * (0.15 + 0.7 * index / 6)
                readonly property real flip: view.mouth === "frown" ? -1 : 1
                position: Qt.vector3d(Math.cos(a) * 11,
                                      -eyeR - 6 - flip * Math.sin(a) * 7
                                      + (view.mouth === "frown" ? -4 : 0), 1)
                scale: Qt.vector3d(0.045, 0.045, 0.04)
            }
        }
        // rosy cheeks
        Ball { col: "#ff8aab"; alpha: 0.55
               position: Qt.vector3d(-eyeGap - 11, -eyeR - 4, 0)
               scale: Qt.vector3d(0.13, 0.08, 0.03) }
        Ball { col: "#ff8aab"; alpha: 0.55
               position: Qt.vector3d(eyeGap + 11, -eyeR - 4, 0)
               scale: Qt.vector3d(0.13, 0.08, 0.03) }
    }
    // One straight run of paperclip wire between two points.
    component Wire: Cyl {
        property real x1: 0; property real y1: 0
        property real x2: 0; property real y2: 10
        col: "#cfd8dc"; rough: 0.22; metal: 0.9
        position: Qt.vector3d((x1 + x2) / 2, (y1 + y2) / 2, 0)
        eulerRotation.z: Math.atan2(y2 - y1, x2 - x1) * 180 / Math.PI - 90
        scale: Qt.vector3d(0.09, Math.sqrt((x2-x1)*(x2-x1) + (y2-y1)*(y2-y1)) / 100, 0.09)
    }
    component Joint: Ball {
        col: "#cfd8dc"; rough: 0.22; metal: 0.9
        scale: Qt.vector3d(0.09, 0.09, 0.09)
    }
    // Stick limb: thin dark cylinder + round hand/foot, pivot at top.
    component Stick: Node {
        property real len: 42
        Cyl { col: "#263238"; rough: 0.6; y: -len / 2
              scale: Qt.vector3d(0.055, len / 100, 0.055) }
        Ball { col: "#263238"; y: -len
               scale: Qt.vector3d(0.11, 0.09, 0.11) }
    }
    component ContactShadow: Ball {
        col: "#000000"; alpha: 0.28; rough: 1
        y: 2
    }

    View3D {
        anchors.fill: parent
        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            depthTestEnabled: true
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.Low // perf on HD 4600
        }
        PerspectiveCamera {
            position: Qt.vector3d(view.poseVal("body", "x", 0) * 0.85,
                                  118, 560
                                  + Math.max(0, view.poseVal("body", "z", 0)) * 0.8)
            eulerRotation.x: -4
            clipNear: 1; clipFar: 2400
            fieldOfView: 34
        }
        // Soft cartoon lighting + real shadow casting between the
        // three (paper shades pencil etc.); contact shadows below
        // ground them on any wallpaper/dock.
        DirectionalLight {
            eulerRotation.x: -38; eulerRotation.y: -22
            brightness: 1.05; color: "#fff6e8"; ambientColor: "#8a8a96"
            castShadow: true
        }
        PointLight {
            position: Qt.vector3d(0, 170, 300)
            brightness: 42; color: "#fff2df"
        }

        Node { // whole trio follows the shared pose
            position: Qt.vector3d(view.poseVal("body", "x", 0),
                                  -view.poseVal("body", "y", 0),
                                  view.poseVal("body", "z", 0))
            eulerRotation.x: view.deg(view.poseVal("body", "rotateX", 0))
            eulerRotation.y: view.facing * 7
                             + view.deg(view.poseVal("body", "rotateY", 0))
            eulerRotation.z: -view.deg(view.poseVal("body", "rotateZ",
                                        view.poseVal("body", "rotate", 0)))
            scale: Qt.vector3d(view.poseVal("body", "scaleX", 1),
                               view.poseVal("body", "scaleY", 1)
                               * view.poseVal("body", "squash", 1),
                               view.poseVal("body", "scaleZ", 1))

            // ---------- contact shadows (shrink as clip jumps) ----
            ContactShadow { visible: view.showClip; x: view.showAll ? -92 : 0; z: -6
                scale: Qt.vector3d(0.62 - view.clipJump * 0.004, 0.06,
                                   0.3 - view.clipJump * 0.002) }
            ContactShadow { visible: view.showPaper; x: view.paperFlyX * 0.8; z: -8
                scale: Qt.vector3d(1.05 - view.flyAmt * 0.55, 0.06,
                                   0.36 - view.flyAmt * 0.16) }
            ContactShadow { visible: view.showPencil; x: view.showAll ? 92 : 0; z: -6; scale: Qt.vector3d(0.58, 0.06, 0.3) }
            ContactShadow { visible: view.showCrate; x: 0; z: 18
                scale: Qt.vector3d(0.85 - view.clipJump * 0.004, 0.06,
                                   0.38 - view.clipJump * 0.002) }

            // ---------- PAPERCLIP (left): stick arms + legs,
            // jumps + bows (bow bends forward at the waist) ----
            Node {
                visible: view.showClip
                x: view.showAll ? -92 : 0; z: 6
                y: view.clipJump + view.bob
                eulerRotation.z: view.anim === "dance"
                                 ? Math.sin(view.animT * 6) * 12 : 0
                // paperclip stick legs (behind the wire; feet on ground)
                // legs + lower wire stay upright while bowing
                Stick { x: -13; y: 40; z: -2; len: 38
                        eulerRotation.z: view.deg(view.poseVal("legL", "rotateZ", 0)) }
                Stick { x: 13; y: 40; z: -2; len: 38
                        eulerRotation.z: view.deg(view.poseVal("legR", "rotateZ", 0)) }
                Wire { x1: -24; y1: 16; x2: -24; y2: 58 }
                Wire { x1: 24; y1: 58; x2: 24; y2: 44 }
                Wire { x1: 24; y1: 44; x2: 17; y2: 30 }
                Wire { x1: 17; y1: 30; x2: 2; y2: 24 }
                Wire { x1: 2; y1: 24; x2: -9; y2: 32 }
                Wire { x1: -9; y1: 32; x2: -11; y2: 58 }
                Joint { x: -24; y: 16 }
                // paperclip stick arms (shoulders on the outer wire)
                // mid body flexes forward from the waist (y 58)
                Node {
                    y: 58; eulerRotation.x: view.bowBendMid
                    Wire { x1: -24; y1: 0; x2: -24; y2: 42 }
                    Wire { x1: 24; y1: 0; x2: 24; y2: 42 }
                    Wire { x1: -11; y1: 0; x2: -11; y2: 38 }
                    Wire { x1: 12; y1: 4; x2: 12; y2: 42 } // inner loop (classic double-loop paperclip)
                    Joint { x: 12; y: 4 }
                    Face { y: 30; z: 10; eyeGap: 11; eyeR: 7.5 }
                    Stick { x: -25; y: 28; z: 2; len: 42
                            eulerRotation.z: -view.deg(view.poseVal("armL", "rotateZ", 0.25)) - 18 }
                    Stick { x: 25; y: 28; z: 2; len: 42
                            eulerRotation.z: -view.deg(view.poseVal("armR", "rotateZ", -0.25)) + 18 }
                    // upper wire flexes further (curl, not rigid)
                    Node {
                        y: 42; eulerRotation.x: view.bowBendTop
                        Wire { x1: -24; y1: 0; x2: -24; y2: 12 }
                        Wire { x1: -24; y1: 12; x2: -17; y2: 30 }
                        Wire { x1: -17; y1: 30; x2: 0; y2: 38 }
                        Wire { x1: 0; y1: 38; x2: 17; y2: 30 }
                        Wire { x1: 17; y1: 30; x2: 24; y2: 12 }
                        Wire { x1: 24; y1: 12; x2: 24; y2: 0 }
                        Wire { x1: -11; y1: -4; x2: -5; y2: 12 }
                        Wire { x1: -5; y1: 12; x2: 6; y2: 16 }
                        Wire { x1: 6; y1: 16; x2: 12; y2: 4 }
                        Wire { x1: 12; y1: 4; x2: 12; y2: 0 }
                    }
                }
            }

            // ---------- SHEET OF PAPER (centre): rolls, flies,
            // origami-folds (product direction (2026-12-26)) ----------------------
            Node {
                visible: view.showPaper
                x: view.paperFlyX; z: -4 + view.flyAmt * 26
                y: view.bob * 0.6 + view.paperFlyY
                eulerRotation.z: view.planeAmt > 0
                    ? -Math.cos(view.flyPhase * Math.PI * 2) * 26 * view.flyAmt
                    : Math.sin(view.animT * 1.7) * 2.5
                      + view.deg(view.poseVal("head", "rotateZ", 0)) * 0.5
                eulerRotation.y: view.planeAmt > 0
                    ? Math.cos(view.flyPhase * Math.PI * 2) * 55 * view.flyAmt
                    : Math.sin(view.animT * 1.3) * 6
                      + view.morphAmt * Math.sin(view.animT * 9) * 14
                eulerRotation.x: view.planeAmt > 0
                    ? Math.sin(view.flyPhase * Math.PI * 4) * 16 * view.flyAmt : 0

                // --- the flat sheet (shrinks away as it morphs;
                // rolls up from the bottom into the scroll;
                // bow bends the sheet forward at the waist) ---
                Node {
                    visible: view.morphAmt < 0.97
                    scale: Qt.vector3d(1 - view.morphAmt * 0.55,
                                       (1 - view.morphAmt * 0.75)
                                       * (1 - view.rollAmt * 0.88), 1)
                    y: view.rollAmt * 118
                    // ruled lines + red margin; paper legs: very small and stubby
                    // lower sheet + stubby legs stay upright
                    Box3 { col: "#ffffff"; rough: 0.85; y: 31.5
                           scale: Qt.vector3d(0.98, 0.53, 0.045) }
                    Box3 { col: "#b9d2f2"; rough: 0.9
                           position: Qt.vector3d(2, 38, 3)
                           scale: Qt.vector3d(0.82, 0.022, 0.012) }
                    Box3 { col: "#b9d2f2"; rough: 0.9
                           position: Qt.vector3d(2, 55, 3)
                           scale: Qt.vector3d(0.82, 0.022, 0.012) }
                    Box3 { col: "#f2a9a9"; rough: 0.9
                           position: Qt.vector3d(-36, 33, 3)
                           scale: Qt.vector3d(0.022, 0.5, 0.012) }
                    Stick { x: -24; y: 18; len: 16
                            visible: view.paperMode === ""
                            eulerRotation.z: view.deg(view.poseVal("legL", "rotateZ", 0)) }
                    Stick { x: 24; y: 18; len: 16
                            visible: view.paperMode === ""
                            eulerRotation.z: view.deg(view.poseVal("legR", "rotateZ", 0)) }
                    // mid sheet flexes forward from the waist
                    Node {
                        y: 58; eulerRotation.x: view.bowBendMid
                        Box3 { col: "#ffffff"; rough: 0.85; y: 21
                               scale: Qt.vector3d(0.98, 0.42, 0.045) }
                        Box3 { col: "#b9d2f2"; rough: 0.9
                               position: Qt.vector3d(2, 14, 3)
                               scale: Qt.vector3d(0.82, 0.022, 0.012) }
                        Box3 { col: "#b9d2f2"; rough: 0.9
                               position: Qt.vector3d(2, 31, 3)
                               scale: Qt.vector3d(0.82, 0.022, 0.012) }
                        Box3 { col: "#f2a9a9"; rough: 0.9
                               position: Qt.vector3d(-36, 21, 3)
                               scale: Qt.vector3d(0.022, 0.42, 0.012) }
                        Face { y: 64; z: 6; eyeGap: 15; eyeR: 9
                               visible: view.paperMode === "" }
                        Stick { x: -50; y: 54; z: 2; len: 44
                                visible: view.paperMode === ""
                                eulerRotation.z: -view.deg(view.poseVal("armL", "rotateZ", 0.25)) - 18 }
                        Stick { x: 50; y: 54; z: 2; len: 44
                                visible: view.paperMode === ""
                                eulerRotation.z: -view.deg(view.poseVal("armR", "rotateZ", -0.25)) + 18 }
                        // upper sheet flexes further
                        Node {
                            y: 42; eulerRotation.x: view.bowBendTop
                            Box3 { col: "#ffffff"; rough: 0.85; y: 33.5
                                   scale: Qt.vector3d(0.98, 0.67, 0.045) }
                            Box3 { col: "#b9d2f2"; rough: 0.9
                                   position: Qt.vector3d(2, 6, 3)
                                   scale: Qt.vector3d(0.82, 0.022, 0.012) }
                            Box3 { col: "#b9d2f2"; rough: 0.9
                                   position: Qt.vector3d(2, 23, 3)
                                   scale: Qt.vector3d(0.82, 0.022, 0.012) }
                            Box3 { col: "#f2a9a9"; rough: 0.9
                                   position: Qt.vector3d(-36, 32, 3)
                                   scale: Qt.vector3d(0.022, 0.64, 0.012) }
                            Box3 { col: "#e8edf5"; rough: 0.85 // folded top-right corner
                                   position: Qt.vector3d(40, 58, 4)
                                   eulerRotation.z: -45
                                   scale: Qt.vector3d(0.2, 0.2, 0.03) }
                        }
                    }
                }
                // --- scroll: horizontal tube the sheet rolls into,
                // spiral end caps, plain paper, no face ---
                Node {
                    visible: view.rollAmt > 0.03
                    y: 22 + view.rollAmt * 96
                    eulerRotation.z: Math.sin(view.animT * 2) * 3 * view.rollAmt
                    Cyl { col: "#ffffff"; rough: 0.85
                          eulerRotation.z: 90
                          scale: Qt.vector3d(0.16 + view.rollAmt * 0.3,
                                             1.02, 0.16 + view.rollAmt * 0.3) }
                    Cyl { col: "#dfe7f2"; rough: 0.9; x: -52
                          eulerRotation.z: 90
                          scale: Qt.vector3d(0.1 + view.rollAmt * 0.24,
                                             0.04, 0.1 + view.rollAmt * 0.24) }
                    Cyl { col: "#dfe7f2"; rough: 0.9; x: 52
                          eulerRotation.z: 90
                          scale: Qt.vector3d(0.1 + view.rollAmt * 0.24,
                                             0.04, 0.1 + view.rollAmt * 0.24) }
                    Box3 { col: "#f2a9a9"; rough: 0.9; y: 14 + view.rollAmt * 12; z: 18
                           scale: Qt.vector3d(0.9, 0.03, 0.02) } // margin stripe
                    // plain scroll: no face while rolled (product direction)
                }
                // --- paper airplane: CLASSIC DART (the product owner reference
                // photo) - long sharp nose, two long swept delta
                // wings meeting at the nose, squared trailing
                // edges, deep central keel/fold underneath.
                // Plain paper: no face/limbs while flying. ---
                Node {
                    visible: view.planeAmt > 0.03
                    y: 86; scale: Qt.vector3d(Math.max(0.03, view.planeAmt),
                                               Math.max(0.03, view.planeAmt),
                                               Math.max(0.03, view.planeAmt))
                    Cone3 { col: "#ffffff"; rough: 0.8; x: -30; y: 10; z: -6
                            eulerRotation.x: 90; eulerRotation.z: 10
                            scale: Qt.vector3d(0.62, 1.72, 0.045) } // dart wing L
                    Cone3 { col: "#e8eef7"; rough: 0.8; x: 30; y: 10; z: -6
                            eulerRotation.x: 90; eulerRotation.z: -10
                            scale: Qt.vector3d(0.62, 1.72, 0.045) } // dart wing R
                    Box3 { col: "#f7fafd"; rough: 0.8; y: 14; z: -4
                           scale: Qt.vector3d(0.07, 0.05, 1.66) } // centre fold ridge
                    Box3 { col: "#d7e1ee"; rough: 0.85; y: -16; z: -14
                           scale: Qt.vector3d(0.06, 0.52, 1.28) } // deep keel
                    Box3 { col: "#c3d2e4"; rough: 0.85; y: -30; z: -38
                           eulerRotation.x: 18
                           scale: Qt.vector3d(0.06, 0.34, 0.72) } // keel tail
                    Cone3 { col: "#ffffff"; y: 12; z: 82
                            eulerRotation.x: 90
                            scale: Qt.vector3d(0.13, 0.42, 0.1) } // dart nose
                }
                // --- origami dove: plump body, flapping wings, tail fan
                Node {
                    visible: view.origamiKind === "dove" && view.origamiAmt > 0.03
                    y: 84; scale: Qt.vector3d(Math.max(0.03, view.origamiAmt),
                                               Math.max(0.03, view.origamiAmt),
                                               Math.max(0.03, view.origamiAmt))
                    Ball { col: "#ffffff"; rough: 0.8
                           scale: Qt.vector3d(0.72, 0.52, 0.95) } // body
                    Ball { col: "#ffffff"; rough: 0.8; y: 30; z: 34
                           scale: Qt.vector3d(0.34, 0.34, 0.34) } // head
                    Cone3 { col: "#ffb74d"; y: 26; z: 56
                            eulerRotation.x: 90
                            scale: Qt.vector3d(0.1, 0.26, 0.1) } // beak
                    Box3 { col: "#f4f8fd"; rough: 0.85; x: -52; y: 18
                           eulerRotation.z: 18 + view.flap * 26
                           scale: Qt.vector3d(0.85, 0.035, 0.42) } // wing L flap
                    Box3 { col: "#eef3fa"; rough: 0.85; x: 52; y: 18
                           eulerRotation.z: -18 - view.flap * 26
                           scale: Qt.vector3d(0.85, 0.035, 0.42) } // wing R flap
                    Box3 { col: "#e8edf5"; rough: 0.85; y: 8; z: -52
                           eulerRotation.x: -24
                           scale: Qt.vector3d(0.62, 0.035, 0.5) } // tail fan
                }
                // --- origami mantis: long body, triangle head, folded
                // antennae, swaying, plain paper (no eyes/limbs) ---
                Node {
                    visible: view.origamiKind === "mantis" && view.origamiAmt > 0.03
                    y: 62; eulerRotation.z: Math.sin(view.animT * 1.9) * 7
                    scale: Qt.vector3d(Math.max(0.03, view.origamiAmt),
                                       Math.max(0.03, view.origamiAmt),
                                       Math.max(0.03, view.origamiAmt))
                    Box3 { col: "#a5d6a7"; rough: 0.8; x: -34; y: 6
                           eulerRotation.z: -32
                           scale: Qt.vector3d(1.05, 0.2, 0.3) } // abdomen
                    Box3 { col: "#81c784"; rough: 0.8; x: 22; y: 34
                           eulerRotation.z: 48
                           scale: Qt.vector3d(0.72, 0.2, 0.28) } // thorax up
                    Cone3 { col: "#66bb6a"; x: 52; y: 72
                            eulerRotation.z: 180
                            scale: Qt.vector3d(0.42, 0.42, 0.3) } // triangle head
                    // plain origami: no eyes, no stick arms/legs
                    // while folded (product direction) - shape + antennae only
                    Box3 { col: "#66bb6a"; rough: 0.8; x: 30; y: 30; z: -6
                           eulerRotation.z: 48
                           scale: Qt.vector3d(0.6, 0.16, 0.24) } // folded wing case
                    Cyl { col: "#388e3c"; x: 44; y: 102; eulerRotation.z: 28
                          scale: Qt.vector3d(0.025, 0.5, 0.025) } // antenna
                    Cyl { col: "#388e3c"; x: 62; y: 102; eulerRotation.z: -28
                          scale: Qt.vector3d(0.025, 0.5, 0.025) } // antenna
                }
                // --- origami crane: long neck, big flapping wings ---
                Node {
                    visible: view.origamiKind === "crane" && view.origamiAmt > 0.03
                    y: 88; scale: Qt.vector3d(Math.max(0.03, view.origamiAmt),
                                               Math.max(0.03, view.origamiAmt),
                                               Math.max(0.03, view.origamiAmt))
                    Ball { col: "#ffffff"; rough: 0.8
                           scale: Qt.vector3d(0.55, 0.42, 0.9) }
                    Cyl { col: "#ffffff"; rough: 0.8; y: 34; z: 36
                          eulerRotation.x: 24
                          scale: Qt.vector3d(0.09, 0.62, 0.09) } // long neck
                    Ball { col: "#ffffff"; y: 66; z: 48
                           scale: Qt.vector3d(0.2, 0.2, 0.2) }
                    Cone3 { col: "#ffb74d"; y: 62; z: 68; eulerRotation.x: 90
                            scale: Qt.vector3d(0.07, 0.34, 0.07) } // beak
                    Box3 { col: "#f4f8fd"; rough: 0.85; x: -62; y: 16
                           eulerRotation.z: 14 + view.flap * 30
                           scale: Qt.vector3d(1.1, 0.035, 0.4) }
                    Box3 { col: "#eef3fa"; rough: 0.85; x: 62; y: 16
                           eulerRotation.z: -14 - view.flap * 30
                           scale: Qt.vector3d(1.1, 0.035, 0.4) }
                    Cone3 { col: "#e8edf5"; y: 14; z: -56; eulerRotation.x: -70
                           scale: Qt.vector3d(0.16, 0.66, 0.16) } // tail point
                }
                // --- origami frog: squat body, eye bumps, hops ---
                Node {
                    visible: view.origamiKind === "frog" && view.origamiAmt > 0.03
                    y: 42; scale: Qt.vector3d(Math.max(0.03, view.origamiAmt),
                                               Math.max(0.03, view.origamiAmt),
                                               Math.max(0.03, view.origamiAmt))
                    Ball { col: "#81c784"; rough: 0.8
                           scale: Qt.vector3d(0.85, 0.55, 0.75) }
                    Ball { col: "#a5d6a7"; x: -24; y: 34; z: 22
                           scale: Qt.vector3d(0.2, 0.2, 0.2) } // eye bump
                    Ball { col: "#a5d6a7"; x: 24; y: 34; z: 22
                           scale: Qt.vector3d(0.2, 0.2, 0.2) } // eye bump
                    Ball { col: "#66bb6a"; x: -52; y: -18
                           scale: Qt.vector3d(0.34, 0.22, 0.5) } // haunch fold
                    Ball { col: "#66bb6a"; x: 52; y: -18
                           scale: Qt.vector3d(0.34, 0.22, 0.5) } // haunch fold
                }
                // --- origami boat: hull + sail, gentle bobbing ---
                Node {
                    visible: view.origamiKind === "boat" && view.origamiAmt > 0.03
                    y: 52; eulerRotation.z: Math.sin(view.animT * 2.4) * 6
                    scale: Qt.vector3d(Math.max(0.03, view.origamiAmt),
                                       Math.max(0.03, view.origamiAmt),
                                       Math.max(0.03, view.origamiAmt))
                    Box3 { col: "#ffffff"; rough: 0.85; x: -30; y: -6
                           eulerRotation.z: 26
                           scale: Qt.vector3d(0.72, 0.34, 0.42) } // hull L
                    Box3 { col: "#eef3fa"; rough: 0.85; x: 30; y: -6
                           eulerRotation.z: -26
                           scale: Qt.vector3d(0.72, 0.34, 0.42) } // hull R
                    Box3 { col: "#ffffff"; rough: 0.85; y: 44
                           eulerRotation.z: 45
                           scale: Qt.vector3d(0.52, 0.52, 0.035) } // sail
                    Cyl { col: "#b9d2f2"; y: 30
                          scale: Qt.vector3d(0.035, 0.72, 0.035) } // mast line
                }
                // --- origami jet: COMPLEX fighter variant (the product owner
                // reference photo, blue) - long pointed nose,
                // swept delta wings, canards, twin tail fins,
                // plain paper, no face/limbs, flies the circle ---
                Node {
                    visible: view.origamiKind === "jet" && view.origamiAmt > 0.03
                    y: 88; eulerRotation.z: Math.sin(view.animT * 1.4) * 16
                    scale: Qt.vector3d(Math.max(0.03, view.origamiAmt),
                                       Math.max(0.03, view.origamiAmt),
                                       Math.max(0.03, view.origamiAmt))
                    Cone3 { col: "#2f6fd0"; x: -42; y: 2; z: -18
                            eulerRotation.x: 90; eulerRotation.z: 14
                            scale: Qt.vector3d(0.86, 1.5, 0.05) } // jet delta wing L
                    Cone3 { col: "#3b7fe0"; x: 42; y: 2; z: -18
                            eulerRotation.x: 90; eulerRotation.z: -14
                            scale: Qt.vector3d(0.86, 1.5, 0.05) } // jet delta wing R
                    Box3 { col: "#2a63bd"; rough: 0.75; y: 8; z: -2
                           scale: Qt.vector3d(0.24, 0.2, 1.72) } // fuselage
                    Cone3 { col: "#3574d6"; y: 8; z: 92
                            eulerRotation.x: 90
                            scale: Qt.vector3d(0.17, 0.62, 0.15) } // jet nose
                    Cone3 { col: "#2f6fd0"; x: -26; y: 4; z: 46
                            eulerRotation.x: 90; eulerRotation.z: 24
                            scale: Qt.vector3d(0.34, 0.62, 0.04) } // canard L
                    Cone3 { col: "#3b7fe0"; x: 26; y: 4; z: 46
                            eulerRotation.x: 90; eulerRotation.z: -24
                            scale: Qt.vector3d(0.34, 0.62, 0.04) } // canard R
                    Box3 { col: "#255aa9"; rough: 0.75; x: -22; y: 26; z: -72
                           eulerRotation.z: 22
                           scale: Qt.vector3d(0.05, 0.52, 0.44) } // twin tail fin L
                    Box3 { col: "#255aa9"; rough: 0.75; x: 22; y: 26; z: -72
                           eulerRotation.z: -22
                           scale: Qt.vector3d(0.05, 0.52, 0.44) } // twin tail fin R
                    Box3 { col: "#1f4c8f"; rough: 0.8; y: -12; z: -30
                           scale: Qt.vector3d(0.08, 0.34, 0.9) } // belly keel
                }
            }

            // ---------- PENCIL (right): stick arms + legs,
            // bow bends forward at the waist ------------------
            Node {
                visible: view.showPencil
                x: view.showAll ? 92 : 0; z: 6
                y: view.bob
                eulerRotation.z: view.anim === "dance"
                                 ? Math.sin(view.animT * 6 + 1) * 9 : 0
                // stick legs (swing with walk/run pose); pink eraser
                // legs + eraser stay upright while bowing
                Stick { x: -11; y: 44; len: 42
                        eulerRotation.z: view.deg(view.poseVal("legL", "rotateZ", 0)) }
                Stick { x: 11; y: 44; len: 42
                        eulerRotation.z: view.deg(view.poseVal("legR", "rotateZ", 0)) }
                Cyl { col: "#ff9eb5"; rough: 0.8; y: 52
                      scale: Qt.vector3d(0.34, 0.2, 0.34) }
                // paperclip stick arms (shoulders on the outer wire)
                // mid body flexes forward from the waist (y 58)
                Node {
                    y: 58; eulerRotation.x: view.bowBendMid
                    Cyl { col: "#b0bec5"; rough: 0.3; metal: 0.85; y: 8
                          scale: Qt.vector3d(0.36, 0.14, 0.36) }
                    Cyl { col: "#ffc21c"; rough: 0.45; y: 26.5
                          scale: Qt.vector3d(0.34, 0.31, 0.34) }
                    Cyl { col: "#f59e0b"; rough: 0.45; y: 26.5; x: 13; z: 9
                          scale: Qt.vector3d(0.1, 0.31, 0.1) }
                    // upper body flexes further; graphite point on top
                    // stick arms (wave/dance/type from the shared pose)
                    Node {
                        y: 42; eulerRotation.x: view.bowBendTop
                        Cyl { col: "#ffc21c"; rough: 0.45; y: 27.5
                              scale: Qt.vector3d(0.34, 0.55, 0.34) }
                        Cyl { col: "#f59e0b"; rough: 0.45; y: 27.5; x: 13; z: 9
                              scale: Qt.vector3d(0.1, 0.55, 0.1) }
                        Cone3 { col: "#f3d9ae"; y: 66
                                scale: Qt.vector3d(0.34, 0.3, 0.34) }
                        Cone3 { col: "#37474f"; y: 78
                                scale: Qt.vector3d(0.13, 0.18, 0.13) }
                        Face { y: 24; z: 17; eyeGap: 10; eyeR: 7 }
                        Stick { x: -18; y: 18; len: 44
                                eulerRotation.z: -view.deg(view.poseVal("armL", "rotateZ", 0.25)) - 18 }
                        Stick { x: 18; y: 18; len: 44
                                eulerRotation.z: -view.deg(view.poseVal("armR", "rotateZ", -0.25)) + 18 }
                    }
                }
            }
            // ---------- CRATE (front and centre, DEFAULT):
            // wooden shipping crate, plank front + frame battens,
            // eyes/eyebrows/mouth, stick arms + legs. In Trio it
            // stands in front (z 30); solo it is centred. Bow
            // bends forward at the waist like all characters. --
            Node {
                visible: view.showCrate
                x: 0; z: 30
                y: view.clipJump + view.bob
                eulerRotation.z: view.anim === "dance"
                                 ? Math.sin(view.animT * 6) * 8 : 0
                // crate stick legs (feet on ground, upright in bow)
                Stick { x: -24; y: 40; z: -4; len: 38
                        eulerRotation.z: view.deg(view.poseVal("legL", "rotateZ", 0)) }
                Stick { x: 24; y: 40; z: -4; len: 38
                        eulerRotation.z: view.deg(view.poseVal("legR", "rotateZ", 0)) }
                // lower crate body + planks (below waist y 82)
                Box3 { col: "#8d5a2b"; rough: 0.85; y: 60
                       scale: Qt.vector3d(0.92, 0.44, 0.62) }
                Box3 { col: "#c98a4b"; rough: 0.8
                       position: Qt.vector3d(0, 49, 31)
                       scale: Qt.vector3d(0.86, 0.2, 0.03) }
                Box3 { col: "#d69a58"; rough: 0.8
                       position: Qt.vector3d(0, 72, 31)
                       scale: Qt.vector3d(0.86, 0.2, 0.03) }
                Box3 { col: "#a66a33"; rough: 0.85
                       position: Qt.vector3d(-41, 60, 32)
                       scale: Qt.vector3d(0.1, 0.44, 0.04) }
                Box3 { col: "#a66a33"; rough: 0.85
                       position: Qt.vector3d(41, 60, 32)
                       scale: Qt.vector3d(0.1, 0.44, 0.04) }
                Box3 { col: "#a66a33"; rough: 0.85
                       position: Qt.vector3d(0, 43, 32)
                       scale: Qt.vector3d(0.92, 0.1, 0.04) }
                // upper crate flexes forward from the waist
                Node {
                    y: 82; eulerRotation.x: view.bowBendMid
                    Box3 { col: "#8d5a2b"; rough: 0.85; y: 25
                           scale: Qt.vector3d(0.92, 0.5, 0.62) }
                    Box3 { col: "#c98a4b"; rough: 0.8
                           position: Qt.vector3d(0, 13, 31)
                           scale: Qt.vector3d(0.86, 0.2, 0.03) }
                    Box3 { col: "#d69a58"; rough: 0.8
                           position: Qt.vector3d(0, 36, 31)
                           scale: Qt.vector3d(0.86, 0.2, 0.03) }
                    Box3 { col: "#a66a33"; rough: 0.85
                           position: Qt.vector3d(-41, 25, 32)
                           scale: Qt.vector3d(0.1, 0.5, 0.04) }
                    Box3 { col: "#a66a33"; rough: 0.85
                           position: Qt.vector3d(41, 25, 32)
                           scale: Qt.vector3d(0.1, 0.5, 0.04) }
                    // crate face: eyes, eyebrows, mouth on the planks
                    Face { y: 24; z: 34; eyeGap: 15; eyeR: 9 }
                    // crate stick arms (shoulders on crate sides)
                    Stick { x: -47; y: 22; z: 6; len: 46
                            eulerRotation.z: -view.deg(view.poseVal("armL", "rotateZ", 0.25)) - 20 }
                    Stick { x: 47; y: 22; z: 6; len: 46
                            eulerRotation.z: -view.deg(view.poseVal("armR", "rotateZ", -0.25)) + 20 }
                    // lid rim flexes further (curl, not rigid)
                    Node {
                        y: 50; eulerRotation.x: view.bowBendTop
                        Box3 { col: "#a66a33"; rough: 0.85; y: 2
                               scale: Qt.vector3d(0.96, 0.08, 0.66) }
                        Box3 { col: "#c98a4b"; rough: 0.8; y: 8
                               scale: Qt.vector3d(0.88, 0.06, 0.58) }
                    }
                }
            }

        }
    }
}
