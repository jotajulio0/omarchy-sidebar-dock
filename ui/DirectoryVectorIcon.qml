import QtQuick
import qs.Commons
import qs.Commons as Commons

// Flat, Omarchy-themed geometric vector folder icon inspired by Omarchy's Files
// icon and aligned with TrashSlot.qml and SearchButton.qml (zero hardcoded hex).
Item {
  id: root

  property int size: 38
  property string badgeKind: "folder"
  property bool peeking: false

  readonly property real scaleFactor: size / 32.0

  // Live theme colors matching TrashSlot.qml and SearchButton.qml.
  readonly property color backTabColor: Qt.tint(Commons.Color.foreground, Util.alpha(Commons.Color.accent, 0.40))
  readonly property color paperColor: Util.alpha(Commons.Color.foreground, 0.92)
  readonly property color stripeColor: Util.alpha(Commons.Color.background, 0.42)
  readonly property color frontColor: Commons.Color.accent
  readonly property color rimColor: Util.alpha(Commons.Color.foreground, 0.22)

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size

  // Layer 1: Back plate with rounded top-left folder tab.
  Canvas {
    id: backCanvas
    anchors.fill: parent
    renderStrategy: Canvas.Cooperative
    antialiasing: true

    property color tabCol: root.backTabColor
    property real k: root.scaleFactor

    onTabColChanged: requestPaint()
    onKChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      var s = root.scaleFactor

      ctx.fillStyle = root.backTabColor
      ctx.beginPath()
      ctx.moveTo(4.0 * s, 7.6 * s)
      ctx.quadraticCurveTo(4.0 * s, 5.4 * s, 6.2 * s, 5.4 * s)
      ctx.lineTo(11.6 * s, 5.4 * s)
      ctx.quadraticCurveTo(12.8 * s, 5.4 * s, 13.5 * s, 6.4 * s)
      ctx.lineTo(14.9 * s, 8.2 * s)
      ctx.lineTo(25.8 * s, 8.2 * s)
      ctx.quadraticCurveTo(28.0 * s, 8.2 * s, 28.0 * s, 10.4 * s)
      ctx.lineTo(28.0 * s, 24.4 * s)
      ctx.quadraticCurveTo(28.0 * s, 26.8 * s, 25.6 * s, 26.8 * s)
      ctx.lineTo(6.4 * s, 26.8 * s)
      ctx.quadraticCurveTo(4.0 * s, 26.8 * s, 4.0 * s, 24.4 * s)
      ctx.closePath()
      ctx.fill()
    }
  }

  // Layer 2: Peeking document card with recessed lines (slides up on hover/open).
  Item {
    id: paperLayer
    width: parent.width
    height: parent.height
    x: 0
    y: root.peeking ? -1.8 * root.scaleFactor : 0

    Behavior on y {
      enabled: !Style.reduceMotion
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
    }

    Canvas {
      id: paperCanvas
      anchors.fill: parent
      renderStrategy: Canvas.Cooperative
      antialiasing: true

      property color fillCol: root.paperColor
      property color lineCol: root.stripeColor
      property real k: root.scaleFactor

      onFillColChanged: requestPaint()
      onLineColChanged: requestPaint()
      onKChanged: requestPaint()
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var s = root.scaleFactor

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

        // Crisp peeking document sheet echoing Omarchy's Files icon.
        ctx.fillStyle = root.paperColor
        roundedRect(7.0 * s, 9.6 * s, 18.0 * s, 9.6 * s, 1.8 * s)
        ctx.fill()

        // Two subtle recessed horizontal lines.
        ctx.fillStyle = root.stripeColor
        roundedRect(9.2 * s, 11.7 * s, 8.2 * s, 1.35 * s, 0.68 * s)
        ctx.fill()
        roundedRect(9.2 * s, 14.0 * s, 11.6 * s, 1.35 * s, 0.68 * s)
        ctx.fill()
      }
    }
  }

  // Layer 3: Front rounded folder pocket + Files pill bar + optional contextual emblem.
  Canvas {
    id: frontCanvas
    anchors.fill: parent
    renderStrategy: Canvas.Cooperative
    antialiasing: true

    property color fillCol: root.frontColor
    property color rimCol: root.rimColor
    property color emblemCol: root.stripeColor
    property string kind: root.badgeKind
    property real k: root.scaleFactor

    onFillColChanged: requestPaint()
    onRimColChanged: requestPaint()
    onEmblemColChanged: requestPaint()
    onKindChanged: requestPaint()
    onKChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      var s = root.scaleFactor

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

      // Main front pocket body.
      ctx.fillStyle = root.frontColor
      roundedRect(3.6 * s, 15.2 * s, 24.8 * s, 11.8 * s, 2.6 * s)
      ctx.fill()

      // Subtle top rim highlight.
      ctx.save()
      ctx.strokeStyle = root.rimColor
      ctx.lineWidth = Math.max(0.8, 0.9 * s)
      ctx.beginPath()
      ctx.moveTo(6.2 * s, 15.7 * s)
      ctx.lineTo(25.8 * s, 15.7 * s)
      ctx.stroke()
      ctx.restore()

      // Signature Omarchy Files bottom-left recessed pill bar.
      ctx.fillStyle = root.stripeColor
      roundedRect(6.4 * s, 23.2 * s, 6.2 * s, 1.5 * s, 0.75 * s)
      ctx.fill()

      // Subtle contextual emblem on the right/center side for recognized XDG dirs.
      var kind = String(root.badgeKind || "folder")
      if (kind === "folder") return

      ctx.save()
      ctx.strokeStyle = root.stripeColor
      ctx.fillStyle = root.stripeColor
      ctx.lineCap = "round"
      ctx.lineJoin = "round"

      if (kind === "downloads") {
        ctx.lineWidth = 1.65 * s
        // Down arrow
        ctx.beginPath()
        ctx.moveTo(21.4 * s, 17.6 * s)
        ctx.lineTo(21.4 * s, 22.0 * s)
        ctx.stroke()
        ctx.beginPath()
        ctx.moveTo(19.0 * s, 20.1 * s)
        ctx.lineTo(21.4 * s, 22.5 * s)
        ctx.lineTo(23.8 * s, 20.1 * s)
        ctx.stroke()
        // Tray bar
        roundedRect(18.2 * s, 23.8 * s, 6.4 * s, 1.3 * s, 0.65 * s)
        ctx.fill()
      } else if (kind === "documents") {
        // Mini document lines with dog-ear corner
        ctx.lineWidth = 1.35 * s
        ctx.beginPath()
        ctx.moveTo(18.6 * s, 17.6 * s)
        ctx.lineTo(22.2 * s, 17.6 * s)
        ctx.lineTo(24.0 * s, 19.4 * s)
        ctx.lineTo(24.0 * s, 24.4 * s)
        ctx.lineTo(18.6 * s, 24.4 * s)
        ctx.closePath()
        ctx.stroke()
        roundedRect(19.8 * s, 20.3 * s, 3.0 * s, 1.0 * s, 0.5 * s)
        ctx.fill()
        roundedRect(19.8 * s, 22.1 * s, 2.2 * s, 1.0 * s, 0.5 * s)
        ctx.fill()
      } else if (kind === "pictures") {
        // Sun circle + mountain ridge
        ctx.beginPath()
        ctx.arc(23.3 * s, 18.8 * s, 1.15 * s, 0, Math.PI * 2)
        ctx.fill()
        ctx.beginPath()
        ctx.moveTo(17.6 * s, 24.3 * s)
        ctx.lineTo(20.1 * s, 20.4 * s)
        ctx.lineTo(21.8 * s, 22.6 * s)
        ctx.lineTo(22.8 * s, 21.4 * s)
        ctx.lineTo(24.8 * s, 24.3 * s)
        ctx.closePath()
        ctx.fill()
      } else if (kind === "videos") {
        // Rounded play triangle
        ctx.beginPath()
        ctx.moveTo(19.4 * s, 18.0 * s)
        ctx.lineTo(24.2 * s, 21.0 * s)
        ctx.lineTo(19.4 * s, 24.0 * s)
        ctx.closePath()
        ctx.fill()
      } else if (kind === "music") {
        // Clean eighth note
        ctx.lineWidth = 1.45 * s
        ctx.beginPath()
        ctx.moveTo(20.4 * s, 23.0 * s)
        ctx.lineTo(20.4 * s, 18.3 * s)
        ctx.lineTo(23.8 * s, 17.5 * s)
        ctx.lineTo(23.8 * s, 22.3 * s)
        ctx.stroke()
        ctx.beginPath()
        ctx.arc(19.4 * s, 23.2 * s, 1.25 * s, 0, Math.PI * 2)
        ctx.fill()
        ctx.beginPath()
        ctx.arc(22.8 * s, 22.5 * s, 1.25 * s, 0, Math.PI * 2)
        ctx.fill()
      } else if (kind === "code") {
        // < > chevrons
        ctx.lineWidth = 1.55 * s
        ctx.beginPath()
        ctx.moveTo(20.2 * s, 18.9 * s)
        ctx.lineTo(18.0 * s, 21.1 * s)
        ctx.lineTo(20.2 * s, 23.3 * s)
        ctx.stroke()
        ctx.beginPath()
        ctx.moveTo(22.4 * s, 18.9 * s)
        ctx.lineTo(24.6 * s, 21.1 * s)
        ctx.lineTo(22.4 * s, 23.3 * s)
        ctx.stroke()
      } else if (kind === "home") {
        // House roof chevron + base walls
        ctx.lineWidth = 1.5 * s
        ctx.beginPath()
        ctx.moveTo(17.9 * s, 20.9 * s)
        ctx.lineTo(21.3 * s, 18.0 * s)
        ctx.lineTo(24.7 * s, 20.9 * s)
        ctx.stroke()
        ctx.beginPath()
        ctx.moveTo(19.1 * s, 20.8 * s)
        ctx.lineTo(19.1 * s, 24.0 * s)
        ctx.lineTo(23.5 * s, 24.0 * s)
        ctx.lineTo(23.5 * s, 20.8 * s)
        ctx.stroke()
      }
      ctx.restore()
    }
  }
}
