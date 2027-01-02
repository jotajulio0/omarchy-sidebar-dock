import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "model/DockModel.js" as DockModel
import "ui"

// Service entry point for jotajulio0.sidebar-dock.
// Coordinates live config, Hyprland window tracking, MPRIS media, XDG Trash,
// lazy-loaded settings window, per-monitor DockWindow surfaces, and ShellIpc.
Item {
  id: root

  property var shell: null
  property var manifest: null

  property alias dockConfig: dockConfig
  property alias media: mediaController
  property alias trash: trashController
  property alias pinnedModel: _pinnedModel
  property alias unpinnedModel: _unpinnedModel

  // Lazy-loaded settings window state (0 scene-graph memory when closed).
  property bool settingsOpen: false
  // Optional quick search popup screen name (empty when closed).
  property string searchPopupScreen: ""
  // Lazy-loaded open folder popover state ({ folderId, screenName, anchorCoord, dockEdgeOffset, editMode } or null).
  property var openFolderState: null
  // Lazy-loaded open directory edit popover state ({ dirId, screenName, anchorCoord, dockEdgeOffset } or null).
  property var openDirState: null
  // Lazy-loaded right-click context menu state ({ kind, itemKey, screenName, anchorCoord, dockEdgeOffset } or null).
  property var openContextMenuState: null
  // Lazy-loaded window preview popover state ({ itemKey, screenName, anchorCoord, dockEdgeOffset } or null).
  property var openPreviewState: null
  // True while the pointer rests on the preview card, which keeps it open.
  property bool previewHovered: false

  // Shared translations loaded from i18n/*.json.
  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }
  function tr(key) {
    return strings.t(key)
  }
  function trn(key, count) {
    return strings.tn(key, count)
  }

  DockConfig { id: dockConfig }
  MediaController {
    id: mediaController
    hideWhenPaused: dockConfig.nowPlaying.hideWhenPaused
    pauseHideDelay: dockConfig.nowPlaying.pauseHideDelay
    titleGraceMs: Math.round(dockConfig.nowPlaying.pauseTitleDelay * 1000)
  }
  TrashController { id: trashController }

  ListModel { id: _pinnedModel }
  ListModel { id: _unpinnedModel }

  // Terminal and web-app desktop entries used for accurate window-to-app matching.
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0) {
        out.push({
          id: entry.id,
          execString: entry.execString,
          command: entry.command,
          runInTerminal: entry.runInTerminal
        })
      }
    }
    return out
  }

  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (let i = 0; i < values.length; i++) {
      const entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0) {
        out.push({ id: entry.id, startupClass: entry.startupClass })
      }
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries)
      || DockModel.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  // Live focused window title read straight from Quickshell's Wayland singleton (0 IPC cost).
  readonly property string activeToplevelTitle: ToplevelManager.activeToplevel
    ? DockModel.sanitizePlainText(ToplevelManager.activeToplevel.title || "", 120) : ""

  readonly property var splitState: {
    var _appsRev = DesktopEntries.applications.values.length
    var folders = dockConfig.apps.folders || []
    var folderExists = {}
    for (let fi = 0; fi < folders.length; fi++) {
      if (folders[fi] && folders[fi].id) folderExists[folders[fi].id] = true
    }
    var directories = dockConfig.apps.directories || []
    var dirExists = {}
    for (let di = 0; di < directories.length; di++) {
      if (directories[di] && directories[di].id) dirExists[directories[di].id] = true
    }
    var pinnedIds = (dockConfig.apps.pinned || []).filter(function(id) {
      if (DockModel.isFolderKey(id)) return !!folderExists[DockModel.folderIdFromKey(id)]
      if (DockModel.isDirKey(id)) return !!dirExists[DockModel.dirIdFromKey(id)]
      return !!DesktopEntries.byId(id)
    })

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (let i = 0; i < toplevels.length; i++) {
      const hlWin = toplevels[i]
      const wayland = hlWin.wayland
      if (!wayland || !wayland.appId) continue
      const ws = hlWin.workspace
      const minimized = !!ws && DockModel.isMinimizedWorkspace(ws.name)
      if (wayland.parent && !minimized) continue
      const entry = root.entryForAppId(wayland.appId)
      windows.push({
        key: entry ? DockModel.standInKey(entry.id, entry.categories, pinnedIds) : wayland.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: ws ? ws.id : -1,
        minimized: minimized,
        focused: !!wayland.activated,
        activated: !!wayland.activated,
        title: DockModel.sanitizePlainText(wayland.title || "", 120),
        address: hlWin.address,
        toplevel: wayland
      })
    }

    return DockModel.buildSplitItems(pinnedIds, windows, dockConfig.apps.showUnpinned, folders, directories)
  }

  readonly property var pinnedItems: splitState.pinned
  readonly property var unpinnedItems: splitState.unpinned
  readonly property var itemsByKey: {
    var map = {}
    for (let i = 0; i < pinnedItems.length; i++) map[pinnedItems[i].key] = pinnedItems[i]
    for (let j = 0; j < unpinnedItems.length; j++) map[unpinnedItems[j].key] = unpinnedItems[j]
    return map
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  function syncListModel(model, items) {
    var keys = items.map(function(item) { return item.key })
    for (let i = 0; i < keys.length; i++) {
      if (i < model.count && model.get(i).key === keys[i]) continue
      let found = -1
      for (let j = i + 1; j < model.count; j++) {
        if (model.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) model.move(found, i, 1)
      else model.insert(i, { key: keys[i] })
    }
    if (model.count > keys.length) model.remove(keys.length, model.count - keys.length)
  }

  onPinnedItemsChanged: {
    syncListModel(_pinnedModel, pinnedItems)
    settleLaunches()
  }
  onUnpinnedItemsChanged: {
    syncListModel(_unpinnedModel, unpinnedItems)
    settleLaunches()
  }

  // Launch pulse feedback (timer runs only while an app launch is settling).
  property var launches: ({})
  readonly property int launchTimeoutMs: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var next = {}
    var changed = false
    var now = Date.now()
    for (const key in root.launches) {
      const info = root.launches[key]
      const item = root.itemsByKey[key]
      const count = item ? item.windowCount : 0
      if (count > info.windows || now - info.at > root.launchTimeoutMs) changed = true
      else next[key] = info
    }
    if (changed) root.launches = next
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  // Desktop entry & icon helpers.
  // Preserves reverse-DNS IDs that legitimately end in ".desktop" (e.g. org.telegram.desktop).
  function resolveDesktopId(rawId) {
    var id = String(rawId === undefined || rawId === null ? "" : rawId).trim()
    if (!id) return ""
    if (DesktopEntries.byId(id)) return id
    if (id.slice(-8) === ".desktop" && DesktopEntries.byId(id.slice(0, -8))) return id.slice(0, -8)
    if (DesktopEntries.byId(id + ".desktop")) return id + ".desktop"
    return DockModel.normalizeId(id)
  }

  function entryForKey(key) {
    var resolved = resolveDesktopId(key)
    return resolved ? DesktopEntries.byId(resolved) : null
  }

  function isMediaAppPlaying(item, nowPlayingVisible) {
    if (!item || !nowPlayingVisible) return false
    var mediaState = {
      isPlaying: mediaController.isPlaying,
      hasMedia: mediaController.hasMedia,
      hold: mediaController.pausedRecently,
      desktopEntry: mediaController.desktopEntry,
      identity: mediaController.identity,
      title: mediaController.title
    }
    if (item.isFolder) {
      const focusedKey = item.focusedAppKey || ""
      if (!focusedKey) return false
      return DockModel.isActiveMediaApp(
        { key: focusedKey, focusedTitle: item.focusedTitle || "" },
        nameForKey(focusedKey),
        mediaState,
        nowPlayingVisible
      )
    }
    return DockModel.isActiveMediaApp(item, nameForKey(item.key), mediaState, nowPlayingVisible)
  }

  function focusedTitleFor(item, nowPlayingVisible) {
    if (!item || item.isDirectory || !item.focused) return ""
    if (isMediaAppPlaying(item, nowPlayingVisible)) return ""
    if (root.activeToplevelTitle.length > 0) return root.activeToplevelTitle
    return item.focusedTitle || ""
  }

  function nameForKey(key) {
    var entry = entryForKey(key)
    return DockModel.sanitizePlainText(entry && entry.name ? entry.name : key, 80)
  }

  function iconForKey(key) {
    var entry = entryForKey(key)
    var candidates = DockModel.iconCandidates(entry ? entry.icon : "", key)
    for (let i = 0; i < candidates.length; i++) {
      const resolved = Quickshell.iconPath(candidates[i], true)
      if (resolved && resolved.length > 0) return resolved
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function trashIconSource(isEmpty) {
    var candidates = isEmpty ? ["user-trash", "trash-empty"] : ["user-trash-full", "trash-full", "user-trash"]
    for (let i = 0; i < candidates.length; i++) {
      const resolved = Quickshell.iconPath(candidates[i], true)
      if (resolved && resolved.length > 0) return resolved
    }
    return ""
  }

  function actionsForKey(key) {
    if (DockModel.isFolderKey(key) || DockModel.isDirKey(key)) return []
    var entry = entryForKey(key)
    if (!entry) return []
    var raw = entry.actions
    var list = Array.isArray(raw) ? raw : (raw && raw.values ? raw.values : [])
    var out = []
    for (let i = 0; i < list.length && out.length < 6; i++) {
      const act = list[i]
      if (!act) continue
      const label = DockModel.sanitizePlainText(act.name || act.id || "", 60)
      if (!label) continue
      out.push({
        id: String(act.id || ""),
        name: label,
        command: act.command || [],
        actionObj: act
      })
    }
    return out
  }

  function executeDesktopAction(key, action) {
    if (!action) return
    var current = root.itemsByKey[key]
    var next = Object.assign({}, root.launches)
    next[key] = { at: Date.now(), windows: current ? current.windowCount : 0 }
    root.launches = next

    var cleanCmd = DockModel.cleanDesktopCommand(action.command)
    if (cleanCmd.length > 0) {
      Util.execArgv(["uwsm-app", "--"].concat(cleanCmd))
      return
    }
    if (action.actionObj && typeof action.actionObj.execute === "function") {
      action.actionObj.execute()
    }
  }

  function launchKey(key) {
    var entry = entryForKey(key)
    if (!entry) return
    var current = root.itemsByKey[key]
    var next = Object.assign({}, root.launches)
    next[key] = { at: Date.now(), windows: current ? current.windowCount : 0 }
    root.launches = next

    if (entry.runInTerminal) {
      const cmd = (entry.command || []).filter(function(word) {
        return !/^%[a-zA-Z]$/.test(String(word))
      })
      if (cmd.length > 0) {
        Util.execArgv(["omarchy-launch-tui"].concat(cmd))
        return
      }
    }
    Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", entry.id + ".desktop"])
  }

  function activateItem(item) {
    if (!item) return
    if (!item.running) {
      launchKey(item.key)
      return
    }
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var index = DockModel.pickWindow(item.windows, workspaceId)
    if (index < 0) {
      launchKey(item.key)
      return
    }
    bringForward(item.windows[index])
  }

  property var _pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (_pendingNoAnimUnsets.indexOf(address) < 0) {
      _pendingNoAnimUnsets = _pendingNoAnimUnsets.concat([address])
    }
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = _pendingNoAnimUnsets
    _pendingNoAnimUnsets = []
    for (let i = 0; i < addresses.length; i++) {
      Hyprland.dispatch('hl.dsp.window.set_prop({ prop = "no_anim", value = "unset", window = "address:' + addresses[i] + '" })')
    }
  }

  Component.onDestruction: {
    flushNoAnimUnsets()
    dirCheckDeadline.stop()
    _dirCheckQueue = []
    _dirCheckActive = null
    if (dirCheckProc.running) dirCheckProc.running = false
  }

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  function bringForward(win) {
    if (!win) return
    var address = String(win.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    if (!/^0x[0-9a-f]+$/i.test(address)) {
      if (win.toplevel) win.toplevel.activate()
      return
    }
    var target = 'window = "address:' + address + '"'
    if (win.minimized) {
      const monitor = Hyprland.focusedMonitor
      const ws = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(ws >= 1)) return
      Hyprland.dispatch('hl.dsp.window.set_prop({ prop = "no_anim", value = "1", ' + target + ' })')
      Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + ws + '", ' + target + ' })')
      scheduleNoAnimUnset(address)
    }
    Hyprland.dispatch('hl.dsp.focus({ ' + target + ' })')
  }

  function focusPlayerWindow() {
    var entryId = mediaController.desktopEntry
    if (entryId) {
      const normalized = DockModel.normalizeId(entryId)
      const item = root.itemsByKey[normalized]
      if (item && item.running) {
        activateItem(item)
        return true
      }
    }
    // Fallback: match by identity substring against running toplevel appIds.
    var ident = String(mediaController.identity || "").toLowerCase()
    if (!ident) return false
    var toplevels = Hyprland.toplevels.values
    for (let i = 0; i < toplevels.length; i++) {
      const w = toplevels[i].wayland
      if (!w || !w.appId) continue
      if (String(w.appId).toLowerCase().indexOf(ident) >= 0) {
        bringForward({
          address: toplevels[i].address,
          minimized: toplevels[i].workspace && DockModel.isMinimizedWorkspace(toplevels[i].workspace.name),
          toplevel: w
        })
        return true
      }
    }
    return false
  }

  function quitItem(item) {
    if (!item || !item.windows) return
    var wins = item.windows.slice()
    for (let i = 0; i < wins.length; i++) {
      if (wins[i].toplevel) wins[i].toplevel.close()
    }
  }

  function activateAppByKey(appKey) {
    var resolved = resolveDesktopId(appKey)
    if (!resolved) return
    var item = root.itemsByKey[resolved]
    if (item && item.running) {
      activateItem(item)
      return
    }
    for (let i = 0; i < root.pinnedItems.length; i++) {
      const pe = root.pinnedItems[i]
      if (!pe || !pe.isFolder || !pe.memberWindows) continue
      const wins = pe.memberWindows[resolved]
      if (wins && wins.length > 0) {
        const monitor = Hyprland.focusedMonitor
        const workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
        const index = DockModel.pickWindow(wins, workspaceId)
        if (index >= 0) {
          bringForward(wins[index])
          return
        }
      }
    }
    launchKey(resolved)
  }

  // Pinning, folders & drag-and-drop helpers.
  function visiblePinnedKeys() {
    var out = []
    for (let i = 0; i < root.pinnedItems.length; i++) {
      out.push(root.pinnedItems[i].key)
    }
    return out
  }

  function isPinned(key) {
    var resolved = (DockModel.isFolderKey(key) || DockModel.isDirKey(key)) ? String(key).trim() : resolveDesktopId(key)
    return (dockConfig.apps.pinned || []).indexOf(resolved) >= 0
  }

  function pinKey(key, index) {
    var resolved = (DockModel.isFolderKey(key) || DockModel.isDirKey(key)) ? String(key).trim() : resolveDesktopId(key)
    var next = DockModel.pinAtVisibleIndex(dockConfig.apps.pinned || [], visiblePinnedKeys(), resolved, index)
    dockConfig.setPinned(next)
  }

  function unpinKey(key) {
    var resolved = (DockModel.isFolderKey(key) || DockModel.isDirKey(key)) ? String(key).trim() : resolveDesktopId(key)
    var next = DockModel.unpin(dockConfig.apps.pinned || [], resolved)
    dockConfig.setPinned(next)
  }

  function reorderPin(fromIndex, toIndex) {
    if (fromIndex === toIndex) return
    var next = DockModel.reorderVisiblePins(dockConfig.apps.pinned || [], visiblePinnedKeys(), fromIndex, toIndex)
    dockConfig.setPinned(next)
  }

  function folderById(folderId) {
    var list = dockConfig.apps.folders || []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].id === folderId) return list[i]
    }
    return null
  }

  function folderItemById(folderId) {
    return root.itemFor(DockModel.folderKey(folderId))
  }

  function createFolder(name, initialApps, insertIndex, replaceAppKey) {
    var res = DockModel.createFolder(
      dockConfig.apps.pinned || [],
      dockConfig.apps.folders || [],
      name || tr("folder.defaultName"),
      initialApps || [],
      insertIndex,
      replaceAppKey ? resolveDesktopId(replaceAppKey) : ""
    )
    dockConfig.setAppsState(res.pinned, res.folders)
    return res.folderId
  }

  function renameFolder(folderId, newName) {
    var nextFolders = DockModel.renameFolder(dockConfig.apps.folders || [], folderId, newName)
    dockConfig.setAppsState(dockConfig.apps.pinned || [], nextFolders)
  }

  function addAppToFolder(folderId, appKey, removeStandalonePin) {
    var res = DockModel.addAppToFolder(
      dockConfig.apps.pinned || [],
      dockConfig.apps.folders || [],
      folderId,
      resolveDesktopId(appKey),
      removeStandalonePin !== false
    )
    dockConfig.setAppsState(res.pinned, res.folders)
  }

  function removeAppFromFolder(folderId, appKey) {
    var nextFolders = DockModel.removeAppFromFolder(dockConfig.apps.folders || [], folderId, resolveDesktopId(appKey))
    dockConfig.setAppsState(dockConfig.apps.pinned || [], nextFolders)
  }

  function ungroupFolder(folderId) {
    if (root.openFolderState && root.openFolderState.folderId === folderId) root.closeFolderPopup()
    var res = DockModel.ungroupFolder(dockConfig.apps.pinned || [], dockConfig.apps.folders || [], folderId)
    dockConfig.setAppsState(res.pinned, res.folders)
  }

  function deleteFolder(folderId) {
    if (root.openFolderState && root.openFolderState.folderId === folderId) root.closeFolderPopup()
    var res = DockModel.deleteFolder(dockConfig.apps.pinned || [], dockConfig.apps.folders || [], folderId)
    dockConfig.setAppsState(res.pinned, res.folders)
  }

  function openFolderPopup(folderId, screenName, anchorCoord, dockEdgeOffset, editMode) {
    if (!folderId) return
    if (root.openFolderState && root.openFolderState.folderId === folderId && !editMode) {
      root.openFolderState = null
      return
    }
    root.settingsOpen = false
    root.searchPopupScreen = ""
    root.openDirState = null
    root.openContextMenuState = null
    root.closeWindowPreview()
    root.openFolderState = {
      folderId: String(folderId),
      screenName: String(screenName || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")),
      anchorCoord: isFinite(anchorCoord) ? Number(anchorCoord) : -1,
      dockEdgeOffset: isFinite(dockEdgeOffset) ? Number(dockEdgeOffset) : 64,
      editMode: !!editMode
    }
  }

  function closeFolderPopup() {
    root.openFolderState = null
  }

  // Filesystem directory helpers & popover lifecycle.
  function expandPath(path) {
    return DockModel.expandHomePath(path, dockConfig.home)
  }

  function contractPath(path) {
    return DockModel.contractHomePath(path, dockConfig.home)
  }

  function openPath(path) {
    var absPath = expandPath(path)
    if (!absPath || absPath.indexOf("/") !== 0 || /[\u0000-\u001F\u007F]/.test(absPath)) return
    Util.execArgv(["uwsm-app", "--", "gio", "open", "--", absPath])
  }

  function directoryById(dirId) {
    var list = dockConfig.apps.directories || []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].id === dirId) return list[i]
    }
    return null
  }

  function directoryItemById(dirId) {
    return root.itemFor(DockModel.dirKey(dirId))
  }

  function presetDirectories() {
    return [
      { label: "Downloads", path: "~/Downloads", badge: "downloads" },
      { label: "Documents", path: "~/Documents", badge: "documents" },
      { label: "Pictures", path: "~/Pictures", badge: "pictures" },
      { label: "Videos", path: "~/Videos", badge: "videos" },
      { label: "Music", path: "~/Music", badge: "music" },
      { label: "Projects", path: "~/Projects", badge: "code" },
      { label: "Home", path: "~", badge: "home" }
    ]
  }

  function nextDefaultPresetPath() {
    var presets = presetDirectories()
    var list = dockConfig.apps.directories || []
    var used = {}
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].path) used[contractPath(list[i].path)] = true
    }
    for (let j = 0; j < presets.length; j++) {
      if (!used[presets[j].path]) return presets[j].path
    }
    return "~"
  }

  // Async argv-only directory existence checker (single Process + bounded queue).
  property var _dirCheckQueue: []
  property var _dirCheckActive: null
  property bool _dirCheckTimedOut: false
  readonly property int maxDirCheckQueue: 8

  function checkDirectoryExists(rawPath, callback) {
    const cb = typeof callback === "function" ? callback : function() {}
    const stored = contractPath(rawPath)
    const absPath = stored ? expandPath(stored) : ""
    if (!absPath || absPath.indexOf("/") !== 0 || /[\u0000-\u001F\u007F]/.test(absPath)) {
      cb(false, "invalid", "")
      return
    }
    if (_dirCheckQueue.length >= maxDirCheckQueue) {
      cb(false, "busy", stored)
      return
    }
    _dirCheckQueue = _dirCheckQueue.concat([{
      absPath: absPath,
      storedPath: stored,
      callback: cb
    }])
    _runNextDirCheck()
  }

  function _runNextDirCheck() {
    if (dirCheckProc.running || _dirCheckActive || _dirCheckQueue.length === 0) return
    const nextQueue = _dirCheckQueue.slice()
    const job = nextQueue.shift()
    _dirCheckQueue = nextQueue
    _dirCheckActive = job
    _dirCheckTimedOut = false
    dirCheckProc.command = ["/usr/bin/test", "-d", job.absPath]
    dirCheckDeadline.restart()
    dirCheckProc.running = true
  }

  Timer {
    id: dirCheckDeadline
    interval: 1500
    repeat: false
    onTriggered: {
      if (dirCheckProc.running) {
        root._dirCheckTimedOut = true
        dirCheckProc.running = false
      }
    }
  }

  Process {
    id: dirCheckProc
    onExited: function(exitCode) {
      dirCheckDeadline.stop()
      const job = root._dirCheckActive
      root._dirCheckActive = null
      const ok = !root._dirCheckTimedOut && exitCode === 0
      if (job && job.callback) {
        job.callback(ok, ok ? "" : "not-found", job.storedPath)
      }
      Qt.callLater(root._runNextDirCheck)
    }
  }

  function addDirectoryVerified(path, name, callback, insertIndex) {
    const cb = typeof callback === "function" ? callback : function() {}
    checkDirectoryExists(path, function(ok, reason, storedPath) {
      if (!ok) {
        cb("", reason)
        return
      }
      const createdId = root.addDirectory(storedPath, name, insertIndex)
      cb(createdId, createdId ? "" : "invalid")
    })
  }

  function updateDirectoryVerified(dirId, name, path, callback) {
    const cb = typeof callback === "function" ? callback : function() {}
    const existing = root.directoryById(dirId)
    if (!existing) {
      cb(false, "not-found")
      return
    }
    const nextName = String(name === undefined || name === null ? "" : name).trim()
    const nextPath = String(path === undefined || path === null ? "" : path).trim()
    if (!nextPath) {
      cb(false, "invalid")
      return
    }
    const storedCandidate = contractPath(nextPath)
    if (!storedCandidate) {
      cb(false, "invalid")
      return
    }
    if (storedCandidate === existing.path) {
      if (nextName.length > 0 && nextName !== existing.name) {
        root.updateDirectory(dirId, { name: nextName })
      }
      cb(true, "")
      return
    }
    checkDirectoryExists(storedCandidate, function(ok, reason, storedPath) {
      if (!ok) {
        cb(false, reason)
        return
      }
      root.updateDirectory(dirId, {
        name: nextName.length > 0 ? nextName : existing.name,
        path: storedPath
      })
      cb(true, "")
    })
  }

  function addDirectory(path, name, insertIndex) {
    var storedPath = contractPath(path)
    if (!storedPath) return ""
    var res = DockModel.addDirectory(
      dockConfig.apps.pinned || [],
      dockConfig.apps.directories || [],
      storedPath,
      name || "",
      insertIndex
    )
    if (!res.dirId) return ""
    dockConfig.setAppsState(res.pinned, dockConfig.apps.folders || [], res.directories)
    return res.dirId
  }

  function updateDirectory(dirId, patch) {
    if (!dirId || !patch) return
    var cleanPatch = Object.assign({}, patch)
    if (cleanPatch.path !== undefined) {
      cleanPatch.path = contractPath(cleanPatch.path)
    }
    var nextDirs = DockModel.updateDirectory(dockConfig.apps.directories || [], dirId, cleanPatch)
    dockConfig.setAppsState(dockConfig.apps.pinned || [], dockConfig.apps.folders || [], nextDirs)
  }

  function removeDirectory(dirId) {
    if (root.openDirState && root.openDirState.dirId === dirId) root.closeDirPopup()
    var res = DockModel.removeDirectory(
      dockConfig.apps.pinned || [],
      dockConfig.apps.directories || [],
      dirId
    )
    dockConfig.setAppsState(res.pinned, dockConfig.apps.folders || [], res.directories)
  }

  function openDirPopup(dirId, screenName, anchorCoord, dockEdgeOffset) {
    if (!dirId) return
    if (root.openDirState && root.openDirState.dirId === dirId) {
      root.openDirState = null
      return
    }
    root.settingsOpen = false
    root.searchPopupScreen = ""
    root.openFolderState = null
    root.openContextMenuState = null
    root.closeWindowPreview()
    root.openDirState = {
      dirId: String(dirId),
      screenName: String(screenName || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")),
      anchorCoord: isFinite(anchorCoord) ? Number(anchorCoord) : -1,
      dockEdgeOffset: isFinite(dockEdgeOffset) ? Number(dockEdgeOffset) : 64
    }
  }

  function closeDirPopup() {
    root.openDirState = null
  }

  function openContextMenu(kind, itemKey, screenName, anchorCoord, dockEdgeOffset) {
    root.settingsOpen = false
    root.searchPopupScreen = ""
    root.openFolderState = null
    root.openDirState = null
    root.closeWindowPreview()
    root.openContextMenuState = {
      kind: String(kind || ""),
      itemKey: String(itemKey || ""),
      screenName: String(screenName || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")),
      anchorCoord: isFinite(anchorCoord) ? Number(anchorCoord) : -1,
      dockEdgeOffset: isFinite(dockEdgeOffset) ? Number(dockEdgeOffset) : 64
    }
  }

  function closeContextMenu() {
    root.openContextMenuState = null
  }

  // Hover window previews. Only a still frame per window is captured, and the
  // popover is destroyed as soon as the pointer leaves it.
  function openWindowPreview(itemKey, screenName, anchorCoord, dockEdgeOffset) {
    var key = String(itemKey || "")
    var item = key ? root.itemFor(key) : null
    if (!item || !item.windows || item.windows.length === 0) return
    if (root.openContextMenuState !== null) return
    if (root.openPreviewState !== null && root.openPreviewState.itemKey === key) return
    root.openPreviewState = {
      itemKey: key,
      screenName: String(screenName || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")),
      anchorCoord: isFinite(anchorCoord) ? Number(anchorCoord) : -1,
      dockEdgeOffset: isFinite(dockEdgeOffset) ? Number(dockEdgeOffset) : 64
    }
  }

  function closeWindowPreview() {
    previewCloseTimer.stop()
    root.previewHovered = false
    root.openPreviewState = null
  }

  function scheduleWindowPreviewClose() {
    if (root.openPreviewState === null) return
    previewCloseTimer.restart()
  }

  function setWindowPreviewHovered(hovered) {
    root.previewHovered = !!hovered
    if (root.previewHovered) previewCloseTimer.stop()
    else scheduleWindowPreviewClose()
  }

  // Kept outside the lazy popover so it outlives the surface it closes.
  Timer {
    id: previewCloseTimer
    interval: 220
    repeat: false
    onTriggered: if (!root.previewHovered) root.closeWindowPreview()
  }

  function keepWindowPreviewOpen(itemKey) {
    if (root.openPreviewState === null) return
    if (root.openPreviewState.itemKey !== String(itemKey || "")) return
    previewCloseTimer.stop()
  }

  // Runs outside lazy popup lifetimes so async directory checks never touch a destroyed window.
  function addPresetDirectoryAndEdit(screenName, anchorCoord, dockEdgeOffset) {
    root.addDirectoryVerified(root.nextDefaultPresetPath(), "", function(newDirId) {
      if (newDirId) {
        root.openDirPopup(newDirId, screenName, anchorCoord, dockEdgeOffset)
      } else {
        root.addDirectoryVerified("~", "Home", function(homeId) {
          if (homeId) root.openDirPopup(homeId, screenName, anchorCoord, dockEdgeOffset)
        })
      }
    })
  }

  function screenByName(name) {
    var screens = Quickshell.screens
    if (!screens || screens.length === 0) return null
    var target = String(name || "")
    for (let i = 0; i < screens.length; i++) {
      if (String(screens[i].name) === target) return screens[i]
    }
    return screens[0]
  }

  // Search button action.
  function triggerSearch(screenName) {
    if (dockConfig.search.action === "popup") {
      root.settingsOpen = false
      root.openFolderState = null
      root.openDirState = null
      root.openContextMenuState = null
      root.closeWindowPreview()
      if (root.searchPopupScreen === screenName && screenName !== "") root.searchPopupScreen = ""
      else root.searchPopupScreen = String(screenName || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""))
      return
    }
    root.searchPopupScreen = ""
    Util.execArgv(["omarchy-menu", "toggle"])
  }

  function closeSearchPopup() {
    root.searchPopupScreen = ""
  }

  // Settings window lifecycle.
  function openSettings() {
    root.searchPopupScreen = ""
    root.openFolderState = null
    root.openDirState = null
    root.openContextMenuState = null
    root.closeWindowPreview()
    root.settingsOpen = true
  }

  function closeSettings() {
    root.settingsOpen = false
  }

  function toggleSettings() {
    if (root.settingsOpen) closeSettings()
    else openSettings()
  }

  // Debounced focused monitor name so grazing a monitor seam does not flicker
  // the dock between displays in "focused" mode.
  readonly property string rawFocusedMonitorName: Hyprland.focusedMonitor
    ? String(Hyprland.focusedMonitor.name || "") : ""
  property string activeMonitorName: ""

  onRawFocusedMonitorNameChanged: {
    if (!activeMonitorName) {
      activeMonitorName = rawFocusedMonitorName
      return
    }
    if (rawFocusedMonitorName === activeMonitorName) {
      monitorSwitchDebounce.stop()
      return
    }
    monitorSwitchDebounce.restart()
  }

  Timer {
    id: monitorSwitchDebounce
    interval: 90
    repeat: false
    onTriggered: root.activeMonitorName = root.rawFocusedMonitorName
  }

  // Filtered screen list honoring config.monitors.
  // In "focused" mode we keep lightweight DockWindow shells mounted per screen
  // so exit/enter slide-and-fade animations play smoothly; inactive windows
  // unmap themselves (visible: false) immediately after exiting.
  readonly property var targetScreens: {
    var screens = Quickshell.screens
    if (!screens || screens.length === 0) return []
    if (dockConfig.monitors === "primary") return [screens[0]]
    return screens
  }

  // Bar edge reported by Omarchy shell so the dock can avoid conflicting placement.
  readonly property string barEdge: shell && shell.bar && !shell.bar.barHidden
    ? String(shell.bar.position || "top") : ""

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      }
    }
  }

  // Lazy-loaded SettingsWindow (destroys scene graph when closed).
  Loader {
    id: settingsLoader
    active: root.settingsOpen
    source: Qt.resolvedUrl("ui/SettingsWindow.qml")
    onLoaded: {
      if (item) {
        item.dock = root
        item.dockConfig = dockConfig
      }
    }
  }

  // Lazy-loaded quick search overlay PanelWindow (destroys scene graph when closed).
  Loader {
    id: searchPopupLoader
    active: root.searchPopupScreen !== ""
    source: Qt.resolvedUrl("ui/AppSearchPopup.qml")
    onLoaded: {
      if (item) {
        item.dock = root
        item.screen = root.screenByName(root.searchPopupScreen)
      }
    }
  }

  // Lazy-loaded App Folder popover PanelWindow (destroys scene graph when closed).
  Loader {
    id: folderPopupLoader
    active: root.openFolderState !== null
    source: Qt.resolvedUrl("ui/FolderPopup.qml")
    onLoaded: {
      if (item && root.openFolderState) {
        item.dock = root
        item.screen = root.screenByName(root.openFolderState.screenName)
        item.popupState = root.openFolderState
      }
    }
  }

  onOpenFolderStateChanged: {
    if (folderPopupLoader.item && root.openFolderState) {
      folderPopupLoader.item.screen = root.screenByName(root.openFolderState.screenName)
      folderPopupLoader.item.popupState = root.openFolderState
    }
  }

  // Lazy-loaded filesystem directory popover PanelWindow (destroys scene graph when closed).
  Loader {
    id: dirPopupLoader
    active: root.openDirState !== null
    source: Qt.resolvedUrl("ui/DirectoryPopup.qml")
    onLoaded: {
      if (item && root.openDirState) {
        item.dock = root
        item.screen = root.screenByName(root.openDirState.screenName)
        item.popupState = root.openDirState
      }
    }
  }

  onOpenDirStateChanged: {
    if (dirPopupLoader.item && root.openDirState) {
      dirPopupLoader.item.screen = root.screenByName(root.openDirState.screenName)
      dirPopupLoader.item.popupState = root.openDirState
    }
  }

  // Lazy-loaded right-click context menu PanelWindow (destroys scene graph when closed).
  Loader {
    id: contextMenuLoader
    active: root.openContextMenuState !== null
    source: Qt.resolvedUrl("ui/ContextMenuPopup.qml")
    onLoaded: {
      if (item && root.openContextMenuState) {
        item.dock = root
        item.screen = root.screenByName(root.openContextMenuState.screenName)
        item.popupState = root.openContextMenuState
      }
    }
  }

  onOpenContextMenuStateChanged: {
    if (contextMenuLoader.item && root.openContextMenuState) {
      contextMenuLoader.item.screen = root.screenByName(root.openContextMenuState.screenName)
      contextMenuLoader.item.popupState = root.openContextMenuState
    }
  }

  // Lazy-loaded window preview popover (destroys its still frame with the surface).
  Loader {
    id: previewPopupLoader
    active: root.openPreviewState !== null
    source: Qt.resolvedUrl("ui/WindowPreviewPopup.qml")
    onLoaded: {
      if (item && root.openPreviewState) {
        item.dock = root
        item.screen = root.screenByName(root.openPreviewState.screenName)
        item.popupState = root.openPreviewState
      }
    }
  }

  onOpenPreviewStateChanged: {
    if (previewPopupLoader.item && root.openPreviewState) {
      previewPopupLoader.item.screen = root.screenByName(root.openPreviewState.screenName)
      previewPopupLoader.item.popupState = root.openPreviewState
    }
  }

  Variants {
    model: root.targetScreens
    delegate: Component {
      DockWindow {
        required property var modelData
        dock: root
        screen: modelData
      }
    }
  }

  ShellIpc {
    target: "jotajulio0.sidebar-dock"

    function toggleSettings(): void { root.toggleSettings() }
    function openSearch(): void {
      var mon = Hyprland.focusedMonitor
      root.triggerSearch(mon ? String(mon.name || "") : "")
    }
    function pin(desktopId: string): string {
      root.pinKey(desktopId)
      return "ok"
    }
    function unpin(desktopId: string): string {
      root.unpinKey(desktopId)
      return "ok"
    }
    function set(path: string, valueJson: string): string {
      try {
        const parsed = JSON.parse(valueJson)
        dockConfig.setValue(path, parsed)
        return "ok"
      } catch (e) {
        dockConfig.setValue(path, valueJson)
        return "ok"
      }
    }
    function reset(): string {
      dockConfig.resetDefaults()
      return "ok"
    }
    function emptyTrash(): string {
      trashController.emptyTrash()
      return "ok"
    }
    function createFolder(name: string, appsJson: string): string {
      var apps = []
      try {
        const parsed = JSON.parse(appsJson || "[]")
        if (Array.isArray(parsed)) apps = parsed
      } catch (e) {
        apps = []
      }
      return root.createFolder(name, apps)
    }
    function deleteFolder(folderId: string): string {
      root.deleteFolder(folderId)
      return "ok"
    }
    function openFolder(folderId: string): string {
      if (!root.folderById(folderId)) return "not-found"
      const mon = Hyprland.focusedMonitor
      root.openFolderPopup(folderId, mon ? String(mon.name || "") : "", -1, 64, false)
      return "ok"
    }
    function addDirectory(path: string, name: string): string {
      const stored = root.contractPath(path)
      if (!stored) return "invalid-path"
      root.addDirectoryVerified(stored, name, function(id, reason) {
        if (!id) console.warn("sidebar-dock: skipped non-existent directory:", stored, reason)
      })
      return "ok"
    }
    function removeDirectory(dirId: string): string {
      root.removeDirectory(dirId)
      return "ok"
    }
    function openDirectory(dirId: string): string {
      const dir = root.directoryById(dirId)
      if (!dir) return "not-found"
      root.openPath(dir.path)
      return "ok"
    }
    function status(): string {
      return JSON.stringify({
        plugin: "jotajulio0.sidebar-dock",
        pinnedCount: root.pinnedItems.length,
        unpinnedCount: root.unpinnedItems.length,
        directoryCount: (dockConfig.apps.directories || []).length,
        trashCount: trashController.itemCount,
        settingsOpen: root.settingsOpen,
        media: mediaController.statusJson(),
        config: dockConfig.data
      })
    }
  }

  Component.onCompleted: {
    activeMonitorName = rawFocusedMonitorName
    syncListModel(_pinnedModel, pinnedItems)
    syncListModel(_unpinnedModel, unpinnedItems)
  }
}
