import test from "node:test"
import assert from "node:assert/strict"
import DockModel from "../model/DockModel.js"

test("buildSplitItems separates pinned apps from unpinned running apps", () => {
  const windows = [
    { key: "firefox", hasEntry: true, workspaceId: 1, focused: true, minimized: false },
    { key: "spotify", hasEntry: true, workspaceId: 2, focused: false, minimized: false },
    { key: "kitty", hasEntry: true, workspaceId: 1, focused: false, minimized: false },
    { key: "hidden-helper", hasEntry: false, workspaceId: 1, focused: false, minimized: false },
    { key: "scratch", hasEntry: true, workspaceId: -99, focused: false, minimized: false },
    { key: "min-app", hasEntry: false, workspaceId: -98, focused: false, minimized: true }
  ]

  const split = DockModel.buildSplitItems(["firefox", "code"], windows, true)
  assert.deepEqual(split.pinned.map((i) => i.key), ["firefox", "code"])
  assert.equal(split.pinned[0].running, true)
  assert.equal(split.pinned[0].focused, true)
  assert.equal(split.pinned[1].running, false)
  assert.equal(split.pinned[1].windowCount, 0)

  assert.deepEqual(split.unpinned.map((i) => i.key), ["spotify", "kitty", "min-app"])
  assert.equal(DockModel.hasSeparator(split.pinned.length, split.unpinned.length, true), true)
  assert.equal(DockModel.hasSeparator(split.pinned.length, split.unpinned.length, false), false)
  assert.equal(DockModel.hasSeparator(2, 0, true), false)
})

test("buildSplitItems omits unpinned running apps when showUnpinned is false", () => {
  const split = DockModel.buildSplitItems(
    ["firefox"],
    [{ key: "spotify", hasEntry: true, workspaceId: 1 }],
    false
  )
  assert.equal(split.pinned.length, 1)
  assert.equal(split.unpinned.length, 0)
})

test("claimingEntryId matches terminal --app-id and org.omarchy.* entries", () => {
  const entries = [
    { id: "btop", execString: "ghostty --app-id=custom.btop -e btop", runInTerminal: false },
    { id: "nvim", command: ["/usr/bin/nvim"], runInTerminal: true }
  ]
  assert.equal(DockModel.claimingEntryId("custom.btop", entries), "btop")
  assert.equal(DockModel.claimingEntryId("org.omarchy.nvim", entries), "nvim")
  assert.equal(DockModel.claimingEntryId("unknown.app", entries), "")
})

test("webAppEntryId matches chrome host prefix", () => {
  const entries = [{ id: "mail", startupClass: "chrome-mail.example.com__-Default" }]
  assert.equal(DockModel.webAppEntryId("chrome-mail.example.com__compose", entries), "mail")
  assert.equal(DockModel.webAppEntryId("chrome-other.example.com__home", entries), "")
})

test("reorderPins, pinAt, and unpin behave cleanly", () => {
  assert.deepEqual(DockModel.reorderPins(["a", "b", "c"], 0, 2), ["b", "c", "a"])
  assert.deepEqual(DockModel.reorderPins(["a", "b", "c"], 2, 0), ["c", "a", "b"])
  assert.deepEqual(DockModel.pinAt(["a", "b"], "c", 1), ["a", "c", "b"])
  assert.deepEqual(DockModel.pinAt(["a", "b", "c"], "c", 0), ["c", "a", "b"])
  assert.deepEqual(DockModel.unpin(["a", "b", "c"], "b.desktop"), ["a", "c"])
})

test("pickWindow prioritizes current workspace, then minimized, then cycles", () => {
  const windows = [
    { workspaceId: 2, minimized: false, focused: false },
    { workspaceId: 1, minimized: false, focused: true },
    { workspaceId: 3, minimized: true, focused: false },
    { workspaceId: 1, minimized: false, focused: false }
  ]
  // Index 1 (ws 1) is focused -> cycles to next ws 1 window (index 3)
  assert.equal(DockModel.pickWindow(windows, 1), 3)

  // On ws 4 with no window there and none focused -> minimized (index 2) comes first
  const unfocused = windows.map((w) => ({ ...w, focused: false }))
  assert.equal(DockModel.pickWindow(unfocused, 4), 2)
})

test("magnifyScale computes symmetric raised-cosine bell curve", () => {
  assert.equal(DockModel.magnifyScale(100, 100, 40, true, 1.5, 2.5), 1.5)
  const left = DockModel.magnifyScale(60, 100, 40, true, 1.5, 2.5)
  const right = DockModel.magnifyScale(140, 100, 40, true, 1.5, 2.5)
  assert.equal(left, right)
  assert.ok(left > 1.0 && left < 1.5)
  assert.equal(DockModel.magnifyScale(200, 100, 40, true, 1.5, 2.5), 1.0)
  assert.equal(DockModel.magnifyScale(100, 100, 40, false, 1.5, 2.5), 1.0)
  assert.equal(DockModel.magnifyScale(100, -1, 40, true, 1.5, 2.5), 1.0)
})

test("sanitizePlainText strips control chars, bounds length, and preserves literal markup", () => {
  const payload = "App\u0007\n<img src=x onerror=alert(1)>"
  const clean = DockModel.sanitizePlainText(payload, 100)
  assert.equal(clean, "App <img src=x onerror=alert(1)>")
  assert.equal(DockModel.sanitizePlainText("a".repeat(20), 10).length, 10)
})

test("buildSplitItems captures sanitized focusedTitle and multiWindowDotCount caps at 3", () => {
  const windows = [
    { key: "code", hasEntry: true, workspaceId: 1, focused: true, title: "Sidebar-Bridge\n\u0007" },
    { key: "code", hasEntry: true, workspaceId: 1, focused: false, title: "Other" },
    { key: "code", hasEntry: true, workspaceId: 2, focused: false, title: "Third" },
    { key: "code", hasEntry: true, workspaceId: 2, focused: false, title: "Fourth" }
  ]
  const split = DockModel.buildSplitItems(["code"], windows, true)
  assert.equal(split.pinned[0].focusedTitle, "Sidebar-Bridge")
  assert.equal(split.pinned[0].windowCount, 4)
  assert.equal(DockModel.multiWindowDotCount(0), 0)
  assert.equal(DockModel.multiWindowDotCount(1), 1)
  assert.equal(DockModel.multiWindowDotCount(2), 2)
  assert.equal(DockModel.multiWindowDotCount(4), 3)
})

test("buildSplitItems sorts windows stably by address and computes activeDotIndex", () => {
  const windows = [
    { key: "ghostty", hasEntry: true, workspaceId: 1, address: "0xb", focused: true, title: "Second" },
    { key: "ghostty", hasEntry: true, workspaceId: 1, address: "0xa", focused: false, title: "First" },
    { key: "ghostty", hasEntry: true, workspaceId: 2, address: "0xc", focused: false, title: "Third" }
  ]
  const split = DockModel.buildSplitItems(["ghostty"], windows, true)
  const item = split.pinned[0]
  assert.deepEqual(item.windows.map((w) => w.address), ["0xa", "0xb", "0xc"])
  assert.equal(item.focusedIndex, 1)
  assert.equal(item.focusedAddress, "0xb")
  assert.equal(DockModel.activeDotIndex(0, 3), 0)
  assert.equal(DockModel.activeDotIndex(1, 3), 1)
  assert.equal(DockModel.activeDotIndex(3, 4), 0)
  assert.equal(DockModel.activeDotIndex(-1, 3), -1)
})

test("isActiveMediaApp suppresses title pill only when matching media is actively playing and visible", () => {
  const spotifast = { key: "spotifast", focusedTitle: "System Of A Down - Lonely Day" }
  const code = { key: "code", focusedTitle: "Dock.qml — VS Code" }
  const playingMedia = {
    isPlaying: true,
    hasMedia: true,
    desktopEntry: "spotifast",
    identity: "Spotifast",
    title: "Lonely Day"
  }

  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", playingMedia, true), true)
  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", playingMedia, false), false)
  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", { ...playingMedia, isPlaying: false }, true), false)
  assert.equal(DockModel.isActiveMediaApp(code, "VS Code", playingMedia, true), false)

  // Web player fallback matching track title inside window title.
  const browser = { key: "brave-origin", focusedTitle: "Lonely Day - YouTube" }
  const webMedia = {
    isPlaying: true,
    hasMedia: true,
    desktopEntry: "",
    identity: "Chromium",
    title: "Lonely Day"
  }
  assert.equal(DockModel.isActiveMediaApp(browser, "Brave Origin", webMedia, true), true)
})

test("mapPointerToRest maps live app-strip coordinates cleanly into rest space", () => {
  assert.equal(DockModel.mapPointerToRest(40, 40, 240, 40, 200), 40)
  assert.equal(DockModel.mapPointerToRest(240, 40, 240, 40, 200), 200)
  assert.equal(DockModel.mapPointerToRest(140, 40, 240, 40, 200), 120)
  assert.equal(DockModel.mapPointerToRest(39, 40, 240, 40, 200), -1)
  assert.equal(DockModel.mapPointerToRest(241, 40, 240, 40, 200), -1)
  assert.equal(DockModel.mapPointerToRest(100, 40, 40, 40, 200), -1)
})

test("normalizeId preserves reverse-DNS IDs ending in .desktop", () => {
  assert.equal(DockModel.normalizeId("org.telegram.desktop"), "org.telegram.desktop")
  assert.equal(DockModel.normalizeId("org.telegram.desktop.desktop"), "org.telegram.desktop")
  assert.equal(DockModel.normalizeId("firefox.desktop"), "firefox")
  const split = DockModel.buildSplitItems(
    ["org.telegram.desktop"],
    [{ key: "org.telegram.desktop", hasEntry: true, workspaceId: 1, address: "0x1", focused: false, title: "Telegram" }],
    true
  )
  assert.equal(split.pinned[0].key, "org.telegram.desktop")
  assert.equal(split.pinned[0].running, true)
})

test("shouldAutohide keeps always-visible dock shown when window is maximized", () => {
  assert.equal(DockModel.shouldAutohide("always", false, 0), false)
  assert.equal(DockModel.shouldAutohide("always", true, 1), false)
  assert.equal(DockModel.shouldAutohide("hidden", false, 0), true)
  assert.equal(DockModel.shouldAutohide("first-app", false, 0), false)
  assert.equal(DockModel.shouldAutohide("first-app", true, 0), true)
  assert.equal(DockModel.shouldAutohide("first-app", false, 1), true)
  assert.equal(DockModel.shouldAutohide("dodge-maximized", true, 0), false)
  assert.equal(DockModel.shouldAutohide("dodge-maximized", true, 1), true)
})

test("reorderVisiblePins and pinAtVisibleIndex map visible indices across hidden pins and folders", () => {
  const raw = ["hidden1", "a", "folder:f-1", "hidden2", "b", "c"]
  const vis = ["a", "folder:f-1", "b", "c"]

  // Dragging "a" (0) right past "b" (2) inserts after "b"
  assert.deepEqual(
    DockModel.reorderVisiblePins(raw, vis, 0, 2),
    ["hidden1", "folder:f-1", "hidden2", "b", "a", "c"]
  )
  // Dragging "c" (3) left to "folder:f-1" (1) inserts before "folder:f-1"
  assert.deepEqual(
    DockModel.reorderVisiblePins(raw, vis, 3, 1),
    ["hidden1", "a", "c", "folder:f-1", "hidden2", "b"]
  )
  // Inserting a new unpinned app before visible index 1 ("folder:f-1")
  assert.deepEqual(
    DockModel.pinAtVisibleIndex(raw, vis, "zed.desktop", 1),
    ["hidden1", "a", "zed", "folder:f-1", "hidden2", "b", "c"]
  )
  // Moving past end appends
  assert.deepEqual(
    DockModel.pinAtVisibleIndex(raw, vis, "a", 10),
    ["hidden1", "folder:f-1", "hidden2", "b", "c", "a"]
  )
})

test("cleanDesktopCommand strips freedesktop field codes and dangling --", () => {
  assert.deepEqual(DockModel.cleanDesktopCommand(["brave-origin", "%U"]), ["brave-origin"])
  assert.deepEqual(DockModel.cleanDesktopCommand(["brave-origin", "--incognito"]), ["brave-origin", "--incognito"])
  assert.deepEqual(DockModel.cleanDesktopCommand(["Telegram", "--", "%U"]), ["Telegram"])
  assert.deepEqual(DockModel.cleanDesktopCommand(["zeditor", "--new", "%U"]), ["zeditor", "--new"])
  assert.equal(DockModel.hasNewWindowAction([{ id: "new-window", name: "New Window" }]), true)
  assert.equal(DockModel.hasNewWindowAction([{ id: "incognito", name: "New Incognito Window" }]), false)
})

test("buildSplitItems claims folder member windows and avoids unpinned duplication", () => {
  const folders = [
    { id: "f-1", name: "Creative", apps: ["gimp", "inkscape"] }
  ]
  const windows = [
    { key: "gimp", hasEntry: true, workspaceId: 1, address: "0x1", focused: true, title: "Canvas" },
    { key: "kitty", hasEntry: true, workspaceId: 1, address: "0x2", focused: false, title: "Shell" }
  ]
  const split = DockModel.buildSplitItems(["brave-origin", "folder:f-1"], windows, true, folders)
  assert.equal(split.pinned.length, 2)
  assert.equal(split.pinned[1].isFolder, true)
  assert.equal(split.pinned[1].folderName, "Creative")
  assert.equal(split.pinned[1].running, true)
  assert.equal(split.pinned[1].focused, true)
  assert.equal(split.pinned[1].focusedTitle, "Canvas")
  assert.equal(split.pinned[1].focusedAppKey, "gimp")
  assert.equal(split.pinned[1].memberSummary.gimp.running, true)
  assert.equal(split.pinned[1].memberSummary.gimp.focused, true)
  assert.equal(split.pinned[1].memberSummary.inkscape.running, false)
  // gimp is claimed by folder:f-1 so only kitty appears in unpinned
  assert.deepEqual(split.unpinned.map((i) => i.key), ["kitty"])

  const unfocusedSplit = DockModel.buildSplitItems(
    ["brave-origin", "folder:f-1"],
    [{ key: "gimp", hasEntry: true, workspaceId: 1, address: "0x1", focused: false, title: "Canvas" }],
    true,
    folders
  )
  assert.equal(unfocusedSplit.pinned[1].focused, false)
  assert.equal(unfocusedSplit.pinned[1].focusedAppKey, "")
  assert.equal(unfocusedSplit.pinned[1].focusedTitle, "")
})

test("folder CRUD helpers create, rename, add/remove apps, ungroup, and delete", () => {
  const created = DockModel.createFolder(["a", "b", "c"], [], "Creative", ["b.desktop"], -1, "b")
  assert.equal(created.folderId, "f-1")
  assert.deepEqual(created.pinned, ["a", "folder:f-1", "c"])
  assert.deepEqual(created.folders[0], { id: "f-1", name: "Creative", apps: ["b"] })

  const added = DockModel.addAppToFolder(created.pinned, created.folders, "f-1", "c", true)
  assert.deepEqual(added.pinned, ["a", "folder:f-1"])
  assert.deepEqual(added.folders[0].apps, ["b", "c"])

  const renamed = DockModel.renameFolder(added.folders, "f-1", "Design")
  assert.equal(renamed[0].name, "Design")

  const removed = DockModel.removeAppFromFolder(renamed, "f-1", "b")
  assert.deepEqual(removed[0].apps, ["c"])

  const ungrouped = DockModel.ungroupFolder(added.pinned, added.folders, "f-1")
  assert.deepEqual(ungrouped.pinned, ["a", "b", "c"])
  assert.equal(ungrouped.folders.length, 0)

  const deleted = DockModel.deleteFolder(added.pinned, added.folders, "f-1")
  assert.deepEqual(deleted.pinned, ["a"])
  assert.equal(deleted.folders.length, 0)
})

test("buildSplitItems supports pinned directories mixed with apps and app folders", () => {
  const folders = [{ id: "f-1", name: "AI", apps: ["chatgpt"] }]
  const dirs = [{ id: "d-1", name: "Downloads", path: "~/Downloads" }]
  const windows = [
    { key: "chatgpt", hasEntry: true, workspaceId: 1, address: "0x1", focused: false, title: "Chat" },
    { key: "kitty", hasEntry: true, workspaceId: 1, address: "0x2", focused: true, title: "Term" }
  ]
  const split = DockModel.buildSplitItems(["brave-origin", "folder:f-1", "dir:d-1"], windows, true, folders, dirs)
  assert.equal(split.pinned.length, 3)
  assert.equal(split.pinned[0].isDirectory, false)
  assert.equal(split.pinned[1].isFolder, true)
  assert.equal(split.pinned[1].isDirectory, false)
  assert.equal(split.pinned[2].isDirectory, true)
  assert.equal(split.pinned[2].dirId, "d-1")
  assert.equal(split.pinned[2].dirName, "Downloads")
  assert.equal(split.pinned[2].dirPath, "~/Downloads")
  assert.deepEqual(split.unpinned.map((i) => i.key), ["kitty"])
})

test("pin reordering and unpin preserve dir tokens", () => {
  const raw = ["hidden1", "a", "folder:f-1", "dir:d-1", "b"]
  const vis = ["a", "folder:f-1", "dir:d-1", "b"]
  assert.deepEqual(
    DockModel.reorderVisiblePins(raw, vis, 2, 0),
    ["hidden1", "dir:d-1", "a", "folder:f-1", "b"]
  )
  assert.deepEqual(
    DockModel.pinAtVisibleIndex(raw, vis, "dir:d-1", 1),
    ["hidden1", "a", "dir:d-1", "folder:f-1", "b"]
  )
  assert.deepEqual(
    DockModel.unpin(["a", "dir:d-1", "folder:f-1"], "dir:d-1"),
    ["a", "folder:f-1"]
  )
  assert.deepEqual(
    DockModel.pinAt(["a", "b"], "dir:d-1", 1),
    ["a", "dir:d-1", "b"]
  )
})

test("directory CRUD helpers and path/badge utilities work cleanly", () => {
  const added = DockModel.addDirectory(["a"], [], "~/Downloads", "")
  assert.equal(added.dirId, "d-1")
  assert.deepEqual(added.pinned, ["a", "dir:d-1"])
  assert.deepEqual(added.directories[0], {
    id: "d-1",
    name: "Downloads",
    path: "~/Downloads"
  })

  const bad = DockModel.addDirectory(added.pinned, added.directories, "relative/path", "Bad")
  assert.equal(bad.dirId, "")
  assert.equal(bad.directories.length, 1)

  const updated = DockModel.updateDirectory(added.directories, "d-1", {
    name: "Drops",
    path: "~/Documents"
  })
  assert.deepEqual(updated[0], {
    id: "d-1",
    name: "Drops",
    path: "~/Documents"
  })

  const removed = DockModel.removeDirectory(added.pinned, updated, "d-1")
  assert.deepEqual(removed.pinned, ["a"])
  assert.equal(removed.directories.length, 0)

  assert.equal(DockModel.expandHomePath("~", "/home/jota"), "/home/jota")
  assert.equal(DockModel.expandHomePath("~/Downloads", "/home/jota/"), "/home/jota/Downloads")
  assert.equal(DockModel.expandHomePath("/opt/app", "/home/jota"), "/opt/app")
  assert.equal(DockModel.contractHomePath("/home/jota", "/home/jota"), "~")
  assert.equal(DockModel.contractHomePath("/home/jota/Projects/x", "/home/jota"), "~/Projects/x")

  assert.equal(DockModel.directoryBadgeKind("~", "/home/jota"), "home")
  assert.equal(DockModel.directoryBadgeKind("/home/jota", "/home/jota"), "home")
  assert.equal(DockModel.directoryBadgeKind("~/Downloads"), "downloads")
  assert.equal(DockModel.directoryBadgeKind("~/Documents"), "documents")
  assert.equal(DockModel.directoryBadgeKind("~/Pictures"), "pictures")
  assert.equal(DockModel.directoryBadgeKind("~/Videos"), "videos")
  assert.equal(DockModel.directoryBadgeKind("~/Music"), "music")
  assert.equal(DockModel.directoryBadgeKind("~/Projects"), "code")
  assert.equal(DockModel.directoryBadgeKind("/opt/custom"), "folder")
})

test("isActiveMediaApp keeps the title suppressed during the pause grace period", () => {
  const spotifast = { key: "spotifast", focusedTitle: "Spotifast" }
  const pausedMedia = {
    isPlaying: false,
    hold: true,
    hasMedia: true,
    desktopEntry: "spotifast",
    identity: "Spotifast",
    title: "Lonely Day"
  }
  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", pausedMedia, true), true)
  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", { ...pausedMedia, hold: false }, true), false)
  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", { ...pausedMedia, hasMedia: false }, true), false)
  assert.equal(DockModel.isActiveMediaApp(spotifast, "Spotifast", pausedMedia, false), false)
})

test("previewWindows prefers the focused window, drops minimized last, and caps the count", () => {
  const wins = [
    { address: "0x1", minimized: true, toplevel: {} },
    { address: "0x2", focused: true, toplevel: {} },
    { address: "0x3", toplevel: {} },
    { address: "0x4", minimized: true, toplevel: {} },
    { address: "0x5" }
  ]
  assert.deepEqual(
    DockModel.previewWindows(wins, 3).map((w) => w.address),
    ["0x2", "0x3", "0x1"]
  )
  assert.deepEqual(
    DockModel.previewWindows(wins, 1).map((w) => w.address),
    ["0x2"]
  )
  assert.deepEqual(
    DockModel.previewWindows(wins, 10).map((w) => w.address),
    ["0x2", "0x3", "0x1", "0x4"]
  )
  assert.deepEqual(DockModel.previewWindows(null, 3), [])
  assert.equal(DockModel.previewWindows(wins, 0).length, 3)
})
