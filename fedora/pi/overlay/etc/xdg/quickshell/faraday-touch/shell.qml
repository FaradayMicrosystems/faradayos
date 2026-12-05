//@ pragma IconTheme Papirus-Dark
// FaradayOS Touch shell (Quickshell): a bar of big finger-sized buttons and a full-screen app grid.
// Linux and Android (Waydroid) apps show in the same grid. Started by niri (spawn-at-startup "quickshell" "-c" "faraday-touch").
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool launcherOpen: false
    readonly property color black: "#0B0B0B"
    readonly property color orange: "#FF7A1A"
    readonly property color yellow: "#FFC53D"
    readonly property color jade: "#00A86B"

    // Runs a command without waiting for it
    Component {
        id: procComponent
        Process {
            onExited: destroy()
        }
    }
    function run(cmd) {
        const p = procComponent.createObject(root, { command: cmd });
        p.running = true;
    }
    function niri(action) {
        run(["niri", "msg", "action", action]);
    }

    component BigButton: Rectangle {
        id: btn
        property string label: ""
        property color accent: "#222222"
        signal activated()
        Layout.preferredHeight: 60
        Layout.preferredWidth: Math.max(80, labelText.implicitWidth + 40)
        radius: 14
        color: tap.pressed ? Qt.lighter(accent, 1.5) : accent
        Text {
            id: labelText
            anchors.centerIn: parent
            text: btn.label
            color: "white"
            font.pixelSize: 24
            font.bold: true
        }
        TapHandler {
            id: tap
            onTapped: btn.activated()
        }
    }

    // The bar along the top
    PanelWindow {
        id: bar
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: 76
        color: root.black

        RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 8

            BigButton { label: "Apps"; accent: root.orange; onActivated: root.launcherOpen = !root.launcherOpen }
            BigButton { label: "‹"; onActivated: root.niri("focus-column-left") }
            BigButton { label: "Overview"; onActivated: root.niri("toggle-overview") }
            BigButton { label: "›"; onActivated: root.niri("focus-column-right") }

            Item { Layout.fillWidth: true }

            Text {
                id: clock
                color: root.yellow
                font.pixelSize: 26
                font.bold: true
                text: Qt.formatDateTime(new Date(), "ddd d MMM  HH:mm")
            }
            Timer {
                interval: 10000
                running: true
                repeat: true
                onTriggered: clock.text = Qt.formatDateTime(new Date(), "ddd d MMM  HH:mm")
            }

            Item { Layout.fillWidth: true }

            BigButton { label: "Keyboard"; accent: root.jade; onActivated: root.run(["pkill", "-RTMIN", "-x", "wvkbd-mobintl"]) }
            BigButton { label: "Close"; accent: "#B3261E"; onActivated: root.niri("close-window") }
        }
    }

    // Full-screen app grid (below the bar); tap Apps again to close it
    PanelWindow {
        id: launcher
        visible: root.launcherOpen
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "#F00B0B0B"

        GridView {
            id: grid
            anchors.fill: parent
            anchors.margins: 24
            cellWidth: 180
            cellHeight: 180
            clip: true
            model: Array.from(DesktopEntries.applications.values)
                .filter(e => !e.noDisplay)
                .sort((a, b) => a.name.localeCompare(b.name))

            delegate: Item {
                id: cell
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 10
                    radius: 20
                    color: appTap.pressed ? "#55FF7A1A" : "#1C1C1C"

                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: 18
                        width: 80
                        height: 80
                        sourceSize.width: 160
                        sourceSize.height: 160
                        source: cell.modelData.icon ? Quickshell.iconPath(cell.modelData.icon) : ""
                    }
                    Text {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: cell.modelData.name
                        color: "white"
                        font.pixelSize: 18
                    }
                    TapHandler {
                        id: appTap
                        onTapped: {
                            cell.modelData.execute();
                            root.launcherOpen = false;
                        }
                    }
                }
            }
        }
    }
}
