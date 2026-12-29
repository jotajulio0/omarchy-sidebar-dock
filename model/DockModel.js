// Pure dock domain logic: pinned vs unpinned grouping, Hyprland/Omarchy window
// matching, drag-and-drop pin operations, window cycling, macOS magnification,
// and plain-text sanitization. Compatible with QML JS imports and Node.js tests.

var MINIMIZED_WORKSPACE = "special:minimized"

var STAND_INS = [
  { id: "omarchy-terminal", category: "TerminalEmulator" },
  { id: "omarchy-browser", category: "WebBrowser" }
]

function normalizeId(value) {
  var id = String(value === undefined || value === null ? "" : value).trim()
  if (id.slice(-16) === ".desktop.desktop") return id.slice(0, -8)
  if (id.slice(-8) === ".desktop" && id.slice(0, -8).indexOf(".") === -1) {
    return id.slice(0, -8)
  }
  return id
}

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

function isDockWindow(win) {
  if (!win || !win.key) return false
  if (win.minimized === true) return true
  return win.hasEntry === true && win.workspaceId >= 1
}

function claimingEntryId(appId, entries) {
  var id = String(appId || "")
  if (!id) return ""
  var list = entries || []
  var flag = "--app-id=" + id
  for (var i = 0; i < list.length; i++) {
    var words = String(list[i].execString || "").split(/\s+/)
    if (words.indexOf(flag) >= 0) return list[i].id
  }
  if (id.indexOf("org.omarchy.") !== 0) return ""
  var command = id.slice("org.omarchy.".length)
  for (var j = 0; j < list.length; j++) {
    var program = String((list[j].command || [])[0] || "")
    var base = program.slice(program.lastIndexOf("/") + 1)
    if (list[j].runInTerminal && base === command) return list[j].id
  }
  return ""
}

function webAppEntryId(appId, entries) {
  var id = String(appId || "")
  var end = id.indexOf("__")
  if (id.indexOf("chrome-") !== 0 || end <= "chrome-".length) return ""
  var host = id.slice(0, end + 2)
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    if (String(list[i].startupClass || "").indexOf(host) === 0) return list[i].id
  }
  return ""
}

function iconCandidates(entryIcon, key) {
  var icon = String(entryIcon || "").trim()
  if (icon) return [icon]
  var id = String(key || "").trim()
  if (!id) return []
  var names = [id]
  if (id.indexOf("org.omarchy.") === 0) {
    var suffix = id.slice("org.omarchy.".length)
    if (suffix && suffix !== "omarchy") names.push(suffix)
    names.push("omarchy")
  } else if (id.toLowerCase() === "omarchy" && id !== "omarchy") {
    names.push("omarchy")
  }
  return names
}

function standInKey(key, categories, pinned) {
  var pins = pinned || []
  if (pins.indexOf(key) >= 0) return key
  for (var i = 0; i < STAND_INS.length; i++) {
    var standIn = STAND_INS[i]
    if (key !== standIn.id && pins.indexOf(standIn.id) >= 0 && (categories || []).indexOf(standIn.category) >= 0) {
      return standIn.id
    }
  }
  return key
}

function summarizeWindows(windows) {
  var focused = false
  var focusedIndex = -1
  var focusedAddress = ""
  var minimized = false
  var focusedTitle = ""
  for (var i = 0; i < windows.length; i++) {
    var w = windows[i]
    if (w && w.focused) {
      focused = true
      if (focusedIndex < 0) {
        focusedIndex = i
        focusedAddress = String(w.address || "")
      }
      if (!focusedTitle && w.title) focusedTitle = sanitizePlainText(w.title, 120)
    }
    if (w && w.minimized) minimized = true
  }
  return {
    running: windows.length > 0,
    windowCount: windows.length,
    focused: focused,
    focusedIndex: focusedIndex,
    focusedAddress: focusedAddress,
    focusedTitle: focusedTitle,
    minimized: minimized
  }
}

function multiWindowDotCount(windowCount) {
  var n = Math.floor(Number(windowCount) || 0)
  return Math.max(0, Math.min(3, n))
}

function activeDotIndex(focusedIndex, windowCount) {
  if (focusedIndex < 0 || windowCount <= 0) return -1
  var dots = multiWindowDotCount(windowCount)
  if (dots <= 0) return -1
  return focusedIndex % dots
}

function sortWindowsStably(windows) {
  var indexed = []
  for (var i = 0; i < windows.length; i++) {
    indexed.push({ win: windows[i], idx: i })
  }
  indexed.sort(function(a, b) {
    var addrA = String((a.win && a.win.address) || "")
    var addrB = String((b.win && b.win.address) || "")
    if (addrA && addrB && addrA !== addrB) return addrA.localeCompare(addrB)
    return a.idx - b.idx
  })
  var out = []
  for (var j = 0; j < indexed.length; j++) out.push(indexed[j].win)
  return out
}

// Suppresses the focused window title pill when the same app is actively playing
// media inside the visible Now Playing card (avoids duplicating track info).
function isActiveMediaApp(item, appName, mediaState, nowPlayingVisible) {
  if (!nowPlayingVisible || !item || !mediaState || !mediaState.isPlaying || !mediaState.hasMedia) {
    return false
  }
  var keyLow = normalizeId(item.key).toLowerCase()
  var nameLow = String(appName || "").trim().toLowerCase()
  var entryLow = normalizeId(mediaState.desktopEntry || "").toLowerCase()
  if (entryLow && entryLow === keyLow) return true

  var identLow = String(mediaState.identity || "").trim().toLowerCase()
  if (identLow && keyLow) {
    if (identLow === keyLow || keyLow.indexOf(identLow) >= 0 || identLow.indexOf(keyLow) >= 0) {
      return true
    }
  }
  if (identLow && nameLow) {
    if (identLow === nameLow || nameLow.indexOf(identLow) >= 0 || identLow.indexOf(nameLow) >= 0) {
      return true
    }
  }

  var trackTitleLow = String(mediaState.title || "").trim().toLowerCase()
  var winTitleLow = String(item.focusedTitle || "").trim().toLowerCase()
  if (trackTitleLow.length >= 4 && winTitleLow && winTitleLow.indexOf(trackTitleLow) >= 0) {
    return true
  }
  return false
}

function buildSplitItems(pinnedIds, windows, showUnpinned) {
  var includeUnpinned = showUnpinned !== false
  var pinned = []
  var unpinned = []
  var byKey = {}

  function ensure(key, isPinned) {
    if (!byKey[key]) {
      var entry = {
        key: key,
        pinned: isPinned,
        windows: [],
        running: false,
        windowCount: 0,
        focused: false,
        focusedIndex: -1,
        focusedAddress: "",
        focusedTitle: "",
        minimized: false
      }
      byKey[key] = entry
      if (isPinned) pinned.push(entry)
      else unpinned.push(entry)
    }
    return byKey[key]
  }

  for (var i = 0; i < (pinnedIds || []).length; i++) {
    var pid = normalizeId(pinnedIds[i])
    if (pid) ensure(pid, true)
  }

  for (var j = 0; j < (windows || []).length; j++) {
    var win = windows[j]
    if (!isDockWindow(win)) continue
    var key = normalizeId(win.key)
    if (!key) continue
    if (!byKey[key] && !includeUnpinned) continue
    ensure(key, false).windows.push(win)
  }

  for (var p = 0; p < pinned.length; p++) {
    pinned[p].windows = sortWindowsStably(pinned[p].windows)
    var ps = summarizeWindows(pinned[p].windows)
    pinned[p].running = ps.running
    pinned[p].windowCount = ps.windowCount
    pinned[p].focused = ps.focused
    pinned[p].focusedIndex = ps.focusedIndex
    pinned[p].focusedAddress = ps.focusedAddress
    pinned[p].focusedTitle = ps.focusedTitle
    pinned[p].minimized = ps.minimized
  }

  for (var u = 0; u < unpinned.length; u++) {
    unpinned[u].windows = sortWindowsStably(unpinned[u].windows)
    var us = summarizeWindows(unpinned[u].windows)
    unpinned[u].running = us.running
    unpinned[u].windowCount = us.windowCount
    unpinned[u].focused = us.focused
    unpinned[u].focusedIndex = us.focusedIndex
    unpinned[u].focusedAddress = us.focusedAddress
    unpinned[u].focusedTitle = us.focusedTitle
    unpinned[u].minimized = us.minimized
  }

  return { pinned: pinned, unpinned: unpinned }
}

function hasSeparator(firstCount, secondCount, showSeparator) {
  return showSeparator !== false && firstCount > 0 && secondCount > 0
}

// Determines whether the dock should auto-hide for the current visibility mode.
// Only true fullscreen (mode >= 2) hides an "always" dock via PanelWindow.shown.
function shouldAutohide(visibilityMode, occupied, fullscreenMode) {
  var mode = String(visibilityMode || "always").trim().toLowerCase()
  var fs = Number(fullscreenMode) || 0
  if (mode === "hidden") return true
  if (mode === "first-app") return !!occupied || fs === 1
  if (mode === "dodge-maximized") return fs >= 1
  return false
}

function reorderPins(pinnedIds, fromIndex, toIndex) {
  var list = (pinnedIds || []).slice()
  if (list.length === 0) return list
  var from = Math.max(0, Math.min(list.length - 1, fromIndex))
  var to = Math.max(0, Math.min(list.length - 1, toIndex))
  if (from === to) return list
  var moved = list.splice(from, 1)[0]
  list.splice(to, 0, moved)
  return list
}

function pinAt(pinnedIds, key, targetIndex) {
  var normalized = normalizeId(key)
  var list = []
  for (var i = 0; i < (pinnedIds || []).length; i++) {
    var existing = normalizeId(pinnedIds[i])
    if (existing && existing !== normalized && list.indexOf(existing) === -1) {
      list.push(existing)
    }
  }
  if (!normalized) return list
  var idx = targetIndex === undefined || targetIndex === null ? list.length : targetIndex
  idx = Math.max(0, Math.min(list.length, idx))
  list.splice(idx, 0, normalized)
  return list
}

function unpin(pinnedIds, key) {
  var normalized = normalizeId(key)
  var out = []
  for (var i = 0; i < (pinnedIds || []).length; i++) {
    var existing = normalizeId(pinnedIds[i])
    if (existing && existing !== normalized) out.push(existing)
  }
  return out
}

function dropIndex(fromIndex, offset, slotStep, count) {
  if (count <= 0 || !(slotStep > 0)) return fromIndex
  var target = fromIndex + Math.round(offset / slotStep)
  return Math.max(0, Math.min(count - 1, target))
}

function pickWindow(windows, workspaceId) {
  var list = windows || []
  if (list.length === 0) return -1

  function rank(w) {
    if (w.minimized) return 1
    return w.workspaceId === workspaceId ? 0 : 2
  }

  var order = list.map(function(_, idx) { return idx })
  order.sort(function(a, b) {
    return rank(list[a]) - rank(list[b]) || a - b
  })

  for (var i = 0; i < order.length; i++) {
    if (list[order[i]].activated || list[order[i]].focused) {
      return order[(i + 1) % order.length]
    }
  }
  return order[0]
}

// Smooth raised-cosine macOS-style magnification curve.
function magnifyScale(slotCenter, pointerCoord, slotStep, enabled, maxScale, radiusSlots) {
  if (!enabled || pointerCoord < 0 || !isFinite(pointerCoord) || !isFinite(slotCenter)) return 1.0
  var cap = Number(maxScale)
  var step = Number(slotStep)
  if (!isFinite(cap) || cap <= 1.0 || !isFinite(step) || step <= 0) return 1.0
  var radius = Math.max(0.5, Number(radiusSlots) || 2.5) * step
  var dist = Math.abs(slotCenter - pointerCoord) / radius
  if (dist >= 1.0) return 1.0
  var weight = 0.5 * (1.0 + Math.cos(Math.PI * dist))
  return 1.0 + (cap - 1.0) * weight
}

// Maps a live pointer coordinate inside the expanded app strip back into the
// un-magnified rest coordinate space so hovering the outer edge never oscillates.
function mapPointerToRest(pointerCoord, liveStart, liveEnd, restStart, restEnd) {
  if (!isFinite(pointerCoord) || !isFinite(liveStart) || !isFinite(liveEnd)) return -1
  if (!isFinite(restStart) || !isFinite(restEnd)) return -1
  if (liveEnd <= liveStart || restEnd <= restStart) return -1
  if (pointerCoord < liveStart || pointerCoord > liveEnd) return -1
  var t = (pointerCoord - liveStart) / (liveEnd - liveStart)
  if (t < 0) t = 0
  else if (t > 1) t = 1
  return restStart + t * (restEnd - restStart)
}

function sanitizePlainText(value, maxLen) {
  var limit = maxLen && maxLen > 0 ? maxLen : 160
  var text = String(value === undefined || value === null ? "" : value)
  // Strip ASCII control characters except standard space.
  text = text.replace(/[\u0000-\u001F\u007F]+/g, " ").replace(/\s+/g, " ").trim()
  if (text.length > limit) text = text.slice(0, limit - 1) + "…"
  return text
}

if (typeof module !== "undefined") {
  module.exports = {
    MINIMIZED_WORKSPACE: MINIMIZED_WORKSPACE,
    normalizeId: normalizeId,
    isMinimizedWorkspace: isMinimizedWorkspace,
    isDockWindow: isDockWindow,
    claimingEntryId: claimingEntryId,
    webAppEntryId: webAppEntryId,
    iconCandidates: iconCandidates,
    standInKey: standInKey,
    buildSplitItems: buildSplitItems,
    multiWindowDotCount: multiWindowDotCount,
    activeDotIndex: activeDotIndex,
    isActiveMediaApp: isActiveMediaApp,
    hasSeparator: hasSeparator,
    shouldAutohide: shouldAutohide,
    reorderPins: reorderPins,
    pinAt: pinAt,
    unpin: unpin,
    dropIndex: dropIndex,
    pickWindow: pickWindow,
    magnifyScale: magnifyScale,
    mapPointerToRest: mapPointerToRest,
    sanitizePlainText: sanitizePlainText
  }
}
