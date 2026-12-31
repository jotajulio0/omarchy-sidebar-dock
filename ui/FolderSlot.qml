import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../model/DockModel.js" as DockModel

// Dock slot representing a user-created App Folder.
// Renders a rounded themed container with a 2x2 mini-grid of up to 4 member
// app icons (or a minimal stacked-layers glyph when empty). Participates in
// magnification, drag-and-drop reordering, tooltips, and running indicators.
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
  property bool showFocusedTitle: true
  property int focusedTitleMaxWidth: 130
  property bool nowPlayingVisible: false
  property bool dragActive: false

  readonly property var itemData: dock ? dock.itemFor(key) : null
  readonly property string folderId: itemData ? itemData.folderId : DockModel.folderIdFromKey(key)
  readonly property string folderName: itemData ? itemData.folderName : "Folder"
  readonly property var folderApps: (itemData && Array.isArray(itemData.folderApps)) ? itemData.folderApps : []
  readonly property var previewApps: folderApps.slice(0, 4)
  readonly property bool running: !!itemData && itemData.running
  readonly property bool focused: !!itemData && itemData.focused
  readonly property string focusedTitle: dock && itemData ? dock.focusedTitleFor(itemData, nowPlayingVisible) : ""
  readonly property bool hovered: mouse.containsMouse && !dragActive
  readonly property bool isOpen: !!dock && !!dock.openFolderState && dock.openFolderState.folderId === folderId

  readonly property bool titlePillActive: !vertical
    && showFocusedTitle
    && focused
    && focusedTitle.length > 0
    && !dragActive

  readonly property real measuredTitleWidth: titlePillActive
    ? Math.min(focusedTitleMaxWidth, Math.ceil(titleMetrics.advanceWidth))
    : 0
  readonly property real pillExtraWidth: titlePillActive
    ? Math.max(0, measuredTitleWidth + 18)
    : 0

  // Velocity-preserving SmoothedAnimation keeps magnify fluid as the pointer glides across icons.
  property real displayScale: (dragActive || titlePillActive) ? 1.0 : targetScale
  Behavior on displayScale {
    enabled: !Style.reduceMotion && !root.dragActive
    SmoothedAnimation {
      duration: Style.duration(130)
      velocity: -1
      reversingMode: SmoothedAnimation.Immediate
    }
  }

  property real displayedPillExtra: pillExtraWidth
  Behavior on displayedPillExtra {
    enabled: !Style.reduceMotion && !root.dragActive
    NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
  }

  readonly property real extraMagnifyAxis: (displayScale - 1.0) * iconSize * 0.92
  readonly property real slotWidth: vertical ? baseSlot : baseSlot + extraMagnifyAxis + displayedPillExtra
  readonly property real slotHeight: vertical ? baseSlot + extraMagnifyAxis : baseSlot
  readonly property color indicatorColor: indicatorColorMode === "foreground"
    ? Commons.Color.foreground : Commons.Color.accent

  readonly property string tooltipLabel: {
    if (!dock) return folderName
    return dock.trn("folder.appsTooltip", folderApps.length)
      .arg(folderName)
      .arg(Commons.I18n.formatNumber(folderApps.length))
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

  TextMetrics {
    id: titleMetrics
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
    text: root.focusedTitle
  }

  Component {
    id: emptyFolderIconComp
    StackedLayersIcon {
      strokeColor: Util.alpha(Commons.Color.foreground, 0.78)
    }
  }

  implicitWidth: slotWidth
  implicitHeight: slotHeight
  z: _isLifted ? 20 : (hovered ? 4 : Math.round((displayScale - 1.0) * 10))

  // Focused window pill backdrop (matches AppSlot Sidebar style).
  Rectangle {
    id: pillBg
    visible: root.displayedPillExtra > 1
    anchors.fill: parent
    anchors.topMargin: 1
    anchors.bottomMargin: 1
    radius: root.dockRadius > 0
      ? Math.min(Math.round(height * 0.34), Math.max(4, root.dockRadius - 2))
      : 0
    color: Util.alpha(Commons.Color.accent, root.hovered ? 0.24 : 0.18)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, 0.36)
    opacity: root.titlePillActive ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  }

  // Folder rounded square container with 2x2 preview icons.
  Rectangle {
    id: iconWrap
    x: (root.titlePillActive ? 6 : Math.round((root.width - width) / 2))
      + (root._isLifted && !root.vertical ? Math.round(root._dragOffset) : 0)
    y: Math.round((root.height - height) / 2)
      + (root._isLifted && root.vertical ? Math.round(root._dragOffset) : 0)
    width: root.iconSize
    height: root.iconSize
    scale: root._isLifted ? 1.12 : root.displayScale
    transformOrigin: root._isLifted ? Item.Center : root.popOrigin
    opacity: root._isLifted ? 0.85 : 1.0
    radius: root.dockRadius > 0
      ? Math.min(Math.round(height * 0.34), Math.max(4, root.dockRadius - 2))
      : 0
    color: Util.alpha(Commons.Color.accent, (root.isOpen || root.hovered) ? 0.24 : 0.18)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, root.isOpen ? 0.55 : 0.36)

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // 2x2 mini-grid of member app icons.
    Grid {
      visible: root.previewApps.length > 0
      anchors.centerIn: parent
      columns: 2
      spacing: Math.max(2, Math.round(root.iconSize * 0.06))
      readonly property int cellSize: Math.max(8, Math.floor((root.iconSize - spacing * 3) / 2))

      Repeater {
        model: root.previewApps
        delegate: AppIcon {
          required property var modelData
          width: parent.cellSize
          height: parent.cellSize
          decodeSize: Math.max(16, Math.round(parent.cellSize * 2))
          source: root.dock ? root.dock.iconForKey(String(modelData)) : ""
        }
      }
    }

    // Lazy GPU vector fallback glyph (loaded only when folder has no apps).
    Loader {
      active: root.previewApps.length === 0
      anchors.centerIn: parent
      width: Math.round(root.iconSize * 0.56)
      height: Math.round(root.iconSize * 0.56)
      sourceComponent: emptyFolderIconComp
    }
  }

  // Focused member app window title text inside expanded pill.
  PlainText {
    id: titleLabel
    visible: root.titlePillActive && root.displayedPillExtra > 12
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: iconWrap.right
    anchors.leftMargin: 7
    anchors.right: parent.right
    anchors.rightMargin: 9
    elide: Text.ElideRight
    maximumLineCount: 1
    text: root.focusedTitle
    color: Commons.Color.foreground
    font.pixelSize: Style.font.caption
    font.bold: true
    opacity: root.titlePillActive ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
  }

  // Running / focused indicator dot or pill when any app inside this folder is running.
  Rectangle {
    visible: root.running && !root.titlePillActive
    readonly property bool pillShape: root.indicatorStyle === "pill" && root.focused
    color: root.focused
      ? root.indicatorColor
      : Util.alpha(Commons.Color.foreground, 0.72)

    width: root.vertical
      ? (pillShape ? 3 : 4)
      : (pillShape ? Math.max(12, Math.round(root.iconSize * 0.36)) : 4)
    height: root.vertical
      ? (pillShape ? Math.max(12, Math.round(root.iconSize * 0.36)) : 4)
      : (pillShape ? 3 : 4)
    radius: Math.min(width, height) / 2

    x: root.vertical
      ? (root.dockWindow && root.dockWindow.position === "right" ? root.width - width + 2 : -2)
      : Math.round((root.width - width) / 2)
    y: root.vertical
      ? Math.round((root.height - height) / 2)
      : (root.dockWindow && root.dockWindow.position === "top" ? -2 : root.height - height + 2)

    Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root._isLifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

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
        if (root.dockWindow && root.itemData) root.dockWindow.openFolderMenu(root.itemData, root)
        return
      }
      if (root.dockWindow) {
        root.dockWindow.closeMenu()
        root.dockWindow.openFolderForSlot(root.folderId, root, false)
      }
    }
  }
}
