// Pure configuration defaults, normalization, and theme-derived geometry helpers.
// Compatible with both QML JS imports and Node.js unit tests.

var FOLDER_PREFIX = "folder:"
var MAX_FOLDERS = 24
var MAX_FOLDER_APPS = 32
var DIR_PREFIX = "dir:"
var MAX_DIRECTORIES = 16

var POSITIONS = ["bottom", "top", "left", "right"]
var VISIBILITIES = ["always", "first-app", "hidden", "dodge-maximized"]
var MONITORS = ["all", "focused", "primary"]
var BACKGROUNDS = ["glassy", "opaque", "auto", "none"]
var RADIUS_MODES = ["theme", "rounded", "pill", "sharp"]
var SEARCH_ACTIONS = ["omarchy-menu", "popup"]
var SEARCH_ICONS = ["search", "omarchy", "grid"]
var INDICATOR_STYLES = ["pill", "dot"]
var INDICATOR_COLORS = ["accent", "foreground"]
var MULTI_WINDOW_INDICATORS = ["dots", "badge", "both", "off"]
var MEDIA_VISIBILITIES = ["auto", "always", "off"]

var DEFAULTS = {
  version: 1,
  position: "bottom",
  visibility: "always",
  monitors: "all",
  appearance: {
    background: "auto",
    opacity: 0.7,
    radiusMode: "theme",
    showBorder: true,
    iconSize: 34,
    edgeMargin: 1,
    windowGap: 0,
    itemSpacing: 8
  },
  magnify: {
    enabled: true,
    scale: 2.2,
    radius: 3.0
  },
  search: {
    enabled: true,
    action: "popup",
    icon: "grid"
  },
  apps: {
    pinned: [],
    folders: [],
    directories: [],
    showUnpinned: true,
    showSeparator: true,
    indicatorStyle: "pill",
    indicatorColor: "foreground",
    showFocusedTitle: true,
    focusedTitleMaxWidth: 90,
    multiWindowIndicator: "both"
  },
  nowPlaying: {
    visibility: "auto",
    maxWidth: 190,
    showAlbumArt: true,
    scrollText: true,
    hideWhenPaused: true,
    pauseHideDelay: 60,
    pauseTitleDelay: 1
  },
  previews: {
    enabled: true,
    delay: 400,
    maxWindows: 3
  },
  trash: {
    enabled: true,
    showSeparator: true
  }
}

function clamp(value, min, max, fallback) {
  var num = Number(value)
  if (!isFinite(num)) return fallback
  if (num < min) return min
  if (num > max) return max
  return num
}

function pickEnum(value, allowed, fallback) {
  var str = String(value === undefined || value === null ? "" : value).trim().toLowerCase()
  return allowed.indexOf(str) >= 0 ? str : fallback
}

function asBool(value, fallback) {
  return typeof value === "boolean" ? value : fallback
}

function normalizeDesktopId(value) {
  var id = String(value === undefined || value === null ? "" : value).trim()
  if (id.slice(-16) === ".desktop.desktop") return id.slice(0, -8)
  if (id.slice(-8) === ".desktop" && id.slice(0, -8).indexOf(".") === -1) {
    return id.slice(0, -8)
  }
  return id
}

function isFolderToken(value) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  if (s.indexOf(FOLDER_PREFIX) !== 0) return false
  var id = s.slice(FOLDER_PREFIX.length)
  return /^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$/.test(id)
}

function folderIdFromToken(value) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  if (!isFolderToken(s)) return ""
  return s.slice(FOLDER_PREFIX.length)
}

function normalizeFolderId(value) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  s = s.replace(/[^A-Za-z0-9._-]/g, "").slice(0, 48)
  if (!s || !/^[A-Za-z0-9]/.test(s)) return ""
  return s
}

function normalizeFolderName(value, fallback) {
  var text = String(value === undefined || value === null ? "" : value)
  text = text.replace(/[\u0000-\u001F\u007F]+/g, " ").replace(/\s+/g, " ").trim()
  if (text.length > 40) text = text.slice(0, 39) + "…"
  if (!text) return fallback !== undefined ? fallback : "Folder"
  return text
}

function normalizeFolders(rawFolders) {
  if (!Array.isArray(rawFolders)) return []
  var out = []
  var seenIds = {}
  for (var i = 0; i < rawFolders.length && out.length < MAX_FOLDERS; i++) {
    var f = rawFolders[i]
    if (!f || typeof f !== "object" || Array.isArray(f)) continue
    var id = normalizeFolderId(f.id)
    if (!id || seenIds[id]) continue
    seenIds[id] = true
    var appsRaw = Array.isArray(f.apps) ? f.apps : []
    var apps = []
    var seenApps = {}
    for (var j = 0; j < appsRaw.length && apps.length < MAX_FOLDER_APPS; j++) {
      if (isFolderToken(appsRaw[j])) continue
      var appId = normalizeDesktopId(appsRaw[j])
      if (appId && !seenApps[appId]) {
        seenApps[appId] = true
        apps.push(appId)
      }
    }
    out.push({
      id: id,
      name: normalizeFolderName(f.name, "Folder"),
      apps: apps
    })
  }
  return out
}

function isDirToken(value) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  if (s.indexOf(DIR_PREFIX) !== 0) return false
  var id = s.slice(DIR_PREFIX.length)
  return /^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$/.test(id)
}

function dirIdFromToken(value) {
  var s = String(value === undefined || value === null ? "" : value).trim()
  if (!isDirToken(s)) return ""
  return s.slice(DIR_PREFIX.length)
}

function normalizeDirectoryPath(value) {
  var p = String(value === undefined || value === null ? "" : value)
  p = p.replace(/[\u0000-\u001F\u007F]+/g, "").trim()
  if (!p || p.length > 512) return ""
  p = p.replace(/\/{2,}/g, "/")
  if (p !== "/" && p !== "~") {
    p = p.replace(/\/+$/, "")
  }
  if (!p) return ""
  if (p === "~" || p.indexOf("~/") === 0 || p.indexOf("/") === 0) {
    return p
  }
  return ""
}

function defaultDirectoryName(path) {
  var clean = normalizeDirectoryPath(path)
  if (!clean || clean === "~") return "Home"
  if (clean === "/") return "Root"
  var idx = clean.lastIndexOf("/")
  var base = idx >= 0 ? clean.slice(idx + 1) : clean
  return normalizeFolderName(base, "Folder")
}

function normalizeDirectories(rawDirs) {
  if (!Array.isArray(rawDirs)) return []
  var out = []
  var seenIds = {}
  for (var i = 0; i < rawDirs.length && out.length < MAX_DIRECTORIES; i++) {
    var d = rawDirs[i]
    if (!d || typeof d !== "object" || Array.isArray(d)) continue
    var id = normalizeFolderId(d.id)
    if (!id || seenIds[id]) continue
    var path = normalizeDirectoryPath(d.path)
    if (!path) continue
    seenIds[id] = true
    out.push({
      id: id,
      name: normalizeFolderName(d.name, defaultDirectoryName(path)),
      path: path
    })
  }
  return out
}

function buildValidIdMap(validIds) {
  if (!validIds || typeof validIds !== "object") return null
  var map = {}
  if (Array.isArray(validIds)) {
    for (var k = 0; k < validIds.length; k++) map[validIds[k]] = true
  } else {
    for (var id in validIds) {
      if (Object.prototype.hasOwnProperty.call(validIds, id) && validIds[id]) {
        map[id] = true
      }
    }
  }
  return map
}

function normalizePinnedList(value, fallbackPins, validFolderIds, validDirIds) {
  var source = Array.isArray(value) ? value : (Array.isArray(fallbackPins) ? fallbackPins : [])
  var folderMap = buildValidIdMap(validFolderIds)
  var dirMap = buildValidIdMap(validDirIds)
  var out = []
  var seen = {}
  for (var i = 0; i < source.length; i++) {
    var raw = source[i]
    var rawStr = String(raw === undefined || raw === null ? "" : raw).trim()
    if (rawStr.indexOf(FOLDER_PREFIX) === 0) {
      if (!isFolderToken(rawStr)) continue
      var tokenId = folderIdFromToken(rawStr)
      if (folderMap && !folderMap[tokenId]) continue
      var token = FOLDER_PREFIX + tokenId
      if (!seen[token]) {
        seen[token] = true
        out.push(token)
      }
      continue
    }
    if (rawStr.indexOf(DIR_PREFIX) === 0) {
      if (!isDirToken(rawStr)) continue
      var dirId = dirIdFromToken(rawStr)
      if (dirMap && !dirMap[dirId]) continue
      var dToken = DIR_PREFIX + dirId
      if (!seen[dToken]) {
        seen[dToken] = true
        out.push(dToken)
      }
      continue
    }
    var id = normalizeDesktopId(raw)
    if (id && !seen[id]) {
      seen[id] = true
      out.push(id)
    }
  }
  return out
}

function clonePlain(obj) {
  return JSON.parse(JSON.stringify(obj))
}

function defaultConfig() {
  return clonePlain(DEFAULTS)
}

function normalizeConfig(raw, fallbackPins) {
  var src = (raw && typeof raw === "object" && !Array.isArray(raw)) ? raw : {}
  var appearance = (src.appearance && typeof src.appearance === "object") ? src.appearance : {}
  var magnify = (src.magnify && typeof src.magnify === "object") ? src.magnify : {}
  var search = (src.search && typeof src.search === "object") ? src.search : {}
  var apps = (src.apps && typeof src.apps === "object") ? src.apps : {}
  var nowPlaying = (src.nowPlaying && typeof src.nowPlaying === "object") ? src.nowPlaying : {}
  var previews = (src.previews && typeof src.previews === "object") ? src.previews : {}
  var trash = (src.trash && typeof src.trash === "object") ? src.trash : {}
  var normalizedFolders = normalizeFolders(apps.folders)
  var validFolderIds = {}
  for (var fi = 0; fi < normalizedFolders.length; fi++) {
    validFolderIds[normalizedFolders[fi].id] = true
  }
  var normalizedDirs = normalizeDirectories(apps.directories)
  var validDirIds = {}
  for (var di = 0; di < normalizedDirs.length; di++) {
    validDirIds[normalizedDirs[di].id] = true
  }

  return {
    version: 1,
    position: pickEnum(src.position, POSITIONS, DEFAULTS.position),
    visibility: pickEnum(src.visibility, VISIBILITIES, DEFAULTS.visibility),
    monitors: pickEnum(src.monitors, MONITORS, DEFAULTS.monitors),
    appearance: {
      background: pickEnum(appearance.background, BACKGROUNDS, DEFAULTS.appearance.background),
      opacity: Math.round(clamp(appearance.opacity, 0.2, 1.0, DEFAULTS.appearance.opacity) * 100) / 100,
      radiusMode: pickEnum(appearance.radiusMode, RADIUS_MODES, DEFAULTS.appearance.radiusMode),
      showBorder: asBool(appearance.showBorder, DEFAULTS.appearance.showBorder),
      iconSize: Math.round(clamp(appearance.iconSize, 28, 56, DEFAULTS.appearance.iconSize)),
      edgeMargin: Math.round(clamp(appearance.edgeMargin, 0, 24, DEFAULTS.appearance.edgeMargin)),
      windowGap: Math.round(clamp(appearance.windowGap, 0, 24, DEFAULTS.appearance.windowGap)),
      itemSpacing: Math.round(clamp(appearance.itemSpacing, 0, 12, DEFAULTS.appearance.itemSpacing))
    },
    magnify: {
      enabled: asBool(magnify.enabled, DEFAULTS.magnify.enabled),
      scale: Math.round(clamp(magnify.scale, 1.0, 3.0, DEFAULTS.magnify.scale) * 100) / 100,
      radius: Math.round(clamp(magnify.radius, 1.5, 4.0, DEFAULTS.magnify.radius) * 10) / 10
    },
    search: {
      enabled: asBool(search.enabled, DEFAULTS.search.enabled),
      action: pickEnum(search.action, SEARCH_ACTIONS, DEFAULTS.search.action),
      icon: pickEnum(search.icon, SEARCH_ICONS, DEFAULTS.search.icon)
    },
    apps: {
      pinned: normalizePinnedList(apps.pinned, fallbackPins, validFolderIds, validDirIds),
      folders: normalizedFolders,
      directories: normalizedDirs,
      showUnpinned: asBool(apps.showUnpinned, DEFAULTS.apps.showUnpinned),
      showSeparator: asBool(apps.showSeparator, DEFAULTS.apps.showSeparator),
      indicatorStyle: pickEnum(apps.indicatorStyle, INDICATOR_STYLES, DEFAULTS.apps.indicatorStyle),
      indicatorColor: pickEnum(apps.indicatorColor, INDICATOR_COLORS, DEFAULTS.apps.indicatorColor),
      showFocusedTitle: asBool(apps.showFocusedTitle, DEFAULTS.apps.showFocusedTitle),
      focusedTitleMaxWidth: Math.round(clamp(apps.focusedTitleMaxWidth, 80, 220, DEFAULTS.apps.focusedTitleMaxWidth)),
      multiWindowIndicator: pickEnum(apps.multiWindowIndicator, MULTI_WINDOW_INDICATORS, DEFAULTS.apps.multiWindowIndicator)
    },
    nowPlaying: {
      visibility: pickEnum(nowPlaying.visibility, MEDIA_VISIBILITIES, DEFAULTS.nowPlaying.visibility),
      maxWidth: Math.round(clamp(nowPlaying.maxWidth, 160, 320, DEFAULTS.nowPlaying.maxWidth)),
      showAlbumArt: asBool(nowPlaying.showAlbumArt, DEFAULTS.nowPlaying.showAlbumArt),
      scrollText: asBool(nowPlaying.scrollText, DEFAULTS.nowPlaying.scrollText),
      hideWhenPaused: asBool(nowPlaying.hideWhenPaused, DEFAULTS.nowPlaying.hideWhenPaused),
      pauseHideDelay: Math.round(clamp(nowPlaying.pauseHideDelay, 5, 600, DEFAULTS.nowPlaying.pauseHideDelay)),
      pauseTitleDelay: Math.round(clamp(nowPlaying.pauseTitleDelay, 0, 5, DEFAULTS.nowPlaying.pauseTitleDelay) * 10) / 10
    },
    previews: {
      enabled: asBool(previews.enabled, DEFAULTS.previews.enabled),
      delay: Math.round(clamp(previews.delay, 0, 2000, DEFAULTS.previews.delay)),
      maxWindows: Math.round(clamp(previews.maxWindows, 1, 4, DEFAULTS.previews.maxWindows))
    },
    trash: {
      enabled: asBool(trash.enabled, DEFAULTS.trash.enabled),
      showSeparator: asBool(trash.showSeparator, DEFAULTS.trash.showSeparator)
    }
  }
}

function setPath(config, dottedPath, value) {
  var next = clonePlain(normalizeConfig(config))
  var parts = String(dottedPath || "").split(".").filter(function(p) { return p.length > 0 })
  if (parts.length === 0) return next

  var forbidden = ["__proto__", "constructor", "prototype"]
  for (var f = 0; f < parts.length; f++) {
    if (forbidden.indexOf(parts[f]) >= 0) return next
  }

  var cursor = next
  for (var i = 0; i < parts.length - 1; i++) {
    var segment = parts[i]
    if (!cursor[segment] || typeof cursor[segment] !== "object" || Array.isArray(cursor[segment])) {
      return next
    }
    cursor = cursor[segment]
  }
  var leaf = parts[parts.length - 1]
  if (!(leaf in cursor)) return next
  cursor[leaf] = value
  return normalizeConfig(next)
}

function isVertical(position) {
  var p = pickEnum(position, POSITIONS, DEFAULTS.position)
  return p === "left" || p === "right"
}

function resolveRadius(radiusMode, themeCornerRadius, dockThickness) {
  var mode = pickEnum(radiusMode, RADIUS_MODES, "theme")
  var thickness = Math.max(0, Number(dockThickness) || 0)
  if (mode === "sharp") return 0
  if (mode === "pill") return Math.round(thickness / 2)
  if (mode === "rounded") return Math.round(thickness * 0.26)
  var themeRadius = Number(themeCornerRadius)
  return isFinite(themeRadius) && themeRadius > 0 ? Math.round(themeRadius) : 0
}

if (typeof module !== "undefined") {
  module.exports = {
    FOLDER_PREFIX: FOLDER_PREFIX,
    MAX_FOLDERS: MAX_FOLDERS,
    MAX_FOLDER_APPS: MAX_FOLDER_APPS,
    DIR_PREFIX: DIR_PREFIX,
    MAX_DIRECTORIES: MAX_DIRECTORIES,
    POSITIONS: POSITIONS,
    VISIBILITIES: VISIBILITIES,
    MONITORS: MONITORS,
    BACKGROUNDS: BACKGROUNDS,
    RADIUS_MODES: RADIUS_MODES,
    SEARCH_ACTIONS: SEARCH_ACTIONS,
    SEARCH_ICONS: SEARCH_ICONS,
    INDICATOR_STYLES: INDICATOR_STYLES,
    INDICATOR_COLORS: INDICATOR_COLORS,
    MULTI_WINDOW_INDICATORS: MULTI_WINDOW_INDICATORS,
    MEDIA_VISIBILITIES: MEDIA_VISIBILITIES,
    DEFAULTS: DEFAULTS,
    clamp: clamp,
    defaultConfig: defaultConfig,
    normalizeConfig: normalizeConfig,
    setPath: setPath,
    isVertical: isVertical,
    resolveRadius: resolveRadius,
    normalizeDesktopId: normalizeDesktopId,
    isFolderToken: isFolderToken,
    folderIdFromToken: folderIdFromToken,
    normalizeFolderId: normalizeFolderId,
    normalizeFolderName: normalizeFolderName,
    normalizeFolders: normalizeFolders,
    isDirToken: isDirToken,
    dirIdFromToken: dirIdFromToken,
    normalizeDirectoryPath: normalizeDirectoryPath,
    defaultDirectoryName: defaultDirectoryName,
    normalizeDirectories: normalizeDirectories,
    normalizePinnedList: normalizePinnedList
  }
}
