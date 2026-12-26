pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Tracks system suspend/resume via logind PrepareForSleep D-Bus signal.
// Exposes `sleeping` so polling timers and active background processes pause on suspend,
// and emits `goingToSleep()` / `wokeUp()` so time-sensitive services refresh immediately on wake.
Singleton {
    id: root

    property bool sleeping: false
    signal goingToSleep()
    signal wokeUp()

    property bool _sawPrepareSignal: false

    function _setSleeping(nextState) {
        if (root.sleeping === nextState) return
        root.sleeping = nextState
        if (nextState) {
            root.goingToSleep()
        } else {
            root.wokeUp()
        }
    }

    Process {
        id: monitorProc
        running: true
        command: [
            "dbus-monitor",
            "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"
        ]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                var trimmed = line.trim()
                if (trimmed.indexOf("member=PrepareForSleep") !== -1) {
                    root._sawPrepareSignal = true
                } else if (root._sawPrepareSignal && trimmed.indexOf("boolean ") === 0) {
                    root._sawPrepareSignal = false
                    if (trimmed === "boolean true") {
                        root._setSleeping(true)
                    } else if (trimmed === "boolean false") {
                        root._setSleeping(false)
                    }
                }
            }
        }

        onExited: function(exitCode) {
            if (!restartTimer.running)
                restartTimer.start()
        }
    }

    Timer {
        id: restartTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!monitorProc.running)
                monitorProc.running = true
        }
    }
}
