import QtQuick
import qs.Commons
import qs.Commons as Commons

// Functional XDG Trash slot at the end of the dock. Participates in macOS
// magnification, displays full/empty icon state, opens Trash on left click,
// and exposes Open / Empty Trash (2-step confirmed) on right click.
Item {
  id: root

  property var dock: null
  property var dockWindow: null
  property bool vertical: false
  property int iconSize: 38
  property int baseSlot: 42
  property real targetScale: 1.0
  property int popOrigin: Item.Bottom

  readonly property var trash: dock ? dock.trash : null
  readonly property bool isEmpty: !trash || trash.isEmpty
  readonly property int itemCount: trash ? trash.itemCount : 0
  readonly property string iconUrl: dock ? dock.trashIconSource(isEmpty) : ""
  readonly property bool hovered: mouse.containsMouse
  readonly property string tooltipText: {
    if (!dock) return ""
    if (isEmpty) return dock.tr("trash.empty")
    return dock.trn("trash.items", itemCount).arg(Commons.I18n.formatNumber(itemCount))
  }

  property real displayScale: targetScale
  Behavior on displayScale {
    enabled: !Style.reduceMotion
    NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic }
  }

  readonly property real extraAxis: (displayScale - 1.0) * iconSize * 0.52
  implicitWidth: vertical ? baseSlot : baseSlot + extraAxis
  implicitHeight: vertical ? baseSlot + extraAxis : baseSlot
  z: hovered ? 4 : Math.round((displayScale - 1.0) * 10)

  Item {
    anchors.centerIn: parent
    width: root.iconSize
    height: root.iconSize
    scale: root.displayScale
    transformOrigin: root.popOrigin

    AppIcon {
      anchors.fill: parent
      visible: root.iconUrl.length > 0
      decodeSize: Math.round(root.iconSize * 2)
      source: root.iconUrl
    }

    PlainText {
      anchors.centerIn: parent
      visible: root.iconUrl.length === 0
      text: root.isEmpty ? "󰩺" : "󰩹"
      color: Commons.Color.foreground
      font.pixelSize: Math.max(16, Math.round(root.iconSize * 0.65))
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
        if (root.dockWindow) root.dockWindow.openTrashMenu(root)
        return
      }
      if (root.dockWindow) root.dockWindow.closeMenu()
      if (root.trash) root.trash.openTrash()
    }
  }
}
