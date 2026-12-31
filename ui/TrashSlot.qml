import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons

// Functional XDG Trash slot with a flat, Omarchy-themed geometric vector icon
// inspired by the macOS-style minimal trash can. Does not participate in dock
// magnification so it remains visually anchored at the end of the island.
Item {
  id: root

  property var dock: null
  property var dockWindow: null
  property bool vertical: false
  property int iconSize: 38
  property int baseSlot: 42

  readonly property var trash: dock ? dock.trash : null
  readonly property bool isEmpty: !trash || trash.isEmpty
  readonly property int itemCount: trash ? trash.itemCount : 0
  readonly property bool hovered: mouse.containsMouse
  readonly property string tooltipText: {
    if (!dock) return ""
    if (isEmpty) return dock.tr("trash.empty")
    return dock.trn("trash.items", itemCount).arg(Commons.I18n.formatNumber(itemCount))
  }

  // Live theme colors (no hardcoded hex values).
  readonly property color binColor: isEmpty
    ? Util.alpha(Commons.Color.accent, 0.72)
    : Commons.Color.accent
  readonly property color stripeColor: Util.alpha(Commons.Color.background, 0.42)
  readonly property color paperColor: Util.alpha(Commons.Color.foreground, 0.92)
  readonly property color lidColor: Qt.tint(Commons.Color.foreground, Util.alpha(Commons.Color.accent, 0.35))

  implicitWidth: baseSlot
  implicitHeight: baseSlot
  z: hovered ? 2 : 0

  // Subtle hover pill matching the search button chrome.
  Rectangle {
    anchors.centerIn: parent
    width: root.iconSize + 2
    height: root.iconSize + 2
    radius: Style.cornerRadius > 0
      ? Math.min(Math.round(width * 0.28), Style.cornerRadius)
      : Math.round(width * 0.20)
    color: mouse.pressed
      ? Util.alpha(Commons.Color.foreground, 0.16)
      : (root.hovered ? Util.alpha(Commons.Color.foreground, 0.08) : "transparent")
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  }

  // Crisp DPI-aware vector trash can (separate bin + animated lid).
  Item {
    id: iconBox
    anchors.centerIn: parent
    width: root.iconSize
    height: root.iconSize

    readonly property real s: root.iconSize / 32.0

    // Peeking crumpled paper sheets + rounded trapezoid bin body in a single GPU Shape.
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      asynchronous: false

      ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillColor: root.isEmpty ? "transparent" : root.paperColor

        startX: 9.2 * iconBox.s
        startY: 12.6 * iconBox.s
        PathLine { x: 10.8 * iconBox.s; y: 8.8 * iconBox.s }
        PathLine { x: 15.6 * iconBox.s; y: 10.0 * iconBox.s }
        PathLine { x: 14.8 * iconBox.s; y: 12.8 * iconBox.s }
        PathLine { x: 9.2 * iconBox.s; y: 12.6 * iconBox.s }
      }

      ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillColor: root.isEmpty ? "transparent" : Qt.rgba(root.paperColor.r, root.paperColor.g, root.paperColor.b, root.paperColor.a * 0.85)

        startX: 15.2 * iconBox.s
        startY: 12.6 * iconBox.s
        PathLine { x: 17.8 * iconBox.s; y: 9.2 * iconBox.s }
        PathLine { x: 22.6 * iconBox.s; y: 11.4 * iconBox.s }
        PathLine { x: 21.6 * iconBox.s; y: 12.8 * iconBox.s }
        PathLine { x: 15.2 * iconBox.s; y: 12.6 * iconBox.s }
      }

      ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillColor: root.binColor

        startX: 7.4 * iconBox.s
        startY: 12.2 * iconBox.s
        PathLine { x: 24.6 * iconBox.s; y: 12.2 * iconBox.s }
        PathQuad {
          controlX: 25.6 * iconBox.s
          controlY: 12.2 * iconBox.s
          x: 25.4 * iconBox.s
          y: 13.3 * iconBox.s
        }
        PathLine { x: 23.5 * iconBox.s; y: 26.6 * iconBox.s }
        PathQuad {
          controlX: 23.2 * iconBox.s
          controlY: 28.4 * iconBox.s
          x: 21.4 * iconBox.s
          y: 28.4 * iconBox.s
        }
        PathLine { x: 10.6 * iconBox.s; y: 28.4 * iconBox.s }
        PathQuad {
          controlX: 8.8 * iconBox.s
          controlY: 28.4 * iconBox.s
          x: 8.5 * iconBox.s
          y: 26.6 * iconBox.s
        }
        PathLine { x: 6.6 * iconBox.s; y: 13.3 * iconBox.s }
        PathQuad {
          controlX: 6.4 * iconBox.s
          controlY: 12.2 * iconBox.s
          x: 7.4 * iconBox.s
          y: 12.2 * iconBox.s
        }
      }
    }

    // Three recessed vertical stripes.
    Rectangle {
      x: 11.1 * iconBox.s
      y: 14.8 * iconBox.s
      width: 2.0 * iconBox.s
      height: 10.6 * iconBox.s
      radius: 1.0 * iconBox.s
      color: root.stripeColor
      antialiasing: true
    }
    Rectangle {
      x: 15.0 * iconBox.s
      y: 14.8 * iconBox.s
      width: 2.0 * iconBox.s
      height: 10.6 * iconBox.s
      radius: 1.0 * iconBox.s
      color: root.stripeColor
      antialiasing: true
    }
    Rectangle {
      x: 18.9 * iconBox.s
      y: 14.8 * iconBox.s
      width: 2.0 * iconBox.s
      height: 10.6 * iconBox.s
      radius: 1.0 * iconBox.s
      color: root.stripeColor
      antialiasing: true
    }

    // Animated lid + handle (pivots smoothly from left edge when full/hovered).
    Item {
      id: lidPivot
      width: parent.width
      height: parent.height
      transformOrigin: Item.Center
      x: 0
      y: root.isEmpty ? 0 : -1.2 * iconBox.s
      rotation: root.isEmpty ? (root.hovered ? 5 : 0) : (root.hovered ? 14 : 10)

      Behavior on rotation {
        enabled: !Style.reduceMotion
        NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
      }
      Behavior on y {
        enabled: !Style.reduceMotion
        NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
      }

      // Top handle arch.
      Rectangle {
        x: 12.2 * iconBox.s
        y: 4.4 * iconBox.s
        width: 7.6 * iconBox.s
        height: 3.6 * iconBox.s
        radius: 1.4 * iconBox.s
        color: root.lidColor
        antialiasing: true
      }

      // Wide rounded lid bar.
      Rectangle {
        x: 5.2 * iconBox.s
        y: 7.4 * iconBox.s
        width: 21.6 * iconBox.s
        height: 3.2 * iconBox.s
        radius: 1.6 * iconBox.s
        color: root.lidColor
        antialiasing: true
      }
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
