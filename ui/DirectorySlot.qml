import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../model/DockModel.js" as DockModel

// Dock slot representing a pinned filesystem directory (Sidebar-style Dock Folder).
// Renders an Omarchy-themed vector folder icon matching TrashSlot and SearchButton,
// participates in macOS magnification, drag-and-drop reordering, and tooltips.
Item {
  id: root

  required property int index
  required property string key

  property var dock: null
  property var dockWindow: null
  property bool isPinnedSection: true
  property bool vertical: false
  property int iconSize: 38
  property int baseSlot: 42
  property real targetScale: 1.0
  property int popOrigin: Item.Bottom
  property real dockRadius: 0
  property string indicatorStyle: "pill"
  property string indicatorColorMode: "accent"
  property bool dragActive: false

  readonly property var itemData: dock ? dock.itemFor(key) : null
  readonly property string dirId: itemData ? itemData.dirId : DockModel.dirIdFromKey(key)
  readonly property string dirName: itemData ? itemData.dirName : "Folder"
  readonly property string dirPath: itemData ? itemData.dirPath : ""
  readonly property string badgeKind: DockModel.directoryBadgeKind(dirPath, dock && dock.dockConfig ? dock.dockConfig.home : "")
  readonly property bool hovered: mouse.containsMouse && !dragActive
  readonly property bool isOpen: !!dock && !!dock.openDirState && dock.openDirState.dirId === dirId

  // Velocity-preserving SmoothedAnimation keeps magnify fluid as the pointer glides across icons.
  property real displayScale: dragActive ? 1.0 : targetScale
  Behavior on displayScale {
    enabled: !Style.reduceMotion && !root.dragActive
    SmoothedAnimation {
      duration: Style.duration(130)
      velocity: -1
      reversingMode: SmoothedAnimation.Immediate
    }
  }

  readonly property real extraMagnifyAxis: (displayScale - 1.0) * iconSize * 0.92
  readonly property real slotWidth: vertical ? baseSlot : baseSlot + extraMagnifyAxis
  readonly property real slotHeight: vertical ? baseSlot + extraMagnifyAxis : baseSlot
  readonly property color indicatorColor: indicatorColorMode === "foreground"
    ? Commons.Color.foreground : Commons.Color.accent

  readonly property string tooltipLabel: {
    var cleanName = DockModel.sanitizePlainText(dirName, 40)
    var cleanPath = DockModel.sanitizePlainText(dirPath, 80)
    var defName = DockModel.defaultDirName(dirPath)
    if (cleanPath && defName.toLowerCase() !== cleanName.toLowerCase()) {
      return cleanName + " (" + cleanPath + ")"
    }
    return cleanName
  }

  property point _pressInWindow: Qt.point(0, 0)
  property point _pointerInWindow: Qt.point(0, 0)
  property bool _dragged: false
  property bool _isLifted: false

  readonly property real _slotCenterAxisInWindow: {
    if (!root._isLifted || !root.dockWindow) return 0
    const _dep = root.dockWindow.islandContentOriginX
      + root.dockWindow.islandContentOriginY
      + root.x + root.y + root.width + root.height
      + (root.parent ? root.parent.x + root.parent.y : 0)
      + (root.parent && root.parent.parent ? root.parent.parent.x + root.parent.parent.y : 0)
    if (_dep !== _dep) return 0
    const c = root.mapToItem(root.dockWindow.contentItem, root.width / 2, root.height / 2)
    return root.vertical ? c.y : c.x
  }
  readonly property real _dragOffset: root._isLifted
    ? ((root.vertical ? root._pointerInWindow.y : root._pointerInWindow.x) - root._slotCenterAxisInWindow)
    : 0

  implicitWidth: slotWidth
  implicitHeight: slotHeight
  z: _isLifted ? 20 : (hovered ? 4 : Math.round((displayScale - 1.0) * 10))

  // Vector folder icon with magnification transform anchored at the dock edge.
  Item {
    id: iconWrap
    x: Math.round((root.width - width) / 2)
      + (root._isLifted && !root.vertical ? Math.round(root._dragOffset) : 0)
    y: Math.round((root.height - height) / 2)
      + (root._isLifted && root.vertical ? Math.round(root._dragOffset) : 0)
    width: root.iconSize
    height: root.iconSize
    scale: root._isLifted ? 1.12 : root.displayScale
    transformOrigin: root._isLifted ? Item.Center : root.popOrigin
    opacity: root._isLifted ? 0.85 : 1.0

    DirectoryVectorIcon {
      anchors.fill: parent
      size: root.iconSize
      badgeKind: root.badgeKind
      peeking: root.hovered || root.isOpen
    }
  }

  // Subtle open indicator dot while this directory's popover is open.
  Rectangle {
    visible: root.isOpen
    readonly property bool pillShape: root.indicatorStyle === "pill"
    color: root.indicatorColor

    width: root.vertical
      ? (pillShape ? 3 : 4)
      : (pillShape ? Math.max(10, Math.round(root.iconSize * 0.30)) : 4)
    height: root.vertical
      ? (pillShape ? Math.max(10, Math.round(root.iconSize * 0.30)) : 4)
      : (pillShape ? 3 : 4)
    radius: Math.min(width, height) / 2

    x: root.vertical
      ? (root.dockWindow && root.dockWindow.position === "right" ? root.width - width + 2 : -2)
      : Math.round((root.width - width) / 2)
    y: root.vertical
      ? Math.round((root.height - height) / 2)
      : (root.dockWindow && root.dockWindow.position === "top" ? -2 : root.height - height + 2)
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root._isLifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    onEntered: if (root.dockWindow && !root.dragActive) root.dockWindow.showTooltip(root, root.tooltipLabel)
    onExited: if (root.dockWindow) root.dockWindow.hideTooltip(root)

    onPressed: function(event) {
      root._dragged = false
      if (event.button === Qt.LeftButton && root.dockWindow) {
        const wPt = root.mapToItem(root.dockWindow.contentItem, event.x, event.y)
        root._pressInWindow = wPt
        root._pointerInWindow = wPt
      }
    }

    onPositionChanged: function(event) {
      if (!(pressedButtons & Qt.LeftButton) || !root.dockWindow) return
      const wPt = root.mapToItem(root.dockWindow.contentItem, event.x, event.y)
      root._pointerInWindow = wPt
      const pressDelta = root.vertical
        ? wPt.y - root._pressInWindow.y
        : wPt.x - root._pressInWindow.x
      if (!root._isLifted) {
        if (Math.abs(pressDelta) < Style.space(6)) return
        root._dragged = true
        root._isLifted = true
        root.dockWindow.hideTooltip(root)
        root.dockWindow.closeMenu()
        if (root.dock) {
          root.dock.closeFolderPopup()
          root.dock.closeDirPopup()
        }
        root.dockWindow.beginAppDrag(root.key, true, root.index)
      }
      root.dockWindow.updateAppDragFromWindow(wPt)
    }

    onReleased: function(event) {
      if (!root._isLifted) return
      const wPt = root.dockWindow
        ? root.mapToItem(root.dockWindow.contentItem, event.x, event.y)
        : root._pointerInWindow
      root._isLifted = false
      if (root.dockWindow) root.dockWindow.finishAppDragFromWindow(wPt)
    }

    onCanceled: {
      if (root._isLifted) {
        root._isLifted = false
        if (root.dockWindow) root.dockWindow.cancelAppDrag()
      }
    }

    onClicked: function(event) {
      if (root._dragged) {
        root._dragged = false
        return
      }
      if (root.dockWindow) root.dockWindow.hideTooltip(root)
      if (event.button === Qt.RightButton) {
        if (root.dockWindow && root.itemData) root.dockWindow.openDirMenu(root.itemData, root)
        return
      }
      if (root.dockWindow) root.dockWindow.closeMenu()
      if (root.dock) root.dock.openPath(root.dirPath)
    }
  }
}
