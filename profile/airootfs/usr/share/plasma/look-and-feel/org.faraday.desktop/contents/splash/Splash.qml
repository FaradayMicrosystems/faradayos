import QtQuick

// Just the FaradayOS icon on black, half the screen high, centred: no loading bar.
Rectangle {
    id: root
    color: "black"
    property int stage

    Image {
        source: "images/logo.png"
        anchors.centerIn: parent
        width: parent.width / 2; height: parent.height / 2
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
