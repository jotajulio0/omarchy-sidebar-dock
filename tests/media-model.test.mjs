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

test("remainingPauseHideMs and shouldHidePausedMedia cover all pause transitions", () => {
  // Playing, no media, or disabled -> never hide (-1)
  assert.equal(MediaModel.remainingPauseHideMs(true, true, 1000, 90000, true, 60), -1)
  assert.equal(MediaModel.remainingPauseHideMs(false, false, 1000, 90000, true, 60), -1)
  assert.equal(MediaModel.remainingPauseHideMs(false, true, 1000, 90000, false, 60), -1)
  assert.equal(MediaModel.shouldHidePausedMedia(false, true, 1000, 90000, false, 60), false)

  // Just paused -> full delay remains
  assert.equal(MediaModel.remainingPauseHideMs(false, true, 10000, 10000, true, 60), 60000)
  assert.equal(MediaModel.shouldHidePausedMedia(false, true, 10000, 10000, true, 60), false)

  // Mid-countdown
  assert.equal(MediaModel.remainingPauseHideMs(false, true, 10000, 35000, true, 60), 35000)

  // Expired at exact boundary and beyond
  assert.equal(MediaModel.remainingPauseHideMs(false, true, 10000, 70000, true, 60), 0)
  assert.equal(MediaModel.shouldHidePausedMedia(false, true, 10000, 70000, true, 60), true)
  assert.equal(MediaModel.shouldHidePausedMedia(false, true, 10000, 99999, true, 60), true)

  // Live delay decrease triggers immediate hide; increase unhides with remaining time
  assert.equal(MediaModel.shouldHidePausedMedia(false, true, 10000, 45000, true, 30), true)
  assert.equal(MediaModel.remainingPauseHideMs(false, true, 10000, 45000, true, 90), 55000)
  assert.equal(MediaModel.shouldHidePausedMedia(false, true, 10000, 45000, true, 90), false)
})
