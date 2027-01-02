import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "../model/ConfigModel.js" as ConfigModel
import "../model/DockModel.js" as DockModel

// Lazy-loaded macOS-style window preview popover shown while the pointer rests
// on a running app slot. Each window is captured as a single still frame (no
// live screencopy) with a close button; clicking a preview focuses that window.
// Destroying the popover releases its scene graph and capture buffers.
PanelWindow {
  id: win

  property var dock: null
  property var popupState: null
  property bool shown: false

  readonly property string itemKey: popupState ? String(popupState.itemKey || "") : ""
  readonly property var appItem: (dock && itemKey) ? dock.itemFor(itemKey) : null
  readonly property var previewCfg: dock ? dock.dockConfig.previews : ConfigModel.DEFAULTS.previews
  readonly property var previews: (appItem && previewCfg.enabled)
    ? DockModel.previewWindows(appItem.windows, previewCfg.maxWindows)
    : []
  readonly property string position: dock ? dock.dockConfig.position : "bottom"
  readonly property bool vertical: position === "left" || position === "right"
  readonly property var appearance: dock ? dock.dockConfig.appearance : ConfigModel.DEFAULTS.appearance
  readonly property string screenName: popupState ? String(popupState.screenName || "") : ""
  readonly property real anchorCoord: (popupState && popupState.anchorCoord >= 0)
    ? Number(popupState.anchorCoord)
    : (vertical ? height / 2 : width / 2)
  readonly property real dockEdgeOffset: (popupState && popupState.dockEdgeOffset >= 0)
    ? Number(popupState.dockEdgeOffset)
    : Style.space(64)

  readonly property int cardPad: Style.space(10)
  readonly property int thumbGap: Style.space(8)
  readonly property int maxCardWidth: Math.max(
    Style.space(240),
    Math.min(win.width - Style.space(24), Style.space(1120))
  )
  readonly property int thumbWidth: {
    var n = Math.max(1, previews.length)
    var avail = maxCardWidth - cardPad * 2 - (n - 1) * thumbGap
    return Math.max(Style.space(180), Math.min(Style.space(360), Math.floor(avail / n)))
  }
  readonly property int thumbHeight: Math.round(thumbWidth * 9 / 16)
  readonly property int thumbRadius: Math.max(0, Math.min(Style.space(10), Style.cornerRadius))
  readonly property color surfaceColor: {
    var mode = appearance.background
    if (mode === "opaque") return Commons.Color.popups.background
    if (mode === "none") return Util.alpha(Commons.Color.background, 0.55)
    return Util.alpha(Commons.Color.background, Math.max(0.5, appearance.opacity))
  }

  function tr(key) {
    return dock ? dock.tr(key) : key
  }

  function closePreview() {
    if (dock) dock.closeWindowPreview()
  }

  function activateWindow(modelData) {
    if (!dock || !modelData) return
    dock.bringForward(modelData)
    closePreview()
  }

  onPreviewsChanged: if (previews.length === 0) closePreview()

  Component.onCompleted: win.shown = true

  color: "transparent"
  visible: true
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  // Only the card accepts input; everything else stays click-through.
  mask: Region { item: card }

  Rectangle {
    id: card

    width: previewRow.implicitWidth + win.cardPad * 2
    height: previewRow.implicitHeight + win.cardPad * 2

    x: {
      if (win.position === "left") return Math.min(win.width - width - 12, win.dockEdgeOffset + 8)
      if (win.position === "right") return Math.max(12, win.width - win.dockEdgeOffset - width - 8)
      return Math.max(12, Math.min(win.width - width - 12, Math.round(win.anchorCoord - width / 2)))
    }
    y: {
      if (win.position === "top") return Math.min(win.height - height - 12, win.dockEdgeOffset + 8)
      if (win.position === "bottom") return Math.max(12, win.height - win.dockEdgeOffset - height - 8)
      return Math.max(12, Math.min(win.height - height - 12, Math.round(win.anchorCoord - height / 2)))
    }

    radius: Style.cornerRadius
    color: win.surfaceColor
    border.width: win.appearance.showBorder && win.appearance.background !== "none" ? 1 : 0
    border.color: Util.alpha(Commons.Color.foreground, 0.16)
    opacity: win.shown ? 1.0 : 0.0
    scale: win.shown ? 1.0 : 0.96
    transformOrigin: win.position === "top" ? Item.Top
      : win.position === "left" ? Item.Left
      : win.position === "right" ? Item.Right
      : Item.Bottom

    Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    HoverHandler {
      id: cardHover
      onHoveredChanged: if (win.dock) win.dock.setWindowPreviewHovered(hovered)
    }

    Row {
      id: previewRow
      x: win.cardPad
      y: win.cardPad
      spacing: win.thumbGap

      Repeater {
        model: win.previews

        delegate: Item {
          id: thumb
          required property var modelData
          required property int index

          readonly property bool captured: capture.hasContent

          width: win.thumbWidth
          height: win.thumbHeight

          // Rounded frame: a still capture scaled to cover, with the app icon
          // as the fallback for minimized windows that render no frame.
          Rectangle {
            id: frame
            anchors.fill: parent
            radius: win.thumbRadius
            color: Util.alpha(Commons.Color.foreground, 0.10)
            border.width: 1
            border.color: Util.alpha(Commons.Color.foreground, 0.14)
            clip: true

            Image {
              anchors.centerIn: parent
              width: Math.round(frame.width * 0.24)
              height: width
              sourceSize.width: 64
              sourceSize.height: 64
              asynchronous: true
              opacity: thumb.captured ? 0.0 : 0.6
              source: win.dock ? win.dock.iconForKey(win.itemKey) : ""
            }

            ScreencopyView {
              id: capture
              anchors.centerIn: parent
              captureSource: thumb.modelData.toplevel
              paintCursor: false
              visible: hasContent
              readonly property real srcW: sourceSize.width > 0 ? sourceSize.width : 16
              readonly property real srcH: sourceSize.height > 0 ? sourceSize.height : 9
              readonly property real cover: Math.max(frame.width / srcW, frame.height / srcH)
              width: Math.round(srcW * cover)
              height: Math.round(srcH * cover)
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: win.activateWindow(thumb.modelData)
          }

          // Close this window without leaving the dock.
          Rectangle {
            id: closeBtn
            readonly property int size: Style.space(22)
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Style.space(6)
            width: size
            height: size
            radius: size / 2
            z: 10
            color: Util.alpha(Commons.Color.background, closeHover.hovered ? 0.92 : 0.68)
            border.width: 1
            border.color: Util.alpha(Commons.Color.foreground, 0.28)

            PlainText {
              anchors.centerIn: parent
              text: "✕"
              color: Commons.Color.foreground
              font.pixelSize: Math.max(9, Math.round(closeBtn.size * 0.5))
              font.bold: true
            }

            HoverHandler {
              id: closeHover
              cursorShape: Qt.PointingHandCursor
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (thumb.modelData && thumb.modelData.toplevel) thumb.modelData.toplevel.close()
              }
            }
          }
        }
      }
    }
  }
}
