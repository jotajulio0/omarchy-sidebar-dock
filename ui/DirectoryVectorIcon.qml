import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons

// 100% GPU-rendered vector folder icon (CurveRenderer + native QML gradients +
// SDF Material Design Nerd Font emblems). Inspired by Omarchy's Files icon and
// stays razor-sharp across fractional HiDPI and up to 3x dock magnification.
Item {
  id: root

  property int size: 38
  property string badgeKind: "folder"
  property bool peeking: false

  readonly property real s: size / 32.0

  // Live theme colors (zero hardcoded hex values).
  readonly property color backTopColor: Util.mix(Commons.Color.accent, Commons.Color.foreground, 0.36)
  readonly property color backBottomColor: Util.mix(Commons.Color.accent, Commons.Color.background, 0.16)
  readonly property color paperColor: Util.alpha(Commons.Color.foreground, 0.94)
  readonly property color paperLineColor: Util.alpha(Commons.Color.background, 0.38)
  readonly property color frontTopColor: Util.mix(Commons.Color.accent, Commons.Color.foreground, 0.14)
  readonly property color frontBottomColor: Commons.Color.accent
  readonly property color topRimColor: Util.alpha(Commons.Color.foreground, 0.30)
  readonly property color cavityShadowColor: Util.alpha(Commons.Color.background, 0.24)
  readonly property color contrastBase: Math.abs(Util.luminance(Commons.Color.background) - Util.luminance(Commons.Color.accent))
    >= Math.abs(Util.luminance(Commons.Color.foreground) - Util.luminance(Commons.Color.accent))
    ? Commons.Color.background
    : Commons.Color.foreground
  readonly property color emblemColor: Util.alpha(contrastBase, 0.62)

  readonly property string badgeGlyph: {
    switch (String(badgeKind || "folder")) {
      case "downloads": return "\u{F01DA}"
      case "documents": return "\u{F0219}"
      case "pictures":  return "\u{F02E9}"
      case "videos":    return "\u{F040A}"
      case "music":     return "\u{F0387}"
      case "code":      return "\u{F0174}"
      case "home":      return "\u{F02DC}"
      default:          return ""
    }
  }

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size

  // Layer 1: Back plate + curved top-left folder tab rendered analytically on GPU.
  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    asynchronous: false

    ShapePath {
      strokeWidth: 0
      strokeColor: "transparent"
      fillGradient: LinearGradient {
        x1: 0
        y1: 4.0 * root.s
        x2: 0
        y2: 28.5 * root.s
        GradientStop { position: 0.0; color: root.backTopColor }
        GradientStop { position: 1.0; color: root.backBottomColor }
      }

      startX: 5.1 * root.s
      startY: 4.0 * root.s
      PathLine { x: 11.4 * root.s; y: 4.0 * root.s }
      PathQuad {
        controlX: 12.9 * root.s
        controlY: 4.0 * root.s
        x: 13.8 * root.s
        y: 5.2 * root.s
      }
      PathLine { x: 15.0 * root.s; y: 6.7 * root.s }
      PathQuad {
        controlX: 15.6 * root.s
        controlY: 7.5 * root.s
        x: 16.7 * root.s
        y: 7.5 * root.s
      }
      PathLine { x: 26.8 * root.s; y: 7.5 * root.s }
      PathQuad {
        controlX: 29.5 * root.s
        controlY: 7.5 * root.s
        x: 29.5 * root.s
        y: 10.2 * root.s
      }
      PathLine { x: 29.5 * root.s; y: 25.3 * root.s }
      PathQuad {
        controlX: 29.5 * root.s
        controlY: 28.5 * root.s
        x: 26.3 * root.s
        y: 28.5 * root.s
      }
      PathLine { x: 5.7 * root.s; y: 28.5 * root.s }
      PathQuad {
        controlX: 2.5 * root.s
        controlY: 28.5 * root.s
        x: 2.5 * root.s
        y: 25.3 * root.s
      }
      PathLine { x: 2.5 * root.s; y: 6.6 * root.s }
      PathQuad {
        controlX: 2.5 * root.s
        controlY: 4.0 * root.s
        x: 5.1 * root.s
        y: 4.0 * root.s
      }
    }
  }

  // Layer 2: Peeking document card with crisp horizontal pill lines.
  Rectangle {
    x: 5.4 * root.s
    y: (root.peeking ? 7.4 : 9.0) * root.s
    width: 21.2 * root.s
    height: 11.2 * root.s
    radius: 2.2 * root.s
    color: root.paperColor
    antialiasing: true

    Behavior on y {
      enabled: !Style.reduceMotion
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
    }

    Rectangle {
      x: 2.6 * root.s
      y: 2.2 * root.s
      width: 9.2 * root.s
      height: 1.5 * root.s
      radius: height / 2
      color: root.paperLineColor
      antialiasing: true
    }

    Rectangle {
      x: 2.6 * root.s
      y: 4.8 * root.s
      width: 13.4 * root.s
      height: 1.5 * root.s
      radius: height / 2
      color: root.paperLineColor
      antialiasing: true
    }
  }

  // Layer 3: Subtle inner shadow band where the pocket overlaps the sheet.
  Rectangle {
    x: 3.4 * root.s
    y: 13.1 * root.s
    width: 25.2 * root.s
    height: 2.2 * root.s
    radius: 1.1 * root.s
    color: root.cavityShadowColor
    antialiasing: true
  }

  // Layer 4: Front rounded folder pocket with subtle theme gradient and emblem.
  Rectangle {
    x: 2.5 * root.s
    y: 13.6 * root.s
    width: 27.0 * root.s
    height: 14.9 * root.s
    radius: 3.2 * root.s
    antialiasing: true

    gradient: Gradient {
      GradientStop { position: 0.0; color: root.frontTopColor }
      GradientStop { position: 1.0; color: root.frontBottomColor }
    }

    // Specular top rim line.
    Rectangle {
      x: 2.8 * root.s
      y: 0.6 * root.s
      width: Math.max(0, parent.width - 5.6 * root.s)
      height: Math.max(1, 0.8 * root.s)
      radius: height / 2
      color: root.topRimColor
    }

    // Signature Omarchy Files bottom-left pill bar for generic folders.
    Rectangle {
      visible: root.badgeGlyph === ""
      x: 3.4 * root.s
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 2.6 * root.s
      width: 7.4 * root.s
      height: 1.7 * root.s
      radius: height / 2
      color: root.emblemColor
      antialiasing: true
    }

    // Crisp SDF Nerd Font emblem for recognized XDG directories.
    PlainText {
      visible: root.badgeGlyph !== ""
      anchors.centerIn: parent
      anchors.verticalCenterOffset: Math.round(0.35 * root.s)
      text: root.badgeGlyph
      color: root.emblemColor
      font.pixelSize: Math.max(8, Math.round(root.size * 0.36))
    }
  }
}
