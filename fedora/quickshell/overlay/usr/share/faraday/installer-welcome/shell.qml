// "Install FaradayOS", first page: Standard or Hardened. Same parts as the first-run tour and Quick Start.
// Opened by faraday-install; Continue runs "faraday-install --start <choice>", which opens the installer.
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        id: win
        title: "Install FaradayOS"
        readonly property int fitW: win.screen ? Math.min(980, win.screen.width - 24) : 980
        readonly property int fitH: win.screen ? Math.min(680, win.screen.height - 56) : 680
        minimumSize: Qt.size(Math.min(860, win.fitW), Math.min(600, win.fitH))
        onClosed: Qt.quit()

        InstallerWelcome { anchors.fill: parent }
    }
}
