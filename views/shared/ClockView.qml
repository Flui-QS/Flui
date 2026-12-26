import QtQuick
import Quickshell
import "../../styles"

Item {
    id: root
    property bool expanded: false
    implicitWidth: clock.implicitWidth
    implicitHeight: clock.implicitHeight

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    Text {
        id: clock
        anchors.centerIn: parent
        color: Theme.textPrimary
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 18
        font.bold: true
        font.features: { "tnum": 1 }
        text: Qt.formatTime(sysClock.date, "HH:mm")
    }
}
