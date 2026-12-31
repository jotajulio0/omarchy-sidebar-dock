import QtQuick
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons

// Compact macOS Sidebar-inspired Now Playing pill card inside the dock.
// Horizontal layout uses 3 columns: album art, stacked title/artist, and
// vertically centered transport controls. Animates smoothly on enter and exit.
Item {
  id: root

  property var dock: null
  property var dockWindow: null
  property bool vertical: false
  property int iconSize: 38
  property int baseSlot: 42
  property string visibilityMode: "auto"
  property int maxWidth: 220
  property bool showAlbumArt: true
  property bool scrollText: true
  property real cornerRadius: 0
  property bool dockShown: true

  readonly property var media: dock ? dock.media : null
  readonly property bool hasMedia: !!media && media.hasMedia
  readonly property bool isPlaying: !!media && media.isPlaying
  readonly property bool pausedTimedOut: !!media && media.pausedTimedOut
  readonly property bool activeVisible: visibilityMode === "always"
    || (visibilityMode === "auto" && hasMedia && !pausedTimedOut)

  property real revealProgress: activeVisible ? 1.0 : 0.0
  Behavior on revealProgress {
    enabled: !Style.reduceMotion
    NumberAnimation {
      duration: Style.duration(root.activeVisible ? 220 : 160)
      easing.type: Easing.OutCubic
    }
  }

  readonly property string titleLine: {
    if (!media) return ""
    if (hasMedia) return media.title || media.trackLine
    return dock ? dock.tr("media.nothingPlaying") : ""
  }
  onTitleLineChanged: {
    tickerTrack.x = 0
    if (marquee.running) marquee.restart()
  }
  readonly property string artistLine: (hasMedia && media && media.artist) ? media.artist : ""
  readonly property string fallbackIcon: {
    if (!dock || !media) return ""
    if (media.desktopEntry) return dock.iconForKey(media.desktopEntry)
    return ""
  }

  // Match AppSlot's focused title pill height (baseSlot - 2) and radius pixel-for-pixel.
  readonly property int pillHeight: Math.max(32, baseSlot - 2)
  readonly property int artSize: vertical
    ? Math.max(28, Math.min(44, iconSize))
    : Math.max(22, pillHeight - 8)
  readonly property int padH: 6
  readonly property int rowGap: 7
  readonly property int controlsWidth: 64
  readonly property int textMaxW: Math.max(
    72,
    maxWidth - (showAlbumArt ? artSize + rowGap : 0) - controlsWidth - rowGap - padH * 2
  )

  readonly property int targetWidth: vertical
    ? artSize + 10
    : Math.min(maxWidth, contentRow.implicitWidth + padH * 2)
  readonly property int targetHeight: vertical
    ? artSize + 10
    : pillHeight
  readonly property real pillRadius: cornerRadius > 0
    ? Math.min(Math.round(targetHeight * 0.34), Math.max(4, cornerRadius - 2))
    : 0

  visible: revealProgress > 0.001
  clip: revealProgress < 0.999
  implicitWidth: vertical
    ? (visible ? targetWidth : 0)
    : Math.round(targetWidth * revealProgress)
  implicitHeight: vertical
    ? Math.round(targetHeight * revealProgress)
    : (visible ? targetHeight : 0)

  Rectangle {
    id: pill
    x: Math.round((root.width - width) / 2)
    y: Math.round((root.height - height) / 2)
    width: root.targetWidth
    height: root.targetHeight
    radius: root.pillRadius
    color: Util.alpha(Commons.Color.accent, cardHover.hovered ? 0.24 : 0.18)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, 0.36)
    opacity: root.revealProgress
    scale: 0.95 + 0.05 * root.revealProgress

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    HoverHandler { id: cardHover }

    // Horizontal 3-column layout: [Art] [Title / Artist] [Prev Play/Pause Next].
    Row {
      id: contentRow
      visible: !root.vertical
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: root.padH
      spacing: root.rowGap

      // Column 1: Album art / player icon button (click focuses player window).
      ClippingRectangle {
        id: artFrame
        visible: root.showAlbumArt
        anchors.verticalCenter: parent.verticalCenter
        width: root.artSize
        height: root.artSize
        radius: root.pillRadius > 0 ? Math.min(Math.round(root.artSize * 0.34), Math.max(4, root.pillRadius - 2)) : 0
        color: Util.alpha(Commons.Color.foreground, 0.08)

        Image {
          id: artImg
          anchors.fill: parent
          visible: status === Image.Ready
          source: root.media && root.media.artUrl ? root.media.artUrl : ""
          sourceSize: Qt.size(96, 96)
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          cache: true
        }

        AppIcon {
          anchors.fill: parent
          anchors.margins: 4
          visible: artImg.status !== Image.Ready && root.fallbackIcon.length > 0
          decodeSize: 64
          source: root.fallbackIcon
        }

        PlainText {
          anchors.centerIn: parent
          visible: artImg.status !== Image.Ready && root.fallbackIcon.length === 0
          text: "󰎈"
          color: root.isPlaying ? Commons.Color.accent : Util.alpha(Commons.Color.foreground, 0.72)
          font.pixelSize: Math.round(root.artSize * 0.52)
        }

        MouseArea {
          anchors.fill: parent
          enabled: root.activeVisible
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(event) {
            if (event.button === Qt.RightButton) {
              if (root.dockWindow) root.dockWindow.openMediaMenu(root)
              return
            }
            if (root.dock) root.dock.focusPlayerWindow()
          }
          onWheel: function(wheel) {
            if (!root.media) return
            if (wheel.angleDelta.y > 0) root.media.previous()
            else if (wheel.angleDelta.y < 0) root.media.next()
          }
        }
      }

      // Column 2: Stacked title (marquee) + artist (elided).
      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: root.textMaxW
        spacing: 0

        Item {
          id: titleClip
          width: parent.width
          height: trackText.implicitHeight
          clip: true

          TextMetrics {
            id: titleMetrics
            font: trackText.font
            text: root.titleLine
          }

          readonly property real textSpan: Math.ceil(titleMetrics.advanceWidth)
          readonly property bool needsScroll: textSpan > width
          readonly property bool marqueeActive: root.scrollText
            && needsScroll
            && root.isPlaying
            && root.activeVisible
            && root.revealProgress >= 0.99
            && root.dockShown
            && !root.vertical
            && !Style.reduceMotion
          readonly property real gap: 36
          readonly property real cycleSpan: textSpan + gap

          Item {
            id: tickerTrack
            x: 0
            y: 0
            width: titleClip.marqueeActive ? titleClip.cycleSpan + titleClip.textSpan : titleClip.width
            height: trackText.implicitHeight

            PlainText {
              id: trackText
              x: 0
              width: titleClip.marqueeActive ? titleClip.textSpan : titleClip.width
              elide: titleClip.marqueeActive ? Text.ElideNone : Text.ElideRight
              maximumLineCount: 1
              text: root.titleLine
              font.pixelSize: Style.font.caption
              font.bold: root.hasMedia
              color: root.hasMedia ? Commons.Color.foreground : Util.alpha(Commons.Color.foreground, 0.55)
            }

            PlainText {
              id: trackTextClone
              visible: titleClip.marqueeActive
              x: titleClip.cycleSpan
              width: titleClip.textSpan
              maximumLineCount: 1
              text: root.titleLine
              font: trackText.font
              color: trackText.color
            }
          }

          SequentialAnimation {
            id: marquee
            running: titleClip.marqueeActive
            loops: Animation.Infinite
            onRunningChanged: if (!running) tickerTrack.x = 0

            PauseAnimation { duration: Style.duration(1400) }
            NumberAnimation {
              target: tickerTrack
              property: "x"
              from: 0
              to: -titleClip.cycleSpan
              duration: Style.duration(Math.max(3000, Math.round(titleClip.cycleSpan * 32)))
              easing.type: Easing.Linear
            }
          }

          MouseArea {
            anchors.fill: parent
            enabled: root.activeVisible
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(event) {
              if (event.button === Qt.RightButton) {
                if (root.dockWindow) root.dockWindow.openMediaMenu(root)
                return
              }
              if (root.dock) root.dock.focusPlayerWindow()
            }
            onWheel: function(wheel) {
              if (!root.media) return
              if (wheel.angleDelta.y > 0) root.media.previous()
              else if (wheel.angleDelta.y < 0) root.media.next()
            }
          }
        }

        PlainText {
          visible: root.artistLine.length > 0
          width: parent.width
          elide: Text.ElideRight
          maximumLineCount: 1
          text: root.artistLine
          font.pixelSize: Math.max(9, Style.font.caption - 1)
          color: Util.alpha(Commons.Color.foreground, 0.65)

          MouseArea {
            anchors.fill: parent
            enabled: root.activeVisible
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(event) {
              if (event.button === Qt.RightButton) {
                if (root.dockWindow) root.dockWindow.openMediaMenu(root)
                return
              }
              if (root.dock) root.dock.focusPlayerWindow()
            }
            onWheel: function(wheel) {
              if (!root.media) return
              if (wheel.angleDelta.y > 0) root.media.previous()
              else if (wheel.angleDelta.y < 0) root.media.next()
            }
          }
        }
      }

      // Column 3: Centered transport controls.
      Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        TransportButton {
          glyph: "󰒮"
          enabledAction: root.activeVisible && !!root.media && root.media.canGoPrevious
          onTriggered: if (root.media) root.media.previous()
        }

        TransportButton {
          glyph: root.isPlaying ? "󰏤" : "󰐊"
          emphasized: root.isPlaying
          enabledAction: root.activeVisible && !!root.media && root.media.canTogglePlaying
          onTriggered: if (root.media) root.media.playPause()
        }

        TransportButton {
          glyph: "󰒭"
          enabledAction: root.activeVisible && !!root.media && root.media.canGoNext
          onTriggered: if (root.media) root.media.next()
        }
      }
    }

    // Vertical compact layout.
    Item {
      visible: root.vertical
      anchors.centerIn: parent
      width: root.artSize
      height: root.artSize

      ClippingRectangle {
        anchors.fill: parent
        radius: root.pillRadius > 0 ? Math.min(Math.round(root.artSize * 0.34), Math.max(4, root.pillRadius - 2)) : 0
        color: Util.alpha(Commons.Color.foreground, 0.08)

        Image {
          id: vArtImg
          anchors.fill: parent
          visible: status === Image.Ready
          source: root.media && root.media.artUrl ? root.media.artUrl : ""
          sourceSize: Qt.size(96, 96)
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          cache: true
        }

        PlainText {
          anchors.centerIn: parent
          visible: vArtImg.status !== Image.Ready
          text: "󰎈"
          font.pixelSize: Math.round(root.artSize * 0.5)
        }

        Rectangle {
          anchors.fill: parent
          color: Util.alpha(Commons.Color.background, vMouse.containsMouse ? 0.62 : 0.30)
          PlainText {
            anchors.centerIn: parent
            text: root.isPlaying ? "󰏤" : "󰐊"
            color: Commons.Color.foreground
            font.pixelSize: Math.round(root.artSize * 0.48)
          }
        }
      }

      MouseArea {
        id: vMouse
        anchors.fill: parent
        enabled: root.activeVisible
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: if (root.dockWindow) root.dockWindow.showTooltip(root, root.media ? root.media.trackLine : root.titleLine)
        onExited: if (root.dockWindow) root.dockWindow.hideTooltip(root)
        onClicked: function(event) {
          if (event.button === Qt.RightButton) {
            if (root.dockWindow) root.dockWindow.openMediaMenu(root)
            return
          }
          if (root.media) root.media.playPause()
        }
        onWheel: function(wheel) {
          if (!root.media) return
          if (wheel.angleDelta.y > 0) root.media.previous()
          else if (wheel.angleDelta.y < 0) root.media.next()
        }
      }
    }
  }

  component TransportButton: Rectangle {
    id: tbtn
    property string glyph: ""
    property bool enabledAction: false
    property bool emphasized: false
    signal triggered()

    width: 20
    height: 22
    radius: root.pillRadius > 0 ? Math.min(6, root.pillRadius) : 0
    opacity: enabledAction ? 1.0 : 0.35
    color: tMouse.pressed
      ? Util.alpha(Commons.Color.foreground, 0.22)
      : (tMouse.containsMouse && enabledAction ? Util.alpha(Commons.Color.foreground, 0.14) : "transparent")

    PlainText {
      anchors.centerIn: parent
      text: tbtn.glyph
      color: tbtn.emphasized ? Commons.Color.accent : Commons.Color.foreground
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: tMouse
      anchors.fill: parent
      hoverEnabled: true
      enabled: tbtn.enabledAction
      cursorShape: Qt.PointingHandCursor
      onClicked: tbtn.triggered()
    }
  }
}
