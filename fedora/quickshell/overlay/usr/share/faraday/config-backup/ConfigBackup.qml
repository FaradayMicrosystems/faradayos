pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Ryoku.Ui
import Ryoku.Ui.Singletons

Rectangle {
    id: root

    color: Tokens.paper
    focus: true
    implicitWidth: 720
    implicitHeight: 560

    property string page: "home"        // home | busy | made | review | done | error
    property string busyText: ""
    property string errorText: ""
    property var backup: ({})           // the backup just made
    property var found: ({})            // the backup being looked at
    property var result: ({})
    property var recent: []
    property bool canUndo: false
    property bool copied: false
    readonly property color orange: "#ff7e2a"

    function fileName(p) { return String(p || "").split("/").pop(); }
    function run(args, text, then) {
        if (text !== "") { root.busyText = text; root.page = "busy"; }
        tool.then = then;
        tool.command = ["/usr/bin/faraday-config"].concat(args);
        tool.running = true;
    }
    function fail(text) { root.errorText = text; root.page = "error"; }
    function home() {
        root.page = "home";
        root.copied = false;
        root.run(["recent"], "", d => { root.recent = d.files || []; root.canUndo = d.undo === true; });
    }
    function back() { if (root.page !== "busy") { if (root.page === "home") Qt.quit(); else root.home(); } }
    function make() { root.run(["backup"], "Packing up your setup", d => { root.backup = d; root.page = "made"; }); }
    function look(path) { root.run(["check", path], "Opening the backup", d => { root.found = d; root.page = "review"; }); }
    function use() { root.run(["apply", root.found.path], "Setting up this computer. The desktop will blink", d => { root.result = d; root.page = "done"; }); }
    function undo() { root.run(["undo"], "Putting your old setup back", d => { root.result = { undone: true }; root.page = "done"; }); }
    function when(iso) { var d = new Date(iso); return isNaN(d) ? "" : Qt.formatDateTime(d, "d MMM yyyy, h:mm ap"); }

    Component.onCompleted: root.home()
    Keys.onEscapePressed: root.back()

    // Exo 2 thin italic, the font of the boot logo's tagline (SIL Open Font License, Exo2-OFL.txt)
    FontLoader { id: thin; source: "Exo2-ExtraLightItalic.ttf" }

    Process {
        id: tool
        property var then: null
        stdout: StdioCollector { id: said }
        onExited: {
            var d = null;
            try { d = JSON.parse(said.text); } catch (e) { d = null; }
            if (!d)
                root.fail("Config Backup stopped early. Try again.");
            else if (d.error)
                root.fail(d.error);
            else if (tool.then)
                tool.then(d);
        }
    }
    Process { id: helper }
    function helperRun(argv) { helper.command = argv; helper.startDetached(); }

    FileDialogHost {
        id: chooser
        title: "Choose a backup"
        nameFilters: ["FaradayOS backups (*.zip)"]
        currentFolder: "file://" + Quickshell.env("HOME") + "/Downloads"
        onAccepted: root.look(decodeURIComponent(String(chooser.selectedFile).replace(/^file:\/\//, "")))
    }

    component Heading: Text {
        width: parent ? parent.width : 0
        color: Tokens.ink
        font.family: thin.name
        font.pixelSize: 38
        font.letterSpacing: 1.2
        wrapMode: Text.WordWrap
    }
    component Note: Text {
        width: parent ? parent.width : 0
        color: Tokens.inkDim
        font.family: Tokens.ui
        font.pixelSize: Tokens.fRow
        wrapMode: Text.WordWrap
        lineHeight: 1.3
    }
    component Panel: Rectangle {
        default property alias inside: col.data
        property bool strong: false
        width: parent ? parent.width : 0
        height: col.implicitHeight + 36
        radius: Tokens.radius
        color: strong ? Qt.rgba(1, 0.49, 0.16, 0.10) : Tokens.paperLift
        border.width: 1
        border.color: strong ? root.orange : Tokens.line
        Column {
            id: col
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 20 }
            spacing: 10
        }
    }
    component Title: Text {
        color: Tokens.ink
        font.family: Tokens.ui
        font.pixelSize: 18
        font.weight: Font.DemiBold
    }

    // ---- top bar
    Item {
        id: topBar
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 60
        Row {
            anchors { left: parent.left; leftMargin: Tokens.s6; verticalCenter: parent.verticalCenter }
            spacing: Tokens.s3
            Image {
                width: 28; height: 28
                source: "file:///usr/share/faraday/brand/mark.svg"
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(56, 56)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "CONFIG BACKUP"
                color: Tokens.ink
                font.family: Tokens.ui
                font.pixelSize: Tokens.fSmall
                font.weight: Font.DemiBold
                font.letterSpacing: Tokens.trackMark
            }
        }
        Btn {
            anchors { right: parent.right; rightMargin: Tokens.s6; verticalCenter: parent.verticalCenter }
            visible: ["made", "review", "done", "error"].indexOf(root.page) >= 0
            text: "Back"
            onAct: root.home()
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: Tokens.line
        }
    }

    Flickable {
        id: view
        anchors { left: parent.left; right: parent.right; top: topBar.bottom; bottom: parent.bottom; leftMargin: Tokens.s6; rightMargin: Tokens.s6 }
        contentHeight: pages.implicitHeight + 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: pages
            y: 24
            width: view.width
            spacing: 18

            // ---- home
            Heading { visible: root.page === "home"; text: "Would you like to back it up?" }
            Panel {
                visible: root.page === "home"
                Title { text: "Back up this computer" }
                Note { text: "Packs your wallpaper, colours, layout, shortcuts and app settings into one zip." }
                Btn { text: "Back it up"; primary: true; onAct: root.make() }
            }
            Panel {
                visible: root.page === "home"
                Title { text: "Use a backup here" }
                Note { text: "Makes this computer match a backup. You can drop the zip on this window." }
                Repeater {
                    model: root.recent
                    Btn {
                        required property string modelData
                        text: root.fileName(modelData)
                        onAct: root.look(modelData)
                    }
                }
                Btn { text: root.recent.length > 0 ? "Choose another file" : "Choose a file"; onAct: chooser.open() }
            }
            Btn { visible: root.page === "home" && root.canUndo; text: "Undo the last backup I used"; onAct: root.undo() }

            // ---- busy
            Heading { visible: root.page === "busy"; text: root.busyText + "…" }

            // ---- made
            Heading { visible: root.page === "made"; text: "Backed up" }
            Panel {
                visible: root.page === "made"
                Title { width: parent.width; elide: Text.ElideMiddle; text: root.fileName(root.backup.path) }
                Note { text: "Saved in your Config Backups folder. Send it to the other computer, open Config Backup there and choose it. It leaves out accounts and anything labelled as a password." }
                Row {
                    spacing: 12
                    Btn {
                        text: root.copied ? "Copied. Now paste it" : "Copy file"
                        primary: true
                        onAct: {
                            // As a file, so it can be pasted into a folder, a chat or an email
                            root.helperRun(["sh", "-c", "printf 'file://%s\\r\\n' \"$(python3 -c 'import sys,urllib.parse as u; print(u.quote(sys.argv[1]))' \"$1\")\" | wl-copy --type text/uri-list", "sh", root.backup.path]);
                            root.copied = true;
                        }
                    }
                    Btn { text: "Show in folder"; onAct: root.helperRun(["sh", "-c", "busctl --user call org.freedesktop.FileManager1 /org/freedesktop/FileManager1 org.freedesktop.FileManager1 ShowItems ass 1 \"file://$(python3 -c 'import sys,urllib.parse as u; print(u.quote(sys.argv[1]))' \"$1\")\" '' || xdg-open \"$(dirname \"$1\")\"", "sh", root.backup.path]) }
                }
            }

            // ---- review
            Heading { visible: root.page === "review"; text: "Use this backup?" }
            Panel {
                visible: root.page === "review"
                Title { width: parent.width; elide: Text.ElideMiddle; text: "From " + (root.found.computer || "another computer") + ", " + root.when(root.found.made) }
                Note { text: "Sets: " + (root.found.parts || []).join(", ") }
                Note { text: "Your setup now is kept, so you can undo it. Your screens, keyboard language and location stay as they are."; color: Tokens.inkMuted }
            }
            Panel {
                visible: root.page === "review"
                strong: true
                Title { text: "Only use backups from people you trust"; color: root.orange }
                Note {
                    readonly property var cmds: root.found.commands || []
                    text: cmds.length === 0 ? "This one starts no programs by itself."
                        : "A backup can start programs and change what your shortcuts do. This one has " + cmds.length + (cmds.length === 1 ? " command: " : " commands: ")
                          + cmds.slice(0, 6).map(c => c.length > 60 ? c.slice(0, 60) + "…" : c).join(", ") + (cmds.length > 6 ? " and " + (cmds.length - 6) + " more" : "")
                    textFormat: Text.PlainText
                }
            }
            Btn { visible: root.page === "review"; text: "Make this computer match"; primary: true; onAct: root.use() }

            // ---- done
            Heading { visible: root.page === "done"; text: root.result.undone ? "Your old setup is back" : "All matched" }
            Note {
                visible: root.page === "done"
                text: root.result.undone ? "Everything is as it was before the backup."
                    : (root.result.note ? root.result.note + " " : "") + "Open apps pick up their new settings when you open them again. Add-ons and lock screens that are not installed on this computer are skipped."
            }
            Row {
                visible: root.page === "done"
                spacing: 12
                Btn { text: "Close"; primary: true; onAct: Qt.quit() }
                Btn { visible: !root.result.undone; text: "Undo"; onAct: root.undo() }
            }

            // ---- error
            Heading { visible: root.page === "error"; text: "That didn't work" }
            Note { visible: root.page === "error"; text: root.errorText; textFormat: Text.PlainText }
        }
    }

    DropArea {
        id: drop
        anchors.fill: parent
        enabled: root.page === "home"
        onDropped: event => { if (event.hasUrls) root.look(decodeURIComponent(String(event.urls[0]).replace(/^file:\/\//, ""))); }
    }
    Rectangle {
        anchors { fill: parent; margins: 8 }
        visible: drop.containsDrag
        color: "transparent"
        radius: Tokens.radius
        border { width: 2; color: root.orange }
    }
}
