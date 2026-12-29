import test from "node:test"
import assert from "node:assert/strict"
import ConfigModel from "../model/ConfigModel.js"

test("defaultConfig returns isolated fresh clones", () => {
  const a = ConfigModel.defaultConfig()
  const b = ConfigModel.defaultConfig()
  a.apps.pinned.push("firefox")
  assert.deepEqual(b.apps.pinned, [])
  assert.equal(a.appearance.radiusMode, "theme")
  assert.equal(a.magnify.enabled, true)
  assert.equal(a.trash.enabled, true)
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
  assert.equal(cfg.appearance.background, "glassy")
  assert.equal(cfg.appearance.opacity, 1.0)
  assert.equal(cfg.appearance.radiusMode, "theme")
  assert.equal(cfg.appearance.iconSize, 28)
  assert.equal(cfg.appearance.edgeMargin, 0)
  assert.equal(cfg.appearance.itemSpacing, 12)
  assert.equal(cfg.magnify.enabled, true)
  assert.equal(cfg.magnify.scale, 1.8)
  assert.equal(cfg.magnify.radius, 1.5)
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
  assert.equal(base.appearance.iconSize, 38)
  assert.equal(updated.appearance.iconSize, 48)

  const clamped = ConfigModel.setPath(updated, "magnify.scale", 5)
  assert.equal(clamped.magnify.scale, 1.8)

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
