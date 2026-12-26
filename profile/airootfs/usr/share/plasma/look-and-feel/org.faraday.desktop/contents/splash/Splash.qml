import QtQuick

// Just the FaradayOS logo on black, like the end of the boot animation: no loading bar.
Rectangle {
    id: root
    color: "black"
    property int stage

    Image {
        source: "images/logo.png"
        anchors.centerIn: parent
        width: parent.width * 2 / 3
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
