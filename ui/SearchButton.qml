import QtQuick
import qs.Commons
import qs.Commons as Commons

// App search trigger button styled to match the floating island.
// Excluded from magnification so it stays anchored at the start of the dock.
Item {
  id: root

  property var dock: null
  property var dockWindow: null
  property bool vertical: false
  property int iconSize: 38
  property int baseSlot: 42
  property real cornerRadius: 0
  property string tooltipText: ""

  readonly property bool hovered: mouse.containsMouse

  implicitWidth: baseSlot
  implicitHeight: baseSlot
  z: hovered ? 2 : 0

  Rectangle {
    id: visual
    anchors.centerIn: parent
    width: root.iconSize
    height: root.iconSize
    radius: Math.min(
      root.iconSize / 2,
      Math.max(
        Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Math.round(root.iconSize * 0.28)) : 0,
        root.cornerRadius > 0 ? Math.round(root.iconSize * 0.24) : 0
      )
    )
    color: mouse.pressed
      ? Util.alpha(Commons.Color.foreground, 0.20)
      : (root.hovered ? Util.alpha(Commons.Color.foreground, 0.14) : Util.alpha(Commons.Color.foreground, 0.08))
    border.width: 1
    border.color: root.hovered ? Util.alpha(Commons.Color.accent, 0.45) : Util.alpha(Commons.Color.foreground, 0.10)

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    PlainText {
      anchors.centerIn: parent
      text: "󰍉"
      color: root.hovered ? Commons.Color.accent : Commons.Color.foreground
      font.pixelSize: Math.max(14, Math.round(root.iconSize * 0.48))
      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onEntered: if (root.dockWindow) root.dockWindow.showTooltip(root, root.tooltipText)
    onExited: if (root.dockWindow) root.dockWindow.hideTooltip(root)
    onClicked: function(event) {
      if (root.dockWindow) root.dockWindow.hideTooltip(root)
      if (event.button === Qt.RightButton) {
        if (root.dockWindow) root.dockWindow.openDockMenu(root)
        return
      }
      if (root.dockWindow) root.dockWindow.closeMenu()
      if (root.dock) root.dock.triggerSearch(root.dockWindow && root.dockWindow.screen ? String(root.dockWindow.screen.name) : "")
    }
  }
}
