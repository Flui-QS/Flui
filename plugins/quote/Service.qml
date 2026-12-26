import QtQuick
import "../../services"
import "."

Item {
    id: root

    // When spawned by PluginService (plugin enabled in store):
    Component.onCompleted: {
        QuoteService.ensureToday()
    }

    Connections {
        target: SleepService
        function onWokeUp() {
            QuoteService.ensureToday()
            GreetingService.refresh()
        }
    }

    Timer {
        interval: 60 * 1000
        running: !SleepService.sleeping
        repeat: true
        onTriggered: QuoteService.ensureToday()
    }

    // When unmounted by PluginService (plugin disabled in store):
    // Qt automatically stops and destroys timer with root
}
