// Pure dock domain logic: pinned vs unpinned grouping, Hyprland/Omarchy window
// matching, drag-and-drop pin operations, window cycling, macOS magnification,
// and plain-text sanitization. Compatible with QML JS imports and Node.js tests.

var MINIMIZED_WORKSPACE = "special:minimized"
var FOLDER_PREFIX = "folder:"
var DIR_PREFIX = "dir:"

var STAND_INS = [
  { id: "omarchy-terminal", category: "TerminalEmulator" },
  { id: "omarchy-browser", category: "WebBrowser" }
]

function isFolderKey(key) {
  return String(key === undefined || key === null ? "" : key).trim().indexOf(FOLDER_PREFIX) === 0
}

function folderKey(id) {
  var clean = String(id === undefined || id === null ? "" : id).trim()
  return clean ? (FOLDER_PREFIX + clean) : ""
}

function folderIdFromKey(key) {
  var s = String(key === undefined || key === null ? "" : key).trim()
  return s.indexOf(FOLDER_PREFIX) === 0 ? s.slice(FOLDER_PREFIX.length) : ""
}

function isDirKey(key) {
  return String(key === undefined || key === null ? "" : key).trim().indexOf(DIR_PREFIX) === 0
}

function dirKey(id) {
  var clean = String(id === undefined || id === null ? "" : id).trim()
  return clean ? (DIR_PREFIX + clean) : ""
}

function dirIdFromKey(key) {
  var s = String(key === undefined || key === null ? "" : key).trim()
  return s.indexOf(DIR_PREFIX) === 0 ? s.slice(DIR_PREFIX.length) : ""
}

function normalizePinToken(value) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  if (isFolderKey(s) || isDirKey(s)) return s
  return normalizeId(s)
}

function cleanDirPath(value) {
  var p = String(value === undefined || value === null ? "" : value)
  p = p.replace(/[\u0000-\u001F\u007F]+/g, "").trim()
  if (!p || p.length > 512) return ""
  p = p.replace(/\/{2,}/g, "/")
  if (p !== "/" && p !== "~") {
    p = p.replace(/\/+$/, "")
  }
  if (!p) return ""
  if (p === "~" || p.indexOf("~/") === 0 || p.indexOf("/") === 0) return p
  return ""
}

function expandHomePath(path, homeDir) {
  var p = String(path === undefined || path === null ? "" : path).trim()
  var home = String(homeDir === undefined || homeDir === null ? "" : homeDir).trim().replace(/\/+$/, "")
  if (!p) return ""
  if (p === "~") return home || p
  if (p.indexOf("~/") === 0) return home ? (home + p.slice(1)) : p
  return p
}

function contractHomePath(path, homeDir) {
  var p = cleanDirPath(path)
  if (!p) return ""
  var home = String(homeDir === undefined || homeDir === null ? "" : homeDir).trim().replace(/\/+$/, "")
  if (!home || p === "~" || p.indexOf("~/") === 0) return p
  if (p === home) return "~"
  if (p.indexOf(home + "/") === 0) return "~" + p.slice(home.length)
  return p
}

function defaultDirName(path) {
  var clean = cleanDirPath(path)
  if (!clean || clean === "~") return "Home"
  if (clean === "/") return "Root"
  var idx = clean.lastIndexOf("/")
  var base = idx >= 0 ? clean.slice(idx + 1) : clean
  return sanitizePlainText(base, 40) || "Folder"
}

function directoryBadgeKind(path, homeDir) {
  var clean = cleanDirPath(path)
  if (!clean) return "folder"
  var home = String(homeDir === undefined || homeDir === null ? "" : homeDir).trim().replace(/\/+$/, "")
  if (clean === "~" || (home && clean === home)) return "home"
  var idx = clean.lastIndexOf("/")
  var base = (idx >= 0 ? clean.slice(idx + 1) : clean).toLowerCase()
  if (["downloads", "download"].indexOf(base) >= 0) return "downloads"
  if (["documents", "docs"].indexOf(base) >= 0) return "documents"
  if (["pictures", "photos", "images", "screenshots"].indexOf(base) >= 0) return "pictures"
  if (["videos", "movies"].indexOf(base) >= 0) return "videos"
  if (["music", "audio"].indexOf(base) >= 0) return "music"
  if (["projects", "code", "src", "dev", "repos", "work", "workspace"].indexOf(base) >= 0) return "code"
  return "folder"
}

function normalizedSuffix(fileName, suffix) {
  var s = String(suffix === undefined || suffix === null ? "" : suffix).trim().toLowerCase()
  if (s.indexOf(".") === 0) s = s.slice(1)
  if (s) return s
  var name = String(fileName === undefined || fileName === null ? "" : fileName)
  var dot = name.lastIndexOf(".")
  if (dot <= 0 || dot === name.length - 1) return ""
  return name.slice(dot + 1).toLowerCase()
}

function isImageSuffix(suffix) {
  var s = normalizedSuffix("", suffix)
  return ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "ico"].indexOf(s) >= 0
}

function fileIconCandidates(fileName, suffix) {
  var s = normalizedSuffix(fileName, suffix)
  if (s === "pdf") return ["application-pdf", "x-office-document", "text-x-generic"]
  if (["zip", "tar", "gz", "tgz", "bz2", "xz", "zst", "7z", "rar"].indexOf(s) >= 0) {
    return ["package-x-generic", "application-x-archive", "text-x-generic"]
  }
  if (["mp3", "flac", "wav", "ogg", "opus", "m4a", "aac", "wma"].indexOf(s) >= 0) {
    return ["audio-x-generic", "text-x-generic"]
  }
  if (["mp4", "mkv", "webm", "mov", "avi", "m4v", "wmv"].indexOf(s) >= 0) {
    return ["video-x-generic", "text-x-generic"]
  }
  if (isImageSuffix(s)) {
    return ["image-x-generic", "text-x-generic"]
  }
  if (["sh", "bash", "zsh", "py", "js", "ts", "mjs", "cjs", "qml", "rs", "go", "c", "cpp", "h", "hpp", "lua", "json", "toml", "yaml", "yml", "html", "css", "xml"].indexOf(s) >= 0) {
    return ["text-x-script", "text-x-generic"]
  }
  if (["doc", "docx", "odt", "rtf"].indexOf(s) >= 0) {
    return ["x-office-document", "text-x-generic"]
  }
  if (["xls", "xlsx", "ods", "csv"].indexOf(s) >= 0) {
    return ["x-office-spreadsheet", "text-x-generic"]
  }
  if (["ppt", "pptx", "odp"].indexOf(s) >= 0) {
    return ["x-office-presentation", "text-x-generic"]
  }
  return ["text-x-generic"]
}

function formatFileSize(bytes) {
  var n = Number(bytes)
  if (!isFinite(n) || n <= 0) return "0 B"
  if (n < 1024) return Math.round(n) + " B"
  var units = ["KB", "MB", "GB", "TB"]
  var val = n / 1024
  var idx = 0
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024
    idx += 1
  }
  return (val >= 10 ? Math.round(val) : Math.round(val * 10) / 10) + " " + units[idx]
}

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

function buildSplitItems(pinnedIds, windows, showUnpinned, folders, directories) {
  var includeUnpinned = showUnpinned !== false
  var pinned = []
  var unpinned = []
  var byKey = {}
  var folderMap = {}
  var dirMap = {}
  var foldersByApp = {}
  var hasOwn = Object.prototype.hasOwnProperty

  var folderList = Array.isArray(folders) ? folders : []
  for (var fi = 0; fi < folderList.length; fi++) {
    var f = folderList[fi]
    if (f && f.id) folderMap[f.id] = f
  }

  var dirList = Array.isArray(directories) ? directories : []
  for (var di = 0; di < dirList.length; di++) {
    var d = dirList[di]
    if (d && d.id) dirMap[d.id] = d
  }

  function ensureApp(key, isPinned) {
    if (!hasOwn.call(byKey, key)) {
      var entry = {
        key: key,
        isFolder: false,
        isDirectory: false,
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
    var rawPid = String(pinnedIds[i] === undefined || pinnedIds[i] === null ? "" : pinnedIds[i]).trim()
    if (!rawPid) continue
    if (isFolderKey(rawPid)) {
      var fid = folderIdFromKey(rawPid)
      var fdef = hasOwn.call(folderMap, fid) ? folderMap[fid] : null
      if (!fdef || hasOwn.call(byKey, rawPid)) continue
      var memberApps = Array.isArray(fdef.apps) ? fdef.apps.slice() : []
      var folderEntry = {
        key: rawPid,
        isFolder: true,
        isDirectory: false,
        folderId: fid,
        folderName: sanitizePlainText(fdef.name || "Folder", 40) || "Folder",
        folderApps: memberApps,
        pinned: true,
        windows: [],
        memberWindows: {},
        memberSummary: {},
        running: false,
        windowCount: 0,
        focused: false,
        focusedIndex: -1,
        focusedAddress: "",
        focusedTitle: "",
        minimized: false
      }
      byKey[rawPid] = folderEntry
      pinned.push(folderEntry)
      for (var ma = 0; ma < memberApps.length; ma++) {
        var mk = normalizeId(memberApps[ma])
        if (!mk) continue
        if (!hasOwn.call(foldersByApp, mk)) foldersByApp[mk] = []
        foldersByApp[mk].push(folderEntry)
      }
    } else if (isDirKey(rawPid)) {
      var did = dirIdFromKey(rawPid)
      var ddef = hasOwn.call(dirMap, did) ? dirMap[did] : null
      if (!ddef || hasOwn.call(byKey, rawPid)) continue
      var dirEntry = {
        key: rawPid,
        isFolder: false,
        isDirectory: true,
        dirId: did,
        dirName: sanitizePlainText(ddef.name || defaultDirName(ddef.path), 40) || "Folder",
        dirPath: String(ddef.path || ""),
        dirViewMode: String(ddef.viewMode || "grid"),
        dirSortBy: String(ddef.sortBy || "name"),
        dirSortReversed: !!ddef.sortReversed,
        dirShowHidden: !!ddef.showHidden,
        pinned: true,
        windows: [],
        running: false,
        windowCount: 0,
        focused: false,
        focusedIndex: -1,
        focusedAddress: "",
        focusedTitle: "",
        minimized: false
      }
      byKey[rawPid] = dirEntry
      pinned.push(dirEntry)
    } else {
      var pid = normalizeId(rawPid)
      if (pid) ensureApp(pid, true)
    }
  }

  for (var j = 0; j < (windows || []).length; j++) {
    var win = windows[j]
    if (!isDockWindow(win)) continue
    var key = normalizeId(win.key)
    if (!key) continue
    var claimed = false
    if (hasOwn.call(byKey, key) && byKey[key].pinned) {
      byKey[key].windows.push(win)
      claimed = true
    }
    if (hasOwn.call(foldersByApp, key)) {
      var targetFolders = foldersByApp[key]
      for (var tf = 0; tf < targetFolders.length; tf++) {
        var fe = targetFolders[tf]
        fe.windows.push(win)
        if (!hasOwn.call(fe.memberWindows, key)) fe.memberWindows[key] = []
        fe.memberWindows[key].push(win)
      }
      claimed = true
    }
    if (!claimed && includeUnpinned) {
      ensureApp(key, false).windows.push(win)
    }
  }

  for (var p = 0; p < pinned.length; p++) {
    var pe = pinned[p]
    pe.windows = sortWindowsStably(pe.windows)
    var ps = summarizeWindows(pe.windows)
    pe.running = ps.running
    pe.windowCount = ps.windowCount
    pe.focused = ps.focused
    pe.focusedIndex = ps.focusedIndex
    pe.focusedAddress = ps.focusedAddress
    pe.focusedTitle = ps.focusedTitle
    pe.minimized = ps.minimized

    if (pe.isFolder) {
      for (var mf = 0; mf < pe.folderApps.length; mf++) {
        var appKey = normalizeId(pe.folderApps[mf])
        if (!appKey) continue
        var mWins = hasOwn.call(pe.memberWindows, appKey)
          ? sortWindowsStably(pe.memberWindows[appKey])
          : []
        pe.memberWindows[appKey] = mWins
        pe.memberSummary[appKey] = summarizeWindows(mWins)
      }
    }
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
  var normalized = normalizePinToken(key)
  var list = []
  for (var i = 0; i < (pinnedIds || []).length; i++) {
    var existing = normalizePinToken(pinnedIds[i])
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
  var normalized = normalizePinToken(key)
  var out = []
  for (var i = 0; i < (pinnedIds || []).length; i++) {
    var existing = normalizePinToken(pinnedIds[i])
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

// Reorders pinned items by visible dock indices while preserving hidden or
// uninstalled entries in rawPinned.
function reorderVisiblePins(rawPinned, visibleKeys, fromVisualIndex, toVisualIndex) {
  var raw = Array.isArray(rawPinned) ? rawPinned.slice() : []
  var vis = Array.isArray(visibleKeys) ? visibleKeys : []
  if (raw.length === 0 || vis.length <= 1) return raw
  var from = Math.max(0, Math.min(vis.length - 1, Math.round(fromVisualIndex)))
  var to = Math.max(0, Math.min(vis.length - 1, Math.round(toVisualIndex)))
  if (from === to) return raw
  var dragKey = vis[from]
  var targetKey = vis[to]
  if (!dragKey || !targetKey || dragKey === targetKey) return raw
  var rawDragIdx = raw.indexOf(dragKey)
  if (rawDragIdx < 0) return raw
  var moved = raw.splice(rawDragIdx, 1)[0]
  var rawTargetIdx = raw.indexOf(targetKey)
  if (rawTargetIdx < 0) {
    raw.push(moved)
    return raw
  }
  if (to > from) raw.splice(rawTargetIdx + 1, 0, moved)
  else raw.splice(rawTargetIdx, 0, moved)
  return raw
}

// Inserts or moves a key into rawPinned at the position corresponding to
// targetVisualIndex inside visibleKeys, preserving hidden entries and folders.
function pinAtVisibleIndex(rawPinned, visibleKeys, key, targetVisualIndex) {
  var normKey = normalizePinToken(key)
  var list = []
  var source = Array.isArray(rawPinned) ? rawPinned : []
  for (var i = 0; i < source.length; i++) {
    var existing = normalizePinToken(source[i])
    if (existing && existing !== normKey && list.indexOf(existing) === -1) {
      list.push(existing)
    }
  }
  if (!normKey) return list
  var vis = Array.isArray(visibleKeys) ? visibleKeys : []
  if (targetVisualIndex === undefined || targetVisualIndex === null) {
    list.push(normKey)
    return list
  }
  var start = Math.max(0, Math.round(targetVisualIndex))
  for (var v = start; v < vis.length; v++) {
    var vk = vis[v]
    if (!vk || vk === normKey) continue
    var pos = list.indexOf(vk)
    if (pos >= 0) {
      list.splice(pos, 0, normKey)
      return list
    }
  }
  list.push(normKey)
  return list
}

// Strips freedesktop Exec field codes (%u, %U, %f, %F, etc.) and any dangling
// "--" separator that only preceded stripped codes.
function cleanDesktopCommand(commandArray) {
  if (!Array.isArray(commandArray)) return []
  var out = []
  var strippedAfterDash = false
  for (var i = 0; i < commandArray.length; i++) {
    var token = String(commandArray[i] === undefined || commandArray[i] === null ? "" : commandArray[i])
    if (!token) continue
    if (/^%[fFuUdDnNickvm]$/.test(token)) {
      if (out.length > 0 && out[out.length - 1] === "--") strippedAfterDash = true
      continue
    }
    strippedAfterDash = false
    out.push(token)
  }
  if (strippedAfterDash && out.length > 0 && out[out.length - 1] === "--") {
    out.pop()
  }
  return out
}

function hasNewWindowAction(actions) {
  if (!Array.isArray(actions)) return false
  for (var i = 0; i < actions.length; i++) {
    var act = actions[i]
    if (!act) continue
    var idLow = String(act.id || "").trim().toLowerCase()
    var nameLow = String(act.name || "").trim().toLowerCase()
    if (idLow === "new-window" || idLow === "newwindow" || idLow === "new_window") return true
    if (nameLow === "new window" || nameLow === "open a new window") return true
  }
  return false
}

// Folder CRUD helpers (pure, return fresh arrays/objects).
function cloneFolders(folders) {
  var list = Array.isArray(folders) ? folders : []
  var out = []
  for (var i = 0; i < list.length; i++) {
    var f = list[i]
    if (!f || !f.id) continue
    out.push({
      id: String(f.id),
      name: String(f.name || "Folder"),
      apps: Array.isArray(f.apps) ? f.apps.slice() : []
    })
  }
  return out
}

function generateFolderId(folders) {
  var used = {}
  var list = Array.isArray(folders) ? folders : []
  for (var i = 0; i < list.length; i++) {
    if (list[i] && list[i].id) used[list[i].id] = true
  }
  var n = 1
  while (used["f-" + n]) n += 1
  return "f-" + n
}

function createFolder(pinned, folders, name, initialApps, insertIndex, replaceAppKey) {
  var nextFolders = cloneFolders(folders)
  var nextPinned = Array.isArray(pinned) ? pinned.slice() : []
  var id = generateFolderId(nextFolders)
  var apps = []
  var seen = {}
  var srcApps = Array.isArray(initialApps) ? initialApps : []
  for (var i = 0; i < srcApps.length; i++) {
    var ak = normalizeId(srcApps[i])
    if (ak && !isFolderKey(ak) && !seen[ak]) {
      seen[ak] = true
      apps.push(ak)
    }
  }
  var cleanName = sanitizePlainText(name || "Folder", 40) || "Folder"
  nextFolders.push({ id: id, name: cleanName, apps: apps })
  var token = folderKey(id)

  var normReplace = replaceAppKey ? normalizeId(replaceAppKey) : ""
  var replaced = false
  if (normReplace) {
    var repIdx = nextPinned.indexOf(normReplace)
    if (repIdx >= 0) {
      nextPinned.splice(repIdx, 1, token)
      replaced = true
    }
  }
  if (!replaced) {
    if (insertIndex !== undefined && insertIndex !== null && insertIndex >= 0) {
      var clamped = Math.max(0, Math.min(nextPinned.length, Math.round(insertIndex)))
      nextPinned.splice(clamped, 0, token)
    } else {
      nextPinned.push(token)
    }
  }
  return { folderId: id, pinned: nextPinned, folders: nextFolders }
}

function renameFolder(folders, folderId, newName) {
  var nextFolders = cloneFolders(folders)
  var clean = sanitizePlainText(newName, 40) || "Folder"
  for (var i = 0; i < nextFolders.length; i++) {
    if (nextFolders[i].id === folderId) {
      nextFolders[i].name = clean
      break
    }
  }
  return nextFolders
}

function addAppToFolder(pinned, folders, folderId, appKey, removeStandalonePin) {
  var nextFolders = cloneFolders(folders)
  var nextPinned = Array.isArray(pinned) ? pinned.slice() : []
  var normApp = normalizeId(appKey)
  if (!normApp || isFolderKey(normApp)) return { pinned: nextPinned, folders: nextFolders }
  var added = false
  for (var i = 0; i < nextFolders.length; i++) {
    if (nextFolders[i].id === folderId) {
      if (nextFolders[i].apps.indexOf(normApp) < 0) {
        nextFolders[i].apps.push(normApp)
        added = true
      }
      break
    }
  }
  if (removeStandalonePin && added) {
    var idx = nextPinned.indexOf(normApp)
    if (idx >= 0) nextPinned.splice(idx, 1)
  }
  return { pinned: nextPinned, folders: nextFolders }
}

function removeAppFromFolder(folders, folderId, appKey) {
  var nextFolders = cloneFolders(folders)
  var normApp = normalizeId(appKey)
  for (var i = 0; i < nextFolders.length; i++) {
    if (nextFolders[i].id === folderId) {
      nextFolders[i].apps = nextFolders[i].apps.filter(function(a) { return normalizeId(a) !== normApp })
      break
    }
  }
  return nextFolders
}

function ungroupFolder(pinned, folders, folderId) {
  var nextFolders = []
  var memberApps = []
  var src = Array.isArray(folders) ? folders : []
  for (var i = 0; i < src.length; i++) {
    var f = src[i]
    if (!f || !f.id) continue
    if (f.id === folderId) {
      memberApps = Array.isArray(f.apps) ? f.apps.slice() : []
    } else {
      nextFolders.push({
        id: String(f.id),
        name: String(f.name || "Folder"),
        apps: Array.isArray(f.apps) ? f.apps.slice() : []
      })
    }
  }
  var token = folderKey(folderId)
  var nextPinned = []
  var seen = {}
  var srcPinned = Array.isArray(pinned) ? pinned : []
  for (var j = 0; j < srcPinned.length; j++) {
    var item = srcPinned[j]
    if (item === token) {
      for (var m = 0; m < memberApps.length; m++) {
        var ak = normalizeId(memberApps[m])
        if (ak && !seen[ak] && srcPinned.indexOf(ak) < 0) {
          seen[ak] = true
          nextPinned.push(ak)
        }
      }
    } else if (item && !seen[item]) {
      seen[item] = true
      nextPinned.push(item)
    }
  }
  return { pinned: nextPinned, folders: nextFolders }
}

function deleteFolder(pinned, folders, folderId) {
  var token = folderKey(folderId)
  var nextFolders = cloneFolders(folders).filter(function(f) { return f.id !== folderId })
  var nextPinned = (Array.isArray(pinned) ? pinned : []).filter(function(item) { return item !== token })
  return { pinned: nextPinned, folders: nextFolders }
}

// Directory CRUD helpers (pure, return fresh arrays/objects).
function cloneDirectories(directories) {
  var list = Array.isArray(directories) ? directories : []
  var out = []
  for (var i = 0; i < list.length; i++) {
    var d = list[i]
    if (!d || !d.id) continue
    out.push({
      id: String(d.id),
      name: String(d.name || defaultDirName(d.path)),
      path: String(d.path || ""),
      viewMode: String(d.viewMode || "grid"),
      sortBy: String(d.sortBy || "name"),
      sortReversed: !!d.sortReversed,
      showHidden: !!d.showHidden
    })
  }
  return out
}

function generateDirId(directories) {
  var used = {}
  var list = Array.isArray(directories) ? directories : []
  for (var i = 0; i < list.length; i++) {
    if (list[i] && list[i].id) used[list[i].id] = true
  }
  var n = 1
  while (used["d-" + n]) n += 1
  return "d-" + n
}

function addDirectory(pinned, directories, path, name, options, insertIndex) {
  var nextDirs = cloneDirectories(directories)
  var nextPinned = Array.isArray(pinned) ? pinned.slice() : []
  var cleanPath = cleanDirPath(path)
  if (!cleanPath) {
    return { dirId: "", pinned: nextPinned, directories: nextDirs }
  }
  var id = generateDirId(nextDirs)
  var opts = (options && typeof options === "object") ? options : {}
  var badge = directoryBadgeKind(cleanPath)
  var defaultSort = badge === "downloads" ? "modified" : "name"
  var defaultReversed = badge === "downloads" ? true : false
  var cleanName = sanitizePlainText(name, 40) || defaultDirName(cleanPath)

  nextDirs.push({
    id: id,
    name: cleanName,
    path: cleanPath,
    viewMode: opts.viewMode === "list" ? "list" : "grid",
    sortBy: ["name", "modified", "size", "type"].indexOf(String(opts.sortBy || "")) >= 0
      ? String(opts.sortBy) : defaultSort,
    sortReversed: typeof opts.sortReversed === "boolean" ? opts.sortReversed : defaultReversed,
    showHidden: typeof opts.showHidden === "boolean" ? opts.showHidden : false
  })

  var token = dirKey(id)
  if (insertIndex !== undefined && insertIndex !== null && insertIndex >= 0) {
    var clamped = Math.max(0, Math.min(nextPinned.length, Math.round(insertIndex)))
    nextPinned.splice(clamped, 0, token)
  } else {
    nextPinned.push(token)
  }
  return { dirId: id, pinned: nextPinned, directories: nextDirs }
}

function updateDirectory(directories, dirId, patch) {
  var nextDirs = cloneDirectories(directories)
  var p = (patch && typeof patch === "object") ? patch : {}
  for (var i = 0; i < nextDirs.length; i++) {
    if (nextDirs[i].id !== dirId) continue
    if (p.path !== undefined) {
      var cleanPath = cleanDirPath(p.path)
      if (cleanPath) nextDirs[i].path = cleanPath
    }
    if (p.name !== undefined) {
      var cleanName = sanitizePlainText(p.name, 40)
      if (cleanName) nextDirs[i].name = cleanName
    }
    if (p.viewMode === "grid" || p.viewMode === "list") {
      nextDirs[i].viewMode = p.viewMode
    }
    if (p.sortBy !== undefined && ["name", "modified", "size", "type"].indexOf(String(p.sortBy)) >= 0) {
      nextDirs[i].sortBy = String(p.sortBy)
    }
    if (typeof p.sortReversed === "boolean") {
      nextDirs[i].sortReversed = p.sortReversed
    }
    if (typeof p.showHidden === "boolean") {
      nextDirs[i].showHidden = p.showHidden
    }
    break
  }
  return nextDirs
}

function removeDirectory(pinned, directories, dirId) {
  var token = dirKey(dirId)
  var nextDirs = cloneDirectories(directories).filter(function(d) { return d.id !== dirId })
  var nextPinned = (Array.isArray(pinned) ? pinned : []).filter(function(item) { return item !== token })
  return { pinned: nextPinned, directories: nextDirs }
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
    FOLDER_PREFIX: FOLDER_PREFIX,
    DIR_PREFIX: DIR_PREFIX,
    normalizeId: normalizeId,
    normalizePinToken: normalizePinToken,
    isFolderKey: isFolderKey,
    folderKey: folderKey,
    folderIdFromKey: folderIdFromKey,
    isDirKey: isDirKey,
    dirKey: dirKey,
    dirIdFromKey: dirIdFromKey,
    cleanDirPath: cleanDirPath,
    expandHomePath: expandHomePath,
    contractHomePath: contractHomePath,
    defaultDirName: defaultDirName,
    directoryBadgeKind: directoryBadgeKind,
    isImageSuffix: isImageSuffix,
    fileIconCandidates: fileIconCandidates,
    formatFileSize: formatFileSize,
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
    reorderVisiblePins: reorderVisiblePins,
    pinAt: pinAt,
    pinAtVisibleIndex: pinAtVisibleIndex,
    unpin: unpin,
    dropIndex: dropIndex,
    pickWindow: pickWindow,
    cleanDesktopCommand: cleanDesktopCommand,
    hasNewWindowAction: hasNewWindowAction,
    generateFolderId: generateFolderId,
    createFolder: createFolder,
    renameFolder: renameFolder,
    addAppToFolder: addAppToFolder,
    removeAppFromFolder: removeAppFromFolder,
    ungroupFolder: ungroupFolder,
    deleteFolder: deleteFolder,
    cloneDirectories: cloneDirectories,
    generateDirId: generateDirId,
    addDirectory: addDirectory,
    updateDirectory: updateDirectory,
    removeDirectory: removeDirectory,
    magnifyScale: magnifyScale,
    mapPointerToRest: mapPointerToRest,
    sanitizePlainText: sanitizePlainText
  }
}
