import QtQuick
import Quickshell.Services.Mpris
import "model/MediaModel.js" as MediaModel

// Reactive MPRIS controller backed directly by Quickshell.Services.Mpris.
// Updates rankedPlayers and activePlayer explicitly via signals to avoid
// QML binding loops and polling timers.
Item {
  id: root

  property string preferredPlayerKey: ""
  property var rankedPlayers: []
  property var activePlayer: null

  readonly property var players: Mpris.players ? Mpris.players.values : []
  readonly property bool hasPlayer: activePlayer !== null
  readonly property bool hasMedia: activePlayer !== null && MediaModel.hasMetadata(activePlayer)
  readonly property bool isPlaying: !!activePlayer && !!activePlayer.isPlaying
  readonly property string title: activePlayer ? String(activePlayer.trackTitle || "") : ""
  readonly property string artist: activePlayer ? String(activePlayer.trackArtist || "") : ""
  readonly property string album: activePlayer && activePlayer.trackAlbum ? String(activePlayer.trackAlbum) : ""
  readonly property string artUrl: activePlayer && activePlayer.trackArtUrl ? String(activePlayer.trackArtUrl) : ""
  readonly property string identity: activePlayer ? MediaModel.playerLabel(activePlayer) : ""
  readonly property string desktopEntry: activePlayer && activePlayer.desktopEntry ? String(activePlayer.desktopEntry) : ""
  readonly property string trackLine: MediaModel.formatTrackLine(title, artist, 180)

  readonly property bool canGoPrevious: !!activePlayer && !!activePlayer.canGoPrevious
  readonly property bool canGoNext: !!activePlayer && !!activePlayer.canGoNext
  readonly property bool canTogglePlaying: !!activePlayer && (!!activePlayer.canTogglePlaying || !!activePlayer.canPlay || !!activePlayer.canPause)

  function refresh() {
    var list = root.players || []
    root.rankedPlayers = MediaModel.rankPlayers(list, root.preferredPlayerKey)
    root.activePlayer = MediaModel.pickActivePlayer(list, root.preferredPlayerKey)
  }

  function scheduleRefresh() {
    refreshTimer.restart()
  }

  function keyFor(player) {
    return MediaModel.playerKey(player)
  }

  function labelFor(player) {
    return MediaModel.playerLabel(player)
  }

  function selectPlayer(key) {
    var k = String(key || "")
    if (!k) return false
    for (let i = 0; i < players.length; i++) {
      if (MediaModel.playerKey(players[i]) === k) {
        preferredPlayerKey = k
        refresh()
        return true
      }
    }
    return false
  }

  function cyclePlayer() {
    var list = rankedPlayers
    if (list.length <= 1) return false
    var currentKey = MediaModel.playerKey(activePlayer)
    var index = 0
    for (let i = 0; i < list.length; i++) {
      if (MediaModel.playerKey(list[i]) === currentKey) { index = i; break }
    }
    var next = list[(index + 1) % list.length]
    preferredPlayerKey = MediaModel.playerKey(next)
    refresh()
    return true
  }

  function playPause() {
    var p = activePlayer
    if (!p) return false
    if (p.isPlaying && p.canPause) {
      p.pause()
      return true
    }
    if (!p.isPlaying && p.canPlay) {
      p.play()
      return true
    }
    if (p.canTogglePlaying) {
      p.togglePlaying()
      return true
    }
    return false
  }

  function next() {
    var p = activePlayer
    if (!p || !p.canGoNext) return false
    p.next()
    return true
  }

  function previous() {
    var p = activePlayer
    if (!p || !p.canGoPrevious) return false
    p.previous()
    return true
  }

  function statusJson() {
    return {
      hasPlayer: root.hasPlayer,
      hasMedia: root.hasMedia,
      isPlaying: root.isPlaying,
      title: root.title,
      artist: root.artist,
      identity: root.identity,
      playerCount: root.players.length
    }
  }

  // Coalesce bursty MPRIS metadata updates (title/artist/isPlaying arrive separately).
  Timer {
    id: refreshTimer
    interval: 40
    repeat: false
    onTriggered: root.refresh()
  }

  Component.onCompleted: refresh()
  onPlayersChanged: scheduleRefresh()
  onPreferredPlayerKeyChanged: refresh()

  Instantiator {
    model: root.players
    delegate: Connections {
      required property var modelData
      target: modelData
      ignoreUnknownSignals: true
      function onIsPlayingChanged() { root.scheduleRefresh() }
      function onTrackTitleChanged() { root.scheduleRefresh() }
      function onTrackArtistChanged() { root.scheduleRefresh() }
    }
  }
}
