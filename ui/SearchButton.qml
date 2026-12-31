import QtQuick
import QtQuick.Shapes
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

  // Lazy-loaded icon style so only the active variant stays in memory.
  Loader {
    id: iconLoader
    anchors.centerIn: parent
    sourceComponent: root.iconStyle === "omarchy"
      ? omarchyIconComp
      : (root.iconStyle === "grid" ? gridIconComp : searchIconComp)
  }

  // Option 1: Crisp GPU-rendered vector magnifying glass.
  Component {
    id: searchIconComp

    Item {
      id: searchIconBox
      implicitWidth: root.iconSize
      implicitHeight: root.iconSize
      width: root.iconSize
      height: root.iconSize
      readonly property real k: root.iconSize / 32.0
      rotation: root.hovered ? -8 : 0

      Behavior on rotation {
        enabled: !Style.reduceMotion
        NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
      }

      // Layer 1: Rounded diagonal handle.
      Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        asynchronous: false

        ShapePath {
          fillColor: "transparent"
          strokeColor: root.handleColor
          strokeWidth: 3.4 * searchIconBox.k
          capStyle: ShapePath.RoundCap

          startX: 19.6 * searchIconBox.k
          startY: 19.6 * searchIconBox.k
          PathLine {
            x: 25.6 * searchIconBox.k
            y: 25.6 * searchIconBox.k
          }
        }
      }

      // Layer 2: Inner glass lens fill.
      Rectangle {
        x: 7.6 * searchIconBox.k
        y: 7.6 * searchIconBox.k
        width: 12.4 * searchIconBox.k
        height: 12.4 * searchIconBox.k
        radius: width / 2
        color: root.lensFillColor
        antialiasing: true
      }

      // Layer 3: Outer lens ring in theme accent.
      Rectangle {
        x: 5.2 * searchIconBox.k
        y: 5.2 * searchIconBox.k
        width: 17.2 * searchIconBox.k
        height: 17.2 * searchIconBox.k
        radius: width / 2
        color: "transparent"
        border.width: 2.8 * searchIconBox.k
        border.color: root.ringColor
        antialiasing: true
      }

      // Layer 4: Subtle glass glint arc.
      Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        asynchronous: false

        ShapePath {
          fillColor: "transparent"
          strokeColor: root.glintColor
          strokeWidth: 1.6 * searchIconBox.k
          capStyle: ShapePath.RoundCap

          PathAngleArc {
            centerX: 13.8 * searchIconBox.k
            centerY: 13.8 * searchIconBox.k
            radiusX: 4.3 * searchIconBox.k
            radiusY: 4.3 * searchIconBox.k
            startAngle: 201.6
            sweepAngle: 64.8
            moveToStart: true
          }
        }
      }
    }
  }

  // Option 2: Native Omarchy top-bar logo glyph (follows active theme live).
  Component {
    id: omarchyIconComp

    PlainText {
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
  }

  // Option 3: Windows 11-inspired 2x2 shaded pane grid tinted from Omarchy theme.
  Component {
    id: gridIconComp

    Item {
      id: gridIconBox
      readonly property int gridSize: Math.max(14, Math.round(root.iconSize * 0.62))
      readonly property int paneGap: Math.max(2, Math.round(root.iconSize * 0.06))
      readonly property int paneSize: Math.max(6, Math.floor((gridSize - paneGap) / 2))
      readonly property int paneRadius: Style.cornerRadius > 0
        ? Math.min(3, Math.max(1, Math.round(Style.cornerRadius * 0.35)))
        : 0

      implicitWidth: paneSize * 2 + paneGap
      implicitHeight: paneSize * 2 + paneGap
      width: implicitWidth
      height: implicitHeight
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
