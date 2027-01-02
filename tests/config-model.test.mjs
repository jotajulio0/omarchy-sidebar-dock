import test from "node:test"
import assert from "node:assert/strict"
import ConfigModel from "../model/ConfigModel.js"

test("defaultConfig returns isolated fresh clones", () => {
  const a = ConfigModel.defaultConfig()
  const b = ConfigModel.defaultConfig()
  a.apps.pinned.push("firefox")
  assert.deepEqual(b.apps.pinned, [])
  assert.equal(a.appearance.background, "auto")
  assert.equal(a.appearance.opacity, 0.7)
  assert.equal(a.appearance.radiusMode, "theme")
  assert.equal(a.appearance.iconSize, 34)
  assert.equal(a.appearance.edgeMargin, 1)
  assert.equal(a.appearance.windowGap, 0)
  assert.equal(a.appearance.itemSpacing, 8)
  assert.equal(a.magnify.enabled, true)
  assert.equal(a.magnify.scale, 2.2)
  assert.equal(a.magnify.radius, 3.0)
  assert.equal(a.search.action, "popup")
  assert.equal(a.search.icon, "grid")
  assert.equal(a.apps.indicatorColor, "foreground")
  assert.equal(a.apps.showFocusedTitle, true)
  assert.equal(a.apps.focusedTitleMaxWidth, 90)
  assert.equal(a.apps.multiWindowIndicator, "both")
  assert.equal(a.nowPlaying.maxWidth, 190)
  assert.equal(a.trash.enabled, true)
})

test("normalizeConfig clamps new windowGap, focusedTitleMaxWidth, and multiWindowIndicator", () => {
  const cfg = ConfigModel.normalizeConfig({
    appearance: { windowGap: 99 },
    apps: {
      showFocusedTitle: "invalid",
      focusedTitleMaxWidth: 20,
      multiWindowIndicator: "glow"
    }
  })
  assert.equal(cfg.appearance.windowGap, 24)
  assert.equal(cfg.apps.showFocusedTitle, true)
  assert.equal(cfg.apps.focusedTitleMaxWidth, 80)
  assert.equal(cfg.apps.multiWindowIndicator, "both")

  const badge = ConfigModel.normalizeConfig({
    appearance: { windowGap: -4 },
    apps: {
      showFocusedTitle: false,
      focusedTitleMaxWidth: 400,
      multiWindowIndicator: "both"
    }
  })
  assert.equal(badge.appearance.windowGap, 0)
  assert.equal(badge.apps.showFocusedTitle, false)
  assert.equal(badge.apps.focusedTitleMaxWidth, 220)
  assert.equal(badge.apps.multiWindowIndicator, "both")
})

test("normalizeConfig clamps out-of-range numbers and rejects invalid enums", () => {
  const cfg = ConfigModel.normalizeConfig({
    position: "diagonal",
    visibility: "never",
    monitors: "invalid",
    appearance: {
      background: "neon",
      opacity: 9,
      radiusMode: "hexagon",
      iconSize: 12,
      edgeMargin: -5,
      itemSpacing: 99
    },
    magnify: {
      enabled: "yes",
      scale: 4.5,
      radius: 0.1
    },
    apps: {
      pinned: ["firefox.desktop", "firefox", "", "kitty.desktop"]
    },
    nowPlaying: {
      visibility: "maybe",
      maxWidth: 999
    }
  })

  assert.equal(cfg.position, "bottom")
  assert.equal(cfg.visibility, "always")
  assert.equal(cfg.monitors, "all")
  assert.equal(cfg.appearance.background, "auto")
  assert.equal(cfg.appearance.opacity, 1.0)
  assert.equal(cfg.appearance.radiusMode, "theme")
  assert.equal(cfg.appearance.iconSize, 28)
  assert.equal(cfg.appearance.edgeMargin, 0)
  assert.equal(cfg.appearance.itemSpacing, 12)
  assert.equal(cfg.magnify.enabled, true)
  assert.equal(cfg.magnify.scale, 3.0)
  assert.equal(cfg.magnify.radius, 1.5)
  const midMagnify = ConfigModel.normalizeConfig({ magnify: { scale: 2.65 } })
  assert.equal(midMagnify.magnify.scale, 2.65)
  assert.deepEqual(cfg.apps.pinned, ["firefox", "kitty"])
  assert.equal(cfg.nowPlaying.visibility, "auto")
  assert.equal(cfg.nowPlaying.maxWidth, 320)
})

test("normalizeConfig uses fallbackPins only when apps.pinned is missing", () => {
  const fromFallback = ConfigModel.normalizeConfig({}, ["brave-origin", "ghostty.desktop"])
  assert.deepEqual(fromFallback.apps.pinned, ["brave-origin", "ghostty"])

  const explicitEmpty = ConfigModel.normalizeConfig({ apps: { pinned: [] } }, ["brave-origin"])
  assert.deepEqual(explicitEmpty.apps.pinned, [])
})

test("setPath updates nested values immutably and guards invalid/prototype paths", () => {
  const base = ConfigModel.defaultConfig()
  const updated = ConfigModel.setPath(base, "appearance.iconSize", 48)
  assert.equal(base.appearance.iconSize, 34)
  assert.equal(updated.appearance.iconSize, 48)

  const clamped = ConfigModel.setPath(updated, "magnify.scale", 5)
  assert.equal(clamped.magnify.scale, 3.0)

  const safeProto = ConfigModel.setPath(base, "__proto__.polluted", true)
  assert.equal(({}).polluted, undefined)
  assert.deepEqual(safeProto, base)

  const unknownLeaf = ConfigModel.setPath(base, "appearance.nonexistent", 123)
  assert.deepEqual(unknownLeaf, base)
})

test("resolveRadius inherits Omarchy theme cornerRadius in theme mode", () => {
  assert.equal(ConfigModel.resolveRadius("theme", 12, 56), 12)
  assert.equal(ConfigModel.resolveRadius("theme", 0, 56), 0)
  assert.equal(ConfigModel.resolveRadius("theme", -4, 56), 0)
  assert.equal(ConfigModel.resolveRadius("sharp", 16, 56), 0)
  assert.equal(ConfigModel.resolveRadius("pill", 0, 56), 28)
  assert.equal(ConfigModel.resolveRadius("rounded", 0, 56), 15)
})

test("normalizeDesktopId preserves reverse-DNS IDs ending in .desktop", () => {
  assert.equal(ConfigModel.normalizeDesktopId("org.telegram.desktop"), "org.telegram.desktop")
  assert.equal(ConfigModel.normalizeDesktopId("org.telegram.desktop.desktop"), "org.telegram.desktop")
  assert.equal(ConfigModel.normalizeDesktopId("firefox.desktop"), "firefox")
  assert.equal(ConfigModel.normalizeDesktopId("kitty"), "kitty")
})

test("normalizeConfig validates folders, preserves valid folder tokens, and prunes orphans", () => {
  const cfg = ConfigModel.normalizeConfig({
    apps: {
      pinned: ["brave-origin", "folder:f-1", "folder:orphan", "folder:f-1", "kitty.desktop"],
      folders: [
        { id: "f-1", name: "  Creative\n\u0007  Apps  ", apps: ["gimp.desktop", "gimp", "folder:f-2", "inkscape"] },
        { id: "f-1", name: "Duplicate", apps: [] },
        { id: "", name: "Invalid", apps: ["foo"] }
      ]
    }
  })

  assert.equal(cfg.apps.folders.length, 1)
  assert.equal(cfg.apps.folders[0].id, "f-1")
  assert.equal(cfg.apps.folders[0].name, "Creative Apps")
  assert.deepEqual(cfg.apps.folders[0].apps, ["gimp", "inkscape"])
  assert.deepEqual(cfg.apps.pinned, ["brave-origin", "folder:f-1", "kitty"])
})

test("normalizePinnedList keeps well-formed folder tokens when validFolderIds is omitted and drops malformed ones", () => {
  assert.deepEqual(
    ConfigModel.normalizePinnedList(["brave-origin", "folder:f-1", "folder:../bad"]),
    ["brave-origin", "folder:f-1"]
  )
})

test("normalizeConfig validates search.icon enum and defaults to grid", () => {
  assert.equal(ConfigModel.defaultConfig().search.icon, "grid")
  assert.equal(ConfigModel.normalizeConfig({ search: { icon: "omarchy" } }).search.icon, "omarchy")
  assert.equal(ConfigModel.normalizeConfig({ search: { icon: "search" } }).search.icon, "search")
  assert.equal(ConfigModel.normalizeConfig({ search: { icon: "star" } }).search.icon, "grid")
})

test("normalizeConfig validates nowPlaying pause auto-hide options", () => {
  const defaults = ConfigModel.defaultConfig()
  assert.equal(defaults.nowPlaying.hideWhenPaused, true)
  assert.equal(defaults.nowPlaying.pauseHideDelay, 60)

  const invalid = ConfigModel.normalizeConfig({
    nowPlaying: { hideWhenPaused: "nope", pauseHideDelay: 1 }
  })
  assert.equal(invalid.nowPlaying.hideWhenPaused, true)
  assert.equal(invalid.nowPlaying.pauseHideDelay, 5)

  const high = ConfigModel.normalizeConfig({
    nowPlaying: { hideWhenPaused: false, pauseHideDelay: 9999 }
  })
  assert.equal(high.nowPlaying.hideWhenPaused, false)
  assert.equal(high.nowPlaying.pauseHideDelay, 600)

  const toggled = ConfigModel.setPath(defaults, "nowPlaying.hideWhenPaused", false)
  assert.equal(toggled.nowPlaying.hideWhenPaused, false)
  const delayed = ConfigModel.setPath(toggled, "nowPlaying.pauseHideDelay", 120)
  assert.equal(delayed.nowPlaying.pauseHideDelay, 120)
})

test("normalizeConfig validates directories, normalizes paths, and prunes orphan dir tokens", () => {
  const cfg = ConfigModel.normalizeConfig({
    apps: {
      pinned: ["brave-origin", "dir:d-1", "dir:orphan", "dir:../bad", "dir:d-1", "kitty"],
      directories: [
        { id: "d-1", name: "  My\nDownloads  ", path: "~/Downloads///", viewMode: "list", sortBy: "modified", sortReversed: true, showHidden: true },
        { id: "d-1", name: "Duplicate", path: "~/Documents" },
        { id: "d-2", path: "relative/unsafe" },
        { id: "d-3", path: "~" },
        { id: "d-4", path: "//opt//tools/" }
      ]
    }
  })

  assert.equal(cfg.apps.directories.length, 3)
  assert.deepEqual(cfg.apps.directories[0], {
    id: "d-1",
    name: "My Downloads",
    path: "~/Downloads"
  })
  assert.equal(cfg.apps.directories[1].id, "d-3")
  assert.equal(cfg.apps.directories[1].name, "Home")
  assert.equal(cfg.apps.directories[1].path, "~")
  assert.equal(cfg.apps.directories[2].id, "d-4")
  assert.equal(cfg.apps.directories[2].name, "tools")
  assert.equal(cfg.apps.directories[2].path, "/opt/tools")
  assert.deepEqual(cfg.apps.pinned, ["brave-origin", "dir:d-1", "kitty"])

  assert.deepEqual(
    ConfigModel.normalizePinnedList(["brave-origin", "dir:d-1", "dir:../bad"]),
    ["brave-origin", "dir:d-1"]
  )
})

test("nowPlaying.pauseTitleDelay and previews defaults and clamping", () => {
  const defaults = ConfigModel.defaultConfig()
  assert.equal(defaults.nowPlaying.pauseTitleDelay, 1)
  assert.deepEqual(defaults.previews, { enabled: true, delay: 400, maxWindows: 3 })

  const invalid = ConfigModel.normalizeConfig({
    nowPlaying: { pauseTitleDelay: "soon" },
    previews: { enabled: "yes", delay: "later", maxWindows: "many" }
  })
  assert.equal(invalid.nowPlaying.pauseTitleDelay, 1)
  assert.equal(invalid.previews.enabled, true)
  assert.equal(invalid.previews.delay, 400)
  assert.equal(invalid.previews.maxWindows, 3)

  const clamped = ConfigModel.normalizeConfig({
    nowPlaying: { pauseTitleDelay: 9 },
    previews: { enabled: false, delay: 99999, maxWindows: 9 }
  })
  assert.equal(clamped.nowPlaying.pauseTitleDelay, 5)
  assert.equal(clamped.previews.enabled, false)
  assert.equal(clamped.previews.delay, 2000)
  assert.equal(clamped.previews.maxWindows, 4)

  const low = ConfigModel.normalizeConfig({
    nowPlaying: { pauseTitleDelay: -2 },
    previews: { delay: -40, maxWindows: 0 }
  })
  assert.equal(low.nowPlaying.pauseTitleDelay, 0)
  assert.equal(low.previews.delay, 0)
  assert.equal(low.previews.maxWindows, 1)

  const rounded = ConfigModel.normalizeConfig({ nowPlaying: { pauseTitleDelay: 1.26 } })
  assert.equal(rounded.nowPlaying.pauseTitleDelay, 1.3)

  const toggled = ConfigModel.setPath(defaults, "previews.enabled", false)
  assert.equal(toggled.previews.enabled, false)
  const delayed = ConfigModel.setPath(toggled, "nowPlaying.pauseTitleDelay", 0.5)
  assert.equal(delayed.nowPlaying.pauseTitleDelay, 0.5)
})

test("setPath rejects unknown previews leaves", () => {
  const defaults = ConfigModel.defaultConfig()
  assert.deepEqual(ConfigModel.setPath(defaults, "previews.delayMs", 10), defaults)
  assert.deepEqual(ConfigModel.setPath(defaults, "previews.__proto__.polluted", 1), defaults)
})
