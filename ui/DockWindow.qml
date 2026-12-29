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

  readonly property bool shown: fullscreenMode < 2
  readonly property bool autohide: visibilityMode === "hidden"
    || fullscreenMode === 1
    || (visibilityMode === "first-app" && occupied)
    || (visibilityMode === "dodge-maximized" && fullscreenMode >= 1)

  property bool revealed: false
  readonly property bool searchPopupOpen: !!dock && !!screen && dock.searchPopupScreen === String(screen.name)
  readonly property bool menuOpen: menuKind !== ""
  readonly property bool tucked: autohide && !(revealed || menuOpen || searchPopupOpen || dragging)
  readonly property bool contentShown: shown && !tucked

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
  readonly property bool showTrashSeparator: trashCfg.enabled
    && trashCfg.showSeparator
    && (searchCfg.enabled || (!!dock && (dock.pinnedModel.count > 0 || dock.unpinnedModel.count > 0)) || showMediaCard)

  readonly property int sepSpan: 7

  // Dynamic room reserved inward so magnified icons, tooltips, and menus never clip.
  readonly property int magnifyOverflow: magnifyCfg.enabled
    ? Math.ceil(iconSize * (magnifyCfg.scale - 1.0)) + 8 : 0
  readonly property int popupRoom: searchPopupOpen ? Style.space(360)
    : (menuOpen ? Style.space(220) : Math.max(magnifyOverflow + Style.space(36), Style.space(48)))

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

  // Pointer position along the dock axis for macOS-style magnification.
  property real pointerCoord: -1
  property bool pointerActive: false
  readonly property real effectivePointer: (pointerActive && !dragging && magnifyCfg.enabled)
    ? pointerCoord : -1

  function restCenterSearch() {
    return baseSlot / 2
  }
  function restCenterPinned(idx) {
    var start = searchCfg.enabled ? (baseSlot + itemSpacing) : 0
    return start + idx * (baseSlot + itemSpacing) + baseSlot / 2
  }
  function restCenterUnpinned(idx) {
    var start = searchCfg.enabled ? (baseSlot + itemSpacing) : 0
    var pCount = dock ? dock.pinnedModel.count : 0
    start += pCount * (baseSlot + itemSpacing)
    if (showAppsSeparator) start += sepSpan + itemSpacing
    return start + idx * (baseSlot + itemSpacing) + baseSlot / 2
  }
  function restCenterTrash() {
    var start = searchCfg.enabled ? (baseSlot + itemSpacing) : 0
    var pCount = dock ? dock.pinnedModel.count : 0
    var uCount = dock ? dock.unpinnedModel.count : 0
    start += pCount * (baseSlot + itemSpacing)
    if (showAppsSeparator) start += sepSpan + itemSpacing
    start += uCount * (baseSlot + itemSpacing)
    if (showMediaCard) start += (vertical ? nowPlayingCard.implicitHeight : nowPlayingCard.implicitWidth) + itemSpacing
    if (showTrashSeparator) start += sepSpan + itemSpacing
    return start + baseSlot / 2
  }
  function scaleAt(restCenter) {
    return DockModel.magnifyScale(
      restCenter,
      window.effectivePointer,
      window.baseSlot + window.itemSpacing,
      window.magnifyCfg.enabled && !window.dragging,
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
  readonly property bool tooltipVisible: window.contentShown && !window.menuOpen && !window.dragging && !window.searchPopupOpen && tooltipAnchor !== null && tooltipText.length > 0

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

  // Context menu state ("", "app", "trash", "media", "dock").
  property string menuKind: ""
  property var menuAppItem: null
  property Item menuSlot: null
  property bool confirmEmptyTrash: false

  function openAppMenu(item, slot) {
    menuAppItem = item
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "app"
  }
  function openTrashMenu(slot) {
    menuAppItem = null
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "trash"
  }
  function openMediaMenu(slot) {
    menuAppItem = null
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "media"
  }
  function openDockMenu(slot) {
    menuAppItem = null
    menuSlot = slot
    confirmEmptyTrash = false
    menuKind = "dock"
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
  visible: window.shown
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: window.searchPopupOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.edgeMargin + window.islandThickness + window.popupRoom : 0
  implicitHeight: window.vertical ? 0 : window.edgeMargin + window.islandThickness + window.popupRoom

  // Strict click-through mask: only the island, autohide edge strip, and open popups accept input.
  mask: Region {
    item: window.contentShown ? island : null
    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: contextMenu.visible ? contextMenu : null }
    Region { item: searchLoader.item && searchLoader.item.visible ? searchLoader.item : null }
  }

  HyprlandFocusGrab {
    active: window.menuOpen || window.searchPopupOpen
    windows: [window]
    onCleared: {
      window.closeMenu()
      if (window.dock) window.dock.closeSearchPopup()
    }
  }

  Timer {
    id: hideTimer
    interval: 150
    repeat: false
    onTriggered: {
      if (!islandHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.searchPopupOpen && !window.dragging) {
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

    readonly property real tuckOffset: window.tucked ? (window.islandThickness + window.edgeMargin + 12) : 0
    property real displayedTuck: tuckOffset
    Behavior on displayedTuck {
      enabled: !Style.reduceMotion
      NumberAnimation { duration: Style.duration(window.tucked ? 140 : 180); easing.type: Easing.OutCubic }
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

    // Subtle drop indicator while dragging an app inside the pinned zone.
    Rectangle {
      visible: window.dragging && window.dragTargetsPin && window.dragTargetIndex >= 0
      color: Commons.Color.accent
      radius: 2
      z: 30
      readonly property real start: window.searchCfg.enabled ? (window.baseSlot + window.itemSpacing) : 0
      readonly property real step: window.baseSlot + window.itemSpacing
      readonly property real pos: start + window.dragTargetIndex * step - window.itemSpacing / 2
      width: window.vertical ? Math.round(window.iconSize * 0.72) : 2
      height: window.vertical ? 2 : Math.round(window.iconSize * 0.72)
      x: window.vertical ? (island.width - width) / 2 : (islandContent.x + pos - 1)
      y: window.vertical ? (islandContent.y + pos - 1) : (island.height - height) / 2
    }

    Grid {
      id: islandContent
      anchors.centerIn: parent
      flow: window.vertical ? Grid.TopToBottom : Grid.LeftToRight
      spacing: window.itemSpacing
      rows: window.vertical ? -1 : 1
      columns: window.vertical ? 1 : -1

      // Search trigger.
      SearchButton {
        visible: window.searchCfg.enabled
        dock: window.dock
        dockWindow: window
        vertical: window.vertical
        iconSize: window.iconSize
        baseSlot: window.baseSlot
        popOrigin: window.popOrigin
        cornerRadius: window.islandRadius
        targetScale: window.scaleAt(window.restCenterSearch())
        tooltipText: window.dock ? window.dock.tr("search.tooltip") : ""
      }

      // Pinned apps.
      Repeater {
        model: window.dock ? window.dock.pinnedModel : null
        delegate: AppSlot {
          dock: window.dock
          dockWindow: window
          isPinnedSection: true
          vertical: window.vertical
          iconSize: window.iconSize
          baseSlot: window.baseSlot
          popOrigin: window.popOrigin
          indicatorStyle: window.appsCfg.indicatorStyle
          indicatorColorMode: window.appsCfg.indicatorColor
          dragActive: window.dragging
          targetScale: window.scaleAt(window.restCenterPinned(index))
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
          indicatorStyle: window.appsCfg.indicatorStyle
          indicatorColorMode: window.appsCfg.indicatorColor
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
        visibilityMode: window.mediaCfg.visibility
        maxWidth: window.mediaCfg.maxWidth
        showAlbumArt: window.mediaCfg.showAlbumArt
        scrollText: window.mediaCfg.scrollText
        cornerRadius: window.islandRadius
        dockShown: window.contentShown
      }

      // Divider before Trash.
      DockSeparator {
        shown: window.showTrashSeparator
        vertical: window.vertical
        iconSize: window.iconSize
      }

      // Functional Trash icon.
      TrashSlot {
        visible: window.trashCfg.enabled
        dock: window.dock
        dockWindow: window
        vertical: window.vertical
        iconSize: window.iconSize
        baseSlot: window.baseSlot
        popOrigin: window.popOrigin
        targetScale: window.scaleAt(window.restCenterTrash())
      }
    }
  }

  // Hover tooltip pill.
  Rectangle {
    id: tooltip
    visible: window.tooltipVisible
    z: 40
    radius: window.islandRadius > 0 ? Math.min(8, window.islandRadius) : 0
    color: Commons.Color.tooltip.background
    border.width: 1
    border.color: Util.alpha(Commons.Color.tooltip.border, 0.25)
    width: tooltipLabel.implicitWidth + 16
    height: tooltipLabel.implicitHeight + 8
    x: window.popupPosX(window.tooltipAnchor, tooltip)
    y: window.position === "bottom"
      ? island.y - window.magnifyOverflow - height - 6
      : (window.position === "top" ? island.y + island.height + window.magnifyOverflow + 6 : window.popupPosY(window.tooltipAnchor, tooltip))

    PlainText {
      id: tooltipLabel
      anchors.centerIn: parent
      text: window.tooltipText
      color: Commons.Color.tooltip.text
      font.pixelSize: Style.font.caption
    }
  }

  // Context menu (App / Trash / Media / Dock).
  BorderSurface {
    id: contextMenu
    visible: window.contentShown && window.menuOpen
    z: 50
    width: Math.max(Style.space(160), menuCol.implicitWidth) + padding * 2
    height: menuCol.implicitHeight + padding * 2
    x: window.popupPosX(window.menuSlot, contextMenu)
    y: window.popupPosY(window.menuSlot, contextMenu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: menuCol
      x: contextMenu.contentLeftInset
      y: contextMenu.contentTopInset
      width: contextMenu.width - contextMenu.contentLeftInset - contextMenu.contentRightInset

      // App menu rows.
      PopupMenuRow {
        visible: window.menuKind === "app" && !!window.menuAppItem && window.menuAppItem.running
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
      PopupMenuRow {
        visible: window.menuKind === "app" && !!window.menuAppItem && window.menuAppItem.running
        text: window.dock ? window.dock.tr("app.quit") : "Quit"
        onTriggered: {
          if (window.dock && window.menuAppItem) window.dock.quitItem(window.menuAppItem)
          window.closeMenu()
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
        visible: window.menuKind !== "dock"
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

  // Lazy-loaded quick app search popup (0 scene-graph memory when closed).
  Loader {
    id: searchLoader
    active: window.searchPopupOpen
    source: Qt.resolvedUrl("AppSearchPopup.qml")
    onLoaded: {
      if (item) {
        item.dock = window.dock
        item.dockWindow = window
        item.x = window.position === "left" ? island.x + island.width + 8
          : window.position === "right" ? island.x - item.width - 8
          : Math.max(8, Math.min(window.width - item.width - 8, island.x))
        item.y = window.position === "top" ? island.y + island.height + 8
          : window.position === "bottom" ? island.y - item.height - 8
          : Math.max(8, Math.min(window.height - item.height - 8, island.y))
      }
    }
  }

  onWorkspaceIdChanged: window.revealed = false
  onShownChanged: if (!shown) { window.closeMenu(); window.revealed = false }
}
