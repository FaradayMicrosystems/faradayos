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
    implicitHeight: 680

    property bool hardened: false
    readonly property bool gaming: Quickshell.env("FI_EDITION") !== "workplace"
    readonly property color orange: "#ff7e2a"

    function go() {
        starter.command = ["/usr/bin/faraday-install", "--start", root.hardened ? "hardened" : "standard"];
        starter.startDetached();
        Qt.quit();
    }

    Process { id: starter }
    // Exo 2 thin italic, the font of the boot logo's tagline (SIL Open Font License, Exo2-OFL.txt)
    FontLoader { id: thin; source: "Exo2-ExtraLightItalic.ttf" }

    Keys.onEscapePressed: Qt.quit()
    Keys.onLeftPressed: hardened = false
    Keys.onRightPressed: hardened = true
    Keys.onReturnPressed: go()
    Keys.onEnterPressed: go()

    component Choice: Rectangle {
        id: card
        required property bool picked
        required property string heading
        required property string note
        required property var points
        signal pick()
        radius: Tokens.radius
        color: picked ? Tokens.tint10 : Tokens.paperLift
        border.width: picked ? 2 : 1
        border.color: picked ? root.orange : Tokens.line

        Column {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 10

            Row {
                spacing: 12
                Rectangle {
                    width: 22; height: 22; radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: "transparent"
                    border.width: 2
                    border.color: card.picked ? root.orange : Tokens.inkFaint
                    Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: root.orange; visible: card.picked }
                }
                Text {
                    text: card.heading
                    color: Tokens.ink
                    font.family: Tokens.ui
                    font.pixelSize: 23
                    font.weight: Font.DemiBold
                }
            }
            Text {
                width: parent.width
                text: card.note
                color: Tokens.inkDim
                font.family: Tokens.ui
                font.pixelSize: Tokens.fBody
                wrapMode: Text.WordWrap
            }
            Repeater {
                model: card.points
                Text {
                    required property string modelData
                    width: card.width - 44
                    text: "•  " + modelData
                    color: Tokens.inkMuted
                    font.family: Tokens.ui
                    font.pixelSize: Tokens.fBody
                    wrapMode: Text.WordWrap
                }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.pick() }
    }

    Item {
        id: topBar
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 64
        Row {
            anchors { left: parent.left; leftMargin: Tokens.s6; verticalCenter: parent.verticalCenter }
            spacing: Tokens.s3
            Image {
                width: 32; height: 32
                source: "file:///usr/share/faraday/brand/mark.svg"
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(64, 64)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "INSTALL FARADAYOS"
                color: Tokens.ink
                font.family: Tokens.ui
                font.pixelSize: Tokens.fSmall
                font.weight: Font.DemiBold
                font.letterSpacing: Tokens.trackMark
            }
        }
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1; color: Tokens.line }
    }

    Column {
        anchors { left: parent.left; right: parent.right; top: topBar.bottom; margins: Tokens.s6; topMargin: 24 }
        spacing: 18

        Text {
            text: "Which FaradayOS do you want?"
            color: Tokens.ink
            font.family: thin.name
            font.pixelSize: 40
            font.letterSpacing: 1.5
        }

        Row {
            id: cards
            width: parent.width
            height: 208
            spacing: 20
            Choice {
                width: (cards.width - cards.spacing) / 2; height: cards.height
                picked: !root.hardened
                heading: "Standard"
                note: "Everything works out of the box. Pick this if you're not sure."
                points: root.gaming ? ["Games, VR, phone link and file sync just work", "Firewall and SELinux are on"]
                                    : ["Printers, phone link and file sync just work", "Firewall and SELinux are on"]
                onPick: root.hardened = false
            }
            Choice {
                width: (cards.width - cards.spacing) / 2; height: cards.height
                picked: root.hardened
                heading: "Hardened"
                note: "Locked down during the install."
                points: ["Nothing on the network can reach this computer", "Tighter kernel, services and sign-in", "Security updates install by themselves"]
                onPick: root.hardened = true
            }
        }

        Rectangle {
            width: parent.width
            height: warning.implicitHeight + 32
            visible: root.hardened
            radius: Tokens.radius
            color: Qt.rgba(1, 0.49, 0.16, 0.10)
            border.width: 1
            border.color: root.orange
            Column {
                id: warning
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 20; rightMargin: 20 }
                spacing: 7
                Text {
                    width: parent.width
                    text: "Just so you know: if you don't know what you're doing, any of these could break"
                    color: root.orange
                    font.family: Tokens.ui
                    font.pixelSize: Tokens.fRow
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }
                Repeater {
                    model: [root.gaming ? "Phone link, file sync, network printers and VR streaming, until you trust the network"
                                        : "Phone link, file sync and network printers, until you trust the network",
                            root.gaming ? "Some games and anti-cheat, and very old programs" : "Very old programs",
                            "Debugging tools and crash reports",
                            "Signing in: repeated wrong passwords lock you out for 10 minutes"]
                    Text {
                        required property string modelData
                        width: warning.width
                        text: "•  " + modelData
                        color: Tokens.ink
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fBody
                        wrapMode: Text.WordWrap
                    }
                }
                Text {
                    width: parent.width
                    text: "Your disk is only encrypted if you also pick encryption later in the installer. To go back to Standard: sudo faraday-harden off"
                    color: Tokens.inkDim
                    font.family: Tokens.ui
                    font.pixelSize: Tokens.fSmall
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 64
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 1; color: Tokens.line }
        Btn {
            anchors { left: parent.left; leftMargin: Tokens.s6; verticalCenter: parent.verticalCenter }
            text: "Try FaradayOS first"
            onAct: Qt.quit()
        }
        Btn {
            anchors { right: parent.right; rightMargin: Tokens.s6; verticalCenter: parent.verticalCenter }
            text: root.hardened ? "I understand, continue" : "Continue"
            primary: true
            onAct: root.go()
        }
    }
}
