import QtQuick
import Quickshell
import "../../styles"

Text {
    id: date
    color: Theme.textSecondary
    font.family: "JetBrainsMono Nerd Font"
    font.pixelSize: 11
    text: Qt.formatDate(sysClock.date, "ddd, MMM d")

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }
}
