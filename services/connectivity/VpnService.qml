pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import ".."

Singleton {
    id: root

    property string vpnName: ""
    readonly property bool connected: vpnName.length > 0

    function check() {
        if (checkProc.running) return
        checkProc.running = true
    }

    Connections {
        target: SleepService
        function onWokeUp() {
            root.check()
            if (!monitorProc.running)
                monitorProc.running = true
        }
    }

    Process {
        id: monitorProc
        running: !SleepService.sleeping
        command: ["nmcli", "monitor"]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                if (line.trim().length > 0)
                    root.check()
            }
        }

        onExited: function() {
            if (!SleepService.sleeping && !restartTimer.running)
                restartTimer.start()
        }
    }

    Timer {
        id: restartTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!SleepService.sleeping && !monitorProc.running)
                monitorProc.running = true
        }
    }

    Process {
        id: checkProc
        command: ["nmcli", "-t", "-f", "TYPE,STATE,NAME", "con", "show", "--active"]

        stdout: StdioCollector {
            id: outCol
            waitForEnd: true
            onStreamFinished: {
                var lines = outCol.text.split("\n")
                var found = ""
                for (var i = 0; i < lines.length; i++) {
                    var line = lines[i]
                    if (!line) continue
                    var first = line.indexOf(":")
                    if (first < 0) continue
                    var second = line.indexOf(":", first + 1)
                    if (second < 0) continue
                    var type = line.slice(0, first)
                    var state = line.slice(first + 1, second)
                    if ((type === "vpn" || type === "wireguard") && state === "activated") {
                        found = line.slice(second + 1).replace(/\\:/g, ":")
                        break
                    }
                }
                root.vpnName = found
            }
        }
    }

    Component.onCompleted: root.check()
}
