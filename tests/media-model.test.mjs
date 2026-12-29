import test from "node:test"
import assert from "node:assert/strict"
import MediaModel from "../model/MediaModel.js"

test("pickActivePlayer prefers active playing non-proxy player over proxies and paused players", () => {
  const players = [
    { dbusName: "org.mpris.MediaPlayer2.playerctld", identity: "playerctld", isPlaying: true, trackTitle: "Proxy" },
    { dbusName: "org.mpris.MediaPlayer2.firefox", identity: "Firefox", isPlaying: false, trackTitle: "Paused Video" },
    { dbusName: "org.mpris.MediaPlayer2.spotify", identity: "Spotify", isPlaying: true, trackTitle: "Real Song", trackArtist: "Artist" }
  ]
  const active = MediaModel.pickActivePlayer(players, "")
  assert.equal(active.identity, "Spotify")
})

test("pickActivePlayer respects preferred playing player", () => {
  const players = [
    { dbusName: "org.mpris.MediaPlayer2.spotify", identity: "Spotify", isPlaying: true, trackTitle: "A" },
    { dbusName: "org.mpris.MediaPlayer2.brave", identity: "Brave", isPlaying: true, trackTitle: "B" }
  ]
  const active = MediaModel.pickActivePlayer(players, "org.mpris.MediaPlayer2.brave")
  assert.equal(active.identity, "Brave")
})

test("pickActivePlayer falls back to paused player with metadata", () => {
  const players = [
    { dbusName: "org.mpris.MediaPlayer2.empty", identity: "Empty", isPlaying: false, trackTitle: "" },
    { dbusName: "org.mpris.MediaPlayer2.spotify", identity: "Spotify", isPlaying: false, trackTitle: "Track" }
  ]
  const active = MediaModel.pickActivePlayer(players, "")
  assert.equal(active.identity, "Spotify")
})

test("formatTrackLine handles missing parts and markup-shaped titles safely", () => {
  assert.equal(MediaModel.formatTrackLine("Song", "Band"), "Song — Band")
  assert.equal(MediaModel.formatTrackLine("Only Title", ""), "Only Title")
  assert.equal(MediaModel.formatTrackLine("", "Only Artist"), "Only Artist")
  assert.equal(
    MediaModel.formatTrackLine("<img src=\"https://example.invalid/t\">\nTrack", "Artist"),
    "<img src=\"https://example.invalid/t\"> Track — Artist"
  )
  assert.equal(MediaModel.formatTrackLine("x".repeat(50), "y".repeat(50), 20).length, 20)
})
