pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Ryoku.Ui
import Ryoku.Ui.Singletons

// One green or red screen: each check with its result, and a button for every fix it has.
// All the work is done by /usr/bin/faraday-health; this file only shows what it says.
Rectangle {
    id: root

    color: Tokens.paper
    focus: true
    implicitWidth: 900
    implicitHeight: 680

    readonly property color good: "#3fbf7f"
    readonly property color bad: "#e5534b"
    readonly property color amber: "#d9a33b"

    property var data: null
    property bool busy: true
    property string message: ""
    // checks | report (FARADAY_HEALTH_PAGE=report opens the report preview first)
    property string page: Quickshell.env("FARADAY_HEALTH_PAGE") === "report" ? "report" : "checks"
    property string reportText: ""
    readonly property var results: root.data ? root.data.results : []
    readonly property var open: root.results.filter(r => r.status === "fail" && !r.ignored)
    property real arrival: 0

    NumberAnimation on arrival { from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }

    function tone(r) {
        return r.status === "ok" ? root.good : (r.status === "fail" && !r.ignored) ? root.bad : root.amber;
    }
    function recheck() {
        if (checker.running)
            return;
        root.busy = true;
        checker.running = true;
    }
    function runFix(id) {
        if (fixer.running)
            return;
        root.message = "Working on it...";
        fixer.command = ["/usr/bin/faraday-health", "--fix", id];
        fixer.running = true;
    }
    function ignore(id) {
        ignorer.command = ["/usr/bin/faraday-health", "--ignore", id];
        ignorer.running = true;
    }
    function showReport() {
        root.page = "report";
        root.reportText = "Collecting...";
        reporter.running = true;
    }

    Component.onCompleted: {
        checker.running = true;
        if (root.page === "report")
            root.showReport();
    }
    Keys.onEscapePressed: root.page === "report" ? root.page = "checks" : Qt.quit()

    Process {
        id: checker
        command: ["/usr/bin/faraday-health", "--check", "--json"]
        stdout: StdioCollector {
            id: checkOut
            onStreamFinished: {
                try {
                    root.data = JSON.parse(checkOut.text);
                } catch (e) {
                    root.message = "The health check could not run. In a terminal: faraday-health --check";
                }
                root.busy = false;
            }
        }
    }
    Process {
        id: fixer
        stdout: StdioCollector {
            id: fixOut
            onStreamFinished: {
                root.message = fixOut.text.trim();
                root.recheck();
            }
        }
    }
    Process {
        id: ignorer
        onExited: root.recheck()
    }
    Process {
        id: reporter
        command: ["/usr/bin/faraday-health", "--report"]
        stdout: StdioCollector {
            id: reportOut
            onStreamFinished: root.reportText = reportOut.text
        }
    }
    Process {
        id: sender
        command: ["/usr/bin/faraday-health", "--send"]
        stdout: StdioCollector {
            id: sendOut
            onStreamFinished: root.message = sendOut.text.trim()
        }
    }
    Process {
        id: saver
        command: ["/usr/bin/faraday-health", "--report", "--save"]
        stdout: StdioCollector {
            id: saveOut
            onStreamFinished: root.message = "Saved to " + saveOut.text.trim()
        }
    }

    // ------------------------------------------------------------ top bar
    Item {
        id: topBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 64
        opacity: root.arrival

        Row {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.s6
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.s3

            Image {
                width: 32
                height: 32
                source: "file:///usr/share/faraday/brand/mark.svg"
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(64, 64)
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    text: "FARADAYOS"
                    color: Tokens.ink
                    font.family: Tokens.ui
                    font.pixelSize: Tokens.fSmall
                    font.weight: Font.DemiBold
                    font.letterSpacing: Tokens.trackMark
                }
                Text {
                    text: root.page === "report" ? "HEALTH  /  REPORT" : "HEALTH"
                    color: Tokens.inkFaint
                    font.family: Tokens.mono
                    font.pixelSize: Tokens.fTiny
                    font.letterSpacing: Tokens.trackLabel
                }
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.s6
            anchors.verticalCenter: parent.verticalCenter
            text: root.data ? root.data.version + (root.data.live ? "  LIVE USB" : "") : ""
            color: Tokens.inkFaint
            font.family: Tokens.mono
            font.pixelSize: Tokens.fTiny
            font.letterSpacing: Tokens.trackLabel
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Tokens.line
        }
    }

    // ------------------------------------------------------------ the checks
    Item {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topBar.bottom
        anchors.bottom: status.top
        anchors.margins: Tokens.s6
        anchors.topMargin: Tokens.s5
        opacity: root.arrival
        visible: root.page === "checks"

        Row {
            id: verdict
            spacing: Tokens.s4
            Rectangle {
                width: 44
                height: 44
                radius: 22
                anchors.verticalCenter: parent.verticalCenter
                color: root.busy && !root.data ? Tokens.line : root.open.length ? root.bad : root.good
                Text {
                    anchors.centerIn: parent
                    text: root.busy && !root.data ? "…" : root.open.length ? "!" : "✓"
                    color: "white"
                    font.family: Tokens.ui
                    font.pixelSize: 24
                    font.weight: Font.Bold
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    text: !root.data ? "Checking this PC..."
                        : root.open.length === 0 ? "Everything looks good"
                        : root.open.length === 1 ? "1 thing needs fixing" : root.open.length + " things need fixing"
                    color: Tokens.ink
                    font.family: Tokens.display
                    font.pixelSize: Math.max(Tokens.fTitle, 32)
                    font.weight: Font.DemiBold
                }
                Text {
                    text: !root.data ? "Keyring, 3D graphics, desktop shell files, services and Ryoku Doctor."
                        : root.open.length ? "Press a fix button. Each one says what it changes." : "Nothing to do. You can close this window."
                    color: Tokens.inkDim
                    font.family: Tokens.ui
                    font.pixelSize: Tokens.fBody
                }
            }
        }

        Flickable {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: verdict.bottom
            anchors.topMargin: Tokens.s5
            anchors.bottom: parent.bottom
            contentHeight: list.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: list
                width: parent.width
                spacing: Tokens.s3

                Repeater {
                    model: root.results
                    Rectangle {
                        id: card
                        required property var modelData
                        readonly property bool ok: card.modelData.status === "ok"
                        width: list.width
                        height: inner.height + Tokens.s4 * 2
                        color: Tokens.paperLift
                        radius: Tokens.radius
                        border.width: Tokens.border
                        border.color: Tokens.line

                        Rectangle {
                            width: 4
                            radius: 2
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.margins: Tokens.s2
                            color: root.tone(card.modelData)
                        }

                        Column {
                            id: inner
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.s4
                            anchors.leftMargin: Tokens.s6
                            spacing: Tokens.s2

                            Row {
                                spacing: Tokens.s3
                                Text {
                                    text: card.modelData.title
                                    color: Tokens.ink
                                    font.family: Tokens.ui
                                    font.pixelSize: Tokens.fRow
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: card.ok ? "OK" : card.modelData.ignored ? "IGNORED" : card.modelData.status === "warn" ? "CHECK" : "FIX"
                                    color: root.tone(card.modelData)
                                    font.family: Tokens.mono
                                    font.pixelSize: Tokens.fTiny
                                    font.letterSpacing: Tokens.trackLabel
                                }
                            }
                            Text {
                                width: inner.width
                                text: card.modelData.summary
                                color: Tokens.inkDim
                                font.family: Tokens.ui
                                font.pixelSize: Tokens.fBody
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                width: inner.width
                                visible: !card.ok && text !== ""
                                text: card.modelData.detail
                                color: Tokens.inkMuted
                                font.family: Tokens.ui
                                font.pixelSize: Tokens.fSmall
                                wrapMode: Text.WordWrap
                                lineHeight: 1.2
                            }
                            Flow {
                                width: inner.width
                                spacing: Tokens.s2
                                visible: !card.ok
                                Repeater {
                                    model: card.modelData.fixes
                                    Btn {
                                        required property var modelData
                                        text: modelData.label + (modelData.root ? "  (password)" : "")
                                        primary: true
                                        enabled: !fixer.running
                                        onAct: root.runFix(modelData.id)
                                    }
                                }
                                Btn {
                                    visible: !card.modelData.ignored && card.modelData.status !== "ok"
                                    text: "Ignore"
                                    onAct: root.ignore(card.modelData.id)
                                }
                            }
                            Text {
                                width: inner.width
                                visible: !card.ok && card.modelData.fixes.length > 0
                                text: card.modelData.fixes.map(f => f.note).filter(n => n).join(" ")
                                color: Tokens.inkFaint
                                font.family: Tokens.ui
                                font.pixelSize: Tokens.fSmall
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ report preview
    Item {
        id: reportPage
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topBar.bottom
        anchors.bottom: status.top
        anchors.margins: Tokens.s6
        anchors.topMargin: Tokens.s5
        visible: root.page === "report"

        Text {
            id: reportHead
            width: parent.width
            text: "This is exactly what a report contains. User names, computer and Wi-Fi names, serial numbers, "
                + "e-mail, IP and MAC addresses are removed. Nothing is sent from this PC: copy or save it, "
                + "or press Copy and report on GitHub to paste it into a new issue there."
            color: Tokens.inkDim
            font.family: Tokens.ui
            font.pixelSize: Tokens.fBody
            wrapMode: Text.WordWrap
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: reportHead.bottom
            anchors.topMargin: Tokens.s4
            anchors.bottom: parent.bottom
            color: Tokens.paperLift
            radius: Tokens.radius
            border.width: Tokens.border
            border.color: Tokens.line
            clip: true

            Flickable {
                id: reportFlick
                anchors.fill: parent
                anchors.margins: Tokens.s4
                contentWidth: width
                contentHeight: reportEdit.paintedHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: reportEdit
                    width: reportFlick.width
                    text: root.reportText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    color: Tokens.ink
                    font.family: Tokens.mono
                    font.pixelSize: Tokens.fSmall
                }
            }
        }
    }

    // ------------------------------------------------------------ status line + buttons
    Text {
        id: status
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navigation.top
        anchors.leftMargin: Tokens.s6
        anchors.rightMargin: Tokens.s6
        anchors.bottomMargin: Tokens.s2
        height: text ? implicitHeight : 0
        text: root.message
        color: Tokens.inkMuted
        font.family: Tokens.ui
        font.pixelSize: Tokens.fSmall
        wrapMode: Text.WordWrap
    }

    Item {
        id: navigation
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 64
        opacity: root.arrival

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Tokens.line
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.s6
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.s2
            Btn {
                visible: root.page === "checks"
                text: "Report a problem"
                onAct: root.showReport()
            }
            Btn {
                visible: root.page === "report"
                text: "Back"
                onAct: root.page = "checks"
            }
            Btn {
                visible: root.page === "report"
                text: "Copy"
                onAct: {
                    reportEdit.selectAll();
                    reportEdit.copy();
                    reportEdit.deselect();
                    root.message = "Copied. Paste it into a message or an issue.";
                }
            }
            Btn {
                visible: root.page === "report"
                text: "Save to file"
                onAct: saver.running = true
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.s6
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.s2
            Btn {
                visible: root.page === "checks"
                text: checker.running ? "Checking..." : "Check again"
                onAct: root.recheck()
            }
            Btn {
                visible: root.page === "checks"
                text: "Close"
                primary: true
                onAct: Qt.quit()
            }
            // Copies the report, then opens GitHub's new-issue page (plain link, no report data in it)
            Btn {
                visible: root.page === "report"
                text: "Copy and report on GitHub"
                primary: true
                onAct: {
                    reportEdit.selectAll();
                    reportEdit.copy();
                    reportEdit.deselect();
                    sender.running = true;
                }
            }
        }
    }
}
