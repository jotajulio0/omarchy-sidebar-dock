// Pure configuration defaults, normalization, and theme-derived geometry helpers.
// Compatible with both QML JS imports and Node.js unit tests.

var POSITIONS = ["bottom", "top", "left", "right"]
var VISIBILITIES = ["always", "first-app", "hidden", "dodge-maximized"]
var MONITORS = ["all", "focused", "primary"]
var BACKGROUNDS = ["glassy", "opaque", "auto", "none"]
var RADIUS_MODES = ["theme", "rounded", "pill", "sharp"]
var SEARCH_ACTIONS = ["omarchy-menu", "popup"]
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
    background: "glassy",
    opacity: 0.72,
    radiusMode: "theme",
    showBorder: true,
    iconSize: 38,
    edgeMargin: 8,
    windowGap: 6,
    itemSpacing: 4
  },
  magnify: {
    enabled: true,
    scale: 1.45,
    radius: 2.5
  },
  search: {
    enabled: true,
    action: "omarchy-menu"
  },
  apps: {
    pinned: [],
    showUnpinned: true,
    showSeparator: true,
    indicatorStyle: "pill",
    indicatorColor: "accent",
    showFocusedTitle: true,
    focusedTitleMaxWidth: 130,
    multiWindowIndicator: "dots"
  },
  nowPlaying: {
    visibility: "auto",
    maxWidth: 220,
    showAlbumArt: true,
    scrollText: true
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

function normalizePinnedList(value, fallbackPins) {
  var source = Array.isArray(value) ? value : (Array.isArray(fallbackPins) ? fallbackPins : [])
  var out = []
  var seen = {}
  for (var i = 0; i < source.length; i++) {
    var id = normalizeDesktopId(source[i])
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
  var trash = (src.trash && typeof src.trash === "object") ? src.trash : {}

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
      scale: Math.round(clamp(magnify.scale, 1.0, 1.8, DEFAULTS.magnify.scale) * 100) / 100,
      radius: Math.round(clamp(magnify.radius, 1.5, 4.0, DEFAULTS.magnify.radius) * 10) / 10
    },
    search: {
      enabled: asBool(search.enabled, DEFAULTS.search.enabled),
      action: pickEnum(search.action, SEARCH_ACTIONS, DEFAULTS.search.action)
    },
    apps: {
      pinned: normalizePinnedList(apps.pinned, fallbackPins),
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
      scrollText: asBool(nowPlaying.scrollText, DEFAULTS.nowPlaying.scrollText)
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
    POSITIONS: POSITIONS,
    VISIBILITIES: VISIBILITIES,
    MONITORS: MONITORS,
    BACKGROUNDS: BACKGROUNDS,
    RADIUS_MODES: RADIUS_MODES,
    SEARCH_ACTIONS: SEARCH_ACTIONS,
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
    normalizePinnedList: normalizePinnedList
  }
}
