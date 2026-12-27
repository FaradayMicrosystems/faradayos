// FaradayOS Health window: started by `faraday-health` (and at sign-in when something is red).
// Same parts as Faraday Quick Start and the FaradayOS welcome tour (Ryoku.Ui tokens and buttons).
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        id: win
        title: "FaradayOS Health"
        readonly property int fitW: win.screen ? Math.min(900, win.screen.width - 24) : 900
        readonly property int fitH: win.screen ? Math.min(680, win.screen.height - 56) : 680
        minimumSize: Qt.size(Math.min(760, win.fitW), Math.min(560, win.fitH))
        onClosed: Qt.quit()

        HealthWindow {
            anchors.fill: parent
        }
    }
}
