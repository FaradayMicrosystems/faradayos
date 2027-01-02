// FaradayOS Dusk: the FaradayOS lock screen and sign-in screen.
// A Queensland sunset painted like a Chinese ink landscape: the Glass House Mountains in mist, gum trees,
// and flying foxes that cross now and then (random times, random group sizes, never more than 6 on screen).
// The Faraday Microsystems logo sits where a painter's seal would, lower left, softly glowing.
//
// One file serves both screens (a qylock skin): SDDM loads it as the sign-in screen, and Ryoku's in-session
// lock (Quickshell WlSessionLock + its SDDM shim) loads it as the lock screen. It talks to them only through
// the SDDM theme API: sddm.login(), sddm.reboot()/powerOff()/suspend(), userModel, sessionModel and the
// loginSucceeded / loginFailed / informationMessage / surfaceRevealed signals.
// Art sources: branding/lockscreen/ in the FaradayOS repo.
import QtQuick
import QtQuick.Window

Rectangle {
    id: root
    width: Screen.width
    height: Screen.height
    color: "#000000"

    // Set by the lock host and the greeter host.
    property bool clock24h: true
    property var clockLocale: Qt.locale()

    // The in-session lock's shim sets fingerprintHint; a real SDDM greeter has no such property.
    readonly property bool isSessionLock: typeof sddm !== "undefined" && sddm !== null && sddm.fingerprintHint === true
    readonly property bool isGreeter: !isSessionLock
    readonly property bool fpVisible: isSessionLock && sddm.fingerprintReady === true
    readonly property string fpState: isSessionLock ? (sddm.fingerprintState || "idle") : "idle"

    // The art is painted at 2560x1440; everything is sized from the screen height.
    readonly property real s: height / 1440
    readonly property color paper: "#ffeadb"

    FontLoader { id: fThin; source: "font/Exo2-ExtraLightItalic.ttf" }
    FontLoader { id: fLight; source: "font/Exo2-LightItalic.ttf" }
    FontLoader { id: fMedium; source: "font/Exo2-MediumItalic.ttf" }

    // ── the painting ────────────────────────────────────────────────────────
    Item {
        id: scene
        anchors.fill: parent
        opacity: 0

        Image {
            id: backdrop
            anchors.fill: parent
            source: "art/backdrop.jpg"
            fillMode: Image.PreserveAspectCrop
            asynchronous: false
            smooth: true
        }

        // Mist drifts slowly to and fro over the valley (two sheets, opposite ways).
        Image {
            id: mistA
            width: parent.width * 1.16; height: parent.height
            source: "art/mist.png"; fillMode: Image.Stretch; smooth: true
            property real t: 0
            x: -parent.width * 0.08 + Math.sin(t) * parent.width * 0.06
            opacity: 0.85 + Math.sin(t * 1.7) * 0.15
            NumberAnimation on t { from: 0; to: Math.PI * 2; duration: 140000; loops: Animation.Infinite; running: scene.opacity > 0 }
        }
        Image {
            width: parent.width * 1.16; height: parent.height
            source: "art/mist.png"; fillMode: Image.Stretch; smooth: true
            transform: Scale { origin.x: width / 2; xScale: -1 }
            property real t: 1.3
            x: -parent.width * 0.08 - Math.sin(t) * parent.width * 0.05
            y: parent.height * 0.02
            opacity: 0.35 + Math.sin(t * 1.3) * 0.15
            NumberAnimation on t { from: 1.3; to: 1.3 + Math.PI * 2; duration: 190000; loops: Animation.Infinite; running: scene.opacity > 0 }
        }

        // Flying foxes fly behind the foreground gums.
        Item { id: batLayer; anchors.fill: parent }

        Image {
            anchors.fill: parent
            source: "art/gums.png"
            fillMode: Image.PreserveAspectCrop
            smooth: true
        }

        // Faraday Microsystems logo: lower left, where the seal goes. At most 1/16 of the screen (it is
        // about 1/30 at 16:9). The glow breathes but is kept tight, so it lights nothing around it.
        Item {
            id: seal
            readonly property real aspect: 960 / 439
            width: Math.min(root.width * 0.19, Math.sqrt(aspect * root.width * root.height / 20))
            height: width / aspect
            x: root.width * 0.045
            y: root.height - height - root.height * 0.066
            Image {
                id: glow
                source: "art/logo-glow.png"
                width: seal.width * 1120 / 960; height: seal.height * 599 / 439
                anchors.centerIn: parent
                smooth: true
                property real t: 0
                opacity: 0.55 + Math.sin(t) * 0.30
                NumberAnimation on t { from: 0; to: Math.PI * 2; duration: 5200; loops: Animation.Infinite; running: scene.opacity > 0 }
            }
            Image { anchors.fill: parent; source: "art/logo.png"; smooth: true; mipmap: true }
        }

        // Quiet clock, lower right.
        Column {
            id: clockBox
            anchors.right: parent.right
            anchors.rightMargin: root.width * 0.047
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.height * 0.078
            spacing: 2 * root.s
            Text {
                id: timeText
                anchors.right: parent.right
                color: Qt.rgba(1, 0.925, 0.86, 0.80)
                font.family: fThin.name; font.pixelSize: 78 * root.s; font.letterSpacing: 4 * root.s
                style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.25)
            }
            Text {
                id: dateText
                anchors.right: parent.right
                color: Qt.rgba(1, 0.886, 0.80, 0.58)
                font.family: fLight.name; font.pixelSize: 24 * root.s; font.letterSpacing: 8 * root.s
            }
        }
    }

    // ── the clock ───────────────────────────────────────────────────────────
    function tick() {
        var d = new Date()
        timeText.text = root.clock24h ? Qt.formatTime(d, "HH:mm") : Qt.formatTime(d, "h:mm AP")
        dateText.text = root.clockLocale.toString(d, "dddd d MMMM").toUpperCase()
    }
    onClock24hChanged: tick()
    onClockLocaleChanged: tick()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.tick() }

    // ── flying foxes ────────────────────────────────────────────────────────
    // A group of 1 to 6 comes at a random time (every 6 to 40 s); never more than 6 are on screen.
    readonly property int maxBats: 6
    property int liveBats: 0
    function rand(a, b) { return a + Math.random() * (b - a) }
    function launchGroup() {
        var room = root.maxBats - root.liveBats
        if (room <= 0 || scene.opacity <= 0)
            return
        // small groups are more common than big ones: 1,1,1,2,2,3,4,5,6 ...
        var n = Math.min(room, 1 + Math.floor(Math.pow(Math.random(), 1.8) * 6))
        var ltr = Math.random() < 0.5
        var band = rand(0.10, 0.42) * root.height           // height in the sky for this group
        var depth = rand(0.28, 0.55)                        // closer groups are bigger and faster
        var dur = rand(16000, 26000) * (0.45 / depth)
        for (var i = 0; i < n; i++) {
            var b = batComp.createObject(batLayer, {
                ltr: ltr,
                y0: band + rand(-0.07, 0.07) * root.height,
                drift: rand(-0.10, 0.06) * root.height,
                size: 220 * root.s * depth * rand(0.8, 1.15),
                duration: dur * rand(0.9, 1.12),
                startDelay: i === 0 ? 0 : rand(150, 2600) * i,
                flap: Math.round(rand(85, 125)),
                bob: rand(0.006, 0.018) * root.height,
                phase: rand(0, 6.28)
            })
            if (b) root.liveBats++
        }
    }
    Timer {
        id: batTimer
        interval: 6000
        running: scene.opacity > 0
        repeat: true
        onTriggered: { root.launchGroup(); interval = Math.round(root.rand(6000, 40000)) }
    }
    Component {
        id: batComp
        Item {
            id: bat
            property bool ltr: true
            property real y0: 0
            property real drift: 0
            property real size: 80
            property int duration: 20000
            property int startDelay: 0
            property int flap: 100
            property real bob: 10
            property real phase: 0
            property real p: 0
            width: size; height: size
            visible: p > 0
            x: ltr ? (-size + p * (root.width + 2 * size)) : (root.width + size - p * (root.width + 2 * size)) - size
            y: y0 + drift * p + Math.sin(p * 18 + phase) * bob
            rotation: (ltr ? 1 : -1) * (drift > 0 ? 6 : -4)
            AnimatedSprite {
                anchors.fill: parent
                source: "art/bat.png"
                frameCount: 8; frameWidth: 220; frameHeight: 220
                frameDuration: bat.flap
                interpolate: false
                running: bat.visible
                currentFrame: Math.floor(Math.random() * 8)
            }
            SequentialAnimation {
                running: true
                PauseAnimation { duration: bat.startDelay }
                NumberAnimation { target: bat; property: "p"; from: 0.0001; to: 1; duration: bat.duration }
                ScriptAction { script: { root.liveBats = Math.max(0, root.liveBats - 1); bat.destroy() } }
            }
        }
    }

    // ── users and sessions (sign-in screen) ─────────────────────────────────
    property int userIndex: (typeof userModel !== "undefined" && userModel && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int sessionIndex: (typeof sessionModel !== "undefined" && sessionModel && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    Repeater {
        id: users
        model: typeof userModel !== "undefined" ? userModel : null
        delegate: Item { property string uName: model.realName || model.name || ""; property string uLogin: model.name || "" }
    }
    Repeater {
        id: sessions
        model: typeof sessionModel !== "undefined" ? sessionModel : null
        delegate: Item { property string sName: model.name || "" }
    }
    function userAt(i) { return (i >= 0 && i < users.count) ? users.itemAt(i) : null }
    function loginName() {
        var u = userAt(root.userIndex)
        if (u && u.uLogin) return u.uLogin
        return (typeof userModel !== "undefined" && userModel && userModel.lastUser) ? userModel.lastUser : ""
    }
    function displayName() {
        var u = userAt(root.userIndex)
        var n = (u && u.uName) ? u.uName : root.loginName()
        return n.charAt(0).toUpperCase() + n.slice(1)
    }
    function sessionName() {
        var it = (root.sessionIndex >= 0 && root.sessionIndex < sessions.count) ? sessions.itemAt(root.sessionIndex) : null
        return it ? it.sName : ""
    }

    // ── the prompt: hidden until a key is pressed or the mouse moves ───────
    property bool promptShown: false
    property bool busy: false
    property string message: ""
    function showPrompt() {
        root.promptShown = true
        hideTimer.restart()
        pass.forceActiveFocus()
    }
    Timer {
        id: hideTimer
        interval: 30000
        onTriggered: if (pass.text.length === 0 && !root.busy) { root.promptShown = false; root.message = "" } else restart()
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.ArrowCursor
        property real lx: -1
        property real ly: -1
        onPositionChanged: (m) => {
            // the first event is where the pointer already was; show on real movement only
            if (lx >= 0 && Math.abs(m.x - lx) + Math.abs(m.y - ly) > 6) root.showPrompt()
            lx = m.x; ly = m.y
        }
        onPressed: root.showPrompt()
    }

    Item {
        id: prompt
        anchors.fill: parent
        opacity: root.promptShown ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

        Image {
            source: "art/shade.png"
            width: 1400 * root.s; height: 640 * root.s
            anchors.horizontalCenter: parent.horizontalCenter
            y: line.y - height * 0.55
            smooth: true
        }

        Text {
            id: who
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: line.top
            anchors.bottomMargin: 30 * root.s
            text: root.displayName().toUpperCase()
            color: Qt.rgba(1, 0.92, 0.86, 0.88)
            font.family: fLight.name; font.pixelSize: 28 * root.s; font.letterSpacing: 12 * root.s
            MouseArea {
                anchors.fill: parent; anchors.margins: -10 * root.s
                enabled: root.isGreeter && users.count > 1
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: { root.userIndex = (root.userIndex + 1) % users.count; pass.text = ""; root.message = ""; root.showPrompt() }
            }
        }

        // The password line is a circuit trace: a pad at each end, like the line in the FaradayOS logo.
        Item {
            id: line
            width: 620 * root.s; height: 64 * root.s
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.height * 0.705
            property real shakeX: 0
            transform: Translate { x: line.shakeX }

            TextInput {
                id: pass
                anchors.fill: parent
                anchors.leftMargin: 30 * root.s; anchors.rightMargin: 30 * root.s
                echoMode: TextInput.Password
                passwordCharacter: "•"
                passwordMaskDelay: 0
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                color: Qt.rgba(1, 0.93, 0.87, 0.95)
                selectionColor: "#DD5B2C"
                font.family: fMedium.name; font.pixelSize: 46 * root.s; font.letterSpacing: 8 * root.s
                clip: true
                focus: true
                enabled: !root.busy
                cursorDelegate: Rectangle {
                    width: 2 * root.s; color: "#ffb347"
                    visible: pass.activeFocus && root.promptShown
                    SequentialAnimation on opacity { loops: Animation.Infinite; NumberAnimation { to: 0; duration: 530 } NumberAnimation { to: 1; duration: 530 } }
                }
                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Escape) { pass.text = ""; root.message = ""; root.promptShown = false; e.accepted = true; return }
                    root.showPrompt()
                    e.accepted = false
                }
                Keys.onReturnPressed: root.submit()
                Keys.onEnterPressed: root.submit()
                onTextChanged: { if (text.length > 0) { root.showPrompt(); if (root.message !== "" && !root.busy) root.message = "" } }
            }
            Rectangle {
                id: trace
                anchors.bottom: parent.bottom
                x: 10 * root.s; width: parent.width - 20 * root.s; height: Math.max(1, 2 * root.s)
                color: root.busy ? "#ffb347" : (pass.text.length > 0 ? "#ff8a3a" : "#DD5B2C")
                opacity: 0.85
                Behavior on color { ColorAnimation { duration: 250 } }
            }
            Rectangle { width: 11 * root.s; height: width; radius: width / 2; color: trace.color; anchors.verticalCenter: trace.verticalCenter; x: 0 }
            Rectangle { width: 11 * root.s; height: width; radius: width / 2; color: trace.color; anchors.verticalCenter: trace.verticalCenter; x: parent.width - width }
        }

        Text {
            id: hint
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: line.bottom
            anchors.topMargin: 22 * root.s
            text: root.message !== "" ? root.message
                : root.busy ? "ONE MOMENT"
                : (typeof keyboard !== "undefined" && keyboard && keyboard.capsLock) ? "CAPS LOCK IS ON"
                : root.fpVisible ? (root.fpState === "fail" ? "FINGERPRINT NOT RECOGNISED. TYPE YOUR PASSWORD"
                                    : "TYPE YOUR PASSWORD OR TOUCH THE FINGERPRINT READER")
                : root.isGreeter ? "ENTER TO SIGN IN" : "ENTER TO UNLOCK"
            color: root.message !== "" ? "#ffb08a" : Qt.rgba(1, 0.88, 0.80, 0.55)
            font.family: fLight.name; font.pixelSize: 19 * root.s; font.letterSpacing: 7 * root.s
        }

        // Session (sign-in screen only) and power, small and quiet along the bottom centre.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.height * 0.085
            spacing: 46 * root.s
            Quiet {
                visible: root.isGreeter && sessions.count > 1
                label: root.sessionName()
                onClicked: { root.sessionIndex = (root.sessionIndex + 1) % sessions.count; root.showPrompt() }
            }
            Quiet { label: "Sleep"; visible: typeof sddm !== "undefined" && sddm && (sddm.canSuspend === undefined || sddm.canSuspend); onClicked: if (typeof sddm !== "undefined" && sddm) sddm.suspend() }
            Quiet { label: "Restart"; onClicked: if (typeof sddm !== "undefined" && sddm) sddm.reboot() }
            Quiet { label: "Shut down"; onClicked: if (typeof sddm !== "undefined" && sddm) sddm.powerOff() }
        }
    }

    component Quiet: Text {
        id: q
        property string label: ""
        signal clicked()
        text: label.toUpperCase()
        color: qm.containsMouse ? "#ffb347" : Qt.rgba(1, 0.88, 0.80, 0.55)
        font.family: fLight.name; font.pixelSize: 17 * root.s; font.letterSpacing: 6 * root.s
        Behavior on color { ColorAnimation { duration: 180 } }
        MouseArea { id: qm; anchors.fill: parent; anchors.margins: -8 * root.s; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: q.clicked() }
    }

    // ── signing in / unlocking ──────────────────────────────────────────────
    function submit() {
        if (root.busy) return
        if (pass.text.length === 0) { root.showPrompt(); return }
        root.busy = true
        root.message = ""
        watchdog.restart()
        if (typeof sddm !== "undefined" && sddm)
            sddm.login(root.loginName(), pass.text, root.isGreeter ? root.sessionIndex : 0)
    }
    function resetPrompt(msg) {
        watchdog.stop()
        root.busy = false
        pass.text = ""
        root.message = msg
        root.showPrompt()
    }
    Timer { id: watchdog; interval: 10000; onTriggered: root.resetPrompt("") }
    SequentialAnimation {
        id: shake
        NumberAnimation { target: line; property: "shakeX"; to: 14 * root.s; duration: 55; easing.type: Easing.InOutSine }
        NumberAnimation { target: line; property: "shakeX"; to: -12 * root.s; duration: 70; easing.type: Easing.InOutSine }
        NumberAnimation { target: line; property: "shakeX"; to: 7 * root.s; duration: 60; easing.type: Easing.InOutSine }
        NumberAnimation { target: line; property: "shakeX"; to: 0; duration: 50; easing.type: Easing.InOutSine }
    }
    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        ignoreUnknownSignals: true
        function onLoginFailed() { root.resetPrompt("WRONG PASSWORD. TRY AGAIN"); shake.start() }
        function onLoginSucceeded() { watchdog.stop(); root.busy = true; fadeOut.start() }
        function onInformationMessage(m) { if (m) { root.message = String(m).toUpperCase(); root.showPrompt() } }
        function onSurfaceRevealed() { root.reveal() }
    }

    // ── showing the painting ────────────────────────────────────────────────
    // The sign-in screen fades in as soon as it loads. The lock screen fades in when the lock host says every
    // screen is covered (surfaceRevealed), or after 1.5 s at the latest, so it is never left black.
    NumberAnimation { id: fadeIn; target: scene; property: "opacity"; to: 1; duration: 1100; easing.type: Easing.InOutQuad }
    NumberAnimation { id: fadeOut; targets: [scene, prompt]; property: "opacity"; to: 0; duration: 350 }
    function reveal() { if (scene.opacity < 1 && !fadeIn.running && !root.busy) fadeIn.start() }
    Timer { interval: root.isSessionLock ? 1500 : 10; running: true; onTriggered: root.reveal() }
    Timer { interval: 300; running: true; onTriggered: pass.forceActiveFocus() }

    Component.onCompleted: {
        tick()
        // the first flock comes a little after the screen appears
        batTimer.interval = Math.round(rand(3000, 12000))
    }
}
