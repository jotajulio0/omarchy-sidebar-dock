import QtQuick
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

    // Peeking paper sheets + trapezoid bin body + 3 recessed vertical stripes.
    Canvas {
      id: binCanvas
      anchors.fill: parent
      renderStrategy: Canvas.Cooperative
      antialiasing: true

      property color fillCol: root.binColor
      property color stripeCol: root.stripeColor
      property color paperCol: root.paperColor
      property bool empty: root.isEmpty
      property real scaleFactor: iconBox.s

      onFillColChanged: requestPaint()
      onStripeColChanged: requestPaint()
      onPaperColChanged: requestPaint()
      onEmptyChanged: requestPaint()
      onScaleFactorChanged: requestPaint()
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var k = iconBox.s

        function roundedRect(x, y, w, h, r) {
          var rr = Math.min(r, w / 2, h / 2)
          ctx.beginPath()
          ctx.moveTo(x + rr, y)
          ctx.lineTo(x + w - rr, y)
          ctx.quadraticCurveTo(x + w, y, x + w, y + rr)
          ctx.lineTo(x + w, y + h - rr)
          ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h)
          ctx.lineTo(x + rr, y + h)
          ctx.quadraticCurveTo(x, y + h, x, y + h - rr)
          ctx.lineTo(x, y + rr)
          ctx.quadraticCurveTo(x, y, x + rr, y)
          ctx.closePath()
        }

        // Peeking crumpled paper sheets when trash contains items.
        if (!root.isEmpty) {
          ctx.save()
          ctx.fillStyle = root.paperColor
          ctx.beginPath()
          ctx.moveTo(9.2 * k, 12.6 * k)
          ctx.lineTo(10.8 * k, 8.8 * k)
          ctx.lineTo(15.6 * k, 10.0 * k)
          ctx.lineTo(14.8 * k, 12.8 * k)
          ctx.closePath()
          ctx.fill()

          ctx.globalAlpha = 0.85
          ctx.beginPath()
          ctx.moveTo(15.2 * k, 12.6 * k)
          ctx.lineTo(17.8 * k, 9.2 * k)
          ctx.lineTo(22.6 * k, 11.4 * k)
          ctx.lineTo(21.6 * k, 12.8 * k)
          ctx.closePath()
          ctx.fill()
          ctx.restore()
        }

        // Rounded trapezoid bin body.
        ctx.fillStyle = root.binColor
        ctx.beginPath()
        ctx.moveTo(7.4 * k, 12.2 * k)
        ctx.lineTo(24.6 * k, 12.2 * k)
        ctx.quadraticCurveTo(25.6 * k, 12.2 * k, 25.4 * k, 13.3 * k)
        ctx.lineTo(23.5 * k, 26.6 * k)
        ctx.quadraticCurveTo(23.2 * k, 28.4 * k, 21.4 * k, 28.4 * k)
        ctx.lineTo(10.6 * k, 28.4 * k)
        ctx.quadraticCurveTo(8.8 * k, 28.4 * k, 8.5 * k, 26.6 * k)
        ctx.lineTo(6.6 * k, 13.3 * k)
        ctx.quadraticCurveTo(6.4 * k, 12.2 * k, 7.4 * k, 12.2 * k)
        ctx.closePath()
        ctx.fill()

        // Three recessed vertical stripes.
        ctx.fillStyle = root.stripeColor
        var stripeW = 2.0 * k
        var stripeH = 10.6 * k
        var stripeY = 14.8 * k
        var stripeR = 1.0 * k

        roundedRect(11.1 * k, stripeY, stripeW, stripeH, stripeR)
        ctx.fill()
        roundedRect(15.0 * k, stripeY, stripeW, stripeH, stripeR)
        ctx.fill()
        roundedRect(18.9 * k, stripeY, stripeW, stripeH, stripeR)
        ctx.fill()
      }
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

      Canvas {
        id: lidCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        property color lidCol: root.lidColor
        property real scaleFactor: iconBox.s

        onLidColChanged: requestPaint()
        onScaleFactorChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
          var ctx = getContext("2d")
          ctx.reset()
          var k = iconBox.s

          function roundedRect(x, y, w, h, r) {
            var rr = Math.min(r, w / 2, h / 2)
            ctx.beginPath()
            ctx.moveTo(x + rr, y)
            ctx.lineTo(x + w - rr, y)
            ctx.quadraticCurveTo(x + w, y, x + w, y + rr)
            ctx.lineTo(x + w, y + h - rr)
            ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h)
            ctx.lineTo(x + rr, y + h)
            ctx.quadraticCurveTo(x, y + h, x, y + h - rr)
            ctx.lineTo(x, y + rr)
            ctx.quadraticCurveTo(x, y, x + rr, y)
            ctx.closePath()
          }

          ctx.fillStyle = root.lidColor
          // Top handle arch.
          roundedRect(12.2 * k, 4.4 * k, 7.6 * k, 3.6 * k, 1.4 * k)
          ctx.fill()
          // Wide rounded lid bar.
          roundedRect(5.2 * k, 7.4 * k, 21.6 * k, 3.2 * k, 1.6 * k)
          ctx.fill()
        }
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
