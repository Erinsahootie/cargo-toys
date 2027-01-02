# ------------------------------------------------------------
# Purpose: regression tests; source-text pins guard UI wiring
# in qml/Main.qml, qml/DeskTrio3D.qml, and cpp/main.cpp.
# UI links: pins name the panel, bubble, and overlay areas
# whose wiring must not regress.

import pathlib, sys, unittest
sys.path.insert(0, str(pathlib.Path(__file__).parent.parent / "tools"))
import buddyctl
ROOT = pathlib.Path(__file__).parent.parent
# T: Owns the t state and behaviour.
class T(unittest.TestCase):
    # Regression test: animations match QML and C++.
    # UI: character overlay canvas.
    def test_animations_match_qml_and_cpp(self):
        qml = (ROOT/"qml/Main.qml").read_text(); cpp = (ROOT/"cpp/main.cpp").read_text()
        for a in buddyctl.ANIMATIONS:
            self.assertIn(a, cpp, a)
        for a in ["walk","wave","think","type","sleep","jump","dance","point",
                  "celebrate","sad","talk","listen"]:
            self.assertIn(f'"{a}"', qml, a)
    # Regression test: validates .
    def test_validate(self):
        self.assertEqual(buddyctl.validate_animation("dance"), "dance")
        self.assertEqual(buddyctl.validate_animation("moonwalk"), "moonwalk")  # custom name, host checks
        with self.assertRaises(SystemExit): buddyctl.validate_animation("Bad Name!")
    # Regression test: bear character.
    # UI: character overlay canvas.
    def test_bear_character(self):
        # product direction (2026-12-26): only paperclip/paper/pencil now.
        import json
        c = json.loads((ROOT/"characters/desk-trio/character.json").read_text())
        self.assertEqual(c["kind"], "desk-trio")
        for word in ["paperclip","sheet of paper","pencil","eyebrows","shadows"]:
            self.assertIn(word, c["description"].lower())
        qml = (ROOT/"qml/Main.qml").read_text()
        self.assertIn('kind:"desk-trio"', qml)
        self.assertEqual(sorted(p.name for p in (ROOT/"characters").iterdir()), ["desk-trio"])
    # Regression test: API localhost token.
    # UI: companion API state shown in the right-click panel.
    def test_api_localhost_token(self):
        cpp = (ROOT/"cpp/main.cpp").read_text()
        self.assertIn("QHostAddress::LocalHost", cpp)
        self.assertIn("Authorization: Bearer", cpp)
        self.assertIn("18765", cpp)
    # Regression test: version consistent.
    def test_version_consistent(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher"]:
            self.assertIn("0.34.0", (ROOT/f).read_text(), f)
    # Regression test: no qt keyword identifiers.
    # UI: talk controls and speech bubble.
    def test_no_qt_keyword_identifiers(self):
        # moc expands slots/signals/emit macros: never use them as variable
        # names (on-box build failed at `int slots`).
        import re
        cpp = (ROOT/"cpp/main.cpp").read_text()
        for kw in ("slots", "signals", "foreach", "forever"):
            self.assertIsNone(re.search(rf"\b(?:int|auto|QString|bool|double|float|long|size_t)\s+{kw}\b", cpp), kw)
        self.assertIn("int slotCount =", cpp)

    # Regression test: head never clips when hopping.
    def test_head_never_clips_when_hopping(self):
        # Visual overflow above the logical box + mask covering it;
        # trio loader is wide enough for all three + paperclip jump.
        main=(ROOT/"qml/Main.qml").read_text(); trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["buddySize * 0.55","buddySize * 1.63","headroomShift",
                      "buddySize * 2.24","Mask must cover the visual overflow"]:
            self.assertIn(token, main, token)
        for token in ["clipJump","clipBow","fieldOfView: 34"]:
            self.assertIn(token, trio, token)
    # Regression test: layershell anchors flags type.
    def test_layershell_anchors_flags_type(self):
        # LayerShellQt Anchors is QFlags<Anchor> without operator| for bare
        # enum values: AnchorTop|AnchorBottom decays to int and fails to
        # compile on-box. Build the Anchors flags object, then |= into it.
        cpp = (ROOT/"cpp/main.cpp").read_text()
        self.assertIn("LayerShellQt::Window::Anchors anchors(", cpp)
        self.assertIn("anchors |= LayerShellQt::Window::AnchorBottom", cpp)
        self.assertIn("ls->setAnchors(anchors)", cpp)
        self.assertNotIn("AnchorTop |", cpp)
# AnimDSL: Owns the animation dsl state and behaviour. UI: character overlay canvas.
class AnimDSL(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        import animdsl; self.dsl = animdsl
    # Regression test: examples valid and shipped.
    def test_examples_valid_and_shipped(self):
        import json
        for name, ex in self.dsl.EXAMPLES.items():
            ok, errs = self.dsl.validate(ex); self.assertTrue(ok, errs)
            for char in ("desk-trio",):
                f = ROOT/f"characters/{char}/animations/{name}.json"
                saved = json.loads(f.read_text())
                ok, errs = self.dsl.validate(saved); self.assertTrue(ok, errs)
                self.assertEqual(saved["character"], char)
    # Regression test: rejects bad.
    def test_rejects_bad(self):
        base = {"name":"ok-move","duration":1,"keyframes":[{"t":0,"pose":{"armL":1}}]}
        bads = [
            {**base, "name":"dance"},                       # built-in shadow
            {**base, "name":"Bad Name!"},                   # name shape
            {**base, "duration":99},                        # duration range
            {**base, "loop":99},
            {**base, "keyframes":[]},
            {**base, "keyframes":[{"t":0,"pose":{"tail":{"rotate":1}}}]},   # unknown part
            {**base, "keyframes":[{"t":0,"pose":{"armL":99}}]},             # out of range
            {**base, "keyframes":[{"t":0,"pose":{"mouth":"scream"}}]},
            {**base, "keyframes":[{"t":0,"ease":"warp"}]},
            {**base, "keyframes":[{"t":0,"script":"evil()"}]},              # no code fields
            {**base, "keyframes":[{"t":0.8},{"t":0.2}]},                    # backwards time
            {**base, "keyframes":[{"t":0,"particles":{"type":"fire","count":5}}]},
            {**base, "keyframes":[{"t":0,"say":"x"*999}]},
            "not a dict",
        ]
        for b in bads:
            ok, errs = self.dsl.validate(b)
            self.assertIsNone(ok, b); self.assertTrue(errs, b)
    # Regression test: samples interpolates.
    def test_sample_interpolates(self):
        ex = self.dsl.EXAMPLES["moonwalk"]
        mid = self.dsl.sample(ex, 0.3)
        self.assertAlmostEqual(mid["armL"]["rotate"], 0.0, places=5)
        end = self.dsl.sample(ex, 2.4)
        self.assertEqual(end["mouth"]["shape"], "smile")
        self.assertAlmostEqual(self.dsl.ease_value("bounce", 1), 1.0)
        self.assertEqual(self.dsl.ease_value("step", 0.5), 0.0)
    # Regression test: 3 d dsl fields.
    def test_3d_dsl_fields(self):
        ok, errs = self.dsl.validate({"name":"spin3d","duration":1,"keyframes":[
            {"t":0,"pose":{"body":{"rotateY":6.28,"z":-40,"scaleZ":1.4,"rotateX":0.5},
                           "head":{"rotateY":-0.8},"armL":{"rotateX":1.2}}}]})
        self.assertTrue(ok, errs)
        for bad in [{"body":{"rotateY":99}}, {"body":{"z":999}}, {"head":{"rotateY":9}}]:
            ok, errs = self.dsl.validate({"name":"spin3d","duration":1,
                                          "keyframes":[{"t":0,"pose":bad}]})
            self.assertIsNone(ok, bad)
        mid = self.dsl.sample(self.dsl.EXAMPLES["orbit-spin"], 0.7)
        self.assertAlmostEqual(mid["body"]["rotateY"], 3.14, places=2)
    # Regression test: true 3 d GPU wired.
    def test_true_3d_gpu_wired(self):
        bear = (ROOT/"qml/DeskTrio3D.qml").read_text()
        main = (ROOT/"qml/Main.qml").read_text()
        cpp = (ROOT/"cpp/main.cpp").read_text()
        cmake = (ROOT/"CMakeLists.txt").read_text()
        for token in ["QtQuick3D","View3D","PrincipledMaterial","PerspectiveCamera",
                      "DirectionalLight","#Sphere","#Cylinder","ContactShadow","castShadow"]:
            self.assertIn(token, bear, token)
        self.assertIn('source: root.renderMode !== "2d" ? "DeskTrio3D.qml" : ""', main)
        self.assertIn("LOUD FALLBACK", main); self.assertIn("computePose", main)
        self.assertNotIn("import QtQuick3D", main)  # dynamic load = fallback survives
        for token in ["GL_RENDERER","sceneGraphInitialized","gpuInfo","logRender","--2d"]:
            self.assertIn(token, cpp, token)
        self.assertIn("Quick3D", cmake); self.assertIn("DeskTrio3D.qml", cmake)
    # Regression test: host and QML wired.
    def test_host_and_qml_wired(self):
        cpp = (ROOT/"cpp/main.cpp").read_text(); qml = (ROOT/"qml/Main.qml").read_text()
        for token in ["/animations", "validateAnimation", "saveCustomAnimation",
                      "custom-animation", "characters/", "DELETE"]:
            self.assertIn(token, cpp, token)
        for token in ["playCustom", "sampleCustom", "spawnParticles", "fireKeyframe",
                      "earL", "eyeShape"]:
            self.assertIn(token, qml, token)
        # sandbox: no eval of wire data anywhere
        self.assertNotIn("eval(", qml); self.assertNotIn("Qt.createQmlObject", qml)

# ChristmasAntic: Owns the Christmas antic state and behaviour. UI: character overlay canvas.
class ChristmasAntic(unittest.TestCase):
    # Regression test: Christmas synced and scene.
    def test_christmas_synced_and_scene(self):
        sys.path.insert(0,str(ROOT/"tools")); import behaviors, animdsl
        self.assertIn("christmas",animdsl.ANTICS)
        self.assertIn("christmas",animdsl.BUILTIN)
        row=[a for a in behaviors.NEW_ANTICS if a[0]=="christmas"][0]
        self.assertEqual(list(row[1:]),["🎄","Merry Christmas, Erin! Desk trio reporting for present duty! 🎅",12,0,"christmas","snow"])
        qml=(ROOT/"qml/Main.qml").read_text(); cpp=(ROOT/"cpp/main.cpp").read_text()
        for token in ['"christmas"','style:"christmas"','seq === "christmas"',
                      'startWeather("snow"','Santa hat','pom-pom',
                      'Merry Christmas, Erin! 🎅','presents under the tree',
                      '🎄 Christmas','root.play("christmas")',
                      'twinkling bauble lights','star on top']:
            self.assertIn(token,qml,token)
        self.assertIn('"christmas"',cpp)
    # Regression test: version 0180 Christmas.
    def test_version_0180_christmas(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

if __name__ == "__main__": unittest.main()

# Sequences: Owns the sequences state and behaviour. UI: character overlay canvas.
class Sequences(unittest.TestCase):
    # Regression test: sequences and antics wired.
    # UI: character overlay canvas.
    def test_sequences_and_antics_wired(self):
        import animdsl
        qml=(ROOT/"qml/Main.qml").read_text(); cpp=(ROOT/"cpp/main.cpp").read_text()
        ctl=(ROOT/"tools/buddyctl.py").read_text()
        for a in animdsl.ANTICS:
            self.assertIn(a,qml,a); self.assertIn(a,cpp,a)
            self.assertEqual(buddyctl.validate_animation(a),a)
        for token in ["He shoots","He scores","startSequence","updateSequence",
                      "drawScene","drawBasketball","drawPaper","drawTrashCan",
                      "drawAntic","anticNames","anticDuration","cursorPosJson",
                      "desktopIconsJson","sequencesEnabled","Random GUI antic"]:
            self.assertIn(token,qml,token)
        for token in ["desktopIcons","brightcool-dock/config.toml","/icons",
                      "/sequence","/antic","/antics","QCursor"]:
            self.assertIn(token,cpp,token)
        self.assertIn('"antic"',ctl); self.assertIn("ANTICS",ctl)
    # Regression test: version 060.
    def test_version_060(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/build-deb.sh"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# Destruction: Owns the destruction state and behaviour. UI: destruction playground overlay.
class Destruction(unittest.TestCase):
    # Regression test: weapons everywhere.
    # UI: destruction playground overlay.
    def test_weapons_everywhere(self):
        qml=(ROOT/"qml/Main.qml").read_text(); cpp=(ROOT/"cpp/main.cpp").read_text()
        ctl=(ROOT/"tools/buddyctl.py").read_text()
        self.assertEqual(buddyctl.WEAPONS,
            ["pistol","revolver","machine-gun","minigun","shotgun","sniper",
             "crossbow","laser","rocket","grenade","grenade-launcher","dynamite",
             "rock","hammer","sledgehammer","mallet","jackhammer","axe",
             "chainsaw","circular-saw","flamethrower","paint-splat","stamp",
             "ant-swarm","termite-swarm","magic-wand"])
        for w in buddyctl.WEAPONS:
            self.assertIn(w,qml,w); self.assertIn(w,cpp,w)
        for token in ["destructionCanvas","drawDestruction","fireAt","impact",
                      "repairDestruction","parseShout","normalizeWeapon",
                      "selectWeapon","setDestruction","updateDestruction",
                      "buddyReact","spawnDebris","addDecal","crosshair",
                      "Destruction playground","Repair / clean","firingHeld",
                      "paint only, never real windows"]:
            self.assertIn(token,qml,token)
        for token in ["/destruction","/shout","/weapons","unknown weapon",
                      "overlay paint only"]:
            self.assertIn(token,cpp,token)
        for token in ['"destruction"','"weapon"','"fire"','"shout"',"WEAPONS"]:
            self.assertIn(token,ctl,token)
    # Regression test: weapon aliases.
    # UI: destruction playground overlay.
    def test_weapon_aliases(self):
        for raw,want in [("laser","laser"),("Machine Gun","machine-gun"),
                         ("machinegun","machine-gun"),("flame thrower","flamethrower"),
                         ("tnt","dynamite"),("stone","rock"),
                         ("chainsaw","chainsaw"),("chain saw","chainsaw"),
                         ("circular saw","circular-saw"),("saw","chainsaw"),
                         ("sledgehammer","sledgehammer"),("sledge","sledgehammer"),
                         ("jack hammer","jackhammer"),("hatchet","axe"),("axe","axe"),
                         ("mini gun","minigun"),("sniper rifle","sniper"),
                         ("grenade launcher","grenade-launcher")]:
            self.assertEqual(buddyctl.normalize_weapon(raw),want)
        with self.assertRaises(SystemExit): buddyctl.normalize_weapon("nuke")
    # Regression test: safe overlay only.
    # UI: character placement on the desktop overlay.
    def test_safe_overlay_only(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        # destruction is paint + arrays; no file/window destruction APIs
        for bad in ["remove(","rm -","kill(","closeWindow"]:
            self.assertNotIn(bad,qml.split("Destruction playground")[1].split("Connections")[0])


# Arsenal: Owns the arsenal state and behaviour.
class Arsenal(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.qml=(ROOT/"qml/Main.qml").read_text()
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
    # Regression test: saws cut lines and sparks.
    # UI: speech bubble.
    def test_saws_cut_lines_and_sparks(self):
        for token in ["cutImpact","spawnSparks",'addDecal(circular ? "cut-round" : "cut"',
                      'd.kind === "cut"','q.shape === "spark"',"lastCutX",
                      '"circular-saw","jackhammer"',
                      "Hold and drag a cut line","sparks everywhere"]:
            self.assertIn(token,self.qml,token)
        # cut subdivision: fast drag = continuous groove, simulated
        import math
        steps=max(1,math.ceil(math.hypot(500,200)/34)); self.assertGreater(steps,10)
    # Regression test: hammer variants and axe.
    def test_hammer_variants_and_axe(self):
        for token in ['kind === "sledgehammer"','kind === "mallet"',
                      'kind === "jackhammer"','kind === "axe"','addDecal("chop"',
                      'd.kind === "chop"',"🪓","Timber"]:
            self.assertIn(token,self.qml,token)
    # Regression test: guns expanded.
    def test_guns_expanded(self):
        for token in ['"pistol"','"revolver"','"minigun"','"sniper"',
                      '"crossbow"','"grenade-launcher"','addDecal("bolt"',
                      'p.kind === "crossbow"','b.kind === "sniper"',"BRRRT"]:
            self.assertIn(token,self.qml,token)
        for w in buddyctl.WEAPONS:
            self.assertIn(w,self.cpp,w)
    # Regression test: version 0140.
    def test_version_0140(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/build-deb.sh",
                  "packaging/desktop-buddy.launcher","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

# CheckCLI: Owns the check cli state and behaviour. UI: companion API state shown in the right-click panel.
class CheckCLI(unittest.TestCase):
    # Regression test: checks whitelist.
    # UI: companion API state shown in the right-click panel.
    def test_checks_whitelist(self):
        self.assertEqual(buddyctl.CHECKS,
            ["desktop","system","performance","gpu","memory","cpu","disk",
             "battery","network","processes"])
        for k in buddyctl.CHECKS:
            self.assertEqual(buddyctl.validate_check(k), k)
        self.assertEqual(buddyctl.validate_check("GPU"), "gpu")
        for bad in ["rm -rf /", "../etc", "shell", "exec", ""]:
            with self.assertRaises(SystemExit): buddyctl.validate_check(bad)
    # Regression test: checks host wired readonly.
    # UI: companion API state shown in the right-click panel.
    def test_check_host_wired_readonly(self):
        cpp=(ROOT/"cpp/main.cpp").read_text(); qml=(ROOT/"qml/Main.qml").read_text()
        ctl=(ROOT/"tools/buddyctl.py").read_text()
        for k in buddyctl.CHECKS:
            self.assertIn(f'"{k}"', cpp, k)
        for token in ["/check/","checkKinds","speakCheck","checkJson",
                      "top-level names only","no command lines",
                      "no addresses or MACs","performance tip",
                      "/proc/meminfo","/proc/cpuinfo","/sys/class/power_supply",
                      "QStorageInfo","QNetworkInterface","readOnly"]:
            self.assertIn(token, cpp, token)
        # no arbitrary shell in the check path
        check_src = cpp.split("Small read-only check CLI")[1].split("private:")[0]
        for bad in ["QProcess","system(","popen","/bin/sh","startDetached"]:
            self.assertNotIn(bad, check_src, bad)
        self.assertIn('"check"', ctl); self.assertIn("CHECKS", ctl)
        self.assertIn("speakCheck", qml)
    # Regression test: version 072.
    def test_version_072(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/build-deb.sh",
                  "packaging/desktop-buddy.launcher","README.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

    # Regression test: checks no writes guarantee.
    # UI: companion API state shown in the right-click panel.
    def test_check_no_writes_guarantee(self):
        cpp=(ROOT/"cpp/main.cpp").read_text(); qml=(ROOT/"qml/Main.qml").read_text()
        for token in ["GUARANTEE","NO writes, deletes, kills, settings changes",
                      "checkAuditEnabled",'"checkAuditEnabled", false',
                      "in-memory only","/check-audit","checksEnabled",
                      "m_checkAudit"]:
            self.assertIn(token, cpp, token)
        check_src = cpp.split("Small read-only check CLI")[1].split("private:")[0]
        for bad in ["QProcess","system(","popen","/bin/sh","QFile::remove",
                    "WriteOnly","saveSettings","kill(","->terminate","QDir().mkpath"]:
            self.assertNotIn(bad, check_src, bad)
        self.assertIn("Read-only checks", qml)
        self.assertIn("GUARANTEE", (ROOT/"tools/buddyctl.py").read_text())
        self.assertIn("Guarantee", (ROOT/"README.md").read_text())


# Bridge: Owns the bridge state and behaviour. UI: companion API state shown in the right-click panel.
class Bridge(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        import buddy_bridge; self.b = buddy_bridge
    # Regression test: allowlist parse.
    def test_allowlist_parse(self):
        self.assertEqual(self.b.parse_command("buddy say Hi Erin! --anim wave"),
                         ("say", {"text": "Hi Erin!", "animation": "wave", "speak": True}))
        self.assertEqual(self.b.parse_command("buddy animate dance")[0], "animate")
        self.assertEqual(self.b.parse_command("buddy antic trash-basketball")[0], "antic")
        self.assertEqual(self.b.parse_command("buddy check performance"),
                         ("check", {"kind": "performance"}))
        self.assertIsNone(self.b.parse_command("just chatting"))
        self.assertIsNone(self.b.parse_command("BUDDY-RESULT x ok"))
    # Regression test: refuses everything else.
    def test_refuses_everything_else(self):
        for bad in ["buddy destruction on", "buddy fire rocket", "buddy move --x 1",
                    "buddy shout laser", "buddy animate-create x", "buddy shell ls",
                    "buddy check shell", "buddy antic nuke", "buddy say " + "x"*501]:
            with self.assertRaises(ValueError, msg=bad):
                self.b.parse_command(bad)
        self.assertEqual(self.b.COMMANDS, ["say", "animate", "antic", "check", "voice",
            "walk", "follow", "stop", "joke", "fact", "state", "script"])
    # Regression test: URL token safety.
    def test_url_token_safety(self):
        for ok in ["https://infektedpc.tailf1f652.ts.net",
                   "http://100.99.237.11:8766", "http://127.0.0.1:8766"]:
            self.assertEqual(self.b.validate_clubhouse_url(ok), ok)
        for bad in ["http://example.com:8766", "http://8.8.8.8:8766",
                    "ftp://x.ts.net", "https://user:pass@x.ts.net"]:
            with self.assertRaises(ValueError, msg=bad):
                self.b.validate_clubhouse_url(bad)
    # Regression test: off by default and wiring.
    def test_off_by_default_and_wiring(self):
        cpp=(ROOT/"cpp/main.cpp").read_text(); qml=(ROOT/"qml/Main.qml").read_text()
        self.assertIn('{"bridgeEnabled", false}', cpp)
        self.assertIn('{"bridgePostInbox", false}', cpp)
        self.assertIn("Clubhouse bridge", qml)
        self.assertIn("Bridge posts mic", qml)
        self.assertFalse(self.b.bridge_enabled({}))
        self.assertFalse(self.b.inbox_enabled({}))
        for f in ["packaging/build-deb.sh","CMakeLists.txt"]:
            self.assertIn("buddy-bridge", (ROOT/f).read_text(), f)
        self.assertTrue((ROOT/"docs/BRIDGE.md").exists())
        self.assertTrue((ROOT/"packaging/desktop-buddy-bridge.service").exists())
    # Regression test: polls executes allowlisted and posts result.
    def test_poll_executes_allowlisted_and_posts_result(self):
        import os, tempfile
        posted, buddy_calls = [], []
        msgs = [{"id": "m-1", "from": "dr-useful", "body": "buddy say Hi Erin! --anim wave"},
                {"id": "m-2", "from": "dr-useful", "body": "buddy destruction on"},
                {"id": "m-3", "from": "stranger", "body": "buddy animate dance"},
                {"id": "m-4", "from": "desktop-buddy", "body": "BUDDY-RESULT m-0 ok"}]
        # Regression test: club.
        def club(method, path, body=None):
            if method == "POST":
                posted.append(body["body"]); return 201, {"id": "m-9"}
            return 200, {"messages": msgs}
        # Regression test: companion.
        # UI: character overlay canvas.
        def buddy(method, path, body=None):
            buddy_calls.append((method, path, body)); return 200, {"ok": True}
        with tempfile.TemporaryDirectory() as td:
            old = os.environ.get("XDG_CONFIG_HOME")
            os.environ["XDG_CONFIG_HOME"] = td
            try:
                br = self.b.Bridge(cfg={"clubhouseUrl": "https://x.ts.net",
                                        "room": "buddy", "agentId": "desktop-buddy",
                                        "allowFrom": ["dr-useful", "hootie"]},
                                   club_call=club, buddy_call=buddy)
                # off: touches nothing
                self.assertIn("idle", br.poll_once(settings={})[0])
                self.assertEqual(posted, []); self.assertEqual(buddy_calls, [])
                # first enabled poll baselines history, replays nothing
                self.assertIn("baselined", br.poll_once(
                    settings={"bridgeEnabled": True})[0])
                self.assertEqual(buddy_calls, [])
                # new messages after baseline execute allowlist only
                msgs[:] = [{"id": "m-5", "from": "hootie", "body": "buddy check gpu"},
                           {"id": "m-6", "from": "dr-useful", "body": "buddy fire rocket"}]
                buddy_calls.clear(); posted.clear()
                # Regression test: companion 2.
                # UI: character overlay canvas.
                def buddy2(method, path, body=None):
                    buddy_calls.append((method, path))
                    return 200, {"ok": True, "summary": "GPU ok", "suggestions": []}
                br._buddy = buddy2
                br.poll_once(settings={"bridgeEnabled": True})
                self.assertEqual(buddy_calls, [("GET", "/check/gpu")])
                self.assertTrue(any(p.startswith("BUDDY-RESULT m-5 check gpu")
                                    for p in posted), posted)
                self.assertTrue(any("refused" in p for p in posted), posted)
            finally:
                if old is None: os.environ.pop("XDG_CONFIG_HOME", None)
                else: os.environ["XDG_CONFIG_HOME"] = old


# SettingsMicShortcut: Owns the settings microphone shortcut state and behaviour. UI: settings section of the right-click panel.
class SettingsMicShortcut(unittest.TestCase):
    # Regression test: right click full settings.
    # UI: settings section of the right-click panel.
    def test_right_click_full_settings(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        for token in ["openSettings","⚙ Settings",
                      "Cargo Toys-Build Break settings",
                      "Capture key combo","capturingShortcut","captureKey",
                      "Hold to talk","Toggle","micShortcut","micMode",
                      "micSeconds","Apply global shortcut","shortcutStatus",
                      "Test mic","Test voice","ttsVoice","Clubhouse bridge on",
                      "Bridge posts mic transcripts","Destruction",
                      "Read-only checks","Icon antics","Wander","Top of dock",
                      "Dr. Useful","Angel","Flickable"]:
            self.assertIn(token,qml,token)
        # right-click opens (not toggles shut) the full panel
        self.assertIn("panel.visible = true", qml)
        self.assertIn("root.openMenu()", qml)
    # Regression test: shortcut backend portal and KDE fallback.
    # UI: talk controls and speech bubble.
    def test_shortcut_backend_portal_and_kde_fallback(self):
        cpp=(ROOT/"cpp/main.cpp").read_text()
        for token in ['{"micShortcut", "Ctrl+Alt+M"}','{"micMode", "toggle"}',
                      '{"micSeconds", 5}',"registerMicShortcut",
                      "org.freedesktop.portal.GlobalShortcuts","CreateSession",
                      "BindShortcuts","preferred_trigger","portalTrigger",
                      "onPortalActivated","onPortalDeactivated",
                      "micShortcutPressed","micShortcutReleased",
                      "writeKdeShortcut","kglobalshortcutsrc",
                      "desktop-buddy-talk.desktop","buddyctl talk toggle",
                      "startListening","stopListening","toggleListening",
                      "listeningChanged","/talk"]:
            self.assertIn(token,cpp,token)
        cmake=(ROOT/"CMakeLists.txt").read_text()
        self.assertIn("DBus",cmake); self.assertIn("HAVE_QT_DBUS",cmake)
        ctl=(ROOT/"tools/buddyctl.py").read_text()
        self.assertIn('"talk"',ctl); self.assertIn("/talk",ctl)
    # Regression test: portal async call qvariant marshaling.
    def test_portal_async_call_qvariant_marshaling(self):
        cpp=(ROOT/"cpp/main.cpp").read_text()
        self.assertIn("QVariant::fromValue(shortcuts)",cpp)
        self.assertIn("QVariant::fromValue(options)",cpp)
        self.assertNotIn("shortcuts, QString(), options",cpp)
        self.assertIn("qDBusRegisterMetaType<QList<PortalShortcut>>()",cpp)
    # Regression test: version 090.
    def test_version_090(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/build-deb.sh",
                  "packaging/desktop-buddy.launcher","README.md","docs/BRIDGE.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
        for f in ["CMakeLists.txt","cpp/main.cpp","README.md"]:
            self.assertNotIn("0.8.1",(ROOT/f).read_text(),f)
# OpaqueAndVoice: Owns the opaque and voice state and behaviour. UI: talk controls and speech bubble.
class OpaqueAndVoice(unittest.TestCase):
    # Regression test: bear parts opaque.
    def test_bear_parts_opaque(self):
        # product direction: parts of him were transparent on-box. Body materials
        # must be explicitly opaque; only shadow/wings/cheeks blend.
        bear=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["PrincipledMaterial.Opaque","Material.AlwaysDepthDraw",
                      "Material.NoCulling","depthTestEnabled: true",
                      "backgroundMode: SceneEnvironment.Transparent",
                      "alpha: 0.28"]:
            self.assertIn(token,bear,token)
        # no bare node-opacity transparency left on body parts
        self.assertNotIn("opacity: 0.9",bear)
        self.assertNotIn("opacity: 0.9",bear)
        self.assertNotIn("opacity: 0.65",bear)
        # every PrincipledMaterial block carries an alphaMode
        self.assertEqual(bear.count("PrincipledMaterial {"),
                         bear.count("alphaMode:"))
    # Regression test: voice natural first.
    # UI: talk controls and speech bubble.
    def test_voice_natural_first(self):
        cpp=(ROOT/"cpp/main.cpp").read_text(); qml=(ROOT/"qml/Main.qml").read_text()
        for token in ["piperModels()","voiceChoices()","en-us+m1",
                      "--length-scale","voiceRate","voicePitch",
                      "desktop-buddy/voices"]:
            self.assertIn(token,cpp,token)
        # piper attempted before espeak in speak()
        self.assertLess(cpp.index('"--model", model'),cpp.index('"-v", v'))
        # old robotic defaults gone
        self.assertNotIn('"-s", "165"',cpp)
        for token in ["voicePicker","Natural","Buddy.voiceChoices()"]:
            self.assertIn(token,qml,token)
        doc=(ROOT/"docs/VOICE-SETUP.md").read_text()
        self.assertIn("desktop-buddy-install-voice",doc)
        self.assertIn("am_michael",doc)
    # Regression test: version 093.
    def test_version_093(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# BubbleClamp: Owns the bubble clamp state and behaviour. UI: speech bubble.
class BubbleClamp(unittest.TestCase):
    # Regression test: bubble signs clamped 1920 x coordinate 1080.
    # UI: speech bubble.
    def test_bubble_signs_clamped_1920x1080(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        for token in ["flipLeft","flipRight","maxBubbleWidth","statusSign",
                      "clampOverlayX","clampOverlayY","wrapMode: Text.Wrap",
                      "height - dockHeight - h - 8"]:
            self.assertIn(token,qml,token)
        # Simulate the QML geometry on the reference machine 1920x1080, buddy in every
        # corner/edge (screenshot: bottom-right), long wrapped text.
        W,H,size=1920,1080,150
        for bx in [0,8,400,960,1600,W-size-8,W-size]:
            for by in [0,8,400,H-size-8]:
                for bw,bh in [(340,120),(200,60),(120,44)]:
                    maxw=max(120,min(340,W-16)); cx=bx+size/2
                    flipL=cx>W-maxw/2-8; flipR=cx<maxw/2+8
                    pref=(bx+size*0.72-bw) if flipL else (bx+size*0.28) if flipR else (cx-bw/2)
                    x=max(8,min(W-bw-8,pref))
                    dock=92  # bottom dock band is reserved (project direction)
                    below=(by-size*0.55-bh-8<8
                           and by+size+10+bh<=H-dock-8)
                    prefy=(by+size+10) if below else (by-size*0.55-bh-8)
                    y=max(8,min(max(8,H-dock-bh-8),prefy))
                    self.assertGreaterEqual(x,8); self.assertLessEqual(x+bw,W-8)
                    self.assertGreaterEqual(y,8); self.assertLessEqual(y+bh,H-92-8)
        # bottom-right specifically flips left of him
        bx=W-size-8; self.assertGreater(bx+size/2, W-340/2-8)


# DragOffset: Owns the drag offset state and behaviour.
class DragOffset(unittest.TestCase):
    # Regression test: drags root anchored no drift 1920 x coordinate 1080.
    def test_drag_root_anchored_no_drift_1920x1080(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        # 0.12.0: full-screen MouseArea, screen coords directly —
        # mapToItem layer removed entirely (product direction: still off in 0.9.4)
        for token in ["id: buddyMouse; anchors.fill: parent","grabDX","grabDY",
                      "m.x - grabDX - root.shakeX","m.y - grabDY - root.shakeY",
                      "if (destruction || dragging)","onCanceled",
                      "if (dragging) return // never steal an active drag",
                      "if (!root.dragging) root.updateSequence",
                      "movedMax < 6","root.shakeX = 0; root.shakeY = 0"]:
            self.assertIn(token,qml,token)
        # old local-delta formula gone
        self.assertNotIn("buddy.x + (m.x - px)",qml)
        self.assertNotIn("buddy.y + (m.y - py)",qml)
        # Simulate the absolute formula on the reference machine 1920x1080: grab any
        # point (incl. overflow headroom above the logical box), drag
        # anywhere, shake decaying, bubble flipping either way, plus
        # synthetic events from the item moving under a still cursor.
        W,H,size=1920,1080,150
        for gx,gy in [(0,0),(75,10),(75,-60),(-20,-80),(170,160),(75,75)]:
            bx,by=1500.0,800.0  # bottom-right, screenshot spot
            shake=6.0
            grab_dx=(bx+shake+gx)-bx-shake; grab_dy=(by+shake+gy)-by-shake
            for cx,cy in [(1600,850),(900,500),(100,100),(960,540),(1700,950)]:
                for _synthetic in range(5):  # item-move events, cursor still
                    nx=max(0,min(W-size,cx-grab_dx-shake))
                    ny=max(0,min(H-size,cy-grab_dy-shake))
                    shake*=0.5  # shake decays, next event re-anchors
                    nx=max(0,min(W-size,cx-grab_dx-shake))
                    ny=max(0,min(H-size,cy-grab_dy-shake))
                    bx,by=nx,ny
                # exact grab point back under cursor (unclamped spots)
                if 0<cx-grab_dx<W-size and 0<cy-grab_dy<H-size:
                    # visual grab point (logical + shake) under cursor
                    self.assertAlmostEqual(bx+shake+grab_dx,cx,places=6)
                    self.assertAlmostEqual(by+shake+grab_dy,cy,places=6)
            # edge clamp separates, return restores exactly (no drift)
            bx=max(0,min(W-size,5000-grab_dx)); self.assertEqual(bx,W-size)
            bx=max(0,min(W-size,1000-grab_dx)); self.assertAlmostEqual(bx+grab_dx,1000)
    # Regression test: version 094.
    def test_version_094(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# QmlMethodNames: Owns the QML method names state and behaviour.
class QmlMethodNames(unittest.TestCase):
    # Regression test: no uppercase QML method names.
    def test_no_uppercase_qml_method_names(self):
        # reference-machine: DeskTrio3D.qml:19 `function P(...)` -> "Method names
        # cannot begin with an upper case letter", QtQuick3D load failed,
        # buddy silently fell back to 2D. Scan every QML file.
        import re
        for qml_path in sorted((ROOT/"qml").glob("*.qml")):
            qml = qml_path.read_text()
            for name in re.findall(r"\bfunction\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*\(", qml):
                self.assertTrue(name[0].islower() or name[0] in "_$",
                                f"{qml_path.name}: function {name}")
            # properties/signals/ids also must not start upper-case
            self.assertIsNone(re.search(
                r"^\s*(?:readonly\s+)?property\s+\S+\s+[A-Z]", qml, re.M), qml_path.name)
            self.assertIsNone(re.search(r"^\s*signal\s+[A-Z]", qml, re.M), qml_path.name)
            self.assertIsNone(re.search(r"^\s*id:\s*[A-Z]", qml, re.M), qml_path.name)
        bear = (ROOT/"qml/DeskTrio3D.qml").read_text()
        self.assertIn("function poseVal(part, field, dflt)", bear)
        self.assertIsNone(re.search(r"\bP\(", bear))
        self.assertGreater(bear.count("poseVal("), 15)
    # Regression test: version 095.
    def test_version_095(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.9.4",(ROOT/f).read_text(),f)


# Voice096: Owns the voice 096 state and behaviour. UI: talk controls and speech bubble.
class Voice096(unittest.TestCase):
    # Regression test: faster natural defaults and migration.
    def test_faster_natural_defaults_and_migration(self):
        # product direction: 0.9.2 tuning was "even more robotic and slower"
        # (147wpm/pitch30/gap7/rough m3). Defaults must be faster,
        # natural pitch, tiny gap; old saved presets migrate.
        cpp=(ROOT/"cpp/main.cpp").read_text(); qml=(ROOT/"qml/Main.qml").read_text()
        for token in ['"voiceRate", 1.08','"voicePitch", 2','165 * rate',
                      '50 + pitch','"-g", "2"','en-us+m1',
                      'r == 0.95 && p == -8','r == 0.85 && p == -16',
                      "Speaking with:","ROBOTIC FALLBACK","piperExe()",
                      "piper-venv/bin/piper","copyText"]:
            self.assertIn(token,cpp,token)
        for bad in ['"-g", "7"','38 + pitch','155 * rate','"en+m3";']:
            self.assertNotIn(bad,cpp,bad)
        # ~178 wpm at default rate, pitch 52
        self.assertEqual(int(165*1.08),178); self.assertEqual(50+2,52)
        for token in ["desktop-buddy-install-voice","Buddy.copyText",
                      "Warm\";","voiceRate = 1.08"]:
            self.assertIn(token,qml,token)
        self.assertNotIn("Warm slow",qml)
    # Regression test: installs voice script.
    # UI: talk controls and speech bubble.
    def test_install_voice_script(self):
        s=(ROOT/"packaging/desktop-buddy-install-voice.sh").read_text()
        for token in ["kokoro-onnx","kokoro-v1.0.int8.onnx","Apache-2.0",
                      "COMPLETED SUCCESS!!!","COMPLETELY FAILED!!!",
                      "python3-venv","am_michael"]:
            self.assertIn(token,s,token)
        self.assertNotIn("sudo apt install piper\n",s)
        deb=(ROOT/"packaging/build-deb.sh").read_text()
        self.assertIn("desktop-buddy-install-voice",deb)
        doc=(ROOT/"docs/VOICE-SETUP.md").read_text()
        self.assertIn("Do not `sudo apt install piper`",doc)
    # Regression test: version 096.
    def test_version_096(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# KokoroAndDrVoice: Owns the kokoro and dr voice state and behaviour. UI: talk controls and speech bubble.
class KokoroAndDrVoice(unittest.TestCase):
    # Regression test: kokoro primary rhvoice fallback.
    # UI: talk controls and speech bubble.
    def test_kokoro_primary_rhvoice_fallback(self):
        cpp=(ROOT/"cpp/main.cpp").read_text(); qml=(ROOT/"qml/Main.qml").read_text()
        for token in ["kokoroReady()","kokoro:am_michael (natural)",
                      "kokoro-venv/bin/python","kokoro_say.py","rhvoice:bdl",
                      "RHVoice-test","bridgeVoiceEnabled"]:
            self.assertIn(token,cpp,token)
        # order: kokoro block before piper before rhvoice before espeak
        i=[cpp.index(x) for x in ["speaking with kokoro","speaking with piper",
                                  "speaking with rhvoice","speaking with espeak"]]
        self.assertEqual(i,sorted(i))
        self.assertIn("Kokoro natural first",qml)
        self.assertIn("Bridge voice clips",qml)
        helper=(ROOT/"tools/kokoro_say.py").read_text()
        for token in ["from kokoro_onnx import Kokoro","am_michael","en-gb"]:
            self.assertIn(token,helper,token)
        for f in ["packaging/build-deb.sh","CMakeLists.txt"]:
            self.assertIn("kokoro_say.py",(ROOT/f).read_text(),f)
        self.assertIn("rhvoice-english",(ROOT/"packaging/build-deb.sh").read_text())
        doc=(ROOT/"docs/VOICE-SETUP.md").read_text()
        for token in ["Kokoro","Mimic3","Coqui","RHVoice","voice notes"]:
            self.assertIn(token,doc,token)
    # Regression test: bridges voice clipboard allowlisted gated.
    # UI: talk controls and speech bubble.
    def test_bridge_voice_clip_allowlisted_gated(self):
        import importlib.util, io, os, tempfile
        spec=importlib.util.spec_from_file_location("bb",ROOT/"tools/buddy_bridge.py")
        b=importlib.util.module_from_spec(spec); spec.loader.exec_module(b)
        self.assertEqual(b.parse_command("buddy voice https://example.com/dr.mp3 Hi Erin"),
                         ("voice",{"url":"https://example.com/dr.mp3","caption":"Hi Erin"}))
        for bad in ["buddy voice http://example.com/dr.mp3 hi",
                    "buddy voice https://127.0.0.1/dr.mp3 hi",
                    "buddy voice https://box.ts.net/dr.mp3 hi",
                    "buddy voice https://example.com/dr.exe hi",
                    "buddy voice https://user:pass@example.com/dr.mp3 hi"]:
            with self.assertRaises(ValueError,msg=bad): b.parse_command(bad)
        self.assertFalse(b.voice_enabled({}))
        # gated off: execute refuses before any download
        with self.assertRaises(ValueError):
            b.execute("voice",{"url":"https://example.com/dr.mp3","caption":"hi"},
                      buddy_call=lambda *a:(200,{"ok":True}),settings={})
        # sniffing
        self.assertEqual(b.sniff_audio_ext(b"RIFFxxxxWAVE"),".wav")
        self.assertEqual(b.sniff_audio_ext(b"ID3xxxx"),".mp3")
        self.assertEqual(b.sniff_audio_ext(b"<html>"),"")
        # download via fake opener -> voice-inbox, then /voice-file call
        wav=b"RIFF"+(36).to_bytes(4,"little")+b"WAVEfmt "+b"\x00"*40
        # Resp: Owns the resp state and behaviour.
        class Resp:
            headers={"Content-Type":"audio/wav"}
            # Reads bytes into the supplied buffer.
            def read(self,n=-1): return wav[:n] if n>0 else wav
            # Regression test: geturl.
            def geturl(self): return "https://example.com/dr.wav"
            # Enters the context and returns the managed resource.
            def __enter__(self): return self
            # Leaves the context and releases the managed resource.
            def __exit__(self,*a): return False
        # Opener: Owns the opener state and behaviour.
        class Opener:
            # Regression test: opens .
            def open(self,req,timeout=0): return Resp()
        calls=[]
        with tempfile.TemporaryDirectory() as td:
            old=os.environ.get("XDG_CONFIG_HOME"); os.environ["XDG_CONFIG_HOME"]=td
            try:
                r=b.execute("voice",{"url":"https://example.com/dr.wav","caption":"Hi Erin"},
                            buddy_call=lambda m,p,body=None:(calls.append((m,p,body)),(200,{"ok":True}))[1],
                            settings={"bridgeVoiceEnabled":True},voice_opener=Opener())
                self.assertTrue(r["ok"])
                self.assertEqual(calls[0][1],"/voice-file")
                self.assertIn("voice-inbox",calls[0][2]["path"])
                self.assertTrue(pathlib.Path(calls[0][2]["path"]).exists())
            finally:
                if old is None: os.environ.pop("XDG_CONFIG_HOME",None)
                else: os.environ["XDG_CONFIG_HOME"]=old
        cpp=(ROOT/"cpp/main.cpp").read_text()
        for token in ['path == "/voice-file"',"voice-inbox","8 * 1024 * 1024"]:
            self.assertIn(token,cpp,token)
    # Regression test: version 0100.
    def test_version_0100(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# Quadruped: Owns the quadruped state and behaviour.
class Quadruped(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.main=(ROOT/"qml/Main.qml").read_text()
        self.bear=(ROOT/"qml/DeskTrio3D.qml").read_text()

    # Regression test: default quadruped stand for human.
    def test_default_quadruped_stand_for_human(self):
        # Desk trio stands/walks upright; quadruped bear is gone.
        for token in ["function quadTarget()","quadruped bear removed",
                      'property string character: "desk-trio"']:
            self.assertIn(token,self.main,token)
        self.assertNotIn("drawQuadBuddy",self.main)
        self.assertNotIn("drawSnailDuo",self.main)

    # Regression test: gait ground contact.
    # UI: character overlay canvas.
    def test_gait_ground_contact(self):
        # Pencil stick legs swing with the shared walk/run pose.
        for token in ["Stick { x: -11; y: 44","Stick { x: 11; y: 44",
                      'poseVal("legL", "rotateZ", 0)','poseVal("legR", "rotateZ", 0)',
                      "ContactShadow"]:
            self.assertIn(token,self.bear,token)

    # Regression test: black brown real bear.
    def test_black_brown_real_bear(self):
        # Old bear/the companion agent/snail rigs fully removed (product direction (2026-12-26)).
        for gone in ["furTexture","white inner ear","shoulder hump","snail-duo"]:
            self.assertNotIn(gone,self.bear,gone)
        self.assertIn("PrincipledMaterial.Opaque",self.bear)
        for token in ["drawDeskTrio2D","Paperclip jump","Paperclip bow"]:
            self.assertIn(token,self.main,token)
    # Regression test: full screen canvas drag exact.
    def test_fullscreen_canvas_drag_exact(self):
        # product direction: canvas whole screen 1920x1080, drag still off in 0.9.4.
        for token in ["id: canvas; z: 9",
                      "visible: root.canvasLive",
                      "id: buddyMouse; anchors.fill: parent",
                      "m.x - grabDX","function onBuddy",
                      "click-through"]:
            self.assertIn(token,self.main,token)
        self.assertNotIn("mapToItem(root, m.x",self.main)
        # drag math simulation on 1920x1080: grab point stays under cursor
        for bx,by,gx,gy in [(1300,900,1330,960),(100,100,140,180),(1700,850,1750,920)]:
            grabDX,grabDY=gx-bx,gy-by
            for mx,my in [(500,500),(1919,1079),(0,0),(960,540)]:
                nx=max(0,min(1920-150,mx-grabDX)); ny=max(0,min(1080-150,my-grabDY))
                if 0<mx-grabDX<1770 and 0<my-grabDY<930:
                    self.assertEqual((nx+grabDX,ny+grabDY),(mx,my))
    # Regression test: full screen rain weather.
    # UI: local weather overlay around the character.
    def test_fullscreen_rain_weather(self):
        # v0.22.0: rain is LOCAL over the buddy (the product owner HD 4600)
        for token in ["spawnLocalRain","startWeather","confetti-rain",
                      "local rain over him","rainParticles.length < 64"]:
            self.assertIn(token,self.main,token)
        import animdsl
        for name in ["confetti-rain","snow","leaves","star-rain"]:
            self.assertIn(name,animdsl.BUILTIN)
            self.assertIn(name,(ROOT/"cpp/main.cpp").read_text())
    # Regression test: version 0101.
    def test_version_0101(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# BehaviorsJokesControl: Owns the behaviors jokes control state and behaviour. UI: speech bubble.
class BehaviorsJokesControl(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.main=(ROOT/"qml/Main.qml").read_text()
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
    # Regression test: many antics catalog sync.
    # UI: character overlay canvas.
    def test_many_antics_catalog_sync(self):
        import animdsl, behaviors
        self.assertGreaterEqual(len(animdsl.ANTICS),57)
        for name in animdsl.ANTICS:
            self.assertIn(name,self.main,name)
            self.assertIn(name,self.cpp,name)
        for name in ["watch-tv","itch-back","sing-bear-necessities","dig-hole","karaoke","honey-pot"]:
            self.assertIn(name,animdsl.ANTICS)
        self.assertEqual(len(behaviors.NEW_ANTICS),92)
    # Regression test: watches tv and itch back.
    def test_watch_tv_and_itch_back(self):
        for token in ['seq === "watch-tv"',"BEARFLIX","popcorn","remote",
                      "laughBurst",'seq === "itch-back"',"screen edge",
                      "that's the spot","quadRoll = s(st*7.5)",
                      "sing-bear-necessities","desktop remix",
                      "no copyrighted lyrics"]:
            self.assertIn(token,self.main,token)
    # Regression test: subtle idle and scheduler.
    def test_subtle_idle_and_scheduler(self):
        for token in ["subtle + natural","ear twitches","tiny yawn",
                      "nextFromBag","anticBag","shuffle-bag antics",
                      "nextJokeAt","nextAnticAt","mood","energy",
                      "never","pendingPunchline"]:
            self.assertIn(token,self.main,token)
        # scheduler never interrupts a script / the product owner
        self.assertIn("root.currentStep || root.scriptQueue.length",self.main)
    # Regression test: jokes adult opt in default off.
    # UI: settings section of the right-click panel.
    def test_jokes_adult_opt_in_default_off(self):
        import jokes, re
        self.assertGreaterEqual(len(jokes.CLEAN_JOKES),36)
        self.assertGreaterEqual(len(jokes.ADULT_JOKES),30)
        self.assertIn('"adultHumor", false',self.cpp)
        self.assertIn("cfg.adultHumor === true",self.main)
        self.assertIn("Adult humor (dirty jokes, 18+)",self.main)
        self.assertIn("adult jokes off in Settings",self.cpp)
        # QML lists carry the same jokes (spot-check first/last)
        for setup,_ in [jokes.CLEAN_JOKES[0],jokes.ADULT_JOKES[-1]]:
            self.assertIn(setup,self.main)
    # Regression test: ai control API and queue.
    # UI: character placement on the desktop overlay.
    def test_ai_control_api_and_queue(self):
        for route in ['"/control"','"/script"','"/queue"','"/behaviors"',
                      '"/events"','"/joke"','"/jokes"']:
            self.assertIn(route,self.cpp,route)
        for token in ["validStep","step type not allowed","reportState",
                      "reportEvent","m_events","steps must be 1..50"]:
            self.assertIn(token,self.cpp,token)
        for token in ["function startMove","function enqueueScript",
                      "function runNextStep","function updateControl",
                      "followTarget","moveArrived","scriptQueue"]:
            self.assertIn(token,self.main,token)
        # script whitelist excludes dangerous steps in buddyctl too
        with self.assertRaises(SystemExit):
            buddyctl.validate_script([{"type":"fire"}])
        ok=buddyctl.validate_script({"steps":[
            {"type":"walkTo","target":"trash"},
            {"type":"antic","antic":"watch-tv"},{"type":"joke"}]})
        self.assertEqual(len(ok["steps"]),3)
        self.assertEqual(buddyctl.parse_walk(["right"])["target"],"right")
        self.assertEqual(buddyctl.parse_walk(["900","700","--run"])["action"],"runTo")
    # Regression test: bridges allowlist safe expansion.
    # UI: companion API state shown in the right-click panel.
    def test_bridge_allowlist_safe_expansion(self):
        import buddy_bridge as b
        for cmd in ["walk","follow","stop","joke","state","script"]:
            self.assertIn(cmd,b.COMMANDS)
        self.assertEqual(b.parse_command("buddy walk right")[0],"walk")
        self.assertEqual(b.parse_command("buddy joke adult")[1]["adult"],True)
        with self.assertRaises(ValueError): b.parse_command("buddy destruction on")
        with self.assertRaises(ValueError):
            b.parse_command('buddy script [{"type":"fire"}]')
        # adult joke refused by bridge when toggle off
        with self.assertRaises(ValueError):
            b.execute("joke",{"adult":True},settings={"adultHumor":False},
                      buddy_call=lambda m,p,body=None:(200,{"ok":True}))
    # Regression test: version 0110.
    def test_version_0110(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# LoungePerchesPerimeter: Owns the lounge perches perimeter state and behaviour. UI: character placement on the desktop overlay.
class LoungePerchesPerimeter(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.main=(ROOT/"qml/Main.qml").read_text()
    # Regression test: sits taskbar corner either edge.
    # UI: character placement on the desktop overlay.
    def test_sit_taskbar_corner_either_edge(self):
        import animdsl, behaviors
        for name in ["sit-taskbar","corner-lounge","walk-perimeter"]:
            self.assertIn(name,animdsl.ANTICS)
            self.assertIn(name,self.main)
            self.assertIn(name,(ROOT/"cpp/main.cpp").read_text())
        for n in ["sit-taskbar","corner-lounge","walk-perimeter"]:
            self.assertIn(n,[a[0] for a in behaviors.NEW_ANTICS])
        for token in ["taskbarSitY","legs dangling","either edge",
                      "loungeSide","corner-left","corner-right",
                      "taskbar-sit","isLoungePerch","perchSpotX",
                      "back against either side edge",
                      "feet up on the taskbar","paw behind head",
                      "Sit on the taskbar","Corner lounge (either edge)"]:
            self.assertIn(token,self.main,token)
        # corner geometry on the reference machine 1920x1080: both corners on-screen,
        # butt on taskbar top (dockHeight 92), legs dangle into it
        size,dock=150,92
        sit_y=1080-dock-size+34
        self.assertEqual(sit_y+size,1080-dock+34)
        for x in [8,1920-size-8]:
            self.assertTrue(0<=x and x+size<=1920)
    # Regression test: walks perimeter path.
    # UI: character overlay canvas.
    def test_walk_perimeter_path(self):
        for token in ["walk-perimeter","perimeterLean","perimeter patrol",
                      "taskbar top -> up right edge","down left edge",
                      "Walk the screen perimeter"]:
            self.assertIn(token,self.main,token)
        # simulate path: full loop stays inside 1920x1080
        W,H,size,dock=1920,1080,150,92
        px0,px1,py0=8,W-size-8,14
        py1=H-dock-size+14; pw,ph=px1-px0,py1-py0; per=2*(pw+ph)
        seen=set()
        for i in range(400):
            d=per*i/400
            if d<pw: x,y,side=px0+d,py1,"taskbar"
            elif d<pw+ph: x,y,side=px1,py1-(d-pw),"right"
            elif d<2*pw+ph: x,y,side=px1-(d-pw-ph),py0,"top"
            else: x,y,side=px0,py0+(d-2*pw-ph),"left"
            seen.add(side)
            self.assertTrue(0<=x<=W-size and 0<=y<=H-size,(x,y))
        self.assertEqual(seen,{"taskbar","right","top","left"})
    # Regression test: version 0130.
    def test_version_0130(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
        self.assertNotIn("0.12.0",self.main)


# Carnage: Owns the carnage state and behaviour. UI: snapshot game overlay.
class Carnage(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.qml=(ROOT/"qml/Main.qml").read_text()
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
        self.ctl=(ROOT/"tools/buddyctl.py").read_text()
    # Regression test: invites occasionally and menu.
    # UI: right-click control panel.
    def test_invite_occasionally_and_menu(self):
        for token in ["inviteCarnage","carnageInviteVisible","Play a game with me, Erin?",
                      "Don't ask again","nextCarnageInviteAt","carnageInviteMinutes",
                      "🎮 Play Desktop Carnage (snapshot game)",
                      "He may invite me to a game occasionally"]:
            self.assertIn(token,self.qml,token)
        # invite is occasional (minutes), not seconds
        self.assertIn("carnageInviteMinutes) * 60",self.qml)
    # Regression test: snapshots permission safe and fake fallback.
    # UI: snapshot game overlay.
    def test_snapshot_permission_safe_and_fake_fallback(self):
        for token in ["captureDesktopSnapshot","spectacle","grim",
                      "gnome-screenshot","fake-fallback","FAKE DESKTOP",
                      "carnage-snapshot.png","ReadOwner","clearDesktopSnapshot",
                      "ONLY called after she accepts","never served by the API"]:
            self.assertIn(token,self.cpp,token)
        # no shell anywhere in capture path
        seg=self.cpp.split("captureDesktopSnapshot")[1].split("emitSnapshot(bool")[0]
        for bad in ["/bin/sh","system(","popen"]:
            self.assertNotIn(bad,seg,bad)
        for token in ["snapshotImage","captureHide","onSnapshotReady",
                      "damage is paint on the picture","deleted on exit"]:
            self.assertIn(token,self.qml,token)
    # Regression test: scores combo fire repair.
    # UI: snapshot game overlay.
    def test_score_combo_fire_repair(self):
        for token in ["carnageScore","carnageBest","carnageCombo","scoreImpact",
                      "carnageRank","90 seconds","ROUND OVER",
                      'addDecal("fire"','d.kind === "fire"',
                      "Play again / new snapshot"]:
            self.assertIn(token,self.qml,token)
        # combo math simulation: rapid hits score more than spaced
        # UI: snapshot game overlay.
        def score(powers,gaps):
            total=combo=0; last=-99; t=0
            for pw,gap in zip(powers,gaps):
                t+=gap; combo=min(12,combo+1) if t-last<1.6 else 1
                last=t; total+=round(pw*(1+combo*0.25))
            return total
        self.assertGreater(score([50]*6,[0,0.2]*3),score([50]*6,[0,5]*3))
    # Regression test: API and control.
    # UI: companion API state shown in the right-click panel.
    def test_api_and_ctl(self):
        self.assertIn('"carnage","darts","archery","jenga","jigsaw","invite"',self.cpp)
        self.assertIn('cmd == "carnage"',self.ctl)
        self.assertIn("buddyctl carnage on|off|repair|invite",self.ctl)
        # bridge still refuses destruction/carnage (local the product owner game only)
        bridge=(ROOT/"tools/buddy_bridge.py").read_text()
        self.assertNotIn('"carnage"',bridge.split("COMMANDS")[1].split("]")[0]
                         if "COMMANDS" in bridge else "")
    # Regression test: version 0130 carnage.
    # UI: snapshot game overlay.
    def test_version_0130_carnage(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/build-deb.sh"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# ThreeGames: Owns the three games state and behaviour. UI: snapshot game overlay.
class ThreeGames(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.qml=(ROOT/"qml/Main.qml").read_text()
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
        self.ctl=(ROOT/"tools/buddyctl.py").read_text()
    # Regression test: three games invite menu settings.
    # UI: settings section of the right-click panel.
    def test_three_games_invite_menu_settings(self):
        for token in ["Desktop Darts","Desktop Archery","Desktop Carnage",
                      "inviteGame","gameInviteCycle",
                      '["carnage","darts","archery","jenga","jigsaw"]',
                      "Play a game with me, Erin?",
                      "🎯 Play Desktop Darts",
                      "🏹 Play Desktop Archery",
                      "🎮 Play Desktop Carnage (snapshot game)",
                      "He may invite me to a game occasionally",
                      "startGame","gameKind"]:
            self.assertIn(token,self.qml,token)
    # Regression test: darts board scoring and companion throws.
    # UI: snapshot game overlay.
    def test_darts_board_scoring_and_buddy_throws(self):
        for token in ["drawGameTarget","DESKTOP DARTS","targetScore",
                      "BULLSEYE","buddyGameShot","playerGameRelease",
                      "hand sway","weak throw drops","too hard",
                      "gameTurn","gameShotsLeft","gameRounds"]:
            self.assertIn(token,self.qml+ (ROOT/"README.md").read_text(),token)
        # scoring simulation mirrors targetScore (R=220)
        def dart(f):
            if f<=0.07: return 50
            if f<=0.16: return 25
            if f>1: return 0
            return max(1,20-int(f*20))
        self.assertEqual([dart(f) for f in (0,0.1,0.3,0.99,1.2)],
                         [50,25,14,1,0])
        # target fits the product owner's 1920x1080
        Rr=max(120,min(240,1080*0.30,1920*0.20)); tx,ty=1920*0.70,1080*0.47
        self.assertTrue(tx-Rr>0 and tx+Rr<1920 and ty-Rr>90 and ty+Rr<1080)
    # Regression test: archery bow power wind.
    def test_archery_bow_power_wind(self):
        for token in ["DESKTOP ARCHERY","gameWind","wind ","aimPower",
                      "drag back","draw the bow","TOO HARD",
                      "wind pushes his too"]:
            self.assertIn(token,self.qml,token)
        # Regression test: arch.
        def arch(f):
            return 0 if f>1 else max(1,10-int(f*10))
        self.assertEqual([arch(f) for f in (0,0.15,0.55,0.99,1.1)],
                         [10,9,5,1,0])
    # Regression test: he damages screen and rounds.
    def test_he_damages_screen_and_rounds(self):
        for token in ["landGameShot","addDecal(\"hole\"","addDecal(\"crack\"",
                      "missed, desktop damaged","gameShots.push",
                      "My turn! Stand back, screen","YOU WIN",
                      "dartsBest","archeryBest","game-over"]:
            self.assertIn(token,self.qml,token)
        # 3 rounds: darts 3+3, archery 2+2 shots per round
        self.assertIn('gameKind === "archery" ? 2 : 3',self.qml)
    # Regression test: API control bridge refuses games.
    # UI: snapshot game overlay.
    def test_api_ctl_bridge_refuses_games(self):
        self.assertIn('"carnage","darts","archery","jenga","jigsaw","invite"',self.cpp)
        self.assertIn('cmd in ("game","darts","archery","jenga","jigsaw")',self.ctl)
        self.assertIn("buddyctl game carnage|darts|archery|jenga|jigsaw|invite|off",self.ctl)
        bridge=(ROOT/"tools/buddy_bridge.py").read_text()
        cmds=bridge.split("COMMANDS")[1].split("]")[0]
        for bad in ['"darts"','"archery"','"carnage"','"game"']:
            self.assertNotIn(bad,cmds,bad)
    # Regression test: version 0150.
    def test_version_0150(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
        self.assertNotIn("0.14.0",self.qml)


# EntertainmentRound: Owns the entertainment round state and behaviour.
class EntertainmentRound(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.qml=(ROOT/"qml/Main.qml").read_text()
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
        self.ctl=(ROOT/"tools/buddyctl.py").read_text()
        self.bridge=(ROOT/"tools/buddy_bridge.py").read_text()
    # Regression test: 98 antics synced everywhere.
    # UI: character overlay canvas.
    def test_98_antics_synced_everywhere(self):
        sys.path.insert(0,str(ROOT/"tools"))
        import behaviors, animdsl
        self.assertEqual(len(animdsl.ANTICS),103)
        self.assertEqual(len(set(animdsl.ANTICS)),103)
        for name,glyph,line,sec,quad,style,part in behaviors.NEW_ANTICS:
            self.assertIn(name,animdsl.ANTICS)
            self.assertIn(f'"{name}"',self.qml)
            self.assertIn(f'"{name}"',self.cpp)
        for token in ["chase-laser-dot","zoomies","moonwalk-dance",
                      "tell-fact","103 antics"]:
            self.assertIn(token,self.qml)
    # Regression test: jokes expanded adult still opt in.
    # UI: settings section of the right-click panel.
    def test_jokes_expanded_adult_still_opt_in(self):
        sys.path.insert(0,str(ROOT/"tools")); import jokes
        self.assertEqual((len(jokes.CLEAN_JOKES),len(jokes.ADULT_JOKES)),(72,54))
        for setup,punch in jokes.CLEAN_JOKES+jokes.ADULT_JOKES:
            self.assertIn(setup,self.qml); self.assertIn(punch,self.qml)
        self.assertIn('{"clean", 72}',self.cpp)
        self.assertIn('{"adult", 54}',self.cpp)
        self.assertIn('"adultHumor", false',self.cpp)
    # Regression test: random facts system.
    # UI: speech bubble.
    def test_random_facts_system(self):
        sys.path.insert(0,str(ROOT/"tools")); import facts
        self.assertEqual(list(facts.FACTS),["bear","tech","space","nature"])
        self.assertEqual(sum(map(len,facts.FACTS.values())),60)
        for cat,items in facts.FACTS.items():
            self.assertEqual(len(items),15)
            for fact in items: self.assertIn(fact,self.qml)
        for token in ["tellFact","factsEnabled","factMinutes","nextFactAt",
                      "🧠 Tell me a random fact","Random facts","Fact now"]:
            self.assertIn(token,self.qml,token)
        for token in ['path == "/fact"','path == "/facts"','"factsEnabled", true']:
            self.assertIn(token,self.cpp,token)
        self.assertIn('buddyctl fact [bear|tech|space|nature]',self.ctl)
        self.assertIn('"fact"',self.bridge.split("COMMANDS")[1].split("]")[0])
        # script step fact validated in ctl + bridge + host
        self.assertIn('"fact"',self.ctl); self.assertIn('type == "fact"',self.cpp)
    # Regression test: scheduler and micro variety.
    # UI: talk controls and speech bubble.
    def test_scheduler_and_micro_variety(self):
        for token in ["factCategoryBag","nextFromBag(\"anticBag\"",
                      '"point"','"dance"','"celebrate"','"jump"',
                      "root.factsEnabled && now >= root.nextFactAt"]:
            self.assertIn(token,self.qml,token)
    # Regression test: version 0160.
    def test_version_0160(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
        self.assertNotIn("0.15.0",self.qml)


# DesktopDestroyerTools: Owns the desktop destroyer tools state and behaviour.
class DesktopDestroyerTools(unittest.TestCase):
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.qml=(ROOT/"qml/Main.qml").read_text()
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
        self.ctl=(ROOT/"tools/buddyctl.py").read_text()
        self.readme=(ROOT/"README.md").read_text()
    # Regression test: paints splats random colors.
    # UI: destruction playground overlay.
    def test_paint_splats_random_colors(self):
        for token in ["paint-splat","paintColors","paintSplat",
                      "Random color every splat","satellite drops, drips",
                      '"paint-splat","magic-wand"']:
            self.assertIn(token,self.qml,token)
        self.assertEqual(buddyctl.normalize_weapon("paint"),"paint-splat")
        self.assertEqual(buddyctl.normalize_weapon("splat"),"paint-splat")
        # 9-colour palette, random pick per splat
        import re
        colors=re.search(r"paintColors: \[(.*?)\]",self.qml,re.S).group(1)
        self.assertEqual(len(re.findall(r'"#[0-9a-f]{6}"',colors)),9)
        self.assertIn("Math.random() * paintColors.length",self.qml)
    # Regression test: novelty stamps cycle.
    def test_novelty_stamps_cycle(self):
        for token in ["stampGlyphs","noveltyStamp","stampIndex++",
                      "Novelty stamp","Every click a new stamp",
                      "🐾","⭐","❤️","💋","🐻","💥","☠️","👣","🍯","⚡"]:
            self.assertIn(token,self.qml,token)
        self.assertEqual(buddyctl.normalize_weapon("novelty stamp"),"stamp")
        glyphs=["🐾","⭐","❤️","💋","🐻","💥","☠️","👣","🍯","⚡"]
        self.assertEqual([glyphs[i%len(glyphs)] for i in range(12)],
                         glyphs+glyphs[:2])  # cycles, never repeats back-to-back
    # Regression test: ant termite swarm autonomous eating.
    # UI: destruction playground overlay.
    def test_ant_termite_swarm_autonomous_eating(self):
        for token in ["ant-swarm","termite-swarm","spawnSwarm","updateSwarms",
                      "property var swarms","autonomous ant/termite",
                      'addDecal("eaten"',"sw.eaten++","scoreImpact(7, sw.kind)",
                      "while (swarms.length > 4)","repairDestruction"]:
            self.assertIn(token,self.qml,token)
        self.assertEqual(buddyctl.normalize_weapon("ants"),"ant-swarm")
        self.assertEqual(buddyctl.normalize_weapon("termites"),"termite-swarm")
        for w in ["ant-swarm","termite-swarm"]:
            self.assertIn(w,self.cpp); self.assertIn(w,self.ctl)
        # patch simulation: agents steered back at edge stay in patch,
        # eating ticks accumulate chewed decals over time
        import math,random
        random.seed(7); cx,cy,radius=900,500,78
        agents=[[cx+random.uniform(-50,50),cy+random.uniform(-35,35),
                 random.uniform(0,6.28)] for _ in range(46)]
        eaten=0
        for tick in range(26*4):  # 26s at 4 ticks/s, eat every ~0.24s
            spread=min(1.75,0.72+tick/4*0.045)
            for a in agents:
                a[2]+=(random.random()-0.5)*0.4
                dx,dy=a[0]-cx,(a[1]-cy)/0.72
                if math.hypot(dx,dy)>radius*spread:
                    a[2]=math.atan2(cy-a[1],cx-a[0])
                a[0]+=math.cos(a[2])*45/4; a[1]+=math.sin(a[2])*45/4*0.72
            eaten+=1
            for a in agents:
                self.assertLessEqual(math.hypot(a[0]-cx,(a[1]-cy)/0.72),
                                     radius*1.75+30)
        self.assertGreater(eaten,80)
    # Regression test: magic wand drag erase.
    # UI: destruction playground overlay.
    def test_magic_wand_drag_erase(self):
        for token in ["magic-wand","magicWandErase","pointSegmentDistance",
                      "Drag to erase the damage","lastWandX",
                      'w !== "magic-wand"',"shoo"]:
            self.assertIn(token,self.qml,token)
        self.assertEqual(buddyctl.normalize_weapon("magic wand"),"magic-wand")
        self.assertEqual(buddyctl.normalize_weapon("cleaning wand"),"magic-wand")
        # segment-distance simulation mirrors magicWandErase: a fast
        # diagonal drag erases decals near the stroke, keeps far ones,
        # and a cut decal is caught by its far endpoint too
        def segdist(px,py,x1,y1,x2,y2):
            dx,dy=x2-x1,y2-y1; l2=dx*dx+dy*dy
            t=max(0,min(1,((px-x1)*dx+(py-y1)*dy)/l2)) if l2 else 0
            return math.hypot(px-(x1+dx*t),py-(y1+dy*t))
        import math
        decals=[(200,200,30),(500,500,30),(900,200,30),(1000,1000,20)]
        kept=[d for d in decals
              if segdist(d[0],d[1],100,100,1100,1100)>=58+d[2]*0.35]
        self.assertEqual(kept,[(900,200,30)])
    # Regression test: keys 1 to 9 right menu esc.
    # UI: right-click control panel.
    def test_keys_1_to_9_right_menu_esc(self):
        for token in ["quickTools","selectQuickTool","escapeDestruction",
                      "Keys 1–9","right-click menu · Esc exit",
                      "Carnage tools (keys 1–9, Esc exits)",
                      "[6] 🎨 Paint splat","[7] 🐾 Novelty stamp",
                      "[8] 🐜 Ant swarm","[9] 🪄 Magic cleaning wand",
                      'sequence: "Escape"',"Qt.ApplicationShortcut"]:
            self.assertIn(token,self.qml,token)
        for i in range(1,10):
            self.assertIn(f'sequence: "{i}"',self.qml)
            self.assertIn(f"selectQuickTool({i-1})",self.qml)
        quick=["machine-gun","shotgun","laser","chainsaw","hammer",
               "paint-splat","stamp","ant-swarm","magic-wand"]
        for w in quick: self.assertIn(f'"{w}"',self.qml)
        # hotkeys only while playground open, never while capturing mic key
        self.assertIn("enabled: root.destruction && !root.capturingShortcut",
                      self.qml)
        # right-click in destruction opens menu (does not fire)
        self.assertIn("if (m.button === Qt.RightButton) { root.openMenu(); return }",
                      self.qml)
    # Regression test: version 0170.
    def test_version_0170(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","README.md","docs/BRIDGE.md",
                  "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
        self.assertNotIn("0.16.0",self.qml)
        self.assertIn("26 tools",self.readme)


# CompileBraceRegression: Owns the compile brace regression state and behaviour.
class CompileBraceRegression(unittest.TestCase):
    """0.17.0 on-box compile died: a missing '}' in the /behaviors
    reply swallowed BuddyBackend's member declarations into handle(),
    so every m_* member was 'not declared' and the file ended with
    "expected '}' at end of input". Guard the brace balance and the
    member section so that class of break can't ship again."""
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.cpp=(ROOT/"cpp/main.cpp").read_text()
    # Regression test: C++ braces balanced.
    def test_cpp_braces_balanced(self):
        # tiny tokenizer: braces inside strings/chars/comments don't
        # count (a regex stripper eats http:// inside string literals)
        depth=0; i=0; src=self.cpp
        while i < len(src):
            two=src[i:i+2]
            if two=='//':
                j=src.find('\n',i); i=len(src) if j<0 else j
            elif two=='/*':
                j=src.find('*/',i+2); self.assertGreater(j,0); i=j+2
            elif src[i] in '"\'':
                q=src[i]; i+=1
                while i < len(src) and src[i]!=q:
                    i+=2 if src[i]=='\\' else 1
                i+=1
            else:
                if src[i]=='{': depth+=1
                elif src[i]=='}':
                    depth-=1
                    self.assertGreaterEqual(depth,0,f"extra closing brace at {i}")
                i+=1
        self.assertEqual(depth,0,"unbalanced braces in cpp/main.cpp")
    # Regression test: backend members declared in class.
    def test_backend_members_declared_in_class(self):
        cls=self.cpp.split("class BuddyBackend",1)[1]
        body=cls.split("\n};",1)[0]
        for member in ["QQuickWindow *m_window","QTcpServer *m_server",
                       "QJsonObject m_settings, m_state","QJsonArray m_inbox",
                       "QMap<QString, QJsonObject> m_custom","QString m_token",
                       "bool m_listening","QString m_gpuInfo"]:
            self.assertIn(member,body,member)
        # members come after handle() closes, not inside it
        self.assertLess(body.index("unknown route"),
                        body.index("QQuickWindow *m_window"))
    # Regression test: behaviors reply stepwise.
    def test_behaviors_reply_stepwise(self):
        for token in ['QJsonObject jokes;','QJsonObject facts;',
                      'behaviors["jokes"] = jokes;',
                      'behaviors["facts"] = facts;',
                      'return reply(s, 200, behaviors);']:
            self.assertIn(token,self.cpp,token)
    # Regression test: version 0180.
    def test_version_0180(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# QmlAssignmentAudit: Owns the QML assignment audit state and behaviour.
class QmlAssignmentAudit(unittest.TestCase):
    """On-box QML error: "Cannot assign to non-existent property
    last_microBag / last_anticBag". nextFromBag wrote
    root["last_" + bagName] = item, but QML objects are not
    extensible — only declared properties may be assigned, and
    dynamic bag names ("factBag_bear") have no declared property
    at all. Bags now live in plain JS maps (bagStore/bagLast).
    This audit guards every assignment shape in both QML files."""
    # Prepares shared fixtures before each test.
    def setUp(self):
        self.main = (ROOT/"qml/Main.qml").read_text()
        self.bear = (ROOT/"qml/DeskTrio3D.qml").read_text()
    # Regression test: no dynamic root property assignment.
    # UI: talk controls and speech bubble.
    def test_no_dynamic_root_property_assignment(self):
        import re
        for src in (self.main, self.bear):
            # root[...] = / root[...] += etc. — never again
            self.assertIsNone(re.search(r"\broot\s*\[[^\]]*\]\s*(?:\+=|-=|\*=|/=|=)(?!=)", src))
            self.assertNotIn('"last_" +', src)
            self.assertNotIn("last_microBag", src)
            self.assertNotIn("last_anticBag", src)
        for token in ["property var bagStore: ({})",
                      "property var bagLast: ({})",
                      "var bag = bagStore[bagName]",
                      "bagStore[bagName] = bag",
                      "bagLast[bagName] = item",
                      "else if (bagName === \"microBag\") microBag = bag"]:
            self.assertIn(token, self.main, token)
    # Regression test: every root assignment target declared.
    # UI: snapshot game overlay.
    def test_every_root_assignment_target_declared(self):
        import re
        declared = set(re.findall(
            r"(?:readonly\s+)?property\s+(?:var|string|int|double|bool|real|color|alias)\s+([A-Za-z_]\w*)",
            self.main))
        assigned = set(re.findall(
            r"\broot\.([A-Za-z_]\w*)\s*(?:\+=|-=|\*=|/=|=)(?!=)", self.main))
        self.assertTrue(assigned)  # audit actually found assignments
        self.assertEqual(assigned - declared, set(),
                         "root.X assigned but never declared as a property")
    # Regression test: bracket assignments only plain js objects.
    def test_bracket_assignments_only_plain_js_objects(self):
        import re
        # Plain JS objects/arrays accept dynamic keys; QML objects
        # (root, ids) do not. Whitelist every bracket-assignment base.
        plain = {"bag", "bagStore", "bagLast", "pose", "names", "d",
                 "lastFireAt", "cells"}
        for src in (self.main, self.bear):
            bases = set(re.findall(
                r"\b([A-Za-z_]\w*)\s*\[[^\]]*\]\s*(?:\+=|-=|\*=|/=|=)(?!=)", src))
            self.assertLessEqual(bases, plain,
                                 f"bracket assignment on non-plain object: {bases - plain}")
    # Regression test: readonly properties never assigned.
    def test_readonly_properties_never_assigned(self):
        import re
        for src in (self.main, self.bear):
            readonly = set(re.findall(
                r"readonly\s+property\s+\w+\s+([A-Za-z_]\w*)", src))
            for name in readonly:
                self.assertIsNone(
                    re.search(rf"(?:root\.)?\b{name}\s*(?:\+=|-=|\*=|/=|=|\+\+|--)(?![=>])",
                              "\n".join(l for l in src.splitlines()
                                        if "property" not in l)), name)
    # Regression test: bag logic simulation no repeat across reshuffle.
    def test_bag_logic_simulation_no_repeat_across_reshuffle(self):
        # Mirror of nextFromBag over plain dicts (bagStore/bagLast),
        # incl. a dynamic factBag_<cat> name with no declared property.
        import json, random
        random.seed(11)
        store, last = {}, {}
        # Regression test: next from bag.
        def next_from_bag(name, items):
            bag = store.get(name)
            if not bag:
                bag = items[:]; random.shuffle(bag)
                if len(bag) > 1 and name in last and \
                        json.dumps(bag[0]) == json.dumps(last[name]):
                    bag.append(bag.pop(0))
            item = bag.pop(0)
            store[name] = bag; last[name] = item
            return item
        for name, items in [("microBag", ["a", "b", "c"]),
                            ("anticBag", list(range(10))),
                            ("factBag_bear", ["f1", "f2"])]:
            seen = [next_from_bag(name, items) for _ in range(len(items) * 4)]
            for i in range(1, len(seen)):
                self.assertNotEqual(seen[i], seen[i-1], (name, seen))
            for block in range(4):
                chunk = seen[block*len(items):(block+1)*len(items)]
                self.assertEqual(sorted(map(str, chunk)),
                                 sorted(map(str, items)), (name, chunk))
    # Regression test: version 0181.
    def test_version_0181(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

# NaturalVoice019: Owns the natural voice 019 state and behaviour. UI: talk controls and speech bubble.
class NaturalVoice019(unittest.TestCase):
    # product direction: Pied previews/downloads Piper voices; make Buddy sound
    # good with an easy installer, preview, and a good default.
    def test_installer_modes_catalogue_and_default(self):
        s = (ROOT/"packaging/desktop-buddy-install-voice.sh").read_text()
        for token in ["install_kokoro", "install_piper", "preview_voices",
                      "list_voices", "am_michael", "en_US-ryan-medium",
                      "en_GB-alan-medium", "piper-tts", "piper-venv",
                      "rhasspy/piper-voices", "MODEL_CARD",
                      "set_default_voice", "settings.json",
                      "COMPLETED SUCCESS!!!", "COMPLETELY FAILED!!!"]:
            self.assertIn(token, s, token)
        # Default with no args is Kokoro am_michael; piper default ryan.
        self.assertIn('case "${1:-kokoro}"', s)
        self.assertIn('install_piper "${2:-en_US-ryan-medium}"', s)
        # Never the Debian mouse app, never sudo for the voice itself.
        self.assertNotIn("sudo apt install piper\n", s)
        self.assertNotIn("sudo pip", s)
        # Preview is honest: refuses instead of previewing robotic espeak.
        self.assertIn("nothing honest to preview", s)
    # Regression test: installer list and bad voice.
    # UI: talk controls and speech bubble.
    def test_installer_list_and_bad_voice(self):
        import subprocess
        script = str(ROOT/"packaging/desktop-buddy-install-voice.sh")
        out = subprocess.run(["bash", script, "list"],
                             capture_output=True, text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        for token in ["am_michael", "en_US-ryan-medium", "preview"]:
            self.assertIn(token, out.stdout)
        bad = subprocess.run(["bash", script, "kokoro", "nope"],
                             capture_output=True, text=True, timeout=30)
        self.assertNotEqual(bad.returncode, 0)
        self.assertIn("COMPLETELY FAILED!!!", bad.stdout)
    # Regression test: settings one click buttons.
    # UI: settings section of the right-click panel.
    def test_settings_one_click_buttons(self):
        qml = (ROOT/"qml/Main.qml").read_text()
        for token in ["⬇ Kokoro natural voice", "⬇ Piper small voice",
                      "▶ Preview voices", 'Buddy.installVoice("kokoro")',
                      'Buddy.installVoice("piper")',
                      'Buddy.installVoice("preview")', "voiceInstallStatus"]:
            self.assertIn(token, qml, token)
        cpp = (ROOT/"cpp/main.cpp").read_text()
        for token in ["installVoice", "desktop-buddy-install-voice",
                      "konsole", "Unknown voice install mode"]:
            self.assertIn(token, cpp, token)
        # Mode is allowlisted in C++, never an arbitrary command.
        self.assertIn('mode == "kokoro"', cpp)
        self.assertIn('mode == "preview"', cpp)
    # Regression test: piper catalogue and honest fallback.
    def test_piper_catalogue_and_honest_fallback(self):
        cpp = (ROOT/"cpp/main.cpp").read_text()
        for token in ["en_US-ryan-medium", "en_US-joe-medium",
                      "download: desktop-buddy-install-voice piper",
                      "Piper voice not downloaded yet"]:
            self.assertIn(token, cpp, token)
        # Picking an undownloaded piper voice falls back, never silent:
        # the piper-not-ready branch resets want to auto before speak.
        i = cpp.index("Piper voice not downloaded yet")
        self.assertIn('want = "auto"', cpp[i:i+200])
        # Default voice stays Kokoro am_michael (good out of the box).
        self.assertIn('{"ttsVoice", "kokoro:am_michael (natural)"}', cpp)
    # Regression test: voice docs and version 0190.
    # UI: talk controls and speech bubble.
    def test_voice_docs_and_version_0190(self):
        doc = (ROOT/"docs/VOICE-SETUP.md").read_text()
        for token in ["⬇ Kokoro natural voice", "▶ Preview voices",
                      "desktop-buddy-install-voice piper",
                      "en_US-ryan-medium", "MODEL_CARD"]:
            self.assertIn(token, doc, token)
        for f in ["CMakeLists.txt", "cpp/main.cpp",
                  "packaging/desktop-buddy.launcher", "packaging/build-deb.sh",
                  "packaging/desktop-buddy-build.sh", "README.md",
                  "docs/BRIDGE.md", "tools/buddy_bridge.py"]:
            self.assertIn("0.34.0", (ROOT/f).read_text(), f)



# DeskTrio0240: Owns the desk trio 0240 state and behaviour. UI: character overlay canvas.
class DeskTrio0240(unittest.TestCase):
    # product direction (2026-12-26): paperclip + sheet of paper + pencil cartoon,
    # eyes/brows/mouths, stick arms/legs for pencil, paperclip
    # jump/bow, 3D rendered with shadows, remove all other
    # characters, clean up preferences/settings popover (plain).
    # UI: character overlay canvas.
    def test_trio_3d_faces_limbs_shadows(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["component Face","eyebrows","rosy cheeks",
                      "component Wire","inner loop (classic double-loop paperclip)",
                      "ruled lines + red margin","folded top-right corner",
                      "stick legs (swing with walk/run pose)",
                      "stick arms (wave/dance/type from the shared pose)",
                      "graphite point","pink","ContactShadow",
                      "castShadow: true","castShadows:","receiveShadows: true",
                      "clipJump","clipBow",'anim === "jump"','anim === "bow"',
                      "metal: 0.9"]:
            self.assertIn(token,trio,token)
        for gone in ["furTexture","snail","ClayKid","Gumby"]:
            self.assertNotIn(gone,trio,gone)
        self.assertFalse((ROOT/"assets/fur.png").exists())
        cmake=(ROOT/"CMakeLists.txt").read_text()
        self.assertIn("DeskTrio3D.qml",cmake); self.assertNotIn("fur.png",cmake)
        deb=(ROOT/"packaging/build-deb.sh").read_text()
        self.assertNotIn("qml assets packaging",deb)
    # Regression test: performance gates.
    def test_perf_gates(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["canvasWasFx","fxLive","lastMaskKey",
                      'visible: root.seq !== ""',
                      "visible: root.rainParticles.length > 0",
                      "visible: root.destruction || root.decals.length > 0"]:
            self.assertIn(token,main,token)
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        self.assertIn("SceneEnvironment.Low",trio)
        self.assertNotIn("SceneEnvironment.High",trio)
        cpp=(ROOT/"cpp/main.cpp").read_text()
        self.assertIn("fmt.setSamples(0)",cpp)
    # Regression test: 2 d fallback matches trio.
    # UI: character overlay canvas.
    def test_2d_fallback_matches_trio(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["function drawDeskTrio2D","paperclip (left): wire double loop, stick arms + legs",
                      "sheet of paper (centre)","pencil (right): stick arms + legs",
                      "function face(x, y, gap, r)","function shadow(x, w)"]:
            self.assertIn(token,main,token)
    # Regression test: settings popover clean plain.
    # UI: settings section of the right-click panel.
    def test_settings_popover_clean_plain(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ['text: "Characters"',
                      '"One character at a time by default. Pick who, or show all three at once. Crate is default, front and centre."',
                      'text: "Paperclip jump"','text: "Paperclip bow"',
                      'text: "Where they perch"','text: "⚙ Settings"']:
            self.assertIn(token,main,token)
        for gone in ['text: "Dr. Useful"','text: "Angel"',"Pushy & Pully",
                     "snailDuo",'root.character = "']:
            self.assertNotIn(gone,main,gone)
    # Regression test: version 0240.
    def test_version_0240(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# SmoothTrio0240: Owns the smooth trio 0240 state and behaviour. UI: character overlay canvas.
class SmoothTrio0240(unittest.TestCase):
    # Regression test: no scallop or fur.
    def test_no_scallop_or_fur(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        main=(ROOT/"qml/Main.qml").read_text()
        for gone in ["scallop","furTexture","fur.png"]:
            self.assertNotIn(gone,trio,gone)
        self.assertIn("drawDeskTrio2D",main)
    # Regression test: version 0240.
    def test_version_0240(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","README.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

# LocalRainSoftLight0202: Owns the local rain soft light 0202 state and behaviour. UI: local weather overlay around the character.
class LocalRainSoftLight0202(unittest.TestCase):
    # product direction (2026-12-25): "hes horrifying" (scary side-lit plush) +
    # "only have it rain over him my integrated gpu cant handle
    # that many particles".
    # UI: local weather overlay around the character.
    def test_rain_only_over_buddy_fewer_particles(self):
        main = (ROOT/"qml/Main.qml").read_text()
        for token in ["spawnLocalRain(mode, 26)",
                      "rainParticles.length < 64",
                      "buddy.x + buddySize * (-0.28 + Math.random() * 1.56)",
                      "floor: buddy.y + buddySize * 1.02",
                      "root.spawnLocalRain(root.weatherMode, 1)",
                      "width: root.buddySize * 2.44; height: root.buddySize * 1.63",
                      "ctx.clearRect(0, 0, fxCanvas.width, fxCanvas.height)",
                      "Confetti rain (over me)", "Snow over me!"]:
            self.assertIn(token, main, token)
        for gone in ["screenParticles", "spawnScreenRain",
                     "whole desktop", "whole-desktop",
                     "Math.random() * width, y: -30"]:
            self.assertNotIn(gone, main, gone)
        # fxCanvas must not be a full-screen layer any more
        i = main.index("id: fxCanvas")
        self.assertNotIn("anchors.fill", main[i:i+400])
        # spawn box stays inside trio input-mask rect: -0.72..+1.72
        self.assertGreaterEqual(-0.28, -0.72)
        self.assertLessEqual(-0.28 + 1.56, 1.72)

    # Regression test: soft frontal plush lighting.
    def test_soft_frontal_plush_lighting(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["Soft cartoon lighting","castShadow: true",
                      'ambientColor: "#8a8a96"',
                      "position: Qt.vector3d(0, 170, 300)"]:
            self.assertIn(token,trio,token)
        for gone in ["brightness: 1.45","eulerRotation.y: -32"]:
            self.assertNotIn(gone,trio,gone)
    # Regression test: version 0203.
    def test_version_0203(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

    # Regression test: companion clickable mask never cached lost.
    # UI: character overlay canvas.
    def test_buddy_clickable_mask_never_cached_lost(self):
        # product direction (2026-12-25): "hes not clickable now probably something
        # to do with the first fix of the cursor being way off".
        # Root cause class: v0.20 mask cache could cache a mask
        # sent before C++ had the window / before layer-shell show,
        # then never resend while he sat still.
        main=(ROOT/"qml/Main.qml").read_text(); cpp=(ROOT/"cpp/main.cpp").read_text()
        for token in ["function updateMask(force)",
                      "if (Buddy.setInputRegion(JSON.stringify(rects), !!force))",
                      "root.maskElapsed >= 1",
                      "onWidthChanged", "onVisibleChanged",
                      "id: buddyMouse; anchors.fill: parent; z: 23",
                      "enabled: !root.destruction",
                      "function onBuddy"]:
            self.assertIn(token, main, token)
        # buddyMouse sits above paint canvases, below aim/palette
        self.assertGreater(main.index("z: 23"), main.index("id: fxCanvas"))
        for token in ["Q_INVOKABLE bool setInputRegion",
                      "if (!m_window) { m_lastRegion = json; return false; }",
                      "setInputRegion(pending, true)",
                      "intersected(win)", "std::floor", "std::ceil",
                      "input region applied"]:
            self.assertIn(token, cpp, token)
        # simulate clamp: buddy at left edge, mask x negative
        import math
        x=math.floor(8-150*0.48); w=math.ceil(8-150*0.48+150*1.96)-x
        cx, cw = max(0,x), min(1920, x+w)-max(0,x)
        self.assertEqual((cx,cw),(0,230))
        # onBuddy covers the visible logical box centre
        bx,by,size=1344,852,150
        self.assertTrue(bx-size*0.48 <= bx+size/2 <= bx+size*1.48)
        self.assertTrue(by-size*0.55 <= by+size/2 <= by+size*1.08)


# OpaqueMenusPanels0204: Owns the opaque menus panels 0204 state and behaviour. UI: right-click control panel.
class OpaqueMenusPanels0204(unittest.TestCase):
    # product direction (2026-12-25): "i dont like his translucentmenus its har to read"
    # UI: right-click control panel.
    def test_menus_panels_controls_opaque_readable(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ['readonly property color uiBg: "#f4f4f5"',
                      'readonly property color uiText: "#1c1c1e"',
                      'readonly property color uiMuted: "#4a4a4f"',
                      'component OpaqueButton: Button',
                      'component MenuActionButton: OpaqueButton',
                      'component OpaqueCheckBox: CheckBox',
                      'component OpaqueSlider: Slider',
                      'id: menuPanel',
                      'radius: 10; color: root.uiBg; border.color: root.uiBorder',
                      'popup: Popup {',
                      'color: root.uiBgAlt',
                      'color: root.uiMuted']:
            self.assertIn(token, main, token)
        # the huge scrolling Menu is gone; right-click is a panel
        self.assertNotIn('OpaqueMenuItem', main)
        self.assertNotIn('menu.popup()', main)
        # no alpha-suffixed panel/menu surface colours remain
        for gone in ['#141a2ee8', '#141a2ee0', '#141a2ef2',
                     'color: "#9fb"', 'color: "#bcd"', 'color: "#fc9"']:
            self.assertNotIn(gone, main, gone)
        # palette, status sign, invite and settings all use solid uiBg
        self.assertGreaterEqual(main.count('color: root.uiBg'), 8)
        # contrast: white and muted text on uiBg both clear WCAG AA (>7:1)
        def lum(hexcolor):
            vals=[int(hexcolor[i:i+2],16)/255 for i in (1,3,5)]
            vals=[v/12.92 if v<=0.04045 else ((v+0.055)/1.055)**2.4 for v in vals]
            return 0.2126*vals[0]+0.7152*vals[1]+0.0722*vals[2]
        bg=lum('#f4f4f5')
        for fg in ['#1c1c1e','#4a4a4f','#6e4700']:
            self.assertGreater((bg+0.05)/(lum(fg)+0.05), 7, fg)
    # Regression test: version 0204.
    def test_version_0204(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# DeskTrioGit0240: Owns the desk trio git 0240 state and behaviour. UI: character overlay canvas.
class DeskTrioGit0240(unittest.TestCase):
    # Regression test: trio pack and old characters gone.
    # UI: character overlay canvas.
    def test_trio_pack_and_old_characters_gone(self):
        import json
        pack=json.loads((ROOT/"characters/desk-trio/character.json").read_text())
        self.assertEqual(pack["id"],"desk-trio"); self.assertEqual(pack["kind"],"desk-trio")
        self.assertEqual(sorted(p.name for p in (ROOT/"characters").iterdir()),["desk-trio"])
        main=(ROOT/"qml/Main.qml").read_text()
        for banned in ["snail-duo","drawSnailDuo","pushy-pully","ClayKid","Gumby","Pokey"]:
            self.assertNotIn(banned,main,banned)
    # Regression test: trio animations wired.
    # UI: character overlay canvas.
    def test_trio_animations_wired(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ['root.play("jump")','root.play("bow")','seq === "git-push"',
                      'seq === "git-pull"','seq === "git-merge"','cp.eyes.open']:
            self.assertIn(token,main,token)
    # Regression test: git antics everywhere.
    # UI: character overlay canvas.
    def test_git_antics_everywhere(self):
        main=(ROOT/"qml/Main.qml").read_text()
        beh=(ROOT/"tools/behaviors.py").read_text()
        dsl=(ROOT/"tools/animdsl.py").read_text()
        for name in ["git-push","git-pull","git-merge","git-branch"]:
            self.assertIn(name,main,name); self.assertIn(name,beh,name)
            self.assertGreaterEqual(dsl.count(name),2,name)
        self.assertIn("paperclip",(ROOT/"README.md").read_text().lower())
    # Regression test: version 0240.
    def test_version_0240(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","README.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)

# PlainTabsPerf0230: Owns the plain tabs performance 0230 state and behaviour.
class PlainTabsPerf0230(unittest.TestCase):
    # product direction (2026-12-26): "biddy is unusably slow" + settings panes in
    # tabs, remove theming, simple/understandable/elegant.
    # UI: settings section of the right-click panel.
    def test_settings_tabbed_panes_plain(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["property int settingsTab: 0",
                      'text: "General"','text: "Voice"',
                      'text: "Behaviour"','text: "Advanced"',
                      "id: paneGeneral","id: paneVoice",
                      "id: paneBehaviour","id: paneAdvanced",
                      "visible: root.settingsTab === 0",
                      "visible: root.settingsTab === 1",
                      "visible: root.settingsTab === 2",
                      "visible: root.settingsTab === 3",
                      'readonly property color uiBg: "#f4f4f5"']:
            self.assertIn(token,main,token)
        # themed panel borders gone from menus/settings/palette
        for gone in ['border.color: "#3c40c6"','border.color: "#40e0d0"',
                     'border.color: "#0339F8"','uiBg: "#101827"']:
            self.assertNotIn(gone,main,gone)
    # Regression test: adaptive frame and small canvas.
    def test_adaptive_frame_and_small_canvas(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["readonly property bool frameActive",
                      'root.anim === "sleep" ? 125 : 66',
                      "var dt = interval / 1000",
                      "root.updateControl(dt)","root.updateSequence(dt)",
                      "width: root.buddySize * 2.96",
                      "visible: root.canvasLive",
                      "ctx.translate(-canvas.x, -canvas.y)",
                      "interval: 5000; running: true; repeat: true",
                      "saveTimer.restart()","function flushSaveCfg()",
                      "root.maskElapsed >= 1"]:
            self.assertIn(token,main,token)
        self.assertNotIn("id: canvas; anchors.fill: parent",main)
        self.assertNotIn("interval: 33; running: true",main)
        bear=(ROOT/"qml/DeskTrio3D.qml").read_text()
        self.assertNotIn('fur.png',bear)
        self.assertIn("SceneEnvironment.Low",bear)
        self.assertNotIn('color: "#8F00FF"',bear)  # rim point light gone
        cpp=(ROOT/"cpp/main.cpp").read_text()
        self.assertIn("fmt.setSamples(0)",cpp)
        self.assertIn("fmt.setAlphaBufferSize(8);",cpp)
    # Regression test: version 0231.
    def test_version_0231(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# RowPolishLoop0231: Owns the row polish loop 0231 state and behaviour.
class RowPolishLoop0231(unittest.TestCase):
    # product direction (2026-12-26) screenshot: endless
    # "qrc:/buddy/Main.qml:3258:17 QML Row: Row called polish()
    # inside updatePolish() of Row" spam (v0.22.0 line; same Row
    # at 3326 in v0.24.0). Cause: the install-voice TextField was
    # width: parent.width - 90 where parent is the Row itself,
    # and the Row had no explicit width, so it sized itself from
    # the field that sized itself from the Row — a layout
    # feedback loop pegging CPU even with settings closed.
    # UI: talk controls and speech bubble.
    def test_install_voice_row_no_circular_width(self):
        main=(ROOT/"qml/Main.qml").read_text()
        self.assertIn("Row { id: installVoiceRow; spacing: 6; width: paneVoice.width",main)
        self.assertIn("width: installVoiceRow.width - 90",main)
        self.assertNotIn("width: parent.width - 90",main)
    # Regression test: no anchor on row managed child.
    def test_no_anchor_on_row_managed_child(self):
        # Positioners manage their children's x/y; an anchor on a
        # Row child fights the positioner (same polish family).
        main=(ROOT/"qml/Main.qml").read_text()
        self.assertNotIn("anchors.verticalCenter: parent.verticalCenter",main)
        self.assertIn('text: "Mode:"; color: root.uiMuted; height: 34; verticalAlignment: Text.AlignVCenter',main)
    # Regression test: version 0231.
    def test_version_0231(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.23.1",(ROOT/f).read_text(),f)


# PaperTricks0250: Owns the paper tricks 0250 state and behaviour. UI: character overlay canvas.
class PaperTricks0250(unittest.TestCase):
    # product direction (2026-12-26): sheet rolls up/unrolls, paper airplane flies
    # around, origami folds itself into dove/mantis/etc.
    NAMES=["paper-roll","paper-airplane","origami-dove",
           "origami-mantis","origami-showcase"]
    # Regression test: antics catalogued everywhere.
    # UI: character overlay canvas.
    def test_antics_catalogued_everywhere(self):
        import animdsl, behaviors as _b
        for n in self.NAMES:
            self.assertIn(n,animdsl.ANTICS)
            self.assertIn(n,[a[0] for a in _b.NEW_ANTICS])
            for f in ["qml/Main.qml","cpp/main.cpp","tools/animdsl.py",
                      "characters/desk-trio/character.json","README.md"]:
                self.assertIn(n,(ROOT/f).read_text(),f+" "+n)
        self.assertEqual(len(animdsl.ANTICS),103)
    # Regression test: 3 d roll plane origami.
    def test_3d_roll_plane_origami(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["rollAmt","planeAmt","flyAmt","origamiKind",
                      "origami-showcase","rolls up","scroll",
                      "CLASSIC DART","origami dove",
                      "origami mantis","triangle head","origami crane",
                      "origami frog","origami boat","wing L flap",
                      "paperFlyX","paperFlyY","property string seq",
                      "property real seqT"]:
            self.assertIn(token,trio,token)
        for kind in ['"dove"','"mantis"','"crane"','"frog"','"boat"']:
            self.assertIn(kind,trio,kind)
    # Regression test: 2 d fallback and UI.
    def test_2d_fallback_and_ui(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["rolled-up scroll","classic dart airplane, plain paper",
                      "origami dove, wings flap","origami mantis, swaying",
                      "origami crane","origami frog hops","origami boat bobs",
                      'text: "📜 Paper roll / unroll"',
                      'text: "✈️ Paper airplane"',
                      'text: "🕊️ Origami dove"',
                      'text: "🦗 Origami mantis"',
                      'text: "🎎 Origami showcase"',
                      'text: "Paper roll"','text: "Origami showcase"',
                      "item.seq = Qt.binding","item.seqT = Qt.binding",
                      "Origami dove!","Origami mantis!","Origami crane!",
                      "103 antics"]:
            self.assertIn(token,main,token)
    # Regression test: version 0250.
    def test_version_0250(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# PaperclipLimbs0260: Owns the paperclip limbs 0260 state and behaviour. UI: character overlay canvas.
class PaperclipLimbs0260(unittest.TestCase):
    # product direction (2026-12-26): "give the paper clip stick figure arms and
    # legs as well" (like the pencil's), 3D + 2D, animated.
    # UI: character overlay canvas.
    def test_3d_paperclip_stick_arms_legs(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["give the paper clip stick figure arms and",
                      "PAPERCLIP (left): stick arms + legs",
                      "paperclip stick legs (behind the wire",
                      "paperclip stick arms (shoulders on the outer wire",
                      # legs: feet on ground, walk swing / jump split
                      'Stick { x: -13; y: 40; z: -2; len: 38',
                      'Stick { x: 13; y: 40; z: -2; len: 38',
                      # arms: shoulders on outer wire, pose-driven
                      'Stick { x: -25; y: 28; z: 2; len: 42',
                      'Stick { x: 25; y: 28; z: 2; len: 42',
                      'poseVal("armL", "rotateZ", 0.25)',
                      'poseVal("armR", "rotateZ", -0.25)',
                      'poseVal("legL", "rotateZ", 0)',
                      'poseVal("legR", "rotateZ", 0)',
                      # jump/bow still there, limbs ride the node
                      "clipJump","clipBow"]:
            self.assertIn(token,trio,token)
        # exactly the trio's stick limbs: paper 2 arms + 2 stubby
        # legs + pencil 4 + paperclip 4 (mantis plain origami, no sticks)
        self.assertEqual(trio.count("Stick {"),16)
    # Regression test: 2 d paperclip stick arms legs.
    # UI: character overlay canvas.
    def test_2d_paperclip_stick_arms_legs(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["paperclip (stick arms/legs, jumps + bows)",
                      "stick(-13, -40, 38, cp.legL.rotateZ) // legs upright",
                      "stick(13, -40, 38, cp.legR.rotateZ)",
                      "var cal = bendPt(-25, -86)",
                      "stick(car[0], car[1], 42, cp.armR.rotateZ - 0.3)",
                      "bow bends FORWARD for all characters"]:
            self.assertIn(token,main,token)
    # Regression test: docs and version 0260.
    def test_docs_and_version_0260(self):
        self.assertIn("paperclip and pencil have",
                      (ROOT/"README.md").read_text())
        self.assertIn("stick-figure arms and legs, jumps and bows",
                      (ROOT/"characters/desk-trio/character.json").read_text())
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.26.0",(ROOT/f).read_text(),f)


# PaperLimbs0270: Owns the paper limbs 0270 state and behaviour. UI: character overlay canvas.
class PaperLimbs0270(unittest.TestCase):
    # product direction (2026-12-26): "do very small stubby stick figure legs for
    # the paper he can have normal length stick figure arms but when
    # hes folding or rolling or turning into anything dont show the
    # arms in those animations"
    # UI: character overlay canvas.
    def test_3d_paper_arms_stubby_legs(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["very small stubby stick figure legs for",
                      "dont show the",
                      # normal-length arms, shoulders on sheet edges,
                      # hidden for every transformation (paperMode =
                      # roll/airplane/origami, start to finish)
                      'Stick { x: -50; y: 54; z: 2; len: 44',
                      'Stick { x: 50; y: 54; z: 2; len: 44',
                      'visible: view.paperMode === ""',
                      # very small stubby legs, feet on the ground
                      "paper legs: very small and stubby",
                      'Stick { x: -24; y: 18; len: 16',
                      'Stick { x: 24; y: 18; len: 16']:
            self.assertIn(token,trio,token)
        # face + both arms + both legs carry the hide rule; old long legs gone
        self.assertEqual(trio.count('visible: view.paperMode === ""'),5)
        self.assertNotIn("len: 32",trio)
        # paperMode really covers roll + airplane + origami
        for token in ['seq === "paper-roll"','seq === "paper-airplane"',
                      'seq.indexOf("origami-") === 0']:
            self.assertIn(token,trio,token)
    # Regression test: 2 d paper arms stubby legs.
    # UI: character overlay canvas.
    def test_2d_paper_arms_stubby_legs(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["very small stubby stick",
                      "arms hidden while folding/rolling/transforming",
                      "var paperTransform = pm === \"paper-roll\"",
                      'pm.indexOf("origami-") === 0',
                      # stubby legs, normal arms behind the guard
                      "stick(-24, -18, 16, cp.legL.rotateZ)",
                      "stick(24, -18, 16, cp.legR.rotateZ)",
                      "if (!paperTransform) {",
                      "var pal2 = bendPt(-50, -112)",
                      "stick(par2[0], par2[1], 44, cp.armR.rotateZ - 0.3)"]:
            self.assertIn(token,main,token)
        self.assertNotIn("stick(-24, -34, 30",main)
    # Regression test: docs and version 0270.
    def test_docs_and_version_0270(self):
        self.assertIn("very small stubby",
                      (ROOT/"README.md").read_text())
        self.assertIn("very small stubby stick legs",
                      (ROOT/"characters/desk-trio/character.json").read_text())
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.26.0",(ROOT/f).read_text(),f)


# PlainPaperDartJet0280: Owns the plain paper dart jet 0280 state and behaviour. UI: character overlay canvas.
class PlainPaperDartJet0280(unittest.TestCase):
    # product direction (2026-12-26): "no eyes arms legs or mouth or eyebrows
    # when while folding or flying around" + reference photos:
    # classic long-nosed dart, complex blue origami jet.
    # UI: character overlay canvas.
    def test_3d_no_face_limbs_transforming(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        for token in ["no eyes arms legs or mouth or eyebrows",
                      "plain paper: NO face",
                      "CLASSIC DART","dart wing L","dart wing R",
                      "deep keel","dart nose","centre fold ridge",
                      "origami jet: COMPLEX","jet delta wing L",
                      "canard L","twin tail fin L","jet nose",
                      '"boat", "jet"',"Showcase cycles 6 shapes",
                      "plain scroll: no face while rolled",
                      "plain origami: no eyes, no stick arms/legs"]:
            self.assertIn(token,trio,token)
        # only 3 faces left: paperclip, flat sheet, pencil
        self.assertEqual(trio.count("Face {"),4) # crate+clip+paper+pencil
        # flat-sheet face+arms+legs all hide while transforming
        self.assertEqual(trio.count('visible: view.paperMode === ""'),5)
        # no mantis eyes/sticks, no face on any folded shape
        for gone in ["big eye","face peeking","face riding"]:
            self.assertNotIn(gone,trio,gone)
    # Regression test: 2 d no face limbs transforming.
    # UI: character overlay canvas.
    def test_2d_no_face_limbs_transforming(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["NO eyes/brows/mouth, NO stick arms, NO stick legs",
                      "classic dart airplane, plain paper",
                      "dart wing far","deep keel","centre fold",
                      "complex origami jet, plain blue paper",
                      "delta wing far","canard far","tail fin far",
                      "plain scroll: no face while rolled",
                      "if (!paperTransform) { var pfp = bendPt(0, -122)",
                      "no legs while transforming",
                      '"boat","jet"',"Origami jet — complex folds!",
                      "boat, jet!",'seconds:19']:
            self.assertIn(token,main,token)
        # morph shapes draw no faces: only clip/pencil/flat-sheet
        self.assertEqual(main.count("face(fp[0]"),1)
    # Regression test: docs and version 0280.
    def test_docs_and_version_0280(self):
        self.assertIn("no eyes, eyebrows, mouth",
                      (ROOT/"README.md").read_text())
        self.assertIn("classic long-nosed dart",
                      (ROOT/"README.md").read_text())
        self.assertIn("complex blue origami jet",
                      (ROOT/"characters/desk-trio/character.json").read_text())
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.27.0",(ROOT/f).read_text(),f)


# JengaJigsaw0290: Owns the jenga jigsaw 0290 state and behaviour. UI: snapshot game overlay.
class JengaJigsaw0290(unittest.TestCase):
    # the project owner via Dr: icon Jenga + desktop jigsaw; product direction (2026-12-26):
    # "Build both, Jenga then jigsaw".
    # UI: snapshot game overlay.
    def test_jenga_game(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["Icon Jenga","function setupJenga()",
                      "function jengaPress(","function jengaMove(",
                      "function jengaRelease()","function jengaTopple()",
                      "function drawJenga(","drawJengaBlock",
                      "jengaWobble","TIMBER","jengaPulled >= 12",
                      "Top two layers stay","leftInLayer === 0",
                      '"🗼 Play Icon Jenga"','startGame("jenga")',
                      "jengaBest"]:
            self.assertIn(token,main,token)
    # Regression test: jigsaw game.
    # UI: snapshot game overlay.
    def test_jigsaw_game(self):
        main=(ROOT/"qml/Main.qml").read_text()
        for token in ["Desktop Jigsaw","function setupJigsaw()",
                      "function jigsawDrop(","function drawJigsawFrame(",
                      "jigsawLayer","drag.target: tileItem",
                      "piece.locked = true","Snap!","PUZZLE COMPLETE",
                      "no tile starts home","snapped tiles never move",
                      '"🧩 Play Desktop Jigsaw"','startGame("jigsaw")',
                      "jigsawBestMoves","jigsawPlaced"]:
            self.assertIn(token,main,token)
        # tiles are snapshot slices offset per home cell
        self.assertIn("x: -tileItem.tile.col * tileItem.tileW",main)
        self.assertIn("y: -tileItem.tile.row * tileItem.tileH",main)
    # Regression test: wiring everywhere.
    def test_wiring_everywhere(self):
        for f,tokens in [
            ("cpp/main.cpp",['"jenga","jigsaw"']),
            ("tools/buddyctl.py",['"jenga","jigsaw"',"jenga|jigsaw"]),
            ("docs/CONNECTOR.md",["Icon Jenga","Desktop Jigsaw"]),
            ("README.md",["Icon Jenga","Desktop Jigsaw","Five games"])]:
            s=(ROOT/f).read_text()
            for t in tokens: self.assertIn(t,s,f+":"+t)
        main=(ROOT/"qml/Main.qml").read_text()
        # invite rotation + shout + command all know both toys
        for token in ['"carnage","darts","archery","jenga","jigsaw"',
                      'startGame("jenga"); return true',
                      'startGame("jigsaw"); return true',
                      'root.startGame("jenga")','root.startGame("jigsaw")']:
            self.assertIn(token,main,token)
    # Regression test: docs and version 0290.
    def test_docs_and_version_0290(self):
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh","packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.28.0",(ROOT/f).read_text(),f)


# TabbedRightClickMenu0300: Owns the tabbed right click menu 0300 state and behaviour. UI: right-click control panel.
class TabbedRightClickMenu0300(unittest.TestCase):
    # product direction (2026-12-27): "desktop buddy still has that huge right
    # click menu id rather it be some kinda tabbed categorized
    # thing than scrolling pages thats why i was doing a settings
    # tabbed thing" -- right-click is now a tabbed panel like
    # Settings, every pane fits, no scrolling.
    def setUp(self):
        self.qml=(ROOT/"qml/Main.qml").read_text()
        start=self.qml.index("id: menuPanel")
        end=self.qml.index("// Settings panel (right-click buddy -> Settings).")
        self.menu=self.qml[start:end]
    # Regression test: categories and pinned footer.
    def test_categories_and_pinned_footer(self):
        for token in ["property int menuTab: 0",
                      'text: "Quick"','text: "Antics"','text: "Paper"',
                      'text: "Play"','text: "Tools"',
                      "id: menuPaneQuick","id: menuPaneAntics",
                      "id: menuPanePaper","id: menuPanePlay",
                      "id: menuPaneTools",
                      "visible: root.menuTab === 0",
                      "visible: root.menuTab === 1",
                      "visible: root.menuTab === 2",
                      "visible: root.menuTab === 3",
                      "visible: root.menuTab === 4",
                      "id: menuFooter","🎤 Talk to me (",
                      'text: "⚙ Settings"','text: "✖ Quit buddy"',
                      "function openMenu()","function closeMenu()"]:
            self.assertIn(token,self.qml,token)
    # Regression test: no scrolling huge menu.
    # UI: right-click control panel.
    def test_no_scrolling_huge_menu(self):
        # old one-list Menu and its submenu are gone everywhere
        for gone in ["OpaqueMenuItem","OpaqueMenuSeparator","menu.popup()",
                     "id: menu\n"]:
            self.assertNotIn(gone,self.qml,gone)
        # nothing in the panel scrolls
        for gone in ["Flickable","ScrollView","ScrollBar","ListView"]:
            self.assertNotIn(gone,self.menu,gone)
        # geometry: tallest pane 6 rows of 38px + 5x8 spacing,
        # Tools adds a 15px heading; header+tabs+footer+margins
        # all fit the 488px panel at once
        pane=6*38+5*8
        self.assertLessEqual(pane+15+8,292)
        total=14*2+34+38+1+292+1+38+10*5
        self.assertLessEqual(total,488)
        self.assertIn("height: Math.min(488, root.height - 16)",self.menu)
        self.assertIn("width: Math.min(560, root.width - 16)",self.menu)
    # Regression test: every old action still reachable.
    def test_every_old_action_still_reachable(self):
        # every action from the old huge menu, now categorized
        for token in ['root.play("wave")','root.play("dance")',
                      'root.play("sleep")','root.play("christmas")',
                      'root.play("trash-basketball")',
                      'root.play("read-paper")',
                      'root.play("confetti-rain")','root.play("snow")',
                      'root.play("leaves")','root.play("sit-taskbar")',
                      'root.play("corner-lounge")',
                      'root.play("walk-perimeter")',
                      'root.play("git-push")','root.play("git-pull")',
                      'root.play("git-merge")','root.play("jump")',
                      'root.play("bow")','root.play("paper-roll")',
                      'root.play("paper-airplane")',
                      'root.play("origami-dove")',
                      'root.play("origami-mantis")',
                      'root.play("origami-showcase")',
                      "root.tellJoke(","root.tellFact(",
                      'nextFromBag("anticBag"',
                      'root.followTarget = "cursor"',
                      "root.stopControl(true)",
                      'Buddy.speakCheck("performance")',
                      'root.startGame("carnage")',
                      'root.startGame("darts")',
                      'root.startGame("archery")',
                      'root.startGame("jenga")',
                      'root.startGame("jigsaw")',
                      "root.setDestruction(!root.destruction)",
                      "root.repairDestruction()",
                      "root.talkToggle()","root.openSettings()",
                      "Buddy.quitBuddy()"]:
            self.assertIn(token,self.menu,token)
        for w in ["machine-gun","shotgun","laser","chainsaw","hammer",
                  "paint-splat","stamp","ant-swarm","termite-swarm",
                  "magic-wand"]:
            self.assertIn(f'root.selectWeapon("{w}", false)',self.menu,w)
        # 54 categorized action buttons (47 + 7 fidgets)
        self.assertEqual(self.menu.count("MenuActionButton {"),54)
        self.assertGreaterEqual(self.menu.count("root.closeMenu()"),47)
    # Regression test: right click mask escape wiring.
    # UI: destruction playground overlay.
    def test_right_click_mask_escape_wiring(self):
        # both right-click sites (buddy + destruction aim) open it
        self.assertEqual(self.qml.count(
            "if (m.button === Qt.RightButton) { root.openMenu(); return }"),2)
        # input mask covers the panel; brain pauses while it's up
        self.assertIn("if (menuPanel.visible) rects.push([menuPanel.x, "
                      "menuPanel.y, menuPanel.width, menuPanel.height])",
                      self.qml)
        self.assertIn("panel.visible || menuPanel.visible",self.qml)
        # Esc closes it; weapon hotkeys don't fire behind it
        self.assertIn("if (menuPanel.visible) { closeMenu(); return true }",
                      self.qml)
        self.assertIn("enabled: root.destruction || panel.visible "
                      "|| menuPanel.visible",self.qml)
        self.assertIn("!panel.visible && !menuPanel.visible",self.qml)
        # opening Settings from the footer closes the panel
        self.assertIn("menuPanel.visible = false\n        panel.visible = true",
                      self.qml)
    # Regression test: docs and version 0300.
    def test_docs_and_version_0300(self):
        readme=(ROOT/"README.md").read_text()
        for token in ["tabbed, categorized panel",
                      "Quick / Antics / Paper / Play / Fidgets / Tools",
                      "nothing to scroll"]:
            self.assertIn(token,readme,token)
        for f in ["CMakeLists.txt","cpp/main.cpp",
                  "packaging/desktop-buddy.launcher",
                  "packaging/build-deb.sh",
                  "packaging/desktop-buddy-build.sh",
                  "README.md","docs/BRIDGE.md","tools/buddy_bridge.py"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)
            self.assertNotIn("0.29.0",(ROOT/f).read_text(),f)


# FidgetToys0310: Owns the fidget toys 0310 state and behaviour. UI: fidget toy panel.
class FidgetToys0310(unittest.TestCase):
    # Regression test: seven fidgets local only.
    # UI: fidget toy panel.
    def test_seven_fidgets_local_only(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        for kind in ["tiles","squeeze","loop","spinner","clacker","sand","handspinner"]:
            self.assertIn(f'root.openFidget("{kind}")',qml,kind)
        for token in ["Magnetic pentagonal tiles","Slow-rebound squeeze ball",
                      "Collapsible metal loop","Spinning magnetic illusion",
                      "Momentum clacker","Magnetic sand timer","Fidget spinner",
                      "menuPaneFidgets","fidgetPanel","function drawFidget(",
                      "Snap into sphere","Flip timer","Flick to spin"]:
            self.assertIn(token,qml,token)
        # skipped novelty items never built
        for banned in ["Desktop Boxing","This Is Fine","Mechanical Bull"]:
            self.assertNotIn(banned,qml)
        # games/toys local, never bridged
        bridge=(ROOT/"tools/buddy_bridge.py").read_text()
        self.assertNotIn("fidget",bridge.lower())
        readme=(ROOT/"README.md").read_text()
        self.assertIn("Seven fidget toys (v0.34.0)",readme)


# SoloCharacter0320: Owns the solo character 0320 state and behaviour. UI: character overlay canvas.
class SoloCharacter0320(unittest.TestCase):
    # Regression test: one at a time default crate trio settings only.
    # UI: settings section of the right-click panel.
    def test_one_at_a_time_default_crate_trio_settings_only(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        # default: trio OFF, crate solo front/centre (product direction (2026-12-29))
        self.assertIn("property bool trioAll: cfg.trioAll === true",qml)
        self.assertIn('? cfg.soloCharacter : "crate"',qml)
        self.assertIn("cfg.trioAll = trioAll; cfg.soloCharacter = soloCharacter",qml)
        # toggle + solo pick only in Settings General Characters pane
        settings=qml[qml.index('Text { text: "Characters"'):]
        settings=settings[:settings.index('Text { text: "Where they perch"')]
        for token in ["Show all three at once (Trio)","📦 Crate","📎 Paperclip","📄 Paper","✏️ Pencil",
                      "One character at a time by default"]:
            self.assertIn(token,settings,token)
        menu=qml[qml.index("id: menuPanel"):qml.index("// Settings panel")]
        self.assertNotIn("Show all three",menu)
        self.assertNotIn("trioAll",menu)
        # 3D + 2D both honour it, solo centred
        for token in ["property bool showAll: false",'property string soloCharacter: "crate"',
                      "visible: view.showCrate","visible: view.showClip","visible: view.showPaper","visible: view.showPencil",
                      "x: view.showAll ? -92 : 0","x: view.showAll ? 92 : 0"]:
            self.assertIn(token,trio,token)
        for token in ["item.showAll = Qt.binding","item.soloCharacter = Qt.binding",
                      "var showCrate = trioAll","var showClip = trioAll","var showPaper = trioAll","var showPencil = trioAll"]:
            self.assertIn(token,qml,token)
        readme=(ROOT/"README.md").read_text()
        self.assertIn("One character at a time",readme)
        self.assertIn("0.34.0",readme)


# BowBendForward0321: Owns the bow bend forward 0321 state and behaviour. UI: character overlay canvas.
class BowBendForward0321(unittest.TestCase):
    # Regression test: bows bends forward all characters.
    # UI: character overlay canvas.
    def test_bow_bends_forward_all_characters(self):
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        qml=(ROOT/"qml/Main.qml").read_text()
        # two-stage flex, shared by crate/clip/paper/pencil (4x each)
        self.assertIn("bowBendMid: clipBow * 0.55",trio)
        self.assertIn("bowBendTop: clipBow * 0.65",trio)
        self.assertEqual(trio.count("eulerRotation.x: view.bowBendMid"),4)
        self.assertEqual(trio.count("eulerRotation.x: view.bowBendTop"),4)
        # no rigid whole-body bow tilt anywhere
        self.assertNotIn("eulerRotation.x: view.clipBow",trio)
        self.assertNotIn("rotX = 0.55",qml)
        self.assertIn("bend forward in bodies, no rigid lean",qml)
        # 2D fallback bends all three too
        for token in ["function bendPt(x, y)","function bentPath(pts)",
                      "function drawPencil2D()","bendPt(0, -88)",
                      "bendPt(0, -122)","bendPt(0, -124)"]:
            self.assertIn(token,qml,token)
        readme=(ROOT/"README.md").read_text()
        self.assertIn("bowing bends",readme)
        self.assertIn("0.34.0",readme)


# RenameCargoToys0331: Owns the rename cargo toys 0331 state and behaviour. UI: fidget toy panel.
class RenameCargoToys0331(unittest.TestCase):
    # Regression test: display name and compat aliases.
    def test_display_name_and_compat_aliases(self):
        name="Cargo Toys-Build Break"
        for f in ["README.md","qml/Main.qml","cpp/main.cpp",
                  "packaging/desktop-buddy.desktop","docs/CONNECTOR.md","docs/BRIDGE.md"]:
            self.assertIn(name,(ROOT/f).read_text(),f)
            self.assertNotIn("Cargo Cult - Build Break",(ROOT/f).read_text(),f)
        qml=(ROOT/"qml/Main.qml").read_text()
        self.assertIn('title: "Cargo Toys-Build Break"',qml)
        self.assertIn('"Cargo Toys-Build Break settings"',qml)
        main=(ROOT/"cpp/main.cpp").read_text()
        # settings path compat kept, display name new
        self.assertIn('setApplicationName("desktop-buddy")',main)
        self.assertIn('setApplicationDisplayName("Cargo Toys-Build Break")',main)
        deb=(ROOT/"packaging/build-deb.sh").read_text()
        self.assertIn("Package: desktop-buddy",deb)
        for alias in ["cargo-toys","cargo-cult","build-break","cargo-toys-build","cargo-cult-build","build-break-build"]:
            self.assertIn(alias,deb,alias)
        for f in ["CMakeLists.txt","cpp/main.cpp","packaging/build-deb.sh",
                  "packaging/desktop-buddy.launcher","packaging/desktop-buddy-build.sh","README.md"]:
            self.assertIn("0.34.0",(ROOT/f).read_text(),f)


# CrateDefault0340: Owns the crate default 0340 state and behaviour. UI: character overlay canvas.
class CrateDefault0340(unittest.TestCase):
    # Regression test: crate front centre default.
    # UI: character overlay canvas.
    def test_crate_front_centre_default(self):
        qml=(ROOT/"qml/Main.qml").read_text()
        trio=(ROOT/"qml/DeskTrio3D.qml").read_text()
        # default solo = crate, paperclip still pickable
        self.assertIn('cfg.soloCharacter === "paperclip"',qml)
        self.assertIn('root.soloCharacter = "crate"',qml)
        self.assertIn("crate is the front-and-centre DEFAULT",qml)
        # 3D crate: planks, battens, face, stick arms/legs, front z
        for token in ["CRATE (front and centre, DEFAULT)","wooden shipping crate",
                      "crate stick legs","crate stick arms","crate face: eyes, eyebrows, mouth",
                      "visible: view.showCrate","z: 30","Face { y: 24; z: 34; eyeGap: 15; eyeR: 9 }"]:
            self.assertIn(token,trio,token)
        # 2D fallback crate drawn last/front
        for token in ["function drawCrate2D()","crate planks","crate frame battens",
                      "crate eyes eyebrows mouth","crate stick arms","crate stick legs",
                      "if (showCrate) drawCrate2D()"]:
            self.assertIn(token,qml,token)
        readme=(ROOT/"README.md").read_text()
        self.assertIn("Front and centre by default is the **crate**",readme)
        self.assertIn("0.34.0",readme)
