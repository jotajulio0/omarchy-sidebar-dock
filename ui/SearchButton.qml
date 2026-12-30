import QtQuick
import qs.Commons
import qs.Commons as Commons

// App search trigger supporting three Omarchy-themed icon styles:
//   - "search": minimal two-tone vector magnifying glass (matches TrashSlot)
//   - "omarchy": native Omarchy top-bar logo glyph ("\ue900", font "omarchy")
//   - "grid": Windows 11-inspired 2x2 shaded pane grid tinted from theme tokens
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
  property string iconStyle: "search"

  readonly property bool hovered: mouse.containsMouse

  // Live theme colors matching TrashSlot.qml (zero hardcoded hex values).
  readonly property color ringColor: Commons.Color.accent
  readonly property color lensFillColor: Util.alpha(Commons.Color.background, 0.36)
  readonly property color glintColor: Util.alpha(Commons.Color.foreground, 0.72)
  readonly property color handleColor: Qt.tint(Commons.Color.foreground, Util.alpha(Commons.Color.accent, 0.35))

  readonly property color gridTopLeft: Commons.Color.accent
  readonly property color gridTopRight: Qt.tint(Commons.Color.accent, Util.alpha(Commons.Color.foreground, 0.22))
  readonly property color gridBottomLeft: Util.alpha(Commons.Color.accent, 0.78)
  readonly property color gridBottomRight: Util.alpha(Qt.tint(Commons.Color.accent, Util.alpha(Commons.Color.background, 0.18)), 0.66)

  implicitWidth: baseSlot
  implicitHeight: baseSlot
  z: hovered ? 2 : 0

  // Subtle hover pill matching TrashSlot chrome.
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

  // Option 1: Crisp DPI-aware vector magnifying glass.
  Item {
    id: searchIconBox
    visible: root.iconStyle === "search"
    anchors.centerIn: parent
    width: root.iconSize
    height: root.iconSize
    rotation: root.hovered ? -8 : 0

    Behavior on rotation {
      enabled: !Style.reduceMotion
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
    }

    Canvas {
      anchors.fill: parent
      renderStrategy: Canvas.Cooperative
      antialiasing: true

      property color ringCol: root.ringColor
      property color fillCol: root.lensFillColor
      property color glintCol: root.glintColor
      property color handleCol: root.handleColor
      property real scaleFactor: root.iconSize / 32.0

      onRingColChanged: requestPaint()
      onFillColChanged: requestPaint()
      onGlintColChanged: requestPaint()
      onHandleColChanged: requestPaint()
      onScaleFactorChanged: requestPaint()
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var k = root.iconSize / 32.0

        // Rounded diagonal handle (two-tone foreground/accent tint).
        ctx.save()
        ctx.strokeStyle = root.handleColor
        ctx.lineWidth = 3.4 * k
        ctx.lineCap = "round"
        ctx.beginPath()
        ctx.moveTo(19.6 * k, 19.6 * k)
        ctx.lineTo(25.6 * k, 25.6 * k)
        ctx.stroke()
        ctx.restore()

        // Inner glass lens fill.
        ctx.fillStyle = root.lensFillColor
        ctx.beginPath()
        ctx.arc(13.8 * k, 13.8 * k, 6.2 * k, 0, Math.PI * 2)
        ctx.fill()

        // Outer lens ring in theme accent.
        ctx.strokeStyle = root.ringColor
        ctx.lineWidth = 2.8 * k
        ctx.beginPath()
        ctx.arc(13.8 * k, 13.8 * k, 7.2 * k, 0, Math.PI * 2)
        ctx.stroke()

        // Subtle glass glint arc.
        ctx.save()
        ctx.strokeStyle = root.glintColor
        ctx.lineWidth = 1.6 * k
        ctx.lineCap = "round"
        ctx.beginPath()
        ctx.arc(13.8 * k, 13.8 * k, 4.3 * k, Math.PI * 1.12, Math.PI * 1.48)
        ctx.stroke()
        ctx.restore()
      }
    }
  }

  // Option 2: Native Omarchy top-bar logo glyph (follows active theme live).
  PlainText {
    id: omarchyLogo
    visible: root.iconStyle === "omarchy"
    anchors.centerIn: parent
    text: "\ue900"
    font.family: "omarchy"
    font.pixelSize: Math.round(root.iconSize * 0.64)
    color: root.hovered ? Commons.Color.accent : Commons.Color.foreground
    scale: root.hovered ? 1.06 : 1.0

    Behavior on color { ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }
    Behavior on scale {
      enabled: !Style.reduceMotion
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
    }
  }

  // Option 3: Windows 11-inspired 2x2 shaded pane grid tinted from Omarchy theme.
  Item {
    id: gridIconBox
    visible: root.iconStyle === "grid"
    anchors.centerIn: parent
    readonly property int gridSize: Math.max(14, Math.round(root.iconSize * 0.62))
    readonly property int paneGap: Math.max(2, Math.round(root.iconSize * 0.06))
    readonly property int paneSize: Math.max(6, Math.floor((gridSize - paneGap) / 2))
    readonly property int paneRadius: Style.cornerRadius > 0
      ? Math.min(3, Math.max(1, Math.round(Style.cornerRadius * 0.35)))
      : 0

    width: paneSize * 2 + paneGap
    height: paneSize * 2 + paneGap
    scale: root.hovered ? 1.06 : 1.0

    Behavior on scale {
      enabled: !Style.reduceMotion
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
    }

    Grid {
      anchors.fill: parent
      columns: 2
      spacing: gridIconBox.paneGap

      Rectangle {
        width: gridIconBox.paneSize
        height: gridIconBox.paneSize
        radius: gridIconBox.paneRadius
        color: root.gridTopLeft
      }
      Rectangle {
        width: gridIconBox.paneSize
        height: gridIconBox.paneSize
        radius: gridIconBox.paneRadius
        color: root.gridTopRight
      }
      Rectangle {
        width: gridIconBox.paneSize
        height: gridIconBox.paneSize
        radius: gridIconBox.paneRadius
        color: root.gridBottomLeft
      }
      Rectangle {
        width: gridIconBox.paneSize
        height: gridIconBox.paneSize
        radius: gridIconBox.paneRadius
        color: root.gridBottomRight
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
        if (root.dockWindow) root.dockWindow.openDockMenu(root)
        return
      }
      if (root.dockWindow) root.dockWindow.closeMenu()
      if (root.dock) root.dock.triggerSearch(root.dockWindow && root.dockWindow.screen ? String(root.dockWindow.screen.name) : "")
    }
  }
}
