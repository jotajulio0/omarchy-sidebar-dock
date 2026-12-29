import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../model/DockModel.js" as DockModel

// One application slot in either the pinned or unpinned section of the dock.
// Supports macOS-style magnification, running/focused indicators, launch pulse,
// tooltips, context menus, and drag-and-drop reordering/pinning.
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
  property string indicatorStyle: "pill"
  property string indicatorColorMode: "accent"
  property bool dragActive: false

  readonly property var itemData: dock ? dock.itemFor(key) : null
  readonly property bool running: !!itemData && itemData.running
  readonly property bool focused: !!itemData && itemData.focused
  readonly property bool launching: !!dock && dock.isLaunching(key)
  readonly property string appName: dock ? dock.nameForKey(key) : key
  readonly property bool hovered: mouse.containsMouse && !dragActive

  property real displayScale: dragActive ? 1.0 : targetScale
  Behavior on displayScale {
    enabled: !Style.reduceMotion && !root.dragActive
    NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic }
  }

  readonly property real extraAxis: (displayScale - 1.0) * iconSize * 0.52
  readonly property real slotWidth: vertical ? baseSlot : baseSlot + extraAxis
  readonly property real slotHeight: vertical ? baseSlot + extraAxis : baseSlot

  property point _pressPoint
  property bool _dragged: false
  property bool _isLifted: false
  property real _dragDelta: 0
  property real _pulse: 1.0

  readonly property color indicatorColor: indicatorColorMode === "foreground"
    ? Commons.Color.foreground : Commons.Color.accent

  implicitWidth: slotWidth
  implicitHeight: slotHeight
  z: _isLifted ? 20 : (hovered ? 4 : Math.round((displayScale - 1.0) * 10))

  // App icon with magnification transform anchored at the dock edge.
  Item {
    id: iconWrap
    anchors.centerIn: parent
    width: root.iconSize
    height: root.iconSize
    scale: root._isLifted ? 1.12 : root.displayScale
    transformOrigin: root.popOrigin
    opacity: root._isLifted ? 0.85 : (root.launching ? root._pulse : 1.0)

    transform: Translate {
      x: root.vertical ? 0 : (root._isLifted ? root._dragDelta : 0)
      y: root.vertical ? (root._isLifted ? root._dragDelta : 0) : 0
    }

    AppIcon {
      anchors.fill: parent
      decodeSize: Math.round(root.iconSize * 2)
      source: root.dock ? root.dock.iconForKey(root.key) : ""
    }
  }

  // Running / focused indicator placed cleanly inside the island edge.
  Rectangle {
    id: indicator
    visible: root.running
    color: root.focused ? root.indicatorColor : Util.alpha(Commons.Color.foreground, 0.72)

    readonly property bool pillShape: root.indicatorStyle === "pill" && root.focused
    width: root.vertical
      ? (pillShape ? 3 : 4)
      : (pillShape ? Math.max(12, Math.round(root.iconSize * 0.36)) : 4)
    height: root.vertical
      ? (pillShape ? Math.max(12, Math.round(root.iconSize * 0.36)) : 4)
      : (pillShape ? 3 : 4)
    radius: Math.min(width, height) / 2

    anchors.horizontalCenter: root.vertical ? undefined : parent.horizontalCenter
    anchors.verticalCenter: root.vertical ? parent.verticalCenter : undefined
    anchors.bottom: (!root.vertical && root.dockWindow && root.dockWindow.position === "bottom") ? parent.bottom : undefined
    anchors.top: (!root.vertical && root.dockWindow && root.dockWindow.position === "top") ? parent.top : undefined
    anchors.left: (root.vertical && root.dockWindow && root.dockWindow.position === "left") ? parent.left : undefined
    anchors.right: (root.vertical && root.dockWindow && root.dockWindow.position === "right") ? parent.right : undefined
    anchors.bottomMargin: -2
    anchors.topMargin: -2
    anchors.leftMargin: -2
    anchors.rightMargin: -2

    Behavior on width { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
  }

  SequentialAnimation {
    running: root.launching && !Style.reduceMotion
    loops: Animation.Infinite
    onRunningChanged: if (!running) root._pulse = 1.0
    NumberAnimation { target: root; property: "_pulse"; from: 1.0; to: 0.62; duration: Style.duration(480); easing.type: Easing.InOutSine }
    NumberAnimation { target: root; property: "_pulse"; to: 1.0; duration: Style.duration(480); easing.type: Easing.InOutSine }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root._isLifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    onEntered: if (root.dockWindow && !root.dragActive) root.dockWindow.showTooltip(root, root.appName)
    onExited: if (root.dockWindow) root.dockWindow.hideTooltip(root)

    onPressed: function(event) {
      root._dragged = false
      root._dragDelta = 0
      if (event.button === Qt.LeftButton && root.dockWindow) {
        root._pressPoint = root.mapToItem(root.dockWindow.islandContent, event.x, event.y)
      }
    }

    onPositionChanged: function(event) {
      if (!(pressedButtons & Qt.LeftButton) || !root.dockWindow) return
      var pt = root.mapToItem(root.dockWindow.islandContent, event.x, event.y)
      var delta = root.vertical ? pt.y - root._pressPoint.y : pt.x - root._pressPoint.x
      if (!root._isLifted) {
        if (Math.abs(delta) < Style.space(6)) return
        root._dragged = true
        root._isLifted = true
        root.dockWindow.hideTooltip(root)
        root.dockWindow.closeMenu()
        root.dockWindow.beginAppDrag(root.key, root.isPinnedSection, root.index)
      }
      root._dragDelta = delta
      root.dockWindow.updateAppDrag(pt)
    }

    onReleased: function(event) {
      if (!root._isLifted) return
      var pt = root.dockWindow ? root.mapToItem(root.dockWindow.islandContent, event.x, event.y) : Qt.point(0, 0)
      root._isLifted = false
      root._dragDelta = 0
      if (root.dockWindow) root.dockWindow.finishAppDrag(pt)
    }

    onCanceled: {
      if (root._isLifted) {
        root._isLifted = false
        root._dragDelta = 0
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
        if (root.dockWindow && root.itemData) root.dockWindow.openAppMenu(root.itemData, root)
        return
      }
      if (root.dockWindow) root.dockWindow.closeMenu()
      if (!root.dock || !root.itemData) return
      if (event.button === Qt.MiddleButton) root.dock.launchKey(root.key)
      else root.dock.activateItem(root.itemData)
    }
  }
}
