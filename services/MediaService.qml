pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root
    property var player: null
    property var pinnedPlayer: null
    property int activePlayerCount: 0
    property int activePlayerIndex: -1
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property string playerIdentity: ""
    property bool isPlaying: false
    property int position: 0
    property int length: 0
    property string subtitle:
        hasPlayer
            ? (title !== "" ? title : (playerIdentity !== "" ? playerIdentity : (isPlaying ? "Playing" : "Paused")))
            : "Nothing Playing"
    readonly property bool hasPlayer: player !== null
    readonly property int playbackPlaying: 1
    readonly property int playbackPaused: 2

    // Tracks the order in which players most recently started playing so the
    // bar and pill always follow the latest active stream.
    property var _wasPlaying: ({})
    property var _lastPlayedSeq: ({})
    property int _playSeq: 0

    function _playerKey(p) {
        if (!p) return ""
        return p.dbusName || p.identity || String(p)
    }

    function _syncPlayOrder(players) {
        if (!players) return
        const nextWas = {}
        const nextSeq = Object.assign({}, root._lastPlayedSeq)
        for (let i = 0; i < players.length; ++i) {
            const p = players[i]
            if (!p) continue
            const key = _playerKey(p)
            const nowPlaying = p.playbackState === playbackPlaying
            nextWas[key] = nowPlaying
            if (nowPlaying && !root._wasPlaying[key]) {
                root._playSeq += 1
                nextSeq[key] = root._playSeq
            }
        }
        // Drop entries for players that disappeared
        for (const k in nextSeq) {
            if (!(k in nextWas))
                delete nextSeq[k]
        }
        root._wasPlaying = nextWas
        root._lastPlayedSeq = nextSeq
    }

    function activePlayers() {
        const players = Mpris.players.values
        const list = []
        if (!players || players.length === 0)
            return list

        _syncPlayOrder(players)

        for (let i = 0; i < players.length; ++i) {
            const p = players[i]
            if (!p)
                continue

            const hasMeta = (p.trackTitle && p.trackTitle.length > 0) || (p.trackArtist && p.trackArtist.length > 0)
            const isPlayingState = p.playbackState === playbackPlaying
            const isPausedState = p.playbackState === playbackPaused

            // Ignore idle/stopped players with no track metadata (e.g. a browser
            // keeping an empty MPRIS object around) so the widget stays hidden
            // instead of showing "No Title" / "Ardia".
            if (!isPlayingState && !isPausedState && !hasMeta)
                continue

            list.push(p)
        }

        // Playing players first, then paused, then others with metadata;
        // within each group, most recently played comes first.
        list.sort(function(a, b) {
            const rank = function(p) {
                if (p.playbackState === playbackPlaying) return 0
                if (p.playbackState === playbackPaused) return 1
                return 2
            }
            const ra = rank(a)
            const rb = rank(b)
            if (ra !== rb) return ra - rb
            const sa = root._lastPlayedSeq[_playerKey(a)] || 0
            const sb = root._lastPlayedSeq[_playerKey(b)] || 0
            if (sa !== sb) return sb - sa
            const ha = ((a.trackTitle && a.trackTitle.length > 0) || (a.trackArtist && a.trackArtist.length > 0)) ? 0 : 1
            const hb = ((b.trackTitle && b.trackTitle.length > 0) || (b.trackArtist && b.trackArtist.length > 0)) ? 0 : 1
            if (ha !== hb) return ha - hb
            return (a.identity || "").localeCompare(b.identity || "")
        })

        return list
    }

    function pickActivePlayer(list) {
        if (!list || list.length === 0)
            return null

        const anyPlaying = list.some(function(p) {
            return p.playbackState === playbackPlaying
        })

        // Keep manual pin while it is still playing, or while nothing else is playing.
        // If the pinned player pauses and another stream is playing, fall through.
        if (pinnedPlayer && list.indexOf(pinnedPlayer) !== -1) {
            if (pinnedPlayer.playbackState === playbackPlaying || !anyPlaying)
                return pinnedPlayer
            pinnedPlayer = null
        }

        // list is already sorted: playing first, most recently played first.
        return list[0]
    }

    function selectPlayerAt(index) {
        const list = activePlayers()
        if (list.length === 0)
            return

        const wrapped = ((index % list.length) + list.length) % list.length
        pinnedPlayer = list[wrapped]
        updatePlayer()
    }

    function nextPlayer() {
        const list = activePlayers()
        if (list.length < 2)
            return

        const idx = list.indexOf(player)
        selectPlayerAt((idx === -1 ? 0 : idx) + 1)
    }

    function previousPlayer() {
        const list = activePlayers()
        if (list.length < 2)
            return

        const idx = list.indexOf(player)
        selectPlayerAt((idx === -1 ? 0 : idx) - 1)
    }

    function clearMetadata() {
        title = ""
        artist = ""
        artUrl = ""
        playerIdentity = ""
        isPlaying = false
        position = 0
        length = 0
    }

    function updatePlayer() {
        const list = activePlayers()
        activePlayerCount = list.length

        if (pinnedPlayer && list.indexOf(pinnedPlayer) === -1)
            pinnedPlayer = null

        const nextPlayer = pickActivePlayer(list)
        if (!nextPlayer) {
            player = null
            activePlayerIndex = -1
            clearMetadata()
            return
        }

        activePlayerIndex = list.indexOf(nextPlayer)

        const switched = (player !== nextPlayer)
        if (switched) {
            player = nextPlayer
            artUrl = ""
            length = 0
            position = 0
        }

        playerIdentity = player.identity || ""
        const rawTitle = player.trackTitle || ""
        const rawArtist = player.trackArtist || ""
        const rawArt = player.trackArtUrl || ""

        title = rawTitle
        artist = rawArtist !== "" ? rawArtist : (rawTitle === "" ? playerIdentity : "")

        // Keep the last valid artwork only for the same player.
        if (rawArt !== "")
            artUrl = rawArt
        else if (switched)
            artUrl = ""

        isPlaying = player.playbackState === playbackPlaying

        const nextPos = Number(player.position)
        position = isFinite(nextPos) && nextPos >= 0 ? Math.floor(nextPos) : 0

        const nextLen = Number(player.length)
        if (isFinite(nextLen) && nextLen > 0)
            length = Math.floor(nextLen)
    }

    function formatTime(seconds) {
        if (!seconds || seconds < 0)
            return "0:00"

        let minutes = Math.floor(seconds / 60)
        let secs = Math.floor(seconds % 60)

        return minutes + ":" + (secs < 10 ? "0" + secs : secs)
    }

    function togglePlayback() {
        if (!player)
            return

        if (player.canTogglePlaying !== false)
            player.togglePlaying()
        else if (isPlaying && player.canPause)
            player.pause()
        else if (!isPlaying && player.canPlay)
            player.play()
    }

    function nextTrack() {
        if (!player)
            return

        if (player.canGoNext !== false)
            player.next()
    }

    function previousTrack() {
        if (!player)
            return

        if (player.canGoPrevious !== false)
            player.previous()
    }

    // Progress ticker while playing, and active-player re-check whenever any
    // MPRIS player is registered (so an idle browser that starts playing is
    // picked up immediately, and stopping with no metadata clears the widget).
    Timer {
        interval: 1000
        repeat: true
        running: Mpris.players.values.length > 0
        onTriggered: root.updatePlayer()
    }

    Connections {
        target: Mpris.players

        function onValuesChanged() {
            root.updatePlayer()
        }
    }

    Connections {
        target: player

        function onTrackTitleChanged() {
            if (!player) return
            const rawTitle = player.trackTitle || ""
            if (rawTitle !== root.title)
                root.length = 0
            root.title = rawTitle
            if (rawTitle === "" && !(player.trackArtist || ""))
                root.artist = root.playerIdentity
        }

        function onTrackArtistChanged() {
            if (!player) return
            const rawArtist = player.trackArtist || ""
            root.artist = rawArtist !== "" ? rawArtist : (root.title === "" ? root.playerIdentity : "")
        }

        function onTrackArtUrlChanged() {
            if (!player) return
            if (player.trackArtUrl && player.trackArtUrl !== "")
                root.artUrl = player.trackArtUrl
        }

        function onPlaybackStateChanged() {
            if (!player) return
            root.isPlaying = player.playbackState === root.playbackPlaying
            if (!root.isPlaying && Mpris.players.values.length > 1)
                root.updatePlayer()
        }

        function onPositionChanged() {
            if (!player) return
            const nextPos = Number(player.position)
            root.position = isFinite(nextPos) && nextPos >= 0 ? Math.floor(nextPos) : 0
        }

        function onLengthChanged() {
            if (!player) return
            const nextLen = Number(player.length)
            if (isFinite(nextLen) && nextLen > 0)
                root.length = Math.floor(nextLen)
        }
    }

    Component.onCompleted: updatePlayer()
}
