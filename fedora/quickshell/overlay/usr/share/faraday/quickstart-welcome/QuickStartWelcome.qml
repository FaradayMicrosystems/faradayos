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
    implicitWidth: 980
    implicitHeight: 640

    property real arrival: 0
    readonly property string count: Quickshell.env("FQS_COUNT") || "0"
    // One line per category: "Category: App, App, App"
    readonly property var groups: (Quickshell.env("FQS_SUMMARY") || "").split("\n").filter(l => l.length > 0)

    NumberAnimation on arrival { from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }

    function install() {
        // Opens a terminal running the install: one password prompt, then everything installs on its own.
        // Detached, so the install keeps running after this window closes.
        runner.startDetached()
        Qt.quit()
    }
    function later() { Qt.quit() }

    Process {
        id: runner
        command: ["/usr/bin/faraday-quickstart", "--terminal"]
    }

    Keys.onEscapePressed: later()
    Keys.onReturnPressed: install()
    Keys.onEnterPressed: install()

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
                    text: "QUICK START"
                    color: Tokens.inkFaint
                    font.family: Tokens.mono
                    font.pixelSize: Tokens.fTiny
                    font.letterSpacing: Tokens.trackLabel
                }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Tokens.line
        }
    }

    Item {
        id: pageFrame
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topBar.bottom
        anchors.bottom: navigation.top
        anchors.margins: Tokens.s6
        anchors.topMargin: Tokens.s4
        anchors.bottomMargin: Tokens.s4
        clip: true
        opacity: root.arrival
        transform: Translate { y: (1 - root.arrival) * 12 }

        Row {
            anchors.fill: parent
            spacing: Tokens.s6

            Rectangle {
                id: artPanel
                width: Math.min(parent.width * 0.29, 280)
                height: parent.height
                color: Tokens.paperLift
                border.width: Tokens.border
                border.color: Tokens.line
                radius: Tokens.radius
                clip: true

                Image {
                    anchors.fill: parent
                    anchors.margins: Tokens.s2
                    source: "file:///usr/share/faraday/brand/wall.webp"
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: 0.9
                }
                Grain { anchors.fill: parent }
                Ticks { anchors.margins: Tokens.s3 }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 112
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: Tokens.paper }
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.margins: Tokens.s5
                    text: "SET AND FORGET"
                    color: Tokens.ink
                    font.family: Tokens.mono
                    font.pixelSize: Tokens.fMicro
                    font.letterSpacing: Tokens.trackMark
                }
            }

            Item {
                width: parent.width - artPanel.width - parent.spacing
                height: parent.height

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.s4

                    Image {
                        width: 56
                        height: 56
                        source: "file:///usr/share/faraday/brand/mark.svg"
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(112, 112)
                    }

                    Text {
                        width: parent.width
                        text: "Faraday Quick Start"
                        color: Tokens.ink
                        font.family: Tokens.display
                        font.pixelSize: Math.max(Tokens.fTitle, 40)
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                        lineHeight: 0.95
                    }

                    Text {
                        width: Math.min(parent.width, 540)
                        text: "Installs the full FaradayOS app set in one go: " + root.count
                            + " apps. Enter your password once, then it runs on its own. Keep using the PC meanwhile."
                        color: Tokens.inkDim
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fRow
                        wrapMode: Text.WordWrap
                        lineHeight: 1.35
                    }

                    Rectangle {
                        width: Math.min(parent.width, 480)
                        height: 1
                        color: Tokens.line
                    }

                    Repeater {
                        model: root.groups
                        Text {
                            required property string modelData
                            width: Math.min(pageFrame.width - artPanel.width - Tokens.s6, 560)
                            text: modelData
                            color: Tokens.inkMuted
                            font.family: Tokens.ui
                            font.pixelSize: Tokens.fBody
                            wrapMode: Text.WordWrap
                            lineHeight: 1.25
                        }
                    }

                    Text {
                        width: Math.min(parent.width, 540)
                        text: "When it is done, Quick Start leaves the dock and Discover takes its place."
                        color: Tokens.inkFaint
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fSmall
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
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

        Btn {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.s6
            anchors.verticalCenter: parent.verticalCenter
            text: "Not now"
            onAct: root.later()
        }

        Btn {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.s6
            anchors.verticalCenter: parent.verticalCenter
            text: "Install everything"
            primary: true
            onAct: root.install()
        }
    }
}
