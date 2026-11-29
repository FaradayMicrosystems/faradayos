// Faraday Quick Start: first-sign-in window. Built from the same parts as the FaradayOS first-run tour
// (Ryoku's welcome: Ryoku.Ui tokens, top bar, art panel, navigation bar) so the two look alike.
// Started by `faraday-quickstart --welcome`, which passes what will install in FQS_* environment variables.
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        id: win
        title: "Faraday Quick Start"
        readonly property int fitW: win.screen ? Math.min(980, win.screen.width - 24) : 980
        readonly property int fitH: win.screen ? Math.min(640, win.screen.height - 56) : 640
        minimumSize: Qt.size(Math.min(860, win.fitW), Math.min(560, win.fitH))
        onClosed: Qt.quit()

        QuickStartWelcome {
            anchors.fill: parent
        }
    }
}
