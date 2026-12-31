import QtQuick
import QtQuick.Shapes
import qs.Commons as Commons

// GPU-rendered stacked-layers vector glyph (CurveRenderer) replacing 2D Canvas
// fallback icons in FolderSlot and FolderPopup.
Shape {
  id: root

  property color strokeColor: Commons.Color.foreground
  property real strokeWidthRatio: 0.09
  property real minStrokeWidth: 1.4

  readonly property real lineW: Math.max(minStrokeWidth, width * strokeWidthRatio)

  preferredRendererType: Shape.CurveRenderer
  asynchronous: false

  // Top diamond.
  ShapePath {
    fillColor: "transparent"
    strokeColor: root.strokeColor
    strokeWidth: root.lineW
    joinStyle: ShapePath.RoundJoin
    capStyle: ShapePath.RoundCap

    startX: root.width * 0.5
    startY: root.height * 0.14
    PathLine { x: root.width * 0.88; y: root.height * 0.34 }
    PathLine { x: root.width * 0.5; y: root.height * 0.54 }
    PathLine { x: root.width * 0.12; y: root.height * 0.34 }
    PathLine { x: root.width * 0.5; y: root.height * 0.14 }
  }

  // Middle chevron.
  ShapePath {
    fillColor: "transparent"
    strokeColor: root.strokeColor
    strokeWidth: root.lineW
    joinStyle: ShapePath.RoundJoin
    capStyle: ShapePath.RoundCap

    startX: root.width * 0.14
    startY: root.height * 0.56
    PathLine { x: root.width * 0.5; y: root.height * 0.74 }
    PathLine { x: root.width * 0.86; y: root.height * 0.56 }
  }

  // Bottom chevron.
  ShapePath {
    fillColor: "transparent"
    strokeColor: root.strokeColor
    strokeWidth: root.lineW
    joinStyle: ShapePath.RoundJoin
    capStyle: ShapePath.RoundCap

    startX: root.width * 0.14
    startY: root.height * 0.73
    PathLine { x: root.width * 0.5; y: root.height * 0.91 }
    PathLine { x: root.width * 0.86; y: root.height * 0.73 }
  }
}
