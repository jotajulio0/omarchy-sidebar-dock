import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/ConfigModel.js" as ConfigModel
import "../model/DockModel.js" as DockModel

// Per-monitor Wayland layer-shell surface rendering the floating-island dock.
// Uses namespace "omarchy-dock" so it automatically inherits Omarchy's native
// Hyprland blur and no_anim rules without modifying system files.
PanelWindow {
  id: window

  property var dock: null
  property alias islandContent: islandContentGrid
  readonly property var cfg: dock ? dock.dockConfig : null
  readonly property string position: cfg ? cfg.position : "bottom"
  readonly property bool vertical: cfg ? cfg.vertical : false
  readonly property string visibilityMode: cfg ? cfg.visibility : "always"
  readonly property var appearance: cfg ? cfg.appearance : ConfigModel.DEFAULTS.appearance
  readonly property var magnifyCfg: cfg ? cfg.magnify : ConfigModel.DEFAULTS.magnify
  readonly property var searchCfg: cfg ? cfg.search : ConfigModel.DEFAULTS.search
  readonly property var appsCfg: cfg ? cfg.apps : ConfigModel.DEFAULTS.apps
  readonly property var mediaCfg: cfg ? cfg.nowPlaying : ConfigModel.DEFAULTS.nowPlaying
  readonly property var trashCfg: cfg ? cfg.trash : ConfigModel.DEFAULTS.trash

  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var tl = toplevels[i]
      if (!tl.workspace || tl.workspace.id !== workspaceId) continue
      var ipc = tl.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }

  readonly property bool monitorActive: !cfg || cfg.monitors !== "focused"
    || !screen || !dock || dock.activeMonitorName === ""
    || String(screen.name) === dock.activeMonitorName
  property bool _mappedForMonitor: true
  property bool _enteringMonitor: false

  readonly property bool shown: fullscreenMode < 2
  readonly property bool autohide: DockModel.shouldAutohide(visibilityMode, occupied, fullscreenMode)
  readonly property bool reservesSpace: shown && monitorActive && visibilityMode === "always"

  property bool revealed: false
  readonly property bool menuOpen: menuKind !== ""
  readonly property bool tucked: !monitorActive || (autohide && !(revealed || menuOpen || dragging))
  readonly property bool contentShown: shown && monitorActive && !tucked

  onMonitorActiveChanged: {
    if (monitorActive) {
      monitorUnmapTimer.stop()
      if (!_mappedForMonitor) {
        _enteringMonitor = true
        _mappedForMonitor = true
        monitorEnterTimer.restart()
      }
    } else {
      monitorEnterTimer.stop()
      _enteringMonitor = false
      closeMenu()
      revealed = false
      pointerActive = false
      pointerCoord = -1
      if (Style.reduceMotion) _mappedForMonitor = false
      else monitorUnmapTimer.restart()
    }
  }

  Component.onCompleted: _mappedForMonitor = monitorActive

  Timer {
    id: monitorEnterTimer
    interval: 16
    repeat: false
    onTriggered: window._enteringMonitor = false
  }

  Timer {
    id: monitorUnmapTimer
    interval: Style.duration(170)
    repeat: false
    onTriggered: if (!window.monitorActive) window._mappedForMonitor = false
  }

  // Geometry derived from config and active Omarchy theme.
  readonly property int iconSize: appearance.iconSize
  readonly property int baseSlot: iconSize + 6
  readonly property int itemSpacing: appearance.itemSpacing
  readonly property int edgeMargin: appearance.edgeMargin
  readonly property int islandPad: Math.max(6, Math.round(iconSize * 0.2))
  readonly property int islandThickness: baseSlot + islandPad * 2
  readonly property int islandRadius: ConfigModel.resolveRadius(
    appearance.radiusMode, Style.cornerRadius, islandThickness
  )
  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  readonly property bool showAppsSeparator: !!dock
    && DockModel.hasSeparator(dock.pinnedModel.count, dock.unpinnedModel.count, appsCfg.showSeparator)
  readonly property bool showMediaCard: nowPlayingCard.activeVisible
  onShowMediaCardChanged: if (!showMediaCard && menuKind === "media") closeMenu()
  readonly property bool showTrashSeparator: trashCfg.enabled
    && trashCfg.showSeparator
    && (searchCfg.enabled || (!!dock && (dock.pinnedModel.count > 0 || dock.unpinnedModel.count > 0)) || showMediaCard)

  readonly property int sepSpan: 7

  // Constant room reserved inward so opening menus or magnifying icons never
  // triggers a Wayland layer-shell surface resize mid-interaction.
  readonly property int magnifyOverflow: magnifyCfg.enabled
    ? Math.ceil(iconSize * (magnifyCfg.scale - 1.0)) + 8 : 0
  readonly property int popupRoom: Math.max(magnifyOverflow + Style.space(42), Style.space(260))

  // Background color inheriting Omarchy's live theme palette (dark & light).
  readonly property color islandColor: {
    var mode = appearance.background
    if (mode === "none") return "transparent"
    if (mode === "opaque") return Commons.Color.popups.background
    if (mode === "auto") {
      var a = occupied ? appearance.opacity : Math.min(0.32, appearance.opacity)
      return Util.alpha(Commons.Color.background, a)
    }
    return Util.alpha(Commons.Color.background, appearance.opacity)
  }

  // Track extra width occupied by the focused window pill so magnification
  // rest-centers stay accurate without polling or layout feedback loops.
  TextMetrics {
    id: pillMetrics
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
    text: window.dock ? window.dock.activeToplevelTitle : ""
  }

  function pillExtraForItem(item) {
    if (window.vertical || !window.appsCfg.showFocusedTitle || !item || item.isFolder || item.isDirectory || !item.focused) return 0
    var title = window.dock ? window.dock.focusedTitleFor(item, window.showMediaCard) : ""
    if (!title) return 0
    var w = Math.min(window.appsCfg.focusedTitleMaxWidth, Math.ceil(pillMetrics.advanceWidth))
    return Math.max(0, w + 18)
  }

  // Pointer position along the dock axis for macOS-style magnification.
  // Restricted strictly to app icons (excluding Search, Now Playing, and Trash),
  // and paused while a context menu is open.
  property real pointerCoord: -1
  property bool pointerActive: false
  readonly property real magnifyZoneStart: window.searchCfg.enabled ? (baseSlot + itemSpacing) : 0
  readonly property real magnifyZoneEnd: {
    var end = magnifyZoneStart
    var pItems = dock ? dock.pinnedItems : []
    var uItems = dock ? dock.unpinnedItems : []
    for (var i = 0; i < pItems.length; i++) {
      end += baseSlot + pillExtraForItem(pItems[i]) + itemSpacing
    }
    if (showAppsSeparator) end += sepSpan + itemSpacing
    for (var j = 0; j < uItems.length; j++) {
      end += baseSlot + pillExtraForItem(uItems[j]) + itemSpacing
    }
    return end
  }
  readonly property real liveAppsStart: searchBtn.visible
    ? (window.vertical ? searchBtn.y + searchBtn.height + itemSpacing : searchBtn.x + searchBtn.width + itemSpacing)
    : 0
  readonly property real liveAppsEnd: {
    var end = window.vertical ? islandContent.height : islandContent.width
    if (nowPlayingCard.visible) {
      end = (window.vertical ? nowPlayingCard.y : nowPlayingCard.x) - itemSpacing
    } else if (trashSep.visible) {
      end = (window.vertical ? trashSep.y : trashSep.x) - itemSpacing
    } else if (trashBtn.visible) {
      end = (window.vertical ? trashBtn.y : trashBtn.x) - itemSpacing
    }
    return Math.max(liveAppsStart, end)
  }
  readonly property real effectivePointer: (pointerActive && !dragging && !menuOpen && magnifyCfg.enabled)
    ? DockModel.mapPointerToRest(pointerCoord, liveAppsStart, liveAppsEnd, magnifyZoneStart, magnifyZoneEnd)
    : -1

  function restCenterPinned(idx) {
    var pos = magnifyZoneStart
    var pItems = dock ? dock.pinnedItems : []
    for (var i = 0; i < idx && i < pItems.length; i++) {
      pos += baseSlot + pillExtraForItem(pItems[i]) + itemSpacing
    }
    var selfExtra = idx < pItems.length ? pillExtraForItem(pItems[idx]) : 0
    return pos + (baseSlot + selfExtra) / 2
  }
  function restCenterUnpinned(idx) {
    var pos = magnifyZoneStart
    var pItems = dock ? dock.pinnedItems : []
    var uItems = dock ? dock.unpinnedItems : []
    for (var i = 0; i < pItems.length; i++) {
      pos += baseSlot + pillExtraForItem(pItems[i]) + itemSpacing
    }
    if (showAppsSeparator) pos += sepSpan + itemSpacing
    for (var j = 0; j < idx && j < uItems.length; j++) {
      pos += baseSlot + pillExtraForItem(uItems[j]) + itemSpacing
    }
    var selfExtra = idx < uItems.length ? pillExtraForItem(uItems[idx]) : 0
    return pos + (baseSlot + selfExtra) / 2
  }
  function scaleAt(restCenter) {
    return DockModel.magnifyScale(
      restCenter,
      window.effectivePointer,
      window.baseSlot + window.itemSpacing,
      window.magnifyCfg.enabled && !window.dragging && !window.menuOpen,
      window.magnifyCfg.scale,
      window.magnifyCfg.radius
    )
  }

  // Drag-and-drop state.
  property bool dragging: false
  property string dragKey: ""
  property bool dragFromPinned: false
  property int dragFromIndex: -1
  property int dragTargetIndex: -1
  property bool dragTargetsPin: false

  function beginAppDrag(key, fromPinned, fromIndex) {
    window.dragging = true
    window.dragKey = key
    window.dragFromPinned = fromPinned
    window.dragFromIndex = fromIndex
    window.dragTargetIndex = fromPinned ? fromIndex : -1
    window.dragTargetsPin = fromPinned
  }

  function updateAppDrag(contentPoint) {
    if (!window.dragging || !window.dock) return
    var axis = window.vertical ? contentPoint.y : contentPoint.x
    var start = window.searchCfg.enabled ? (window.baseSlot + window.itemSpacing) : 0
    var step = window.baseSlot + window.itemSpacing
    var pCount = window.dock.pinnedModel.count
    var pinnedEnd = start + pCount * step

    if (window.dragFromPinned) {
      var rel = axis - start
      var idx = DockModel.dropIndex(0, rel - window.baseSlot / 2, step, pCount)
      window.dragTargetIndex = Math.max(0, Math.min(Math.max(0, pCount - 1), idx))
      window.dragTargetsPin = true
    } else {
      // Allow dragging an unpinned running app left/up of the separator to pin it.
      if (axis <= pinnedEnd + (window.showAppsSeparator ? window.sepSpan : 0)) {
        var ins = Math.round((axis - start) / step)
        window.dragTargetIndex = Math.max(0, Math.min(pCount, ins))
        window.dragTargetsPin = true
      } else {
        window.dragTargetIndex = -1
        window.dragTargetsPin = false
      }
    }
  }

  function finishAppDrag(contentPoint) {
    if (!window.dragging || !window.dock) return
    updateAppDrag(contentPoint)
    var key = window.dragKey
    var fromPinned = window.dragFromPinned
    var fromIdx = window.dragFromIndex
    var targetIdx = window.dragTargetIndex
    var shouldPin = window.dragTargetsPin
    cancelAppDrag()

    if (fromPinned && targetIdx >= 0 && targetIdx !== fromIdx) {
      window.dock.reorderPin(fromIdx, targetIdx)
    } else if (!fromPinned && shouldPin && targetIdx >= 0) {
      window.dock.pinKey(key, targetIdx)
    }
  }

  function cancelAppDrag() {
    window.dragging = false
    window.dragKey = ""
    window.dragFromPinned = false
    window.dragFromIndex = -1
    window.dragTargetIndex = -1
    window.dragTargetsPin = false
    if (window.autohide) hideTimer.restart()
  }

  // Tooltip state.
  property Item tooltipAnchor: null
  property string tooltipText: ""
  readonly property bool tooltipVisible: window.contentShown && !window.menuOpen && !window.dragging && tooltipAnchor !== null && tooltipText.length > 0

  function showTooltip(anchorItem, text) {
    tooltipAnchor = anchorItem
    tooltipText = String(text || "")
  }
  function hideTooltip(anchorItem) {
    if (tooltipAnchor === anchorItem) {
      tooltipAnchor = null
      tooltipText = ""
    }
  }

  // Context menu state ("", "app", "folder", "directory", "trash", "media", "dock").
  property string menuKind: ""
  property var menuAppItem: null
  property Item menuSlot: null
  property bool confirmEmptyTrash: false
  readonly property var menuAppActions: (menuKind === "app" && menuAppItem && dock)
    ? dock.actionsForKey(menuAppItem.key) : []
  readonly property var menuDirDef: (menuKind === "directory" && menuAppItem && dock)
    ? dock.directoryById(menuAppItem.dirId) : null
  readonly property var menuAvailableFolders: {
    if (menuKind !== "app" || !menuAppItem || !dock) return []
    var folders = dock.dockConfig.apps.folders || []
    var appKey = DockModel.normalizeId(menuAppItem.key)
    var out = []
    for (let i = 0; i < folders.length && out.length < 3; i++) {
      const f = folders[i]
      if (!f || !f.id) continue
      const apps = Array.isArray(f.apps) ? f.apps : []
      if (apps.indexOf(appKey) < 0) out.push(f)
    }
    return out
  }

  function openAppMenu(item, slot) {
    if (dock) {
      dock.closeFolderPopup()
      dock.closeDirPopup()
    }
    menuAppItem = item
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "app"
  }
  function openFolderMenu(folderItem, slot) {
    if (dock) {
      dock.closeFolderPopup()
      dock.closeDirPopup()
    }
    menuAppItem = folderItem
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "folder"
  }
  function openDirMenu(dirItem, slot) {
    if (dock) {
      dock.closeFolderPopup()
      dock.closeDirPopup()
    }
    menuAppItem = dirItem
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "directory"
  }
  function openTrashMenu(slot) {
    if (dock) {
      dock.closeFolderPopup()
      dock.closeDirPopup()
    }
    menuAppItem = null
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "trash"
  }
  function openMediaMenu(slot) {
    if (dock) {
      dock.closeFolderPopup()
      dock.closeDirPopup()
    }
    menuAppItem = null
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "media"
  }
  function openDockMenu(slot) {
    if (dock) {
      dock.closeFolderPopup()
      dock.closeDirPopup()
    }
    menuAppItem = null
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "dock"
  }
  function openFolderForSlot(folderId, slot, editMode) {
    if (!window.dock || !folderId) return
    var screenName = window.screen ? String(window.screen.name || "") : ""
    var edgeOffset = window.edgeMargin + window.islandThickness
    var coord = -1
    if (slot) {
      if (window.vertical) {
        coord = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
      } else {
        coord = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
      }
    }
    window.dock.openFolderPopup(folderId, screenName, coord, edgeOffset, !!editMode)
  }
  function openDirForSlot(dirId, slot, editMode) {
    if (!window.dock || !dirId) return
    var screenName = window.screen ? String(window.screen.name || "") : ""
    var edgeOffset = window.edgeMargin + window.islandThickness
    var coord = -1
    if (slot) {
      if (window.vertical) {
        coord = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
      } else {
        coord = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
      }
    }
    window.dock.openDirPopup(dirId, screenName, coord, edgeOffset, !!editMode)
  }
  function closeMenu() {
    menuKind = ""
    menuAppItem = null
    menuSlot = null
    confirmEmptyTrash = false
    if (window.autohide) hideTimer.restart()
  }

  function popupPosX(slot, popup) {
    if (!slot) return window.edgeMargin
    if (window.position === "left") return island.x + island.width + 8
    if (window.position === "right") return island.x - 8 - popup.width
    var center = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
    return Math.max(8, Math.min(window.width - popup.width - 8, Math.round(center - popup.width / 2)))
  }
  function popupPosY(slot, popup) {
    if (!slot) return window.edgeMargin
    if (window.position === "top") return island.y + island.height + 8
    if (window.position === "bottom") return island.y - 8 - popup.height
    var center = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
    return Math.max(8, Math.min(window.height - popup.height - 8, Math.round(center - popup.height / 2)))
  }

  // Layer-shell configuration.
  color: "transparent"
  visible: window.shown && window._mappedForMonitor
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: window.reservesSpace
    ? (window.islandThickness + window.edgeMargin + window.appearance.windowGap) : 0

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.edgeMargin + window.islandThickness + window.popupRoom : 0
  implicitHeight: window.vertical ? 0 : window.edgeMargin + window.islandThickness + window.popupRoom

  // Strict click-through mask: only the island, autohide edge strip, and open menu accept input.
  mask: Region {
    item: window.contentShown ? island : null
    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: contextMenu.visible ? contextMenu : null }
  }

  HyprlandFocusGrab {
    active: window.menuOpen
    windows: [window]
    onCleared: window.closeMenu()
  }

  Timer {
    id: hideTimer
    interval: 150
    repeat: false
    onTriggered: {
      if (!islandHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.dragging) {
        window.revealed = false
      }
    }
  }

  // Invisible edge trigger zone for auto-hide.
  Item {
    id: edgeTrigger
    readonly property int margin: Style.space(28)
    readonly property int depth: window.tucked ? Math.max(8, window.edgeMargin + 4) : window.edgeMargin + window.islandThickness + 16
    readonly property int length: (window.vertical ? island.height : island.width) + margin * 2

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : island.x - margin
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : island.y - margin
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  // Floating island container.
  Rectangle {
    id: island

    readonly property real tuckOffset: (window.tucked || window._enteringMonitor) ? (window.islandThickness + window.edgeMargin + 12) : 0
    property real displayedTuck: tuckOffset
    Behavior on displayedTuck {
      enabled: !Style.reduceMotion && !window._enteringMonitor
      NumberAnimation { duration: Style.duration(window.tucked ? 150 : 210); easing.type: Easing.OutCubic }
    }

    property real targetMonitorOpacity: (window.monitorActive && !window._enteringMonitor) ? 1.0 : 0.0
    opacity: targetMonitorOpacity
    Behavior on opacity {
      enabled: !Style.reduceMotion && !window._enteringMonitor
      NumberAnimation { duration: Style.duration(window.monitorActive ? 200 : 140); easing.type: Easing.OutCubic }
    }

    width: (window.vertical ? window.islandThickness : islandContent.implicitWidth + window.islandPad * 2)
    height: (window.vertical ? islandContent.implicitHeight + window.islandPad * 2 : window.islandThickness)
    radius: window.islandRadius
    color: window.islandColor
    border.width: window.appearance.showBorder && window.appearance.background !== "none" ? 1 : 0
    border.color: Util.alpha(Commons.Color.foreground, 0.16)

    Behavior on color { ColorAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }

    x: window.position === "left" ? window.edgeMargin - displayedTuck
      : window.position === "right" ? window.width - width - window.edgeMargin + displayedTuck
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? window.edgeMargin - displayedTuck
      : window.position === "bottom" ? window.height - height - window.edgeMargin + displayedTuck
      : Math.round((window.height - height) / 2)

    HoverHandler {
      id: islandHover
      onHoveredChanged: {
        window.pointerActive = hovered
        if (!hovered) {
          window.pointerCoord = -1
          if (window.autohide) hideTimer.restart()
        }
      }
      onPointChanged: {
        if (!hovered) return
        var mapped = island.mapToItem(islandContent, point.position.x, point.position.y)
        window.pointerCoord = window.vertical ? mapped.y : mapped.x
      }
    }

    // Right-click empty dock surface to open Dock menu.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.RightButton
      onClicked: function(event) {
        if (event.button === Qt.RightButton) {
          window.openDockMenu(island)
        }
      }
    }

    // Subtle drop indicator while dragging an app or folder inside the pinned zone.
    Rectangle {
      visible: window.dragging && window.dragTargetsPin && window.dragTargetIndex >= 0
      color: Commons.Color.accent
      radius: 2
      z: 30
      readonly property real start: window.searchCfg.enabled ? (window.baseSlot + window.itemSpacing) : 0
      readonly property real step: window.baseSlot + window.itemSpacing
      readonly property real indicatorSlot: (window.dragFromPinned && window.dragTargetIndex > window.dragFromIndex)
        ? window.dragTargetIndex + 1 : window.dragTargetIndex
      readonly property real pos: start + indicatorSlot * step - window.itemSpacing / 2
      width: window.vertical ? Math.round(window.iconSize * 0.72) : 2
      height: window.vertical ? 2 : Math.round(window.iconSize * 0.72)
      x: window.vertical ? (island.width - width) / 2 : (islandContent.x + pos - 1)
      y: window.vertical ? (islandContent.y + pos - 1) : (island.height - height) / 2
    }

    Grid {
      id: islandContentGrid
      anchors.centerIn: parent
      flow: window.vertical ? Grid.TopToBottom : Grid.LeftToRight
      verticalItemAlignment: Grid.AlignVCenter
      horizontalItemAlignment: Grid.AlignHCenter
      spacing: window.itemSpacing
      rows: window.vertical ? -1 : 1
      columns: window.vertical ? 1 : -1

      // Search trigger (excluded from magnification).
      SearchButton {
        id: searchBtn
        visible: window.searchCfg.enabled
        dock: window.dock
        dockWindow: window
        vertical: window.vertical
        iconSize: window.iconSize
        baseSlot: window.baseSlot
        cornerRadius: window.islandRadius
        iconStyle: window.searchCfg.icon
        tooltipText: window.dock ? window.dock.tr("search.tooltip") : ""
      }

      // Pinned apps, App Folders, and filesystem directories.
      Repeater {
        model: window.dock ? window.dock.pinnedModel : null
        delegate: Item {
          id: pinnedDelegate
          required property int index
          required property string key
          readonly property bool isFolderSlot: DockModel.isFolderKey(key)
          readonly property bool isDirSlot: DockModel.isDirKey(key)
          readonly property real displayScale: slotLoader.item ? slotLoader.item.displayScale : 1.0

          implicitWidth: slotLoader.item ? slotLoader.item.implicitWidth : window.baseSlot
          implicitHeight: slotLoader.item ? slotLoader.item.implicitHeight : window.baseSlot
          z: slotLoader.item ? slotLoader.item.z : 0

          Loader {
            id: slotLoader
            anchors.fill: parent
            sourceComponent: pinnedDelegate.isFolderSlot
              ? folderSlotComp
              : (pinnedDelegate.isDirSlot ? dirSlotComp : appSlotComp)
          }

          Component {
            id: appSlotComp
            AppSlot {
              index: pinnedDelegate.index
              key: pinnedDelegate.key
              dock: window.dock
              dockWindow: window
              isPinnedSection: true
              vertical: window.vertical
              iconSize: window.iconSize
              baseSlot: window.baseSlot
              popOrigin: window.popOrigin
              dockRadius: window.islandRadius
              indicatorStyle: window.appsCfg.indicatorStyle
              indicatorColorMode: window.appsCfg.indicatorColor
              showFocusedTitle: window.appsCfg.showFocusedTitle
              focusedTitleMaxWidth: window.appsCfg.focusedTitleMaxWidth
              multiWindowIndicator: window.appsCfg.multiWindowIndicator
              nowPlayingVisible: window.showMediaCard
              dragActive: window.dragging
              targetScale: window.scaleAt(window.restCenterPinned(pinnedDelegate.index))
            }
          }

          Component {
            id: folderSlotComp
            FolderSlot {
              index: pinnedDelegate.index
              key: pinnedDelegate.key
              dock: window.dock
              dockWindow: window
              isPinnedSection: true
              vertical: window.vertical
              iconSize: window.iconSize
              baseSlot: window.baseSlot
              popOrigin: window.popOrigin
              dockRadius: window.islandRadius
              indicatorStyle: window.appsCfg.indicatorStyle
              indicatorColorMode: window.appsCfg.indicatorColor
              dragActive: window.dragging
              targetScale: window.scaleAt(window.restCenterPinned(pinnedDelegate.index))
            }
          }

          Component {
            id: dirSlotComp
            DirectorySlot {
              index: pinnedDelegate.index
              key: pinnedDelegate.key
              dock: window.dock
              dockWindow: window
              isPinnedSection: true
              vertical: window.vertical
              iconSize: window.iconSize
              baseSlot: window.baseSlot
              popOrigin: window.popOrigin
              dockRadius: window.islandRadius
              indicatorStyle: window.appsCfg.indicatorStyle
              indicatorColorMode: window.appsCfg.indicatorColor
              dragActive: window.dragging
              targetScale: window.scaleAt(window.restCenterPinned(pinnedDelegate.index))
            }
          }
        }
      }

      // Divider between pinned and unpinned running apps.
      DockSeparator {
        shown: window.showAppsSeparator
        vertical: window.vertical
        iconSize: window.iconSize
      }

      // Unpinned running apps.
      Repeater {
        model: window.dock ? window.dock.unpinnedModel : null
        delegate: AppSlot {
          dock: window.dock
          dockWindow: window
          isPinnedSection: false
          vertical: window.vertical
          iconSize: window.iconSize
          baseSlot: window.baseSlot
          popOrigin: window.popOrigin
          dockRadius: window.islandRadius
          indicatorStyle: window.appsCfg.indicatorStyle
          indicatorColorMode: window.appsCfg.indicatorColor
          showFocusedTitle: window.appsCfg.showFocusedTitle
          focusedTitleMaxWidth: window.appsCfg.focusedTitleMaxWidth
          multiWindowIndicator: window.appsCfg.multiWindowIndicator
          nowPlayingVisible: window.showMediaCard
          dragActive: window.dragging
          targetScale: window.scaleAt(window.restCenterUnpinned(index))
        }
      }

      // Now Playing card (adapts automatically to horizontal/vertical).
      NowPlayingCard {
        id: nowPlayingCard
        dock: window.dock
        dockWindow: window
        vertical: window.vertical
        iconSize: window.iconSize
        baseSlot: window.baseSlot
        visibilityMode: window.mediaCfg.visibility
        maxWidth: window.mediaCfg.maxWidth
        showAlbumArt: window.mediaCfg.showAlbumArt
        scrollText: window.mediaCfg.scrollText
        cornerRadius: window.islandRadius
        dockShown: window.contentShown
      }

      // Divider before Trash.
      DockSeparator {
        id: trashSep
        shown: window.showTrashSeparator
        vertical: window.vertical
        iconSize: window.iconSize
      }

      // Functional Trash icon (excluded from magnification).
      TrashSlot {
        id: trashBtn
        visible: window.trashCfg.enabled
        dock: window.dock
        dockWindow: window
        vertical: window.vertical
        iconSize: window.iconSize
        baseSlot: window.baseSlot
      }
    }
  }

  // Hover tooltip pill with dynamic distance matching the hovered icon's live scale.
  Rectangle {
    id: tooltip
    readonly property real anchorScale: (window.tooltipAnchor && window.tooltipAnchor.displayScale !== undefined)
      ? Math.max(1.0, Number(window.tooltipAnchor.displayScale)) : 1.0
    readonly property real dynamicLift: Math.max(0, (anchorScale - 1.0) * window.iconSize)

    visible: window.tooltipVisible
    z: 40
    radius: window.islandRadius > 0 ? Math.min(8, window.islandRadius) : 0
    color: Commons.Color.tooltip.background
    border.width: 1
    border.color: Util.alpha(Commons.Color.tooltip.border, 0.25)
    width: tooltipLabel.implicitWidth + 16
    height: tooltipLabel.implicitHeight + 8
    x: window.position === "left"
      ? island.x + island.width + dynamicLift + 8
      : (window.position === "right" ? island.x - dynamicLift - width - 8 : window.popupPosX(window.tooltipAnchor, tooltip))
    y: window.position === "bottom"
      ? island.y - dynamicLift - height - 8
      : (window.position === "top" ? island.y + island.height + dynamicLift + 8 : window.popupPosY(window.tooltipAnchor, tooltip))

    PlainText {
      id: tooltipLabel
      anchors.centerIn: parent
      text: window.tooltipText
      color: Commons.Color.tooltip.text
      font.pixelSize: Style.font.caption
    }
  }

  // Context menu (App / Folder / Trash / Media / Dock).
  BorderSurface {
    id: contextMenu
    visible: window.contentShown && window.menuOpen
    z: 50
    width: Math.max(Style.space(180), menuCol.implicitWidth) + contentLeftInset + contentRightInset
    height: Math.min(window.popupRoom - 16, menuCol.implicitHeight + contentTopInset + contentBottomInset)
    x: window.popupPosX(window.menuSlot, contextMenu)
    y: window.popupPosY(window.menuSlot, contextMenu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Flickable {
      id: menuFlick
      x: contextMenu.contentLeftInset
      y: contextMenu.contentTopInset
      width: contextMenu.width - contextMenu.contentLeftInset - contextMenu.contentRightInset
      height: contextMenu.height - contextMenu.contentTopInset - contextMenu.contentBottomInset
      contentWidth: width
      contentHeight: menuCol.implicitHeight
      clip: true
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: menuCol
        width: menuFlick.width

        // Multi-window switcher when the app has 2+ open windows.
        Repeater {
          model: (window.menuKind === "app" && window.menuAppItem && window.menuAppItem.windowCount > 1)
            ? window.menuAppItem.windows : []
          delegate: PopupMenuRow {
            required property var modelData
            readonly property string wsTag: modelData.minimized
              ? (window.dock ? window.dock.tr("app.minimized") : "Minimized")
              : (modelData.workspaceId >= 1 && window.dock
                ? window.dock.tr("app.workspaceShort").arg(modelData.workspaceId) : "")
            readonly property string baseTitle: modelData.title && modelData.title.length > 0
              ? modelData.title : (window.dock && window.menuAppItem ? window.dock.nameForKey(window.menuAppItem.key) : "")
            text: wsTag ? ("[" + wsTag + "] " + baseTitle.slice(0, 32)) : baseTitle.slice(0, 36)
            checked: !!modelData.focused
            onTriggered: {
              if (window.dock) window.dock.bringForward(modelData)
              window.closeMenu()
            }
          }
        }

        PanelSeparator {
          visible: window.menuKind === "app" && !!window.menuAppItem && window.menuAppItem.windowCount > 1
        }

        // App-specific .desktop actions (e.g. New Window, New Incognito Window).
        Repeater {
          model: window.menuAppActions
          delegate: PopupMenuRow {
            required property var modelData
            text: modelData.name
            onTriggered: {
              if (window.dock && window.menuAppItem) {
                window.dock.executeDesktopAction(window.menuAppItem.key, modelData)
              }
              window.closeMenu()
            }
          }
        }

        PanelSeparator {
          visible: window.menuKind === "app" && window.menuAppActions.length > 0
        }

        // App menu rows.
        PopupMenuRow {
          visible: window.menuKind === "app"
            && !!window.menuAppItem
            && window.menuAppItem.running
            && !DockModel.hasNewWindowAction(window.menuAppActions)
          text: window.dock ? window.dock.tr("app.newWindow") : "New Window"
          onTriggered: {
            if (window.dock && window.menuAppItem) window.dock.launchKey(window.menuAppItem.key)
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "app" && !!window.menuAppItem && !!window.dock && !!window.dock.entryForKey(window.menuAppItem.key)
          text: window.dock && window.menuAppItem
            ? window.dock.tr(window.menuAppItem.pinned ? "app.unpin" : "app.pin") : ""
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              if (window.menuAppItem.pinned) window.dock.unpinKey(window.menuAppItem.key)
              else window.dock.pinKey(window.menuAppItem.key)
            }
            window.closeMenu()
          }
        }

        // Folder assignment actions for apps.
        Repeater {
          model: window.menuAvailableFolders
          delegate: PopupMenuRow {
            required property var modelData
            text: window.dock ? window.dock.tr("app.addToFolder").arg(modelData.name) : ("Move to " + modelData.name)
            onTriggered: {
              if (window.dock && window.menuAppItem) {
                window.dock.addAppToFolder(modelData.id, window.menuAppItem.key, true)
              }
              window.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "app" && !!window.menuAppItem && !!window.dock && !!window.dock.entryForKey(window.menuAppItem.key)
          text: window.dock ? window.dock.tr("app.newFolderWithApp") : "New Folder with App..."
          onTriggered: {
            var item = window.menuAppItem
            var slot = window.menuSlot
            var screenName = window.screen ? String(window.screen.name || "") : ""
            var edgeOffset = window.edgeMargin + window.islandThickness
            var coord = -1
            if (slot) {
              coord = window.vertical
                ? slot.mapToItem(window.contentItem, 0, slot.height / 2).y
                : slot.mapToItem(window.contentItem, slot.width / 2, 0).x
            }
            window.closeMenu()
            if (window.dock && item) {
              var newId = window.dock.createFolder(
                window.dock.tr("folder.defaultName"),
                [item.key],
                -1,
                item.pinned ? item.key : ""
              )
              window.dock.openFolderPopup(newId, screenName, coord, edgeOffset, true)
            }
          }
        }

        PopupMenuRow {
          visible: window.menuKind === "app" && !!window.menuAppItem && window.menuAppItem.running
          text: window.dock ? window.dock.tr("app.quit") : "Quit"
          onTriggered: {
            if (window.dock && window.menuAppItem) window.dock.quitItem(window.menuAppItem)
            window.closeMenu()
          }
        }

        // Folder context menu rows.
        PopupMenuRow {
          visible: window.menuKind === "folder" && !!window.menuAppItem
          text: window.dock ? window.dock.tr("folder.edit") : "Edit Folder..."
          onTriggered: {
            var item = window.menuAppItem
            var slot = window.menuSlot
            window.closeMenu()
            if (item) window.openFolderForSlot(item.folderId, slot, true)
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "folder" && !!window.menuAppItem
          text: window.dock ? window.dock.tr("folder.ungroup") : "Ungroup Folder"
          onTriggered: {
            if (window.dock && window.menuAppItem) window.dock.ungroupFolder(window.menuAppItem.folderId)
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "folder" && !!window.menuAppItem
          text: window.dock ? window.dock.tr("folder.delete") : "Delete Folder"
          onTriggered: {
            if (window.dock && window.menuAppItem) window.dock.deleteFolder(window.menuAppItem.folderId)
            window.closeMenu()
          }
        }

        // Filesystem directory context menu rows.
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuAppItem
          text: window.dock ? window.dock.tr("directory.openInFiles") : "Open in Files"
          onTriggered: {
            if (window.dock && window.menuAppItem) window.dock.openPath(window.menuAppItem.dirPath)
            window.closeMenu()
          }
        }
        PanelSeparator {
          visible: window.menuKind === "directory" && !!window.menuAppItem
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.viewGrid") : "Grid"
          checked: !!window.menuDirDef && window.menuDirDef.viewMode === "grid"
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { viewMode: "grid" })
            }
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.viewList") : "List"
          checked: !!window.menuDirDef && window.menuDirDef.viewMode === "list"
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { viewMode: "list" })
            }
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.sortByName") : "Sort by Name"
          checked: !!window.menuDirDef && window.menuDirDef.sortBy === "name"
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { sortBy: "name" })
            }
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.sortByModified") : "Sort by Date Modified"
          checked: !!window.menuDirDef && window.menuDirDef.sortBy === "modified"
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { sortBy: "modified" })
            }
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.sortBySize") : "Sort by Size"
          checked: !!window.menuDirDef && window.menuDirDef.sortBy === "size"
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { sortBy: "size" })
            }
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.sortByType") : "Sort by Type"
          checked: !!window.menuDirDef && window.menuDirDef.sortBy === "type"
          onTriggered: {
            if (window.dock && window.menuAppItem) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { sortBy: "type" })
            }
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuDirDef
          text: window.dock ? window.dock.tr("directory.showHidden") : "Show Hidden Files"
          checked: !!window.menuDirDef && !!window.menuDirDef.showHidden
          onTriggered: {
            if (window.dock && window.menuAppItem && window.menuDirDef) {
              window.dock.updateDirectory(window.menuAppItem.dirId, { showHidden: !window.menuDirDef.showHidden })
            }
            window.closeMenu()
          }
        }
        PanelSeparator {
          visible: window.menuKind === "directory" && !!window.menuAppItem
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuAppItem
          text: window.dock ? window.dock.tr("directory.edit") : "Edit Directory..."
          onTriggered: {
            var item = window.menuAppItem
            var slot = window.menuSlot
            window.closeMenu()
            if (item) window.openDirForSlot(item.dirId, slot, true)
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "directory" && !!window.menuAppItem
          text: window.dock ? window.dock.tr("directory.remove") : "Remove from Dock"
          onTriggered: {
            if (window.dock && window.menuAppItem) window.dock.removeDirectory(window.menuAppItem.dirId)
            window.closeMenu()
          }
        }

        // Dock background menu rows.
        PopupMenuRow {
          visible: window.menuKind === "dock"
          text: window.dock ? window.dock.tr("folder.newFolder") : "New Folder..."
          onTriggered: {
            var slot = window.menuSlot
            window.closeMenu()
            if (window.dock) {
              var newId = window.dock.createFolder(window.dock.tr("folder.defaultName"), [])
              window.openFolderForSlot(newId, slot, true)
            }
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "dock"
          text: window.dock ? window.dock.tr("directory.addDirectory") : "Add Directory..."
          onTriggered: {
            var slot = window.menuSlot
            window.closeMenu()
            if (window.dock) {
              var newDirId = window.dock.addDirectory(window.dock.nextDefaultPresetPath(), "")
              if (newDirId) window.openDirForSlot(newDirId, slot, true)
            }
          }
        }

        // Trash menu rows with 2-step empty confirmation.
        PopupMenuRow {
          visible: window.menuKind === "trash"
          text: window.dock ? window.dock.tr("menu.openTrash") : "Open Trash"
          onTriggered: {
            if (window.dock) window.dock.trash.openTrash()
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "trash" && !!window.dock && !window.dock.trash.isEmpty && !window.confirmEmptyTrash
          text: window.dock ? window.dock.tr("menu.emptyTrash") : "Empty Trash..."
          onTriggered: window.confirmEmptyTrash = true
        }
        PopupMenuRow {
          visible: window.menuKind === "trash" && window.confirmEmptyTrash
          highlighted: true
          text: window.dock ? window.dock.tr("menu.confirmEmptyTrash") : "Confirm Empty Trash"
          onTriggered: {
            if (window.dock) window.dock.trash.emptyTrash()
            window.closeMenu()
          }
        }
        PopupMenuRow {
          visible: window.menuKind === "trash" && window.confirmEmptyTrash
          text: window.dock ? window.dock.tr("menu.cancel") : "Cancel"
          onTriggered: window.confirmEmptyTrash = false
        }

        // Media player switcher rows.
        PopupMenuRow {
          visible: window.menuKind === "media" && !!window.dock && window.dock.media.hasMedia
          text: window.dock ? window.dock.tr("menu.focusPlayer") : "Focus Player Window"
          onTriggered: {
            if (window.dock) window.dock.focusPlayerWindow()
            window.closeMenu()
          }
        }
        Repeater {
          model: (window.menuKind === "media" && window.dock) ? window.dock.media.rankedPlayers : []
          delegate: PopupMenuRow {
            required property var modelData
            text: window.dock ? window.dock.media.labelFor(modelData) : ""
            checked: !!window.dock && window.dock.media.activePlayer === modelData
            onTriggered: {
              if (window.dock) window.dock.media.selectPlayer(window.dock.media.keyFor(modelData))
              window.closeMenu()
            }
          }
        }

        PanelSeparator {
          visible: true
        }

        // Always available shortcut to Dock Settings.
        PopupMenuRow {
          text: window.dock ? window.dock.tr("menu.settings") : "Dock Settings..."
          onTriggered: {
            window.closeMenu()
            if (window.dock) window.dock.openSettings()
          }
        }
      }
    }
  }

  onWorkspaceIdChanged: window.revealed = false
  onShownChanged: if (!shown) { window.closeMenu(); window.revealed = false }
}
