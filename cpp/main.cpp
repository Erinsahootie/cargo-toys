// Cargo Toys-Build Break — Qt6 host: transparent overlay window, local control
// API (the companion agents hook-in), voice (TTS/STT, local only), settings.
// Copyright (C) 2026 Swirlbase Software and contributors
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Security: control API binds 127.0.0.1 ONLY and requires a bearer token
// generated into ~/.config/desktop-buddy/token (0600). Never expose it.

// ------------------------------------------------------------
// Purpose: Qt host — overlay window, settings storage, voice input and
// output, the localhost companion API, and desktop queries.
// UI links: exposes the Buddy context property to qml/Main.qml; the
// right-click panel and settings section call these methods.

#include <QApplication>
#include <QClipboard>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlComponent>
#include <QQuickWindow>
#include <QCursor>
#include <QImage>
#include <QPainter>
#include <QLinearGradient>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStorageInfo>
#include <QSysInfo>
#include <QThread>
#include <QNetworkInterface>
#include <algorithm>
#include <cmath>
#include <QRegion>
#include <QScreen>
#include <QSGRendererInterface>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QSettings>
#include <QSurfaceFormat>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <cstdio>
#ifdef HAVE_QT_DBUS
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDBusArgument>
#include <QDBusMetaType>
#endif
#include <cstring>

#ifdef HAVE_LAYER_SHELL
#include <LayerShellQt/window.h>
#endif

static const char *VERSION = "0.34.0";
static const int API_PORT = 18765;

// Returns the configuration directory.
// UI: settings section of the right-click panel.
static QString configDir() {
    QString d = qEnvironmentVariable("XDG_CONFIG_HOME",
        QDir::homePath() + "/.config") + "/desktop-buddy";
    QDir().mkpath(d);
    return d;
}
// Returns the which.
static QString which(const QStringList &names) {
    for (const QString &n : names) {
        QString p = QStandardPaths::findExecutable(n);
        if (!p.isEmpty()) return p;
    }
    return QString();
}

#ifdef HAVE_QT_DBUS
// a(sa{sv}) for portal BindShortcuts
struct PortalShortcut { QString id; QVariantMap options; };
inline QDBusArgument &operator<<(QDBusArgument &arg, const PortalShortcut &sc) {
    arg.beginStructure(); arg << sc.id << sc.options; arg.endStructure();
    return arg;
}
inline const QDBusArgument &operator>>(const QDBusArgument &arg, PortalShortcut &sc) {
    arg.beginStructure(); arg >> sc.id >> sc.options; arg.endStructure();
    return arg;
}
Q_DECLARE_METATYPE(PortalShortcut)
Q_DECLARE_METATYPE(QList<PortalShortcut>)
#endif

class BuddyBackend : public QObject {
    Q_OBJECT
public:
    // Constructs the companion backend object and wires its signals and state.
    // UI: character overlay canvas.
    explicit BuddyBackend(QObject *parent = nullptr) : QObject(parent) {
        loadToken();
        loadSettings();
        loadCustomAnimations();
        startApi();
        // Global mic shortcut (portal best-effort; KDE fallback is
        // written only when the product owner clicks Apply in Settings).
        QTimer::singleShot(600, this, [this]() { registerMicShortcut(false); });
    }
    // Sets the window.
    void setWindow(QQuickWindow *w) {
        m_window = w;
        // QML timers can send the first input region before the
        // window exists (engine.load runs before setWindow). That
        // region is kept pending and applied here -- dropping it
        // left him unclickable once QML started caching masks.
        if (m_window && !m_lastRegion.isEmpty()) {
            QString pending = m_lastRegion; m_lastRegion.clear();
            setInputRegion(pending, true);
        }
    }

signals:
    // command: say/animate/emote/move/state JSON for QML
    // UI: companion API state shown in the right-click panel.
    void command(const QString &json);
    // Handles transcript.
    // UI: talk controls and speech bubble.
    void transcript(const QString &text);
    // Handles the voice status notification.
    // UI: talk controls and speech bubble.
    void voiceStatus(const QString &text);
    // Signal emitted when the listening state changes.
    // UI: talk controls and speech bubble.
    void listeningChanged(bool listening);
    // Signal emitted when the shortcut status state changes.
    // UI: talk controls and speech bubble.
    void shortcutStatusChanged(const QString &status);
    // Snapshots the ready.
    // UI: snapshot game overlay.
    void snapshotReady(const QString &json);

public:
    // Returns the version.
    Q_INVOKABLE QString version() { return VERSION; }
    // Returns the settings as JSON.
    // UI: settings section of the right-click panel.
    Q_INVOKABLE QString settingsJson() {
        return QString::fromUtf8(QJsonDocument(m_settings).toJson(QJsonDocument::Compact));
    }
    // Saves the settings text through the core and reports success.
    // UI: settings section of the right-click panel.
    Q_INVOKABLE void saveSettings(const QString &json) {
        QJsonObject o = QJsonDocument::fromJson(json.toUtf8()).object();
        QString oldCombo = m_settings.value("micShortcut").toString();
        for (auto it = o.begin(); it != o.end(); ++it) m_settings[it.key()] = it.value();
        QFile f(configDir() + "/settings.json");
        if (f.open(QIODevice::WriteOnly)) f.write(QJsonDocument(m_settings).toJson());
        if (m_settings.value("micShortcut").toString() != oldCombo)
            registerMicShortcut(false);
    }
    // Returns the custom animations as JSON.
    // UI: character overlay canvas.
    Q_INVOKABLE QString customAnimationsJson() {
        QJsonArray a;
        for (auto it = m_custom.begin(); it != m_custom.end(); ++it)
            a.append(QJsonObject{{"name", it.key()},
                {"character", it.value().value("character").toString()},
                {"description", it.value().value("description").toString()}});
        return QString::fromUtf8(QJsonDocument(a).toJson(QJsonDocument::Compact));
    }
    // Returns the GPU information.
    Q_INVOKABLE QString gpuInfo() {
        return m_gpuInfo.isEmpty()
            ? QString("GPU: probing… (OpenGL, adapter logged at startup)")
            : "GPU: " + m_gpuInfo;
    }
    // Logs the render.
    Q_INVOKABLE void logRender(const QString &msg) {
        std::fprintf(stderr, "desktop-buddy: %s\n", qPrintable(msg));
        if (msg.contains("FALLBACK")) m_gpuInfo = "2D FALLBACK — " + msg;
    }
    // Sets the GPU information.
    void setGpuInfo(const QString &info) { m_gpuInfo = info; }
    // Returns the API information.
    // UI: companion API state shown in the right-click panel.
    Q_INVOKABLE QString apiInfo() {
        return QString("http://127.0.0.1:%1  token file: %2/token")
            .arg(API_PORT).arg(configDir());
    }
    // QML feeds live state + an event ring so an AI connector can
    // see where he is / what he is doing and poll what happened.
    // UI: companion API state shown in the right-click panel.
    Q_INVOKABLE void reportState(const QString &json) {
        QJsonObject o = QJsonDocument::fromJson(json.toUtf8()).object();
        if (!o.isEmpty()) m_state = o;
    }
    // Reports the event.
    // UI: companion API state shown in the right-click panel.
    Q_INVOKABLE void reportEvent(const QString &json) {
        QJsonObject o = QJsonDocument::fromJson(json.toUtf8()).object();
        addEvent(o.value("type").toString("event"),
                 o.value("detail").toString(), o);
    }
    // Adds the event.
    // UI: companion API state shown in the right-click panel.
    void addEvent(const QString &type, const QString &detail,
                  const QJsonObject &extra = {}) {
        QJsonObject e = extra;
        e["seq"] = ++m_eventSeq;
        e["type"] = type; e["detail"] = detail;
        e["at"] = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
        m_events.append(e);
        while (m_events.size() > 200) m_events.removeFirst();
    }

    // Kokoro-82M (Apache-2.0 weights, kokoro-onnx MIT): the product owner's new
    // primary voice software. Much more natural than espeak/piper,
    // CPU-only ONNX, int8 model ~114MB + voices ~28MB, installed by
    // desktop-buddy-install-voice into ~/.local/share/desktop-buddy/.
    QString kokoroPython() {
        for (const QString &c : {QDir::homePath() + "/.local/share/desktop-buddy/kokoro-venv/bin/python",
                QDir::homePath() + "/.local/share/pipx/venvs/kokoro-onnx/bin/python"})
            if (QFileInfo(c).isExecutable()) return c;
        return QString();
    }
    // Returns the kokoro model.
    QString kokoroModel() {
        for (const QString &c : {QDir::homePath() + "/.local/share/desktop-buddy/kokoro/kokoro-v1.0.int8.onnx",
                QDir::homePath() + "/.local/share/desktop-buddy/kokoro/kokoro-v1.0.onnx",
                configDir() + "/kokoro/kokoro-v1.0.int8.onnx"})
            if (QFile::exists(c)) return c;
        return QString();
    }
    // Returns the kokoro voices.
    // UI: talk controls and speech bubble.
    QString kokoroVoices() {
        for (const QString &c : {QDir::homePath() + "/.local/share/desktop-buddy/kokoro/voices-v1.0.bin",
                configDir() + "/kokoro/voices-v1.0.bin"})
            if (QFile::exists(c)) return c;
        return QString();
    }
    // Returns the kokoro script.
    // UI: character overlay canvas.
    QString kokoroScript() {
        for (const QString &c : {QString("/usr/lib/desktop-buddy/kokoro_say.py"),
                QString("/usr/share/desktop-buddy/src/tools/kokoro_say.py"),
                QCoreApplication::applicationDirPath() + "/../tools/kokoro_say.py",
                QDir::currentPath() + "/tools/kokoro_say.py"})
            if (QFile::exists(c)) return c;
        return QString();
    }
    // Returns whether the natural voice engine is ready.
    bool kokoroReady() {
        return !kokoroPython().isEmpty() && !kokoroModel().isEmpty()
            && !kokoroVoices().isEmpty() && !kokoroScript().isEmpty();
    }
    // Returns the rhvoice exe.
    // UI: talk controls and speech bubble.
    QString rhvoiceExe() { return which({"RHVoice-test", "rhvoice-test"}); }
    // Piper voices auto-discovered (product direction: he sounded awful on the
    // espeak default). Drop a free .onnx voice in any of these and it
    // is picked up + listed in Settings, no settings.json editing:
    //   ~/.local/share/desktop-buddy/voices/
    //   ~/.local/share/piper-voices/  ~/.config/desktop-buddy/voices/
    //   /usr/share/piper-voices/
    QStringList piperModels() {
        QStringList dirs{configDir() + "/voices",
            QDir::homePath() + "/.local/share/desktop-buddy/voices",
            QDir::homePath() + "/.local/share/piper-voices",
            "/usr/share/piper-voices"};
        QStringList out;
        QString chosen = m_settings.value("piperModel").toString();
        if (!chosen.isEmpty() && QFile::exists(chosen)) out << chosen;
        for (const QString &d : dirs) {
            QDir dir(d);
            for (const QString &f : dir.entryList({"*.onnx"}, QDir::Files, QDir::Name)) {
                QString full = dir.filePath(f);
                if (!out.contains(full)) out << full;
            }
        }
        // Prefer warm natural male voices for Dr, then any English.
        auto rank = [](const QString &m) {
            QString n = QFileInfo(m).fileName().toLower();
            const char *pref[] = {"bryce", "joe", "john", "ryan", "danny",
                                  "norman", "alan", "kusal", "en_us", "en_gb", "en_"};
            for (int i = 0; i < 11; ++i) if (n.contains(pref[i])) return i;
            return 99;
        };
        std::sort(out.begin(), out.end(),
                  [&](const QString &a, const QString &b) { return rank(a) < rank(b); });
        if (!chosen.isEmpty() && out.contains(chosen)) {
            out.removeAll(chosen); out.prepend(chosen);
        }
        return out;
    }
    // Piper engine: PATH, pipx, or our own one-command installer venv
    // (desktop-buddy-install-voice). Debian apt "piper" is a mouse app.
    QString piperExe() {
        QString p = which({"piper"});
        if (!p.isEmpty()) return p;
        for (const QString &c : {QDir::homePath() + "/.local/bin/piper",
                QDir::homePath() + "/.local/share/desktop-buddy/piper-venv/bin/piper",
                QDir::homePath() + "/.local/share/pipx/venvs/piper-tts/bin/piper"})
            if (QFileInfo(c).isExecutable()) return c;
        return QString();
    }
    // Copies the text.
    Q_INVOKABLE void copyText(const QString &text) {
        if (QClipboard *cb = QGuiApplication::clipboard()) cb->setText(text);
    }
    // Pied-style one-click natural voice (product direction): Settings buttons run
    // desktop-buddy-install-voice in a real terminal so she sees the
    // download progress and the COMPLETED SUCCESS!!! verdict, instead
    // of a silent background download. Mode is allowlisted here —
    // QML can never turn this into an arbitrary command.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE QString installVoice(const QString &mode) {
        QString arg;
        if (mode == "kokoro") arg = "kokoro";
        else if (mode == "piper") arg = "piper";
        else if (mode == "preview") arg = "preview";
        else return "Unknown voice install mode: " + mode;
        QString installer = which({"desktop-buddy-install-voice"});
        if (installer.isEmpty()
            && QFileInfo("/usr/bin/desktop-buddy-install-voice").isExecutable())
            installer = "/usr/bin/desktop-buddy-install-voice";
        if (installer.isEmpty())
            return "Installer not found — reinstall the buddy deb, or run "
                   "desktop-buddy-install-voice in a terminal.";
        QString script = installer + " " + arg
            + "; echo; read -r -p 'Press Enter to close...' _";
        QString term = which({"konsole", "gnome-terminal",
                              "xfce4-terminal", "xterm"});
        if (term.isEmpty()) {
            copyText(installer + " " + arg);
            return "No terminal found — command copied, paste it in a terminal: "
                   + installer + " " + arg;
        }
        QStringList args;
        if (term.endsWith("gnome-terminal")) args = {"--", "bash", "-lc", script};
        else args = {"-e", "bash", "-lc", script};
        if (!QProcess::startDetached(term, args))
            return "Could not open " + term + " — run in a terminal: "
                   + installer + " " + arg;
        return arg == "preview"
            ? "Previewing natural voices in a terminal window…"
            : "Installing natural voice in a terminal window — watch it "
              "finish, then restart me and Test voice.";
    }
    // Returns the voice choices.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE QStringList voiceChoices() {
        QStringList out;
        QString kSuffix = kokoroReady() ? "" : " (run desktop-buddy-install-voice)";
        out << "kokoro:am_michael (natural)" + kSuffix
            << "kokoro:bm_george (British Dr)" + kSuffix
            << "kokoro:am_adam" + kSuffix << "kokoro:am_onyx" + kSuffix
            << "kokoro:af_heart" + kSuffix << "kokoro:bf_emma" + kSuffix;
        for (const QString &m : piperModels())
            out << "piper:" + QFileInfo(m).completeBaseName();
        // Pied-style catalogue: downloadable Piper voices are listed
        // before download too, labelled with how to get them. Picking
        // one before it is downloaded falls back honestly (never
        // silent) until desktop-buddy-install-voice piper fetches it.
        for (const QString &v : {"en_US-ryan-medium", "en_US-joe-medium",
                                 "en_GB-alan-medium", "en_US-amy-medium",
                                 "en_US-lessac-medium"}) {
            bool have = false;
            for (const QString &m : piperModels())
                if (QFileInfo(m).completeBaseName() == v) have = true;
            if (!have)
                out << "piper:" + v
                    + " (download: desktop-buddy-install-voice piper " + v + ")";
        }
        out << "rhvoice:bdl (male, apt)" << "rhvoice:slt (female, apt)"
            << "rhvoice:clb (female, apt)"
            << "espeak:en-us+m1 (robotic fallback)" << "espeak:en+m1"
            << "espeak:en-us" << "espeak:en-us+m3 (rough)"
            << "espeak:en+f3 (bright)"
            << "speech-dispatcher:default" << "speech-dispatcher:male1"
            << "speech-dispatcher:female1";
        return out;
    }
    // Returns the voice information.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE QString voiceInfo() {
        QString stt = sttEngine();
        QString rec = which({"pw-record", "arecord", "sox"});
        QStringList models = piperModels();
        double rate = m_settings.value("voiceRate").toDouble(1.08);
        int pitch = m_settings.value("voicePitch").toInt(2);
        QString speaking;
        if (kokoroReady())
            speaking = "Kokoro natural voice am_michael (Apache-2.0, local CPU)";
        else if (!piperExe().isEmpty() && !models.isEmpty())
            speaking = "piper natural voice " + QFileInfo(models.first()).completeBaseName()
                + " — Kokoro not installed yet: run desktop-buddy-install-voice";
        else if (!rhvoiceExe().isEmpty())
            speaking = "RHVoice bdl (apt voice, better than espeak) — "
                       "Kokoro not installed yet: run desktop-buddy-install-voice";
        else if (!which({"espeak-ng", "espeak"}).isEmpty())
            speaking = QString("espeak-ng en-us+m1 @%1 wpm pitch %2 — ROBOTIC FALLBACK, "
                               "no Kokoro voice yet: run desktop-buddy-install-voice")
                           .arg(qBound(90, int(165 * rate), 240)).arg(qBound(0, 50 + pitch, 99));
        else if (!which({"spd-say"}).isEmpty())
            speaking = "speech-dispatcher (usually espeak underneath — robotic fallback)";
        else
            speaking = "none — run desktop-buddy-install-voice (Kokoro)";
        return QString("Speaking with: %1 | STT: %2 | mic recorder: %3")
            .arg(speaking,
                 stt.isEmpty() ? "none (install whisper.cpp or vosk)" : stt,
                 rec.isEmpty() ? "none (install pipewire-utils or alsa-utils)" : rec);
    }
    // Speak locally, natural first. The product owner 0.9.2: "even more robotic
    // and slower" — that tuning (147 wpm, pitch 30, word gap 7,
    // rough m3 variant) was the problem. Now faster + natural pitch:
    // espeak en-us+m1 ~178 wpm, pitch 52, gap 2. Still synthetic;
    // piper (desktop-buddy-install-voice) is the real fix.
    // voiceEngine setting can force piper/espeak/speech-dispatcher.
    // No cloud, ever.
    Q_INVOKABLE bool speak(const QString &text) {
        if (!m_settings.value("voiceEnabled").toBool(true) || text.trimmed().isEmpty())
            return false;
        stopProc(m_tts);
        double rate = qBound(0.6, m_settings.value("voiceRate").toDouble(1.08), 1.4);
        int pitch = qBound(-50, m_settings.value("voicePitch").toInt(2), 50);
        QString engine = m_settings.value("voiceEngine").toString("auto");
        QString voice = m_settings.value("ttsVoice").toString();
        // Explicit picker prefix wins; else voiceEngine; else auto:
        // Kokoro -> piper -> RHVoice -> espeak -> speech-dispatcher.
        QString want = engine;
        for (const QString &e : {"kokoro", "piper", "rhvoice", "espeak", "speech-dispatcher"})
            if (voice.startsWith(e + ":")) want = e;
        if (want == "kokoro" && !kokoroReady()) {
            emit voiceStatus("Kokoro not installed yet — run desktop-buddy-install-voice; using fallback voice");
            want = "auto";
        }
        if (want == "piper" && (piperExe().isEmpty() || piperModels().isEmpty())) {
            emit voiceStatus("Piper voice not downloaded yet — run desktop-buddy-install-voice piper; using fallback voice");
            want = "auto";
        }
        // --- Kokoro: primary natural voice (the product owner asked for different
        // voice software; espeak robotic, piper install friction) ---
        if ((want == "auto" || want == "kokoro") && kokoroReady()) {
            QString kv = "am_michael";
            if (voice.startsWith("kokoro:"))
                kv = voice.mid(7).split(' ').first();
            if (!QRegularExpression("^[ab][fm]_[a-z]+$").match(kv).hasMatch())
                kv = "am_michael";
            QString wav = QDir::tempPath() + "/desktop-buddy-tts.wav";
            m_tts = new QProcess(this);
            connect(m_tts, &QProcess::finished, this,
                    [this, wav](int code, QProcess::ExitStatus) {
                if (code != 0) {
                    emit voiceStatus("Kokoro failed — check desktop-buddy-install-voice");
                    return;
                }
                QString player = which({"pw-play", "aplay", "paplay"});
                if (!player.isEmpty()) QProcess::startDetached(player, {wav});
            });
            std::fprintf(stderr, "desktop-buddy: speaking with kokoro %s speed %.2f\n",
                         qPrintable(kv), rate);
            m_tts->start(kokoroPython(), {kokoroScript(), "--model", kokoroModel(),
                "--voices", kokoroVoices(), "--voice", kv,
                "--speed", QString::number(rate, 'f', 2), "--output", wav});
            m_tts->write(text.toUtf8());
            m_tts->closeWriteChannel();
            return true;
        }
        // --- piper: retained if already installed ---
        QString piper = piperExe();
        QStringList models = piperModels();
        if ((want == "auto" || want == "piper")
            && !piper.isEmpty() && !models.isEmpty()) {
            QString model = models.first();
            if (voice.startsWith("piper:"))
                for (const QString &m : models)
                    if (QFileInfo(m).completeBaseName()
                        == voice.mid(6).split(' ').first()) model = m;
            QString wav = QDir::tempPath() + "/desktop-buddy-tts.wav";
            m_tts = new QProcess(this);
            connect(m_tts, &QProcess::finished, this, [this, wav](int, QProcess::ExitStatus) {
                QString player = which({"pw-play", "aplay", "paplay"});
                if (!player.isEmpty()) QProcess::startDetached(player, {wav});
            });
            std::fprintf(stderr, "desktop-buddy: speaking with piper %s rate %.2f\n",
                         qPrintable(QFileInfo(model).completeBaseName()), rate);
            m_tts->start(piper, {"--model", model, "--output_file", wav,
                "--length-scale", QString::number(1.0 / rate, 'f', 2),
                "--sentence-silence", "0.12", "--noise-scale", "0.667",
                "--noise-w", "0.8"});
            m_tts->write(text.toUtf8());
            m_tts->closeWriteChannel();
            return true;
        }
        // --- RHVoice: apt-installable, recorded-voice based, far less
        // robotic than espeak, instant. sudo apt install rhvoice rhvoice-english
        QString rh = rhvoiceExe();
        if ((want == "auto" || want == "rhvoice") && !rh.isEmpty()) {
            QString v = "bdl";
            if (voice.startsWith("rhvoice:")) v = voice.mid(8).split(' ').first();
            int rhRate = qBound(50, int(rate * 100), 200);
            int rhPitch = qBound(50, 100 + pitch * 2, 200);
            std::fprintf(stderr, "desktop-buddy: speaking with rhvoice %s rate %d pitch %d\n",
                         qPrintable(v), rhRate, rhPitch);
            m_tts = new QProcess(this);
            m_tts->start(rh, {"-p", v, "-r", QString::number(rhRate),
                              "-t", QString::number(rhPitch)});
            m_tts->write(text.toUtf8());
            m_tts->closeWriteChannel();
            return true;
        }
        // --- espeak-ng fallback: faster, natural pitch, tiny gap.
        // (0.9.2 slow/low/gappy/rough was worse — the product owner said so.) ---
        QString es = which({"espeak-ng", "espeak"});
        if ((want == "auto" || want == "espeak") && !es.isEmpty()) {
            QString v = "en-us+m1";
            if (voice.startsWith("espeak:")) v = voice.mid(7).split(' ').first();
            else if (!voice.isEmpty() && !voice.contains(':')) v = voice;
            int wpm = qBound(90, int(165 * rate), 240);
            int esPitch = qBound(0, 50 + pitch, 99); // natural pitch, not dropped
            std::fprintf(stderr, "desktop-buddy: speaking with espeak %s @%d wpm pitch %d (robotic fallback)\n",
                         qPrintable(v), wpm, esPitch);
            m_tts = new QProcess(this);
            m_tts->start(es, {"-v", v, "-s", QString::number(wpm),
                              "-p", QString::number(esPitch),
                              "-a", "180", "-g", "2", "--", text});
            return true;
        }
        // --- speech-dispatcher, rate/pitch applied ---
        QString spd = which({"spd-say"});
        if ((want == "auto" || want == "speech-dispatcher") && !spd.isEmpty()) {
            QStringList args;
            QString t = voice.startsWith("speech-dispatcher:") ? voice.mid(18) : voice;
            if (!t.isEmpty() && t != "default") args << "-t" << t;
            args << "-r" << QString::number(qBound(-100, int((rate - 1.0) * 120), 100))
                 << "-p" << QString::number(qBound(-100, pitch * 2, 100))
                 << "--" << text;
            m_tts = new QProcess(this); m_tts->start(spd, args); return true;
        }
        emit voiceStatus("No TTS found: run desktop-buddy-install-voice (Kokoro) in a terminal");
        return false;
    }
    // Push-to-talk mic (product direction): click him, right-click -> Talk, the
    // global key combo (Settings, default Ctrl+Alt+M), or buddyctl talk.
    // Hold mode: press starts, release stops (portal Activated/
    // Deactivated). Toggle mode: press starts, press again stops.
    // KDE custom-shortcut fallback only delivers presses, so there a
    // press toggles even in hold mode (auto-stop at micSeconds) —
    // Settings says so honestly. Local STT -> transcript + inbox.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE bool listening() { return m_listening; }
    // Listens the requested item.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE bool listen(int seconds) { return startListening(seconds); }
    // Starts the listening.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE bool startListening(int seconds = 0) {
        if (m_listening) return true;
        if (!m_settings.value("micEnabled").toBool(true)) {
            emit voiceStatus("Mic is off in Settings (right-click buddy)");
            return false;
        }
        QString rec = which({"pw-record", "arecord", "sox"});
        QString stt = sttEngine();
        if (rec.isEmpty() || stt.isEmpty()) {
            emit voiceStatus("Mic/STT not set up: " + voiceInfo());
            return false;
        }
        if (seconds <= 0) seconds = m_settings.value("micSeconds").toInt(5);
        m_micWav = QDir::tempPath() + "/desktop-buddy-mic.wav";
        m_micStt = stt;
        stopProc(m_rec);
        m_rec = new QProcess(this);
        QStringList args;
        if (rec.endsWith("pw-record")) args = {"--rate", "16000", "--channels", "1", m_micWav};
        else if (rec.endsWith("arecord")) args = {"-q", "-f", "S16_LE", "-r", "16000", "-c", "1", m_micWav};
        else args = {"-d", "-r", "16000", "-c", "1", m_micWav}; // sox rec-style
        m_rec->start(rec, args);
        m_listening = true;
        emit listeningChanged(true);
        emit voiceStatus(m_settings.value("micMode").toString("toggle") == "hold"
            ? "Listening… release the keys to send" : "Listening… press again to send");
        emit command(QString::fromUtf8(QJsonDocument(QJsonObject{
            {"type","animate"},{"animation","listen"}}).toJson(QJsonDocument::Compact)));
        if (!m_micTimer) {
            m_micTimer = new QTimer(this); m_micTimer->setSingleShot(true);
            connect(m_micTimer, &QTimer::timeout, this, [this]() { stopListening(); });
        }
        m_micTimer->start(qBound(1, seconds, 30) * 1000);
        return true;
    }
    // Stops the listening.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE bool stopListening() {
        if (!m_listening) return false;
        m_listening = false;
        if (m_micTimer) m_micTimer->stop();
        // Give the recorder a beat to flush the wav before killing it.
        QProcess *rec = m_rec; m_rec = nullptr;
        if (rec) { rec->terminate(); rec->waitForFinished(400); rec->deleteLater(); }
        emit listeningChanged(false);
        transcribe(m_micWav, m_micStt);
        return true;
    }
    // Toggles the listening.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE bool toggleListening() {
        return m_listening ? stopListening() : startListening(0);
    }
    // Shortcut press/release from portal, KDE fallback, or in-app keys.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE void micShortcutPressed() {
        if (m_settings.value("micMode").toString("toggle") == "hold")
            startListening(0);
        else
            toggleListening();
    }
    // Handles the microphone shortcut released notification.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE void micShortcutReleased() {
        if (m_settings.value("micMode").toString("toggle") == "hold")
            stopListening();
    }
    // Returns the shortcut information.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE QString shortcutInfo() { return m_shortcutStatus; }
    // Register the global combo. Portal first (KDE Wayland); with
    // writeKdeFallback, also write the KDE custom shortcut (desktop
    // action running `buddyctl talk toggle` + kglobalshortcutsrc entry)
    // which works on KDE X11/Wayland but only delivers presses.
    // UI: talk controls and speech bubble.
    Q_INVOKABLE QString registerMicShortcut(bool writeKdeFallback) {
        QString combo = m_settings.value("micShortcut").toString("Ctrl+Alt+M");
        QStringList notes;
        if (combo.isEmpty() || combo == "None") {
            setShortcutStatus("Mic shortcut: none set. Right-click buddy -> Settings to capture a key combo.");
            return m_shortcutStatus;
        }
        bool portal = registerPortalShortcut(combo);
        notes << (portal ? "portal GlobalShortcuts requested for " + combo
                         : "portal GlobalShortcuts unavailable here");
        if (writeKdeFallback)
            notes << writeKdeShortcut(combo);
        else if (!portal)
            notes << "click Apply global shortcut in Settings for the KDE fallback";
        setShortcutStatus("Mic shortcut " + combo + " (" +
            m_settings.value("micMode").toString("toggle") + "): " + notes.join("; ") + ".");
        return m_shortcutStatus;
    }
    // Sets shortcut status.
    // UI: talk controls and speech bubble.
    void setShortcutStatus(const QString &status) {
        m_shortcutStatus = status;
        std::fprintf(stderr, "desktop-buddy: %s\n", qPrintable(status));
        emit shortcutStatusChanged(status);
    }
    // Portal trigger syntax: CTRL+ALT+m / SUPER+b / CTRL+SHIFT+space
    static QString portalTrigger(const QString &combo) {
        QStringList out;
        for (QString part : combo.split('+')) {
            part = part.trimmed();
            QString low = part.toLower();
            if (low == "ctrl" || low == "control") out << "CTRL";
            else if (low == "alt") out << "ALT";
            else if (low == "shift") out << "SHIFT";
            else if (low == "super" || low == "meta" || low == "win") out << "SUPER";
            else if (part.size() == 1) out << low;
            else out << low;
        }
        return out.join('+');
    }
    // Registers the portal shortcut.
    // UI: talk controls and speech bubble.
    bool registerPortalShortcut(const QString &combo) {
#ifdef HAVE_QT_DBUS
        QDBusConnection bus = QDBusConnection::sessionBus();
        if (!bus.isConnected()) return false;
        QDBusInterface portal("org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.GlobalShortcuts", bus);
        if (!portal.isValid()) return false;
        // Activated/Deactivated give real hold-to-talk press+release.
        if (!m_portalConnected) {
            m_portalConnected = true;
            bus.connect("org.freedesktop.portal.Desktop",
                "/org/freedesktop/portal/desktop",
                "org.freedesktop.portal.GlobalShortcuts", "Activated",
                this, SLOT(onPortalActivated(QDBusObjectPath,QString,qulonglong,QVariantMap)));
            bus.connect("org.freedesktop.portal.Desktop",
                "/org/freedesktop/portal/desktop",
                "org.freedesktop.portal.GlobalShortcuts", "Deactivated",
                this, SLOT(onPortalDeactivated(QDBusObjectPath,QString,qulonglong,QVariantMap)));
        }
        QVariantMap options;
        options["handle_token"] = "desktop_buddy_mic";
        options["session_handle_token"] = "desktop_buddy_session";
        QDBusPendingCall call = portal.asyncCall("CreateSession", QVariant::fromValue(options));
        auto *watcher = new QDBusPendingCallWatcher(call, this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this,
                [this, combo](QDBusPendingCallWatcher *w) {
            w->deleteLater();
            QDBusMessage reply = w->reply();
            if (reply.type() == QDBusMessage::ErrorMessage) {
                setShortcutStatus("Mic shortcut: portal CreateSession failed (" +
                    reply.errorMessage() + ") — use Apply global shortcut (KDE fallback) in Settings.");
                return;
            }
            // Response arrives on the request object; listen once.
            QDBusObjectPath request = reply.arguments().value(0).value<QDBusObjectPath>();
            QDBusConnection::sessionBus().connect(
                "org.freedesktop.portal.Desktop", request.path(),
                "org.freedesktop.portal.Request", "Response",
                this, SLOT(onPortalSessionResponse(uint,QVariantMap)));
            m_pendingCombo = combo;
        });
        return true;
#else
        Q_UNUSED(combo);
        return false;
#endif
    }
    // Writes the KDE shortcut.
    // UI: talk controls and speech bubble.
    QString writeKdeShortcut(const QString &combo) {
        // Desktop action + kglobalshortcutsrc. Press-only (toggles).
        QString apps = QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation);
        if (apps.isEmpty())
            apps = QDir::homePath() + "/.local/share/applications";
        QDir().mkpath(apps);
        QFile df(apps + "/desktop-buddy-talk.desktop");
        if (df.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            df.write("[Desktop Entry]\nType=Application\nName=Cargo Toys-Build Break Talk\n"
                     "Exec=buddyctl talk toggle\nNoDisplay=true\nActions=talk;\n\n"
                     "[Desktop Action talk]\nName=Talk to Cargo Toys-Build Break\n"
                     "Exec=buddyctl talk toggle\n");
        }
        QString cfg = qEnvironmentVariable("XDG_CONFIG_HOME",
                                           QDir::homePath() + "/.config");
        QSettings ks(cfg + "/kglobalshortcutsrc", QSettings::IniFormat);
        ks.beginGroup("desktop-buddy-talk.desktop");
        ks.setValue("talk", combo + ",none,Talk to Cargo Toys-Build Break");
        ks.endGroup(); ks.sync();
        return "KDE shortcut written (" + combo +
               " -> buddyctl talk toggle; press toggles, may need re-login "
               "or System Settings > Shortcuts to go live)";
    }
public slots:
#ifdef HAVE_QT_DBUS
    // Handles the portal session response change or event.
    void onPortalSessionResponse(uint response, const QVariantMap &results) {
        if (response != 0 || !results.contains("session_handle")) {
            setShortcutStatus("Mic shortcut: portal session refused — use Apply global shortcut (KDE fallback) in Settings.");
            return;
        }
        m_portalSession = results.value("session_handle").value<QDBusObjectPath>();
        QDBusInterface portal("org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.GlobalShortcuts",
            QDBusConnection::sessionBus());
        QVariantMap shortcut;
        shortcut["description"] = "Talk to Cargo Toys-Build Break (push-to-talk)";
        shortcut["preferred_trigger"] = portalTrigger(m_pendingCombo);
        qDBusRegisterMetaType<PortalShortcut>();
        qDBusRegisterMetaType<QList<PortalShortcut>>();
        QList<PortalShortcut> shortcuts{{"mic-talk", shortcut}};
        QVariantMap options; options["handle_token"] = "desktop_buddy_bind";
        portal.asyncCall("BindShortcuts", QVariant::fromValue(m_portalSession),
                         QVariant::fromValue(shortcuts), QVariant::fromValue(QString()),
                         QVariant::fromValue(options));
        setShortcutStatus("Mic shortcut " + m_pendingCombo +
            ": portal bind requested (KDE may ask you to confirm; hold = press/release).");
    }
    // Handles the portal activated change or event.
    void onPortalActivated(const QDBusObjectPath &, const QString &id,
                           qulonglong, const QVariantMap &) {
        if (id == "mic-talk") micShortcutPressed();
    }
    // Handles the portal deactivated change or event.
    void onPortalDeactivated(const QDBusObjectPath &, const QString &id,
                             qulonglong, const QVariantMap &) {
        if (id == "mic-talk") micShortcutReleased();
    }
#endif
public:
    // Returns true only when the mask was applied to the window.
    // QML caches on true; on false (no window yet) it retries next
    // frame. force=true re-applies even if unchanged -- the
    // compositor can drop the mask on layer-shell show/resize and
    // a cached-forever mask left the product owner with an unclickable buddy.
    // UI: character placement on the desktop overlay.
    Q_INVOKABLE bool setInputRegion(const QString &json, bool force = false) {
        if (!m_window) { m_lastRegion = json; return false; }
        if (!force && json == m_lastRegion) return true;
        QRegion region;
        QRect win(0, 0, m_window->width(), m_window->height());
        for (const QJsonValue &v : QJsonDocument::fromJson(json.toUtf8()).array()) {
            QJsonArray r = v.toArray();
            if (r.size() != 4) continue;
            // Round outward, then clamp inside the window: negative
            // or off-screen rects (buddy at an edge) must not make
            // the whole input region invalid on Wayland.
            int x = int(std::floor(r[0].toDouble()));
            int y = int(std::floor(r[1].toDouble()));
            int w = int(std::ceil(r[0].toDouble() + r[2].toDouble())) - x;
            int h = int(std::ceil(r[1].toDouble() + r[3].toDouble())) - y;
            QRect rect = QRect(x, y, w, h).intersected(win);
            if (!rect.isEmpty()) region += rect;
        }
        if (region.isEmpty()) return false;
        bool changed = (json != m_lastRegion);
        m_lastRegion = json;
        m_window->setMask(region);
        if (changed)
            std::fprintf(stderr, "desktop-buddy: input region applied (%d rect(s), buddy clickable)\n",
                         int(region.rectCount()));
        return true;
    }

    // ---- Icon-aware sequences: where are the trash / text icons? ----
    // Best effort, honest estimates: Bright & Cool Dock config (pins in
    // dock order + plugin docklets, trash is a default plugin) gives a
    // centred-dock estimate; ~/Desktop entries give a desktop-grid
    // estimate (KDE icon positions aren't readable portably). If neither
    // is found, QML stages its own prop icon on the dock instead.
    // UI: desktop snapshot used by games and placement.
    Q_INVOKABLE QString desktopIconsJson(int screenW, int screenH, int dockHeight) {
        return QString::fromUtf8(QJsonDocument(desktopIcons(screenW, screenH, dockHeight))
                                 .toJson(QJsonDocument::Compact));
    }
    // Returns the desktop icons.
    // UI: desktop snapshot used by games and placement.
    QJsonObject desktopIcons(int screenW, int screenH, int dockHeight) {
        QJsonArray icons; QJsonObject trash, text;
        auto cfgDir = qEnvironmentVariable("XDG_CONFIG_HOME",
                                           QDir::homePath() + "/.config");
        // Bright & Cool Dock: pinned = [...], plugins = [...], icon_size
        QStringList pinned, plugins = {"trash","cpu","battery","wifi","tray","power"};
        QStringList folders = {"~/Downloads"};
        int iconSize = 56; QString position = "bottom";
        QFile dc(cfgDir + "/brightcool-dock/config.toml");
        if (dc.open(QIODevice::ReadOnly)) {
            for (QString line : QString::fromUtf8(dc.readAll()).split('\n')) {
                line = line.split('#').first().trimmed();
                int eq = line.indexOf('='); if (eq < 0) continue;
                QString k = line.left(eq).trimmed(), v = line.mid(eq + 1).trimmed();
                auto arr = [&]() {
                    QStringList out;
                    for (QString s : v.remove('[').remove(']').split(','))
                        if (!s.trimmed().remove('"').isEmpty()) out << s.trimmed().remove('"');
                    return out;
                };
                if (k == "pinned") pinned = arr();
                else if (k == "plugins") plugins = arr();
                else if (k == "folders") folders = arr();
                else if (k == "icon_size") iconSize = qBound(24, v.toInt(), 96);
                else if (k == "position") position = v.remove('"');
            }
        }
        if (position == "bottom" || position == "top") {
            int slotWidth = iconSize + 10;
            int slotCount = 1 + pinned.size() + folders.size() + plugins.size();
            int startX = screenW / 2 - slotCount * slotWidth / 2;
            int cy = position == "bottom" ? screenH - dockHeight / 2 : dockHeight / 2;
            auto dockIcon = [&](const QString &kind, int index, const QString &label) {
                return QJsonObject{{"kind", kind}, {"source", "dock"},
                    {"x", startX + index * slotWidth + slotWidth / 2}, {"y", cy},
                    {"label", label}, {"estimated", true}};
            };
            int ti = plugins.indexOf("trash");
            if (ti >= 0) { trash = dockIcon("trash", 1 + pinned.size() + folders.size() + ti, "Trash"); icons.append(trash); }
            for (int i = 0; i < pinned.size(); ++i) {
                QString id = pinned[i].toLower();
                if (id.contains("kate") || id.contains("kwrite") || id.contains("gedit")
                    || id.contains("code") || id.contains("text") || id.contains("editor")
                    || id.contains("notepad") || id.contains("mousepad")) {
                    text = dockIcon("text", 1 + i, pinned[i]); icons.append(text); break;
                }
            }
        }
        // ~/Desktop: trash / text-file / editor entries, grid estimate
        QDir desk(QDir::homePath() + "/Desktop");
        QStringList names = desk.entryList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot,
                                           QDir::Name);
        for (int i = 0; i < names.size(); ++i) {
            QString n = names[i], low = n.toLower(), body = low;
            if (low.endsWith(".desktop")) {
                QFile f(desk.filePath(n));
                if (f.open(QIODevice::ReadOnly)) body += QString::fromUtf8(f.readAll()).toLower();
            }
            QJsonObject o{{"source", "desktop"}, {"label", n}, {"estimated", true},
                          {"x", 52 + (i / 8) * 96}, {"y", 52 + (i % 8) * 104}};
            if (trash.isEmpty() && (body.contains("trash") || body.contains("recycle"))) {
                o["kind"] = "trash"; trash = o; icons.append(o);
            } else if (text.isEmpty() && (low.endsWith(".txt") || low.endsWith(".md")
                       || body.contains("text editor") || body.contains("kate")
                       || body.contains("gedit"))) {
                o["kind"] = "text"; text = o; icons.append(o);
            }
        }
        // Staged-prop fallback positions on the dock (QML draws the prop)
        if (trash.isEmpty())
            trash = QJsonObject{{"kind","trash"},{"source","staged"},
                {"x", screenW - 90}, {"y", screenH - dockHeight / 2},
                {"label","Trash"},{"estimated",true}};
        if (text.isEmpty())
            text = QJsonObject{{"kind","text"},{"source","staged"},
                {"x", 150}, {"y", screenH - dockHeight / 2},
                {"label","notes.txt"},{"estimated",true}};
        return QJsonObject{{"icons", icons}, {"trash", trash}, {"text", text}};
    }
    // Returns the cursor position as JSON.
    // UI: desktop snapshot used by games and placement.
    Q_INVOKABLE QString cursorPosJson() {
        QPoint p = QCursor::pos();
        return QString("{\"x\":%1,\"y\":%2}").arg(p.x()).arg(p.y());
    }
    // Quits the companion.
    // UI: character overlay canvas.
    Q_INVOKABLE void quitBuddy() { QCoreApplication::quit(); }
    // Desktop Carnage snapshot (product direction): ONLY called after she accepts
    // the invite / clicks Play. Permission-safe: tries the desktop's
    // own screenshot tools (KDE spectacle first; the compositor may
    // ask/deny), no shell, file stays local 0600 in config dir, is
    // deleted on exit/repair-close, and is never served by the API
    // or bridge. Denied/no tool -> clearly-labelled FAKE desktop.
    // UI: snapshot game overlay.
    Q_INVOKABLE bool captureDesktopSnapshot() {
        if (m_snapshotProc) return false;
        m_snapshotPath = configDir() + "/carnage-snapshot.png";
        QFile::remove(m_snapshotPath);
        tryCaptureTool(0);
        return true;
    }
    // Clears the desktop snapshot.
    // UI: snapshot game overlay.
    Q_INVOKABLE void clearDesktopSnapshot() {
        if (!m_snapshotPath.isEmpty()) QFile::remove(m_snapshotPath);
        QFile::remove(configDir() + "/carnage-snapshot.png");
    }
    // Tries the capture tool.
    // UI: desktop snapshot used by games and placement.
    void tryCaptureTool(int idx) {
        struct Tool { QString prog; QStringList args; };
        const QString path = m_snapshotPath;
        const QList<Tool> tools = {
            {"spectacle", {"-b", "-n", "-f", "-o", path}},   // KDE
            {"grim", {path}},                                // wlroots
            {"gnome-screenshot", {"-f", path}},
            {"scrot", {path}},
            {"import", {"-window", "root", path}},           // ImageMagick X11
        };
        if (idx >= tools.size()) { fakeSnapshot("no screenshot tool worked"); return; }
        QString exe = which({tools[idx].prog});
        if (exe.isEmpty()) { tryCaptureTool(idx + 1); return; }
        m_snapshotProc = new QProcess(this);
        QProcess *proc = m_snapshotProc;
        connect(proc, &QProcess::finished, this,
                [this, proc, idx, prog = tools[idx].prog](int code, QProcess::ExitStatus) {
            proc->deleteLater();
            if (m_snapshotProc == proc) m_snapshotProc = nullptr;
            QImage img(m_snapshotPath);
            if (code == 0 && !img.isNull()
                && QFileInfo(m_snapshotPath).size() > 1024) {
                QFile::setPermissions(m_snapshotPath,
                    QFileDevice::ReadOwner | QFileDevice::WriteOwner);
                emitSnapshot(true, prog, img.size());
            } else {
                QFile::remove(m_snapshotPath);
                tryCaptureTool(idx + 1); // denied/failed: next, then fake
            }
        });
        connect(proc, &QProcess::errorOccurred, this,
                [this, proc, idx](QProcess::ProcessError) {
            if (m_snapshotProc == proc) { m_snapshotProc = nullptr; proc->deleteLater(); tryCaptureTool(idx + 1); }
        });
        proc->start(exe, tools[idx].args);
        QTimer::singleShot(12000, proc, [proc]() { if (proc->state() != QProcess::NotRunning) proc->kill(); });
    }
    // Handles fake snapshot.
    // UI: snapshot game overlay.
    void fakeSnapshot(const QString &why) {
        QScreen *scr = QGuiApplication::primaryScreen();
        QSize sz = scr ? scr->size() : QSize(1920, 1080);
        QImage img(sz, QImage::Format_RGB32);
        QPainter pt(&img);
        QLinearGradient g(0, 0, sz.width(), sz.height());
        g.setColorAt(0, QColor("#1a0b2e")); g.setColorAt(0.6, QColor("#0339F8"));
        g.setColorAt(1, QColor("#40E0D0"));
        pt.fillRect(img.rect(), g);
        pt.setBrush(QColor(20, 26, 46, 220)); pt.setPen(Qt::NoPen);
        pt.drawRoundedRect(sz.width()/4, sz.height()/5, sz.width()/2, sz.height()/2, 18, 18);
        pt.drawRect(0, sz.height() - 52, sz.width(), 52); // fake taskbar
        pt.setPen(Qt::white); pt.setFont(QFont("sans-serif", 30, QFont::Bold));
        pt.drawText(img.rect(), Qt::AlignCenter,
            "FAKE DESKTOP\n(screenshot unavailable: " + why + ")\nWreck this one instead!");
        pt.end();
        img.save(m_snapshotPath, "PNG");
        QFile::setPermissions(m_snapshotPath,
            QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        emitSnapshot(true, "fake-fallback", sz);
    }
    // Emits the snapshot.
    // UI: snapshot game overlay.
    void emitSnapshot(bool ok, const QString &source, QSize sz) {
        QJsonObject o{{"ok", ok}, {"source", source},
            {"url", QUrl::fromLocalFile(m_snapshotPath).toString()},
            {"width", sz.width()}, {"height", sz.height()}};
        std::fprintf(stderr, "desktop-buddy: carnage snapshot via %s %dx%d (local only)\n",
                     qPrintable(source), sz.width(), sz.height());
        emit snapshotReady(QString::fromUtf8(
            QJsonDocument(o).toJson(QJsonDocument::Compact)));
    }

    // ---- Small read-only check CLI for the companion agents (product direction) ----
    // Whitelist only: desktop|system|performance|gpu|memory|cpu|disk|
    // battery|network|processes. GUARANTEE (product direction): small non-damaging
    // subset only — NO writes, deletes, kills, settings changes, or
    // shell. This path only reads /proc, /sys and Qt info. The optional
    // audit log is OFF by default and in-memory only (never a file),
    // because writing a log would itself break the no-writes rule.
    // Privacy:
    // desktop = top-level names only (no contents/sizes), processes =
    // name+pid+RSS only (no cmdlines), network = names/state only
    // (no addresses/MACs). Reads /proc + /sys + Qt storage info.
    static const QStringList &checkKinds() {
        static const QStringList k = {"desktop","system","performance","gpu",
            "memory","cpu","disk","battery","network","processes"};
        return k;
    }
    // Checks the JSON.
    // UI: companion API state shown in the right-click panel.
    Q_INVOKABLE QString checkJson(const QString &kind) {
        return QString::fromUtf8(QJsonDocument(check(kind)).toJson(QJsonDocument::Compact));
    }
    // Speaks the check.
    // UI: companion API state shown in the right-click panel.
    Q_INVOKABLE QString speakCheck(const QString &kind) {
        QJsonObject r = check(kind);
        auditCheck(kind, r.value("ok").toBool());
        if (!r.value("ok").toBool()) return r.value("error").toString();
        QString text = r.value("summary").toString();
        QJsonArray sug = r.value("suggestions").toArray();
        if (!sug.isEmpty()) text += " Tip: " + sug.first().toString();
        QJsonObject cmd{{"type","say"},{"text",text},{"animation","think"}};
        emit command(QString::fromUtf8(QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
        speak(text);
        return text;
    }
    // Audits the check.
    // UI: companion API state shown in the right-click panel.
    void auditCheck(const QString &kind, bool ok) {
        if (!m_settings.value("checkAuditEnabled").toBool(false)) return; // off default
        m_checkAudit.append(QJsonObject{{"at",QDateTime::currentDateTimeUtc().toString(Qt::ISODate)},
                                        {"kind",kind},{"ok",ok}});
        while (m_checkAudit.size() > 50) m_checkAudit.removeFirst(); // memory only
    }
    // Checks the requested item.
    // UI: companion API state shown in the right-click panel.
    QJsonObject check(const QString &kindIn) {
        QString kind = kindIn.trimmed().toLower();
        if (!m_settings.value("checksEnabled").toBool(true))
            return {{"ok",false},{"error","checks disabled in buddy Settings"},
                    {"readOnly",true}};
        if (!checkKinds().contains(kind))
            return {{"ok",false},{"error","unknown check: "+kind},
                    {"checks", QJsonArray::fromStringList(checkKinds())}};
        QJsonObject data; QString summary; QJsonArray suggestions;
        auto readTrim = [](const QString &p) {
            QFile f(p); return f.open(QIODevice::ReadOnly)
                ? QString::fromUtf8(f.readAll()).trimmed() : QString();
        };
        auto mem = [&]() {
            QMap<QString,qint64> m;
            for (const QString &line : readTrim("/proc/meminfo").split('\n')) {
                QStringList p = line.split(QRegularExpression("\\s+"));
                if (p.size() >= 2) m[p[0].chopped(1)] = p[1].toLongLong() * 1024;
            } return m;
        };
        auto cpuModel = [&]() {
            for (const QString &line : readTrim("/proc/cpuinfo").split('\n'))
                if (line.startsWith("model name")) return line.section(':',1).trimmed();
            return QSysInfo::currentCpuArchitecture();
        };
        auto load = [&]() {
            QStringList p = readTrim("/proc/loadavg").split(' ');
            return QJsonArray{p.value(0).toDouble(), p.value(1).toDouble(), p.value(2).toDouble()};
        };
        auto gib = [](qint64 b){ return qRound(b / 107374182.4) / 10.0; };
        if (kind == "desktop") {
            QDir desk(QDir::homePath() + "/Desktop");
            QStringList names = desk.entryList(QDir::Files|QDir::Dirs|QDir::NoDotAndDotDot, QDir::Name);
            QJsonArray folders, files; int shown = 0;
            for (const QString &n : names) {
                if (shown++ >= 200) break;
                if (QFileInfo(desk.filePath(n)).isDir()) folders.append(n); else files.append(n);
            }
            data = {{"folders",folders},{"files",files},{"folderCount",folders.size()},
                    {"fileCount",files.size()},{"total",names.size()},
                    {"truncated",names.size()>200},
                    {"privacy","top-level names only; no contents or sizes read"}};
            summary = QString("Desktop: %1 folders, %2 files%3.")
                .arg(folders.size()).arg(files.size())
                .arg(names.size()>200 ? " (first 200 shown)" : "");
        } else if (kind == "cpu") {
            int cores = QThread::idealThreadCount();
            QJsonArray l = load();
            double temp = -1;
            for (const QString &z : QDir("/sys/class/thermal").entryList({"thermal_zone*"})) {
                double t = readTrim("/sys/class/thermal/"+z+"/temp").toDouble()/1000.0;
                if (t > temp && t < 150) temp = t;
            }
            data = {{"model",cpuModel()},{"logicalCores",cores},{"loadAverage",l},
                    {"arch",QSysInfo::currentCpuArchitecture()}};
            if (temp > 0) data["temperatureC"] = qRound(temp);
            summary = QString("CPU: %1, %2 cores, load %3.")
                .arg(cpuModel()).arg(cores).arg(l.first().toDouble(),0,'f',2);
            if (temp >= 85) suggestions.append("CPU is hot ("+QString::number(qRound(temp))+"C): check vents/fans and heavy processes.");
        } else if (kind == "memory") {
            auto m = mem(); qint64 total=m["MemTotal"], avail=m["MemAvailable"];
            qint64 swapT=m["SwapTotal"], swapF=m["SwapFree"];
            data = {{"totalGiB",gib(total)},{"availableGiB",gib(avail)},
                    {"usedGiB",gib(total-avail)},
                    {"usedPercent", total? qRound(100.0*(total-avail)/total):0},
                    {"swapTotalGiB",gib(swapT)},{"swapUsedGiB",gib(swapT-swapF)}};
            summary = QString("Memory: %1 of %2 GiB used, %3 GiB available.")
                .arg(gib(total-avail)).arg(gib(total)).arg(gib(avail));
            if (total && avail < total/10) suggestions.append("RAM nearly full: close heavy apps/tabs or add RAM; check buddyctl check processes.");
            if (swapT && swapT-swapF > swapT/2) suggestions.append("Swap is over half used: the box is memory-pressured; closing apps will help more than tweaks.");
        } else if (kind == "disk") {
            QJsonArray vols; double worstFree = 100; QString worst;
            for (const QStorageInfo &v : QStorageInfo::mountedVolumes()) {
                if (!v.isReady() || v.bytesTotal() <= 0) continue;
                QString rootPath = v.rootPath();
                if (rootPath.startsWith("/snap") || rootPath.startsWith("/proc")
                    || rootPath.startsWith("/sys") || rootPath.startsWith("/dev")) continue;
                double freePct = 100.0 * v.bytesFree() / v.bytesTotal();
                if (freePct < worstFree) { worstFree = freePct; worst = rootPath; }
                vols.append(QJsonObject{{"mount",rootPath},
                    {"filesystem",QString::fromUtf8(v.fileSystemType())},
                    {"totalGiB",gib(v.bytesTotal())},{"freeGiB",gib(v.bytesFree())},
                    {"freePercent",qRound(freePct)}});
                if (vols.size() >= 24) break;
            }
            data = {{"volumes",vols}};
            summary = QString("Disk: tightest volume %1 has %2% free.")
                .arg(worst.isEmpty()?"?":worst).arg(qRound(worstFree));
            if (worstFree < 10) suggestions.append("Disk nearly full on "+worst+": free space (build folders/caches first) — full disks slow everything.");
            else if (worstFree < 20) suggestions.append("Disk getting full on "+worst+": worth a cleanup soon.");
        } else if (kind == "gpu") {
            QJsonArray cards;
            for (const QString &c : QDir("/sys/class/drm").entryList({"card[0-9]"})) {
                QString base = "/sys/class/drm/"+c+"/device/";
                QString driver;
                for (const QString &line : readTrim(base+"uevent").split('\n'))
                    if (line.startsWith("DRIVER=")) driver = line.mid(7);
                cards.append(QJsonObject{{"card",c},{"driver",driver},
                    {"vendorId",readTrim(base+"vendor")},{"deviceId",readTrim(base+"device")}});
            }
            data = {{"renderer", m_gpuInfo.isEmpty() ? "probing (adapter logged at startup)" : m_gpuInfo},
                    {"renderMode", m_settings.value("renderMode").toString("auto")},
                    {"cards",cards}};
            summary = "GPU: " + data["renderer"].toString() + ".";
            if (m_gpuInfo.contains("SOFTWARE") || m_gpuInfo.contains("llvmpipe",Qt::CaseInsensitive)
                || m_gpuInfo.contains("FALLBACK"))
                suggestions.append("Software rendering detected: check GPU drivers so the 3D trio/dock run on hardware.");
        } else if (kind == "battery") {
            QJsonArray bats; bool ac = false; QString first;
            for (const QString &d : QDir("/sys/class/power_supply").entryList(QDir::Dirs|QDir::NoDotAndDotDot)) {
                QString base = "/sys/class/power_supply/"+d+"/";
                QString type = readTrim(base+"type");
                if (type == "Mains") ac = readTrim(base+"online") == "1";
                else if (type == "Battery") {
                    int cap = readTrim(base+"capacity").toInt();
                    QString st = readTrim(base+"status");
                    bats.append(QJsonObject{{"name",d},{"percent",cap},{"status",st}});
                    if (first.isEmpty()) first = QString("%1%, %2").arg(cap).arg(st);
                }
            }
            data = {{"batteries",bats},{"acOnline",ac}};
            summary = bats.isEmpty() ? "Battery: none found (desktop / AC only)."
                      : "Battery: " + first + (ac ? ", on AC." : ", on battery.");
            if (!bats.isEmpty() && !ac) suggestions.append("On battery: plug in for builds/compiles; they drain fast.");
        } else if (kind == "network") {
            QJsonArray ifs; int up = 0;
            for (const QNetworkInterface &i : QNetworkInterface::allInterfaces()) {
                if (i.flags() & QNetworkInterface::IsLoopBack) continue;
                bool isUp = (i.flags() & QNetworkInterface::IsUp)
                         && (i.flags() & QNetworkInterface::IsRunning);
                if (isUp) up++;
                QString type = i.type()==QNetworkInterface::Wifi ? "wifi"
                    : i.type()==QNetworkInterface::Ethernet ? "ethernet" : "other";
                QJsonObject o{{"name",i.humanReadableName()},{"type",type},{"up",isUp}};
                QString speed = readTrim("/sys/class/net/"+i.name()+"/speed");
                if (!speed.isEmpty() && speed.toInt() > 0) o["linkMbps"] = speed.toInt();
                ifs.append(o);
            }
            data = {{"interfaces",ifs},{"upCount",up},
                    {"privacy","names/state only; no addresses or MACs"}};
            summary = QString("Network: %1 interface(s) up of %2.").arg(up).arg(ifs.size());
            if (!up) suggestions.append("No network interface up: check Wi-Fi/cable/VPN before blaming the clubhouse.");
        } else if (kind == "processes") {
            struct P { QString name; int pid; qint64 rss; };
            QVector<P> ps;
            for (const QString &d : QDir("/proc").entryList(QDir::Dirs|QDir::NoDotAndDotDot)) {
                bool ok=false; int pid=d.toInt(&ok); if(!ok) continue;
                QString name = readTrim("/proc/"+d+"/comm");
                qint64 rss = 0;
                for (const QString &line : readTrim("/proc/"+d+"/status").split('\n'))
                    if (line.startsWith("VmRSS:"))
                        rss = line.split(QRegularExpression("\\s+")).value(1).toLongLong()*1024;
                if (!name.isEmpty() && rss > 0) ps.append({name,pid,rss});
            }
            std::sort(ps.begin(), ps.end(), [](const P&a,const P&b){return a.rss>b.rss;});
            QJsonArray top;
            for (int i=0;i<qMin(10,ps.size());++i)
                top.append(QJsonObject{{"name",ps[i].name},{"pid",ps[i].pid},
                                       {"rssMiB",qRound(ps[i].rss/1048576.0)}});
            data = {{"topByMemory",top},{"processCount",ps.size()},
                    {"privacy","name+pid+memory only; no command lines read"}};
            summary = top.isEmpty() ? "Processes: none readable."
                : QString("Heaviest process: %1 using %2 MiB.")
                    .arg(top.first().toObject()["name"].toString())
                    .arg(top.first().toObject()["rssMiB"].toInt());
        } else { // system | performance
            auto m = mem(); qint64 total=m["MemTotal"], avail=m["MemAvailable"];
            QStorageInfo home(QDir::homePath());
            double diskFreePct = home.bytesTotal() ? 100.0*home.bytesFree()/home.bytesTotal() : 100;
            int cores = QThread::idealThreadCount();
            double load1 = load().first().toDouble();
            qint64 uptime = readTrim("/proc/uptime").split(' ').value(0).toLongLong();
            data = {{"os",QSysInfo::prettyProductName()},
                    {"kernel",QSysInfo::kernelVersion()},
                    {"arch",QSysInfo::currentCpuArchitecture()},
                    {"desktop",qEnvironmentVariable("XDG_CURRENT_DESKTOP")},
                    {"session",qEnvironmentVariable("XDG_SESSION_TYPE")},
                    {"cpu",cpuModel()},{"logicalCores",cores},{"loadAverage",load()},
                    {"ramTotalGiB",gib(total)},{"ramAvailableGiB",gib(avail)},
                    {"gpu",m_gpuInfo.isEmpty()?"probing":m_gpuInfo},
                    {"homeDiskFreeGiB",gib(home.bytesFree())},
                    {"homeDiskFreePercent",qRound(diskFreePct)},
                    {"uptimeHours",qRound(uptime/360.0)/10.0}};
            summary = QString("%1, %2 (%3 cores), %4 GiB RAM, load %5.")
                .arg(QSysInfo::prettyProductName(), cpuModel()).arg(cores)
                .arg(gib(total)).arg(load1,0,'f',2);
            if (kind == "performance") {
                if (total && total < qint64(8)*1024*1024*1024)
                    suggestions.append("Under 8 GiB RAM: keep browser tabs lean, prefer zram/swap, avoid parallel big builds.");
                if (total && avail < total/10)
                    suggestions.append("RAM nearly full right now: close heavy apps; see buddyctl check processes.");
                if (cores > 0 && load1 > cores)
                    suggestions.append("Load above core count: something is saturating the CPU; check top processes and let builds finish one at a time.");
                if (cores <= 4)
                    suggestions.append("4 or fewer cores: build with -j"+QString::number(qMax(1,cores))+" and expect Rust/Qt builds to take a while; ccache/sccache helps repeat builds.");
                if (diskFreePct < 10)
                    suggestions.append("Home disk nearly full: prune target/build folders and caches — full disks slow compiles and updates.");
                if (m_gpuInfo.contains("SOFTWARE") || m_gpuInfo.contains("llvmpipe",Qt::CaseInsensitive)
                    || m_gpuInfo.contains("FALLBACK"))
                    suggestions.append("GPU software rendering: fix drivers/OpenGL so dock + buddy use hardware 3D.");
                if (uptime > 14*86400)
                    suggestions.append("Uptime over two weeks: a reboot picks up kernel/driver updates and clears stuck state.");
                if (suggestions.isEmpty())
                    suggestions.append("Looks healthy: RAM, load, disk and GPU all have headroom. Biggest wins would be an SSD and keeping build folders pruned.");
                summary += " " + QString::number(suggestions.size()) + " performance tip(s).";
            }
        }
        QJsonObject r{{"ok",true},{"kind",kind},{"summary",summary},{"data",data},
                      {"readOnly",true},
                      {"guarantee","read-only whitelist; no shell, writes, deletes, kills or settings changes"},
                      {"audit", m_settings.value("checkAuditEnabled").toBool(false)
                          ? "in-memory only (off by default; never written to disk)" : "off"}};
        if (!suggestions.isEmpty()) r["suggestions"] = suggestions;
        return r;
    }

private:
    // Returns the tts engine.
    QString ttsEngine() {
        if (kokoroReady()) return "kokoro (natural, Apache-2.0)";
        if (!piperExe().isEmpty() && !piperModels().isEmpty())
            return "piper (natural)";
        if (!rhvoiceExe().isEmpty()) return "rhvoice (apt, recorded voice)";
        if (!which({"espeak-ng"}).isEmpty()) return "espeak-ng (robotic fallback)";
        if (!which({"spd-say"}).isEmpty()) return "speech-dispatcher";
        if (!which({"espeak"}).isEmpty()) return "espeak (robotic fallback)";
        return QString();
    }
    // Returns the stt engine.
    QString sttEngine() {
        if (!which({"whisper-cli", "whisper-cpp", "main"}).isEmpty() &&
            !m_settings.value("whisperModel").toString().isEmpty()) return "whisper.cpp";
        if (!which({"vosk-transcriber"}).isEmpty()) return "vosk";
        if (!which({"whisper"}).isEmpty()) return "whisper";
        return QString();
    }

    // ---- Custom animation DSL (connector-invented, data only) ----
    // Mirrors tools/animdsl.py. Sandbox: strict whitelist, numeric ranges,
    // no code/eval anywhere; QML only interpolates numbers/whitelisted
    // shape names. Saved into the character pack overlay:
    // ~/.config/desktop-buddy/characters/<id>/animations/<name>.json
    static const QStringList &builtinAnims() {
        static const QStringList a = {
            "idle","walk","run","wave","think","type","sleep","jump","dance","point",
            "celebrate","sad","talk","listen","spin","bow","shrug","clap","peek","sit",
            "laugh","love","angry","surprised","yawn","stretch","stumble","hide","confetti-rain","snow","leaves","star-rain",
            "trash-basketball","read-paper",
            "knock-window","climb-icon","sit-clock","chase-cursor","push-notification","wipe-screen","peek-window","ride-scrollbar","dock-door",
            "dig-hole","chase-butterfly","catch-fish","picnic","campfire","stargaze","snowball-fight","skateboard","pogo-stick","hula-hoop","jump-rope","lift-weights","yoga","meditate","paint-screen","play-guitar","drum-solo","dj-scratch","magic-trick","juggle","tightrope","trampoline","rocket-ride","treasure-hunt","plant-flower","water-plants","rake-leaves","fix-dock","polish-icons","honey-pot","bee-chase","squirrel-chase","bird-watch","selfie","karaoke","tell-joke","roll-in-grass","sniff-flowers","nap-under-tree","scratch-back","watch-tv","itch-back","sing-bear-necessities","sit-taskbar","corner-lounge","walk-perimeter","chase-laser-dot","roll-in-snow","dig-snow-den","sniff-pizza","chase-tail","shake-water-off","splash-puddle","stalk-desktop-mouse","pounce-leaf","zoomies","bury-bone","track-footprints","bake-cookies","build-snowman","fly-kite","ride-bicycle","surf-wave","bowl-strike","golf-putt","shadow-box","breakdance","moonwalk-dance","do-laundry","vacuum-dock","code-review","debug-code","chess-move","read-comic","play-piano","play-violin","conduct-orchestra","photo-booth","wrap-present","build-rocket","tell-fact","fortune-cookie","christmas","git-push","git-pull","git-merge","git-branch","paper-roll","paper-airplane","origami-dove","origami-mantis","origami-showcase"};
        return a;
    }
    // Returns the animation directory.
    // UI: character overlay canvas.
    QString animDir(const QString &character) {
        QString d = configDir() + "/characters/" + character + "/animations";
        QDir().mkpath(d); return d;
    }
    // Loads custom animations.
    // UI: character overlay canvas.
    void loadCustomAnimations() {
        // Pack examples shipped with the deb + user overlay (overlay wins).
        QStringList roots = {QCoreApplication::applicationDirPath() + "/../share/desktop-buddy/characters",
                             "/usr/share/desktop-buddy/characters",
                             configDir() + "/characters"};
        for (const QString &root : roots) {
            for (const QString &ch : QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                QDir d(root + "/" + ch + "/animations");
                for (const QString &f : d.entryList({"*.json"}, QDir::Files)) {
                    QFile file(d.filePath(f));
                    if (!file.open(QIODevice::ReadOnly)) continue;
                    QJsonObject def = QJsonDocument::fromJson(file.readAll()).object();
                    QStringList errs;
                    QJsonObject ok = validateAnimation(def, errs);
                    if (!ok.isEmpty()) m_custom[ok.value("name").toString()] = ok;
                    else std::fprintf(stderr, "desktop-buddy: skipping bad animation %s: %s\n",
                                      qPrintable(d.filePath(f)), qPrintable(errs.join("; ")));
                }
            }
        }
    }
    // Saves the custom animation.
    // UI: settings section of the right-click panel.
    bool saveCustomAnimation(const QJsonObject &def) {
        QString ch = def.value("character").toString();
        if (ch.isEmpty()) ch = m_settings.value("character").toString("desk-trio");
        QSaveFile f(animDir(ch) + "/" + def.value("name").toString() + ".json");
        if (!f.open(QIODevice::WriteOnly)) return false;
        QJsonObject out = def; out["character"] = ch;
        f.write(QJsonDocument(out).toJson(QJsonDocument::Indented));
        return f.commit();
    }
    // Validates the animation.
    // UI: character overlay canvas.
    QJsonObject validateAnimation(const QJsonObject &def, QStringList &errs) {
        static const QRegularExpression nameRe("^[a-z][a-z0-9-]{1,40}$");
        static const QStringList easings = {"linear","easeIn","easeOut","easeInOut","bounce","elastic","step"};
        static const QStringList mouths = {"smile","frown","open","o","flat","grin","tongue"};
        static const QStringList eyeShapes = {"normal","happy","heart","star","dizzy","wink"};
        static const QStringList particleTypes = {"stars","hearts","notes","confetti","sparkles","zzz","bubbles","leaves","snow"};
        // part -> field -> {min,max}
        static const QMap<QString, QMap<QString, QPair<double,double>>> parts = {
            {"body", {{"x",{-160,160}},{"y",{-160,80}},{"z",{-160,160}},
                      {"rotate",{-3.2,3.2}},{"rotateX",{-3.2,3.2}},
                      {"rotateY",{-12.6,12.6}},{"rotateZ",{-3.2,3.2}},
                      {"scaleX",{0.3,2.2}},{"scaleY",{0.3,2.2}},{"scaleZ",{0.3,2.2}},
                      {"squash",{0.4,1.8}}}},
            {"head", {{"x",{-60,60}},{"y",{-60,60}},{"z",{-60,60}},
                      {"rotate",{-1.6,1.6}},{"rotateX",{-1.6,1.6}},
                      {"rotateY",{-3.2,3.2}},{"rotateZ",{-1.6,1.6}}}},
            {"armL", {{"rotate",{-3.4,3.4}},{"rotateX",{-3.4,3.4}},
                      {"rotateY",{-3.4,3.4}},{"rotateZ",{-3.4,3.4}}}},
            {"armR", {{"rotate",{-3.4,3.4}},{"rotateX",{-3.4,3.4}},
                      {"rotateY",{-3.4,3.4}},{"rotateZ",{-3.4,3.4}}}},
            {"legL", {{"rotate",{-2.2,2.2}},{"rotateX",{-2.2,2.2}},
                      {"rotateY",{-2.2,2.2}},{"rotateZ",{-2.2,2.2}}}},
            {"legR", {{"rotate",{-2.2,2.2}},{"rotateX",{-2.2,2.2}},
                      {"rotateY",{-2.2,2.2}},{"rotateZ",{-2.2,2.2}}}},
            {"earL", {{"rotate",{-1.6,1.6}},{"rotateX",{-1.6,1.6}},
                      {"rotateY",{-1.6,1.6}},{"rotateZ",{-1.6,1.6}}}},
            {"earR", {{"rotate",{-1.6,1.6}},{"rotateX",{-1.6,1.6}},
                      {"rotateY",{-1.6,1.6}},{"rotateZ",{-1.6,1.6}}}},
            {"eyes", {{"open",{0,1.6}},{"lookX",{-1,1}},{"lookY",{-1,1}}}}};
        auto num = [](const QJsonValue &v) { return v.isDouble() && std::isfinite(v.toDouble()); };
        for (auto it = def.begin(); it != def.end(); ++it)
            if (!QStringList{"name","description","character","duration","loop","keyframes","author"}.contains(it.key()))
                errs << "unknown field " + it.key();
        QString name = def.value("name").toString();
        if (!nameRe.match(name).hasMatch()) errs << "name must match [a-z][a-z0-9-]{1,40}";
        if (builtinAnims().contains(name)) errs << "name is a built-in animation; pick another";
        QString ch = def.value("character").toString();
        if (!ch.isEmpty() && !nameRe.match(ch).hasMatch()) errs << "bad character id";
        double dur = def.value("duration").toDouble(-1);
        if (!num(def.value("duration")) || dur < 0.2 || dur > 30) errs << "duration must be 0.2..30";
        QJsonValue loop = def.value("loop");
        if (!loop.isUndefined() && !loop.isBool() &&
            !(loop.isDouble() && loop.toInt() >= 1 && loop.toInt() <= 20 &&
              loop.toDouble() == loop.toInt()))
            errs << "loop must be true, false, or 1..20";
        if (def.value("description").toString().size() > 200) errs << "description >200 chars";
        if (def.value("author").toString().size() > 40) errs << "author >40 chars";
        QJsonArray kfs = def.value("keyframes").toArray();
        if (kfs.isEmpty() || kfs.size() > 64) { errs << "keyframes must be 1..64"; return {}; }
        QJsonArray outKfs; double prevT = -1;
        for (int i = 0; i < kfs.size(); ++i) {
            QString where = QString("keyframes[%1]").arg(i);
            QJsonObject kf = kfs[i].toObject();
            if (kf.isEmpty() && !kfs[i].isObject()) { errs << where + " must be an object"; continue; }
            for (auto it = kf.begin(); it != kf.end(); ++it)
                if (!QStringList{"t","ease","pose","say","speak","emote","particles","dx","facing"}.contains(it.key()))
                    errs << where + ": unknown field " + it.key();
            double t = kf.value("t").toDouble(-1);
            if (!num(kf.value("t")) || t < 0 || t > dur) errs << where + ".t must be 0..duration";
            if (t < prevT) errs << where + ".t goes backwards";
            prevT = t;
            QString ease = kf.value("ease").toString("easeInOut");
            if (!easings.contains(ease)) errs << where + ".ease not allowed";
            QJsonObject poseIn = kf.value("pose").toObject(), pose;
            for (auto pit = poseIn.begin(); pit != poseIn.end(); ++pit) {
                QString part = pit.key();
                if (part == "mouth") {
                    QString shape = pit.value().isObject()
                        ? pit.value().toObject().value("shape").toString() : pit.value().toString();
                    if (!mouths.contains(shape)) errs << where + ".pose.mouth shape not allowed";
                    else pose["mouth"] = QJsonObject{{"shape", shape}};
                    continue;
                }
                if (!parts.contains(part)) { errs << where + ".pose: unknown part " + part; continue; }
                QJsonObject fields = pit.value().isDouble()
                    ? QJsonObject{{"rotate", pit.value()}} : pit.value().toObject();
                QJsonObject clean;
                for (auto fit = fields.begin(); fit != fields.end(); ++fit) {
                    if (part == "eyes" && fit.key() == "shape") {
                        if (!eyeShapes.contains(fit.value().toString()))
                            errs << where + ".pose.eyes.shape not allowed";
                        else clean["shape"] = fit.value();
                        continue;
                    }
                    if (!parts[part].contains(fit.key())) {
                        errs << where + ".pose." + part + ": unknown field " + fit.key(); continue;
                    }
                    auto range = parts[part][fit.key()];
                    if (!num(fit.value()) || fit.value().toDouble() < range.first ||
                        fit.value().toDouble() > range.second)
                        errs << where + ".pose." + part + "." + fit.key() + " out of range";
                    else clean[fit.key()] = fit.value();
                }
                pose[part] = clean;
            }
            QJsonObject okf{{"t", t}, {"ease", ease}, {"pose", pose}};
            QString say = kf.value("say").toString();
            if (!say.isEmpty()) {
                if (say.size() > 280) errs << where + ".say >280 chars";
                else { okf["say"] = say; okf["speak"] = kf.value("speak").toBool(true); }
            }
            QString emote = kf.value("emote").toString();
            if (!emote.isEmpty()) {
                if (emote.size() > 8) errs << where + ".emote >8 chars";
                else okf["emote"] = emote;
            }
            if (kf.contains("particles")) {
                QJsonObject pr = kf.value("particles").toObject();
                int count = pr.value("count").toInt(12);
                if (!particleTypes.contains(pr.value("type").toString()))
                    errs << where + ".particles.type not allowed";
                else if (count < 1 || count > 60) errs << where + ".particles.count must be 1..60";
                else okf["particles"] = QJsonObject{{"type", pr.value("type")}, {"count", count}};
            }
            if (kf.contains("dx")) {
                if (!num(kf.value("dx")) || qAbs(kf.value("dx").toDouble()) > 400)
                    errs << where + ".dx must be -400..400";
                else okf["dx"] = kf.value("dx");
            }
            if (kf.contains("facing")) {
                int f = kf.value("facing").toInt(0);
                if (f != -1 && f != 1) errs << where + ".facing must be -1 or 1";
                else okf["facing"] = f;
            }
            outKfs.append(okf);
        }
        if (!errs.isEmpty()) return {};
        return QJsonObject{{"name", name}, {"description", def.value("description").toString()},
            {"character", ch}, {"author", def.value("author").toString()},
            {"duration", dur}, {"loop", loop.isUndefined() ? QJsonValue(false) : loop},
            {"keyframes", outKfs}};
    }
    // Plays the custom.
    // UI: character overlay canvas.
    void playCustom(const QJsonObject &def) {
        QJsonObject cmd{{"type", "custom-animation"}, {"animation", def.value("name")},
                        {"definition", def}};
        emit command(QString::fromUtf8(QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
    }
    // Transcribes the requested item.
    void transcribe(const QString &wav, const QString &stt) {
        emit voiceStatus("Transcribing…");
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p](int, QProcess::ExitStatus) {
            QString out = QString::fromUtf8(p->readAllStandardOutput()).trimmed();
            // whisper.cpp prints [timestamps] text; strip leading brackets
            QStringList lines;
            for (QString line : out.split('\n')) {
                int i = line.indexOf("] ");
                if (line.startsWith('[') && i > 0) line = line.mid(i + 2);
                if (!line.trimmed().isEmpty()) lines << line.trimmed();
            }
            QString text = lines.join(' ').trimmed();
            if (!text.isEmpty()) {
                QJsonObject item{{"at", QDateTime::currentDateTimeUtc().toString(Qt::ISODate)},
                                 {"text", text}, {"from", "mic"}};
                m_inbox.append(item);
                while (m_inbox.size() > 50) m_inbox.removeFirst();
                emit transcript(text);
            }
            emit voiceStatus(text.isEmpty() ? "Heard nothing" : "Heard: " + text);
            p->deleteLater();
        });
        if (stt == "whisper.cpp") {
            QString exe = which({"whisper-cli", "whisper-cpp", "main"});
            p->start(exe, {"-m", m_settings.value("whisperModel").toString(),
                           "-f", wav, "-nt"});
        } else if (stt == "vosk") {
            p->start(which({"vosk-transcriber"}), {wav});
        } else {
            p->start(which({"whisper"}), {wav, "--model", "base", "--fp16", "False",
                                          "--output_format", "txt", "--output_dir", QDir::tempPath()});
        }
    }
    // Stops process.
    void stopProc(QProcess *&p) {
        if (p) { p->terminate(); if (!p->waitForFinished(300)) p->kill(); p->deleteLater(); p = nullptr; }
    }
    // Loads the token.
    void loadToken() {
        QString path = configDir() + "/token";
        QFile f(path);
        if (f.open(QIODevice::ReadOnly)) m_token = QString::fromUtf8(f.readAll()).trimmed();
        if (m_token.size() < 24) {
            QByteArray raw;
            for (int i = 0; i < 32; ++i) raw.append(char(QRandomGenerator::system()->bounded(256)));
            m_token = QString::fromLatin1(raw.toHex());
            if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
                f.write(m_token.toUtf8()); f.close();
                QFile::setPermissions(path, QFile::ReadOwner | QFile::WriteOwner);
            }
        }
    }
    // Loads settings.
    // UI: settings section of the right-click panel.
    void loadSettings() {
        m_settings = QJsonObject{
            {"character", "desk-trio"}, {"perch", "dock-top"}, {"dockHeight", 92},
            {"size", 150}, {"voiceEnabled", true}, {"micEnabled", true},
            {"micShortcut", "Ctrl+Alt+M"}, {"micMode", "toggle"}, {"micSeconds", 5},
            {"ttsVoice", "kokoro:am_michael (natural)"}, {"piperModel", ""}, {"whisperModel", ""},
            {"voicePreset", "natural-dr"}, {"voiceRate", 1.08},
            {"voicePitch", 2}, {"voiceEngine", "auto"},
            {"animationsEnabled", true}, {"wander", true}, {"renderMode", "auto"},
            {"sequencesEnabled", true},
            {"checksEnabled", true}, {"checkAuditEnabled", false},
            {"bridgeEnabled", false}, {"bridgePostInbox", false},
            {"bridgeVoiceEnabled", false},
            {"autonomous", true}, {"jokesEnabled", true},
            {"adultHumor", false}, {"jokeMinutes", 4},
            {"anticSeconds", 35}, {"factsEnabled", true},
            {"factMinutes", 6}};
        QFile f(configDir() + "/settings.json");
        if (f.open(QIODevice::ReadOnly)) {
            QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
            for (auto it = o.begin(); it != o.end(); ++it) m_settings[it.key()] = it.value();
        }
        // Migrate the 0.9.2 slow/robotic presets the product owner rejected, and a
        // saved rough-m3 pick, to the faster natural defaults.
        double r = m_settings.value("voiceRate").toDouble(1.08);
        int p = m_settings.value("voicePitch").toInt(2);
        QString preset = m_settings.value("voicePreset").toString();
        if ((preset == "natural-dr" && r == 0.95 && p == -8)
            || (preset == "warm" && r == 0.85 && p == -16)) {
            m_settings["voiceRate"] = 1.08; m_settings["voicePitch"] = 2;
            m_settings["voicePreset"] = "natural-dr";
        }
        if (m_settings.value("ttsVoice").toString().startsWith("espeak:en+m3"))
            m_settings["ttsVoice"] = "kokoro:am_michael (natural)";
        // the product owner asked for different voice software: empty/espeak-default
        // picks move to Kokoro (falls back gracefully until installed).
        QString tv = m_settings.value("ttsVoice").toString();
        if (tv.isEmpty() || tv.startsWith("espeak:en-us+m1"))
            m_settings["ttsVoice"] = "kokoro:am_michael (natural)";
    }
    // Starts the API.
    // UI: companion API state shown in the right-click panel.
    void startApi() {
        m_server = new QTcpServer(this);
        connect(m_server, &QTcpServer::newConnection, this, [this]() {
            while (QTcpSocket *s = m_server->nextPendingConnection()) {
                connect(s, &QTcpSocket::readyRead, this, [this, s]() { handle(s); });
            }
        });
        if (!m_server->listen(QHostAddress::LocalHost, API_PORT))
            std::fprintf(stderr, "desktop-buddy: API port %d busy, hook-in disabled\n", API_PORT);
        else
            std::fprintf(stderr, "desktop-buddy: hook-in API http://127.0.0.1:%d (token in %s/token)\n",
                         API_PORT, qPrintable(configDir()));
    }
    // Replies the requested item.
    void reply(QTcpSocket *s, int code, const QJsonObject &o) {
        QByteArray body = QJsonDocument(o).toJson(QJsonDocument::Compact);
        QByteArray head = QString("HTTP/1.1 %1\r\nContent-Type: application/json\r\n"
                                  "Content-Length: %2\r\nConnection: close\r\n\r\n")
                              .arg(code).arg(body.size()).toUtf8();
        s->write(head + body); s->flush(); s->disconnectFromHost();
    }
    // ---- AI control validation: data only, whitelist step types.
    // No destruction/fire/check/voice/settings/shell steps, ever.
    bool validStep(const QJsonObject &in, QJsonObject &out, QStringList &errs,
                   int depth = 0) {
        static const QStringList types = {"say","animate","emote","antic",
            "walkTo","moveTo","runTo","follow","patrol","wait","weather",
            "joke","fact","face","jump","stop"};
        static const QStringList targets = {"left","right","center","dock",
            "dock-top","floor","trash","text","random","cursor","point"};
        QString type = in.value("type").toString();
        if (!types.contains(type)) {
            errs << "step type not allowed: " + type; return false;
        }
        out = QJsonObject{{"type", type}};
        auto numField = [&](const char *k, double lo, double hi) {
            if (!in.contains(k)) return;
            double v = in.value(k).toDouble(lo - 1);
            if (!in.value(k).isDouble() || v < lo || v > hi)
                errs << QString("step.%1 must be %2..%3").arg(k).arg(lo).arg(hi);
            else out[k] = v;
        };
        if (type == "say") {
            QString text = in.value("text").toString();
            if (text.isEmpty() || text.size() > 500)
                errs << "say step text must be 1..500 chars";
            out["text"] = text;
            out["speak"] = in.value("speak").toBool(true);
            QString anim = in.value("animation").toString();
            if (!anim.isEmpty()) {
                if (!builtinAnims().contains(anim) && !m_custom.contains(anim))
                    errs << "say step unknown animation: " + anim;
                else out["animation"] = anim;
            }
        }
        if (type == "animate" || type == "emote") {
            QString anim = in.value("animation").toString(
                in.value("emote").toString());
            if (!builtinAnims().contains(anim) && !m_custom.contains(anim))
                errs << "unknown animation: " + anim;
            out["animation"] = anim;
        }
        if (type == "antic") {
            QString antic = in.value("antic").toString();
            if (!builtinAnims().contains(antic) || !antic.contains('-'))
                errs << "unknown antic: " + antic;
            out["antic"] = antic;
        }
        if (type == "walkTo" || type == "moveTo" || type == "runTo"
            || type == "follow") {
            QString target = in.value("target").toString();
            if (!target.isEmpty() && !targets.contains(target))
                errs << "unknown target: " + target;
            if (!target.isEmpty()) out["target"] = target;
            numField("x", 0, 10000); numField("y", 0, 10000);
            numField("speed", 30, 420);
            if (in.contains("run")) out["run"] = in.value("run").toBool();
        }
        if (type == "patrol") {
            QJsonArray pts = in.value("points").toArray();
            if (depth > 0 || pts.isEmpty() || pts.size() > 12)
                errs << "patrol points must be 1..12";
            QJsonArray cleanPts;
            for (const QJsonValue &pv : pts) {
                QJsonObject pt = pv.toObject(), cleanPt;
                QString target = pt.value("target").toString();
                if (!target.isEmpty() && !targets.contains(target))
                    errs << "patrol unknown target: " + target;
                if (!target.isEmpty()) cleanPt["target"] = target;
                for (const char *k : {"x", "y"})
                    if (pt.contains(k)) {
                        double v = pt.value(k).toDouble(-1);
                        if (v < 0 || v > 10000) errs << "patrol coord range";
                        else cleanPt[k] = v;
                    }
                cleanPts.append(cleanPt);
            }
            out["points"] = cleanPts;
            numField("pauseSeconds", 0, 30); numField("speed", 30, 420);
            if (in.contains("run")) out["run"] = in.value("run").toBool();
        }
        if (type == "weather") {
            QString mode = in.value("mode").toString("confetti-rain");
            if (!QStringList{"confetti-rain","snow","leaves","star-rain"}
                    .contains(mode))
                errs << "unknown weather mode: " + mode;
            out["mode"] = mode;
        }
        if (type == "joke") {
            out["adult"] = in.value("adult").toBool(false);
            out["speak"] = in.value("speak").toBool(true);
            if (out.value("adult").toBool()
                && !m_settings.value("adultHumor").toBool(false))
                errs << "adult jokes off in Settings (Adult humor toggle)";
        }
        if (type == "fact") {
            QString cat = in.value("category").toString();
            if (!cat.isEmpty() && !QStringList{"bear","tech","space","nature"}.contains(cat))
                errs << "fact category must be bear|tech|space|nature";
            out["category"] = cat;
            out["speak"] = in.value("speak").toBool(true);
        }
        if (type == "face") {
            int f = in.value("facing").toInt(0);
            if (f != -1 && f != 1) errs << "face facing must be -1 or 1";
            else out["facing"] = f;
        }
        numField("seconds", 0.1, 120);
        return errs.isEmpty();
    }
    // Handles the requested item.
    void handle(QTcpSocket *s) {
        QByteArray data = s->readAll();
        // Wait for full body if Content-Length not yet satisfied.
        int split = data.indexOf("\r\n\r\n");
        if (split < 0) return;
        QString head = QString::fromUtf8(data.left(split));
        QByteArray body = data.mid(split + 4);
        int clen = 0;
        for (const QString &line : head.split("\r\n"))
            if (line.startsWith("Content-Length:", Qt::CaseInsensitive))
                clen = line.mid(15).trimmed().toInt();
        if (body.size() < clen) return; // readyRead fires again
        QStringList first = head.split("\r\n").first().split(' ');
        if (first.size() < 2) return reply(s, 400, {{"ok", false}, {"error", "bad request"}});
        QString method = first[0], path = first[1];
        QString query; int qi = path.indexOf('?');
        if (qi >= 0) { query = path.mid(qi+1); path = path.left(qi); }
        bool authed = head.contains("Authorization: Bearer " + m_token) ||
                      head.contains("X-Buddy-Token: " + m_token);
        if (path == "/health")
            return reply(s, 200, {{"ok", true}, {"app", "desktop-buddy"}, {"version", VERSION}});
        if (!authed) return reply(s, 401, {{"ok", false}, {"error", "bad or missing token"}});
        QJsonObject o = QJsonDocument::fromJson(body).object();
        const QStringList &anims = builtinAnims();
        auto knownAnim = [&](const QString &n) { return anims.contains(n) || m_custom.contains(n); };
        if (method == "GET" && path == "/animations") {
            QJsonArray a, custom;
            for (auto &n : anims) a.append(n);
            for (auto it = m_custom.begin(); it != m_custom.end(); ++it)
                custom.append(QJsonObject{{"name", it.key()},
                    {"character", it.value().value("character").toString()},
                    {"description", it.value().value("description").toString()},
                    {"author", it.value().value("author").toString()},
                    {"duration", it.value().value("duration")},
                    {"loop", it.value().value("loop")}});
            return reply(s, 200, {{"ok", true}, {"animations", a}, {"custom", custom}});
        }
        if (path.startsWith("/animations/")) {
            QString name = path.mid(12);
            if (method == "GET") {
                if (!m_custom.contains(name))
                    return reply(s, 404, {{"ok", false}, {"error", "no custom animation " + name}});
                return reply(s, 200, {{"ok", true}, {"animation", m_custom[name]}});
            }
            if (method == "DELETE") {
                if (!m_custom.contains(name))
                    return reply(s, 404, {{"ok", false}, {"error", "no custom animation " + name}});
                QString ch = m_custom[name].value("character").toString();
                if (ch.isEmpty()) ch = m_settings.value("character").toString("desk-trio");
                bool removed = QFile::remove(animDir(ch) + "/" + name + ".json");
                m_custom.remove(name);
                return reply(s, 200, {{"ok", true}, {"deleted", name}, {"fileRemoved", removed}});
            }
        }
        if (method == "POST" && path == "/animations") {
            // Invent on the fly: {animation:{...DSL...}, play:true, save:true}
            // or the DSL object directly. Validated/sandboxed, played now,
            // saved into the character pack overlay.
            QJsonObject defIn = o.contains("animation") && o.value("animation").isObject()
                ? o.value("animation").toObject() : o;
            QStringList errs;
            QJsonObject def = validateAnimation(defIn, errs);
            if (def.isEmpty()) {
                QJsonArray ea; for (auto &e : errs) ea.append(e);
                return reply(s, 400, {{"ok", false}, {"error", "invalid animation"}, {"errors", ea}});
            }
            bool save = o.value("save").toBool(true);
            bool saved = false;
            if (save) {
                if (def.value("character").toString().isEmpty())
                    def["character"] = m_settings.value("character").toString("desk-trio");
                saved = saveCustomAnimation(def);
                if (!saved)
                    return reply(s, 500, {{"ok", false}, {"error", "could not save into character pack"}});
                m_custom[def.value("name").toString()] = def;
            }
            if (o.value("play").toBool(true)) playCustom(def);
            return reply(s, 200, {{"ok", true}, {"name", def.value("name")},
                                  {"saved", saved}, {"played", o.value("play").toBool(true)},
                                  {"character", def.value("character")}});
        }
        // Destruction playground: fake damage painted only on the
        // buddy overlay; never touches real windows/icons/files.
        static const QStringList weapons = {"pistol","revolver","machine-gun",
            "minigun","shotgun","sniper","crossbow","laser","rocket","grenade",
            "grenade-launcher","dynamite","rock","hammer","sledgehammer",
            "mallet","jackhammer","axe","chainsaw","circular-saw","flamethrower",
            "paint-splat","stamp","ant-swarm","termite-swarm","magic-wand"};
        if (method == "GET" && (path == "/weapons" || path == "/destruction")) {
            QJsonArray a; for (const QString &w : weapons) a.append(w);
            return reply(s, 200, {{"ok", true}, {"weapons", a},
                {"safe", "overlay paint only; POST /destruction {action:repair} cleans it"},
                {"games", "POST {action:carnage|darts|archery|jenga|jigsaw} snapshot games/toys; {action:invite} he asks Erin"}});
        }
        if (method == "POST" && (path == "/destruction" || path == "/shout")) {
            QString action = o.value("action").toString(path == "/shout" ? "shout" : "on");
            QString weapon = o.value("weapon").toString();
            if (!weapon.isEmpty() && !weapons.contains(weapon))
                return reply(s, 400, {{"ok", false}, {"error", "unknown weapon: " + weapon}});
            if (!QStringList{"on","off","select","weapon","fire","shoot",
                             "repair","clean","shout","carnage","darts","archery","jenga","jigsaw","invite"}.contains(action))
                return reply(s, 400, {{"ok", false}, {"error", "unknown destruction action: " + action}});
            QJsonObject cmd = o;
            cmd["type"] = "destruction"; cmd["action"] = action;
            // clamp aim coords to a sane screen-ish range
            if (cmd.contains("x")) cmd["x"] = qBound(0.0, cmd.value("x").toDouble(), 10000.0);
            if (cmd.contains("y")) cmd["y"] = qBound(0.0, cmd.value("y").toDouble(), 10000.0);
            emit command(QString::fromUtf8(QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
            return reply(s, 200, {{"ok", true}, {"action", action}, {"weapon", weapon}});
        }
        if (method == "GET" && path == "/antics") {
            QJsonArray a;
            for (const QString &n : builtinAnims())
                if (n.contains('-') && n != "confetti-rain"
                    && n != "star-rain") a.append(n); // GUI antics
            return reply(s, 200, {{"ok", true}, {"antics", a}});
        }
        if (method == "GET" && path == "/icons") {
            QScreen *scr = QGuiApplication::primaryScreen();
            QSize sz = scr ? scr->size() : QSize(1920, 1080);
            return reply(s, 200, {{"ok", true},
                {"icons", desktopIcons(sz.width(), sz.height(),
                    m_settings.value("dockHeight").toInt(92))}});
        }

        if (method == "GET" && path == "/check-audit") {
            return reply(s, 200, {{"ok",true},
                {"enabled", m_settings.value("checkAuditEnabled").toBool(false)},
                {"storage","in-memory only; cleared on exit; never written to disk"},
                {"entries", m_checkAudit}});
        }
        if (method == "GET" && (path == "/check" || path.startsWith("/check/"))) {
            // Read-only whitelist checks; token required (above). No shell.
            QString kind = path == "/check" ? QString() : path.mid(7);
            if (kind.isEmpty()) {
                QJsonArray a; for (const QString &k : checkKinds()) a.append(k);
                return reply(s, 200, {{"ok",true},{"checks",a},
                    {"privacy","desktop names only; processes name+pid+RSS; network names/state; no file contents, cmdlines, addresses"}});
            }
            if (!checkKinds().contains(kind))
                return reply(s, 400, {{"ok",false},{"error","unknown check: "+kind},
                    {"checks", QJsonArray::fromStringList(checkKinds())}});
            QJsonObject r = check(kind);
            auditCheck(kind, r.value("ok").toBool());
            if (!r.value("ok").toBool()) return reply(s, 403, r);
            if (query.contains("speak=1") || query.contains("speak=true")) {
                QString text = r.value("summary").toString();
                QJsonArray sug = r.value("suggestions").toArray();
                if (!sug.isEmpty()) text += " Tip: " + sug.first().toString();
                QJsonObject cmd{{"type","say"},{"text",text},{"animation","think"}};
                emit command(QString::fromUtf8(QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
                speak(text); r["spoken"] = text;
            }
            return reply(s, 200, r);
        }
        if (method == "GET" && path == "/inbox") {
            QJsonArray a = m_inbox; m_inbox = QJsonArray();
            return reply(s, 200, {{"ok", true}, {"messages", a}});
        }
        if (method == "GET" && path == "/state")
            return reply(s, 200, {{"ok", true}, {"state", m_state}, {"settings", m_settings}});
        if (path == "/talk") {
            // KDE shortcut / buddyctl talk: start|stop|toggle push-to-talk.
            QString action = o.value("action").toString("toggle");
            bool ok = false;
            if (method == "GET") ok = true;
            else if (action == "start") ok = startListening(0);
            else if (action == "stop") ok = stopListening();
            else if (action == "toggle") ok = toggleListening();
            else return reply(s, 400, {{"ok",false},
                {"error","unknown talk action: " + action}});
            return reply(s, ok ? 200 : 503, {{"ok", ok},
                {"listening", m_listening}, {"action", action},
                {"shortcut", m_settings.value("micShortcut")},
                {"mode", m_settings.value("micMode")}});
        }
        if (method == "GET" && path == "/behaviors") {
            QJsonArray a, antics;
            for (const QString &n : anims) {
                a.append(n);
                if (n.contains('-') && !QStringList{"confetti-rain",
                        "star-rain"}.contains(n)) antics.append(n);
            }
            // Build nested objects stepwise: the old one-liner missed a
            // closing brace on "jokes", which swallowed the rest of
            // BuddyBackend (members included) into handle() and broke
            // the on-box compile with "expected '}' at end of input".
            QJsonObject jokes;
            jokes["clean"] = 72;
            jokes["adult"] = 54;
            jokes["adultEnabled"] =
                m_settings.value("adultHumor").toBool(false);
            QJsonObject facts;
            facts["total"] = 60;
            facts["categories"] =
                QJsonArray{"bear", "tech", "space", "nature"};
            facts["factsEnabled"] =
                m_settings.value("factsEnabled").toBool(true);
            QJsonObject behaviors;
            behaviors["ok"] = true;
            behaviors["animations"] = a;
            behaviors["antics"] = antics;
            behaviors["control"] = QJsonArray{"walkTo", "moveTo", "runTo",
                "follow", "patrol", "face", "jump", "stop"};
            behaviors["stepTypes"] = QJsonArray{"say", "animate", "emote",
                "antic", "walkTo", "moveTo", "runTo", "follow", "patrol",
                "wait", "weather", "joke", "fact", "face", "jump", "stop"};
            behaviors["targets"] = QJsonArray{"left", "right", "center",
                "dock", "floor", "trash", "text", "random", "cursor"};
            behaviors["jokes"] = jokes;
            behaviors["facts"] = facts;
            return reply(s, 200, behaviors);
        }
        if (method == "GET" && path == "/events") {
            int since = 0;
            for (const QString &kv : query.split('&'))
                if (kv.startsWith("since=")) since = kv.mid(6).toInt();
            QJsonArray a;
            for (const QJsonValue &ev : m_events)
                if (ev.toObject().value("seq").toInt() > since) a.append(ev);
            return reply(s, 200, {{"ok", true}, {"events", a},
                                  {"latestSeq", m_eventSeq}});
        }
        if (method == "GET" && path == "/queue")
            return reply(s, 200, {{"ok", true},
                {"queue", m_state.value("queue")}});
        if (method == "GET" && path == "/jokes")
            return reply(s, 200, {{"ok", true}, {"clean", 72},
                {"adult", 54},
                {"adultEnabled", m_settings.value("adultHumor").toBool(false)},
                {"jokesEnabled", m_settings.value("jokesEnabled").toBool(true)}});
        if (method == "POST" && path == "/joke") {
            bool adult = o.value("adult").toBool(false);
            if (adult && !m_settings.value("adultHumor").toBool(false))
                return reply(s, 403, {{"ok", false},
                    {"error", "adult jokes off in Settings (Adult humor toggle)"}});
            QJsonObject cmd{{"type", "joke"}, {"adult", adult},
                            {"speak", o.value("speak").toBool(true)}};
            emit command(QString::fromUtf8(
                QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
            addEvent("joke-request", adult ? "adult" : "clean");
            return reply(s, 200, {{"ok", true}, {"adult", adult}});
        }
        if (method == "GET" && path == "/facts")
            return reply(s, 200, {{"ok", true}, {"total", 60},
                {"categories", QJsonArray{"bear","tech","space","nature"}},
                {"factsEnabled", m_settings.value("factsEnabled").toBool(true)},
                {"factMinutes", m_settings.value("factMinutes").toInt(6)}});
        if (method == "POST" && path == "/fact") {
            QString cat = o.value("category").toString();
            if (!cat.isEmpty() && !QStringList{"bear","tech","space","nature"}.contains(cat))
                return reply(s, 400, {{"ok", false},
                    {"error", "fact category must be bear|tech|space|nature"}});
            QJsonObject cmd{{"type", "fact"}, {"category", cat},
                            {"speak", o.value("speak").toBool(true)}};
            emit command(QString::fromUtf8(
                QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
            addEvent("fact-request", cat.isEmpty() ? "random" : cat);
            return reply(s, 200, {{"ok", true}, {"category", cat}});
        }
        if (method == "POST" && path == "/control") {
            QString action = o.value("action").toString("walkTo");
            QJsonObject step = o; step["type"] = action;
            QJsonObject clean; QStringList errs;
            if (!QStringList{"walkTo","moveTo","runTo","follow","patrol",
                    "face","jump","stop"}.contains(action)
                || !validStep(step, clean, errs)) {
                QJsonArray ea; for (const QString &e : errs) ea.append(e);
                return reply(s, 400, {{"ok", false},
                    {"error", "invalid control action"}, {"errors", ea}});
            }
            clean["type"] = "control"; clean["action"] = action;
            clean["clearQueue"] = o.value("clearQueue").toBool(false);
            clean["replace"] = o.value("replace").toBool(false);
            emit command(QString::fromUtf8(
                QJsonDocument(clean).toJson(QJsonDocument::Compact)));
            addEvent("control", action);
            return reply(s, 200, {{"ok", true}, {"action", action}});
        }
        if (method == "POST" && (path == "/script" || path == "/queue")) {
            if (path == "/queue" && o.contains("action")) {
                QString qa = o.value("action").toString();
                if (!QStringList{"clear","pause","resume","skip"}.contains(qa))
                    return reply(s, 400, {{"ok", false},
                        {"error", "unknown queue action: " + qa}});
                QJsonObject cmd{{"type", "queue"}, {"action", qa}};
                emit command(QString::fromUtf8(
                    QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
                addEvent("queue", qa);
                return reply(s, 200, {{"ok", true}, {"action", qa}});
            }
            QJsonArray stepsIn = o.value("steps").toArray();
            if (stepsIn.isEmpty() || stepsIn.size() > 50)
                return reply(s, 400, {{"ok", false},
                    {"error", "steps must be 1..50"}});
            QJsonArray steps; QStringList errs;
            for (const QJsonValue &sv : stepsIn) {
                QJsonObject clean;
                if (validStep(sv.toObject(), clean, errs)) steps.append(clean);
            }
            if (!errs.isEmpty()) {
                QJsonArray ea; for (const QString &e : errs) ea.append(e);
                return reply(s, 400, {{"ok", false},
                    {"error", "invalid script"}, {"errors", ea}});
            }
            QJsonObject cmd{{"type", "script"}, {"steps", steps},
                {"replace", o.value("replace").toBool(true)},
                {"name", o.value("name").toString().left(60)}};
            emit command(QString::fromUtf8(
                QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
            addEvent("script", QString("%1 steps").arg(steps.size()));
            return reply(s, 200, {{"ok", true},
                                  {"queued", steps.size()}});
        }
        if (method == "DELETE" && path == "/queue") {
            QJsonObject cmd{{"type", "queue"}, {"action", "clear"}};
            emit command(QString::fromUtf8(
                QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
            return reply(s, 200, {{"ok", true}, {"action", "clear"}});
        }
        if (method == "POST" && (path == "/say" || path == "/animate" ||
                                 path == "/emote" || path == "/move" ||
                                 path == "/sequence" || path == "/antic")) {
            QString anim = o.value("animation").toString(
                o.value("emote").toString(o.value("sequence").toString(o.value("antic").toString())));
            if (!anim.isEmpty() && !knownAnim(anim))
                return reply(s, 400, {{"ok", false}, {"error", "unknown animation: " + anim}});
            if (m_custom.contains(anim) && path != "/move") {
                // Custom: ship the definition to QML with the command.
                o["type"] = "custom-animation"; o["definition"] = m_custom[anim];
                emit command(QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact)));
                if (path == "/say" && o.value("speak").toBool(true))
                    speak(o.value("text").toString());
                return reply(s, 200, {{"ok", true}, {"custom", true}});
            }
            o["type"] = (path == "/sequence" || path == "/antic") ? QString("animate") : path.mid(1);
            if (path == "/sequence" || path == "/antic") o["animation"] = anim;
            emit command(QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact)));
            if (path == "/say" && o.value("speak").toBool(true))
                speak(o.value("text").toString());
            return reply(s, 200, {{"ok", true}});
        }

        if (method == "POST" && path == "/voice-file") {
            // the companion agent's actual voice: bridge downloads a clip into
            // configDir/voice-inbox and asks us to play it. Localhost +
            // token (above), path must stay inside that inbox, audio
            // extensions + size cap only. Never a URL, never shell.
            if (!m_settings.value("voiceEnabled").toBool(true))
                return reply(s, 403, {{"ok", false}, {"error", "voice off in Settings"}});
            QString inbox = QFileInfo(configDir() + "/voice-inbox").canonicalFilePath();
            QString file = QFileInfo(o.value("path").toString()).canonicalFilePath();
            QString ext = QFileInfo(file).suffix().toLower();
            if (inbox.isEmpty() || file.isEmpty() || !file.startsWith(inbox + "/")
                || !QStringList{"wav","mp3","ogg","opus","m4a","flac"}.contains(ext)
                || QFileInfo(file).size() <= 0
                || QFileInfo(file).size() > 8 * 1024 * 1024)
                return reply(s, 400, {{"ok", false},
                    {"error", "voice file must be audio <=8MB inside voice-inbox"}});
            QString player = which({"pw-play", "paplay", "aplay", "ffplay", "mpv"});
            if (player.isEmpty())
                return reply(s, 503, {{"ok", false}, {"error", "no audio player found"}});
            stopProc(m_tts);
            QStringList pargs = player.endsWith("ffplay")
                ? QStringList{"-nodisp", "-autoexit", "-loglevel", "quiet", file}
                : player.endsWith("mpv")
                ? QStringList{"--no-video", "--really-quiet", file}
                : QStringList{file};
            m_tts = new QProcess(this);
            m_tts->start(player, pargs);
            QString caption = o.value("caption").toString().left(500);
            if (caption.isEmpty()) caption = "Dr. Useful";
            QJsonObject cmd{{"type", "say"}, {"text", caption},
                            {"animation", "talk"}};
            emit command(QString::fromUtf8(
                QJsonDocument(cmd).toJson(QJsonDocument::Compact)));
            std::fprintf(stderr, "desktop-buddy: playing Dr voice clip %s\\n",
                         qPrintable(QFileInfo(file).fileName()));
            return reply(s, 200, {{"ok", true}, {"playing", QFileInfo(file).fileName()},
                                  {"caption", caption}});
        }
        if (method == "POST" && path == "/state") {
            m_state = o; return reply(s, 200, {{"ok", true}});
        }
        return reply(s, 404, {{"ok", false}, {"error", "unknown route " + method + " " + path}});
    }

    QQuickWindow *m_window = nullptr;
    QTcpServer *m_server = nullptr;
    QProcess *m_tts = nullptr, *m_rec = nullptr, *m_snapshotProc = nullptr;
    QString m_snapshotPath;
    QTimer *m_micTimer = nullptr;
    bool m_listening = false;
    QString m_micWav, m_micStt, m_shortcutStatus =
        "Mic shortcut: not registered yet (right-click buddy -> Settings).";
    QString m_pendingCombo;
    bool m_portalConnected = false;
#ifdef HAVE_QT_DBUS
    QDBusObjectPath m_portalSession;
#endif
    QString m_token, m_lastRegion;
    QJsonObject m_settings, m_state;
    QJsonArray m_inbox;
    QJsonArray m_events; // AI event ring, in-memory, last 200
    int m_eventSeq = 0;
    QJsonArray m_checkAudit; // optional, off default, in-memory only
    QMap<QString, QJsonObject> m_custom;
    QString m_gpuInfo;
};

// Program entry point: parses arguments and runs the application.
int main(int argc, char *argv[]) {
    bool checkQml = false, noLayerShell = false, force2d = false;
    for (int i = 1; i < argc; ++i) {
        if (!std::strcmp(argv[i], "--version")) { std::printf("desktop-buddy %s\n", VERSION); return 0; }
        if (!std::strcmp(argv[i], "--check-qml")) checkQml = true;
        if (!std::strcmp(argv[i], "--no-layer-shell")) noLayerShell = true;
        if (!std::strcmp(argv[i], "--2d")) force2d = true;
        if (!std::strcmp(argv[i], "--help")) {
            std::printf("Cargo Toys-Build Break %s\nUsage: desktop-buddy [--no-layer-shell] [--2d]\n"
                        "True 3D GPU paperclip/paper/pencil by default (QtQuick3D/OpenGL); --2d forces loud 2D fallback.\n"
                        "Hook-in API: http://127.0.0.1:%d (token ~/.config/desktop-buddy/token)\n"
                        "Control it: buddyctl say \"hi\" | buddyctl walk-to right | buddyctl follow cursor | buddyctl script show.json | buddyctl joke | buddyctl fact | buddyctl animate dance\n", VERSION, API_PORT);
            return 0;
        }
    }
    if (checkQml) { qputenv("QSG_RHI_BACKEND", "software"); qputenv("QT_QUICK_BACKEND", "software"); }
    else { // GPU always (the product owner's rule), software only loud fallback
        qputenv("QSG_RHI_BACKEND", "opengl"); qunsetenv("QT_QUICK_BACKEND");
        QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
        QSurfaceFormat fmt = QSurfaceFormat::defaultFormat();
        fmt.setSamples(0); // perf: no MSAA on the full-screen transparent surface (HD 4600)
        fmt.setAlphaBufferSize(8);
        QSurfaceFormat::setDefaultFormat(fmt);
    }
    // Returns the app.
    QApplication app(argc, argv);
    QCoreApplication::setOrganizationName("BrightCool");
    QCoreApplication::setApplicationName("desktop-buddy"); // compat: settings path
    QCoreApplication::setApplicationDisplayName("Cargo Toys-Build Break");
    BuddyBackend backend;
    QQmlApplicationEngine engine;
    engine.addImportPath(":/"); // the product owner's dock fix, same here
    engine.rootContext()->setContextProperty("Buddy", &backend);
    engine.load(QUrl("qrc:/buddy/Main.qml"));
    if (engine.rootObjects().isEmpty()) {
        std::fprintf(stderr, "desktop-buddy: QML failed to load\n"); return 1;
    }
    if (checkQml) {
        QQmlComponent bear(&engine, QUrl("qrc:/buddy/DeskTrio3D.qml"));
        if (bear.isError())
            std::printf("desktop-buddy: WARNING QtQuick3D unavailable (%s) — "
                        "2D fallback will be used; install qml6-module-qtquick3d\n",
                        qPrintable(bear.errorString().trimmed()));
        else
            std::printf("desktop-buddy: QtQuick3D desk-trio QML OK (true 3D GPU)\n");
        std::printf("desktop-buddy: QML check OK\n"); return 0;
    }
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    backend.setWindow(window);
    if (force2d) {
        backend.saveSettings("{\"renderMode\":\"2d\"}");
        std::fprintf(stderr, "desktop-buddy: LOUD FALLBACK: --2d given, 2D canvas trio (no 3D GPU)\n");
    }
    // Log the real GPU adapter by name once the scene graph is up
    // (the product owner's rule: hardware GPU, software only as loud fallback).
    QObject::connect(window, &QQuickWindow::sceneGraphInitialized, window,
                     [window, &backend]() {
        QString api = "unknown";
        if (auto *ri = window->rendererInterface()) {
            switch (ri->graphicsApi()) {
            case QSGRendererInterface::OpenGL: api = "OpenGL"; break;
            case QSGRendererInterface::Vulkan: api = "Vulkan"; break;
            case QSGRendererInterface::Metal: api = "Metal"; break;
            case QSGRendererInterface::Direct3D11: api = "Direct3D11"; break;
            case QSGRendererInterface::Software: api = "SOFTWARE"; break;
            default: break;
            }
        }
        QString adapter = "unknown adapter";
        if (QOpenGLContext *ctx = QOpenGLContext::currentContext()) {
            QOpenGLFunctions *f = ctx->functions();
            auto str = [&](GLenum n) {
                const GLubyte *v = f->glGetString(n);
                return v ? QString::fromLatin1(reinterpret_cast<const char *>(v))
                         : QString("?");
            };
            adapter = str(GL_RENDERER) + " | " + str(GL_VENDOR)
                      + " | GL " + str(GL_VERSION);
        }
        QString info = api + " — " + adapter;
        backend.setGpuInfo(info);
        if (api == "SOFTWARE" || adapter.contains("llvmpipe", Qt::CaseInsensitive)
            || adapter.contains("softpipe", Qt::CaseInsensitive))
            std::fprintf(stderr, "desktop-buddy: LOUD FALLBACK: software rendering (%s); "
                                 "3D trio will be slow — check GPU drivers\n", qPrintable(info));
        else
            std::fprintf(stderr, "desktop-buddy: 3D GPU renderer: %s\n", qPrintable(info));
    });
    bool layerShell = false;
#ifdef HAVE_LAYER_SHELL
    if (!noLayerShell && QGuiApplication::platformName().contains("wayland")) {
        auto *ls = LayerShellQt::Window::get(window);
        ls->setScope("desktop-buddy");
        ls->setLayer(LayerShellQt::Window::LayerOverlay);
        // Anchors is QFlags<Anchor> with no operator| for bare enum values
        // on this LayerShellQt: enum|enum decays to int (on-box compile
        // error). Build the flags object first, then OR into it.
        LayerShellQt::Window::Anchors anchors(LayerShellQt::Window::AnchorTop);
        anchors |= LayerShellQt::Window::AnchorBottom;
        anchors |= LayerShellQt::Window::AnchorLeft;
        anchors |= LayerShellQt::Window::AnchorRight;
        ls->setAnchors(anchors);
        ls->setExclusiveZone(0); // overlay, reserves nothing
        ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
        layerShell = true;
    }
#else
    Q_UNUSED(noLayerShell);
#endif
    if (!layerShell)
        std::fprintf(stderr, "desktop-buddy: layer-shell unavailable, X11 always-on-top fallback\n");
    window->show();
    return app.exec();
}
#include "main.moc"
