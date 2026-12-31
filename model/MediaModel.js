// Pure MPRIS player selection and safe track-label formatting.
// Compatible with both QML JS imports and Node.js unit tests.

function isProxyPlayer(player) {
  if (!player) return false
  var id = String(player.dbusName || player.identity || player.desktopEntry || "").toLowerCase()
  return id.indexOf("playerctld") >= 0 || id.indexOf("plasma-browser-integration") >= 0
}

function hasMetadata(player) {
  if (!player) return false
  var title = String(player.trackTitle || "").trim()
  var artist = String(player.trackArtist || "").trim()
  return title.length > 0 || artist.length > 0
}

function playerKey(player) {
  if (!player) return ""
  return String(player.dbusName || player.desktopEntry || player.identity || "")
}

function playerLabel(player) {
  if (!player) return ""
  var label = String(player.identity || player.desktopEntry || player.dbusName || "").trim()
  if (label.indexOf("org.mpris.MediaPlayer2.") === 0) {
    label = label.slice("org.mpris.MediaPlayer2.".length)
  }
  return label
}

function rankPlayers(players, preferredKey) {
  var list = []
  var src = players || []
  for (var i = 0; i < src.length; i++) {
    if (src[i]) list.push(src[i])
  }

  list.sort(function(a, b) {
    var aPlay = !!a.isPlaying
    var bPlay = !!b.isPlaying
    if (aPlay !== bPlay) return aPlay ? -1 : 1

    var aPref = !!preferredKey && playerKey(a) === preferredKey
    var bPref = !!preferredKey && playerKey(b) === preferredKey
    if (aPref !== bPref) return aPref ? -1 : 1

    var aProxy = isProxyPlayer(a)
    var bProxy = isProxyPlayer(b)
    if (aProxy !== bProxy) return aProxy ? 1 : -1

    var aMeta = hasMetadata(a)
    var bMeta = hasMetadata(b)
    if (aMeta !== bMeta) return aMeta ? -1 : 1

    return playerLabel(a).localeCompare(playerLabel(b))
  })

  return list
}

function pickActivePlayer(players, preferredKey) {
  var ranked = rankPlayers(players, preferredKey)
  if (ranked.length === 0) return null
  for (var i = 0; i < ranked.length; i++) {
    if (ranked[i].isPlaying && hasMetadata(ranked[i])) return ranked[i]
  }
  for (var j = 0; j < ranked.length; j++) {
    if (ranked[j].isPlaying) return ranked[j]
  }
  for (var k = 0; k < ranked.length; k++) {
    if (hasMetadata(ranked[k])) return ranked[k]
  }
  return ranked[0]
}

function cleanText(value, maxLen) {
  var limit = maxLen && maxLen > 0 ? maxLen : 120
  var str = String(value === undefined || value === null ? "" : value)
  str = str.replace(/[\u0000-\u001F\u007F]+/g, " ").replace(/\s+/g, " ").trim()
  if (str.length > limit) str = str.slice(0, limit - 1) + "…"
  return str
}

function formatTrackLine(title, artist, maxLen) {
  var limit = maxLen && maxLen > 0 ? maxLen : 180
  var t = cleanText(title, limit)
  var a = cleanText(artist, limit)
  var combined = t && a ? (t + " — " + a) : (t || a)
  if (combined.length > limit) combined = combined.slice(0, limit - 1) + "…"
  return combined
}

// Returns milliseconds remaining before paused media auto-hides, 0 if expired,
// or -1 when auto-hide does not apply (playing, no media, or disabled).
function remainingPauseHideMs(isPlaying, hasMedia, pausedSinceMs, nowMs, hideWhenPaused, pauseHideDelaySec) {
  if (!hideWhenPaused || !hasMedia || isPlaying) return -1
  var delaySec = Number(pauseHideDelaySec)
  if (!isFinite(delaySec) || delaySec <= 0) return 0
  var delayMs = Math.round(delaySec * 1000)
  var since = Number(pausedSinceMs)
  var now = Number(nowMs)
  if (!isFinite(since) || since <= 0 || !isFinite(now)) return delayMs
  var elapsed = Math.max(0, now - since)
  return Math.max(0, delayMs - elapsed)
}

function shouldHidePausedMedia(isPlaying, hasMedia, pausedSinceMs, nowMs, hideWhenPaused, pauseHideDelaySec) {
  return remainingPauseHideMs(isPlaying, hasMedia, pausedSinceMs, nowMs, hideWhenPaused, pauseHideDelaySec) === 0
}

if (typeof module !== "undefined") {
  module.exports = {
    isProxyPlayer: isProxyPlayer,
    hasMetadata: hasMetadata,
    playerKey: playerKey,
    playerLabel: playerLabel,
    rankPlayers: rankPlayers,
    pickActivePlayer: pickActivePlayer,
    formatTrackLine: formatTrackLine,
    remainingPauseHideMs: remainingPauseHideMs,
    shouldHidePausedMedia: shouldHidePausedMedia
  }
}
