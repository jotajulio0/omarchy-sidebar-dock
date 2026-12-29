import QtQuick
import Quickshell
import Quickshell.Hyprland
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
  // Optional quick search popup screen name (null when closed).
  property string searchPopupScreen: ""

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
  MediaController { id: mediaController }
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
    var pinnedIds = (dockConfig.apps.pinned || []).filter(function(id) {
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

    return DockModel.buildSplitItems(pinnedIds, windows, dockConfig.apps.showUnpinned)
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
      desktopEntry: mediaController.desktopEntry,
      identity: mediaController.identity,
      title: mediaController.title
    }
    return DockModel.isActiveMediaApp(item, nameForKey(item.key), mediaState, nowPlayingVisible)
  }

  function focusedTitleFor(item, nowPlayingVisible) {
    if (!item || !item.focused) return ""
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

  Component.onDestruction: flushNoAnimUnsets()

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

  // Pinning & drag-and-drop helpers.
  function isPinned(key) {
    var resolved = resolveDesktopId(key)
    return (dockConfig.apps.pinned || []).indexOf(resolved) >= 0
  }

  function pinKey(key, index) {
    var next = DockModel.pinAt(dockConfig.apps.pinned || [], resolveDesktopId(key), index)
    dockConfig.setPinned(next)
  }

  function unpinKey(key) {
    var next = DockModel.unpin(dockConfig.apps.pinned || [], resolveDesktopId(key))
    dockConfig.setPinned(next)
  }

  function reorderPin(fromIndex, toIndex) {
    if (fromIndex === toIndex) return
    var next = DockModel.reorderPins(dockConfig.apps.pinned || [], fromIndex, toIndex)
    dockConfig.setPinned(next)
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
    function status(): string {
      return JSON.stringify({
        plugin: "jotajulio0.sidebar-dock",
        pinnedCount: root.pinnedItems.length,
        unpinnedCount: root.unpinnedItems.length,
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
