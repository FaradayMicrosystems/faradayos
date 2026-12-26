//@ pragma AppId faraday-config
// Config Backup: the whole look and layout in one zip, for another FaradayOS computer. The work is done by
// /usr/bin/faraday-config; this is its window, built from the same parts as Settings.
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        id: win
        title: "Config Backup"
        minimumSize: Qt.size(640, 520)
        onClosed: Qt.quit()
        ConfigBackup { anchors.fill: parent }
    }
}
