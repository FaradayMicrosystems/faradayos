import QtQuick

// Just the FaradayOS icon on black, 35% of the screen high, centred: no loading bar.
Rectangle {
    id: root
    color: "black"
    property int stage

    Image {
        source: "images/logo.png"
        anchors.centerIn: parent
        width: parent.width * 0.35; height: parent.height * 0.35
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
