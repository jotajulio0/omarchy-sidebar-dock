import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/ConfigModel.js" as ConfigModel
import "../model/DockModel.js" as DockModel

// Lazy-loaded edit popover for a pinned filesystem directory.
// Left-clicking the dock icon opens the default file manager directly; this
// slim card lets the user rename, change path / XDG preset, or remove it.
PanelWindow {
  id: win

  property var dock: null
  property var popupState: null
  property bool confirmRemove: false
  property bool shown: false
  property string pathError: ""
  property bool checkingPath: false

  readonly property string dirId: popupState ? String(popupState.dirId || "") : ""
  readonly property var dirDef: (dock && dirId) ? dock.directoryById(dirId) : null
  readonly property string dirName: dirDef ? String(dirDef.name || "Folder") : "Folder"
  readonly property string storedPath: dirDef ? String(dirDef.path || "") : ""
  readonly property string activeBadgeKind: DockModel.directoryBadgeKind(
    storedPath,
    dock && dock.dockConfig ? dock.dockConfig.home : ""
  )
  readonly property string position: dock ? dock.dockConfig.position : "bottom"
  readonly property var appearance: dock ? dock.dockConfig.appearance : ConfigModel.DEFAULTS.appearance
  readonly property color surfaceColor: {
    var mode = appearance.background
    if (mode === "opaque") return Commons.Color.popups.background
    if (mode === "none") return Util.alpha(Commons.Color.background, 0.55)
    return Util.alpha(Commons.Color.background, Math.max(0.36, appearance.opacity))
  }
  readonly property int surfaceRadius: {
    if (appearance.radiusMode === "sharp") return 0
    if (appearance.radiusMode === "theme") return Style.cornerRadius
    return Math.max(Style.cornerRadius, Style.space(14))
  }

  function tr(key) {
    return dock ? dock.tr(key) : key
  }

  function closePopup() {
    if (dock) dock.closeDirPopup()
  }

  function commitEdits(closeOnSuccess) {
    if (!dock || !dirId || checkingPath) return
    const nextName = nameInput.text.trim()
    const nextPath = pathInput.text.trim()
    if (!nextPath) {
      pathError = tr("directory.invalidPath")
      return
    }
    checkingPath = true
    pathError = ""
    dock.updateDirectoryVerified(dirId, nextName, nextPath, function(ok, reason) {
      win.checkingPath = false
      if (!ok) {
        win.pathError = reason === "not-found"
          ? win.tr("directory.notFound")
          : win.tr("directory.invalidPath")
        return
      }
      win.pathError = ""
      if (closeOnSuccess) win.closePopup()
    })
  }

  function syncInputs() {
    nameInput.text = win.dirName
    pathInput.text = win.storedPath
    pathError = ""
  }

  onPopupStateChanged: {
    if (popupState) {
      confirmRemove = false
      Qt.callLater(function() {
        win.syncInputs()
        nameInput.forceActiveFocus()
        nameInput.selectAll()
      })
    }
  }

  onDirDefChanged: {
    if (dock && dirId && !dirDef) closePopup()
  }

  color: "transparent"
  visible: true
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
  exclusionMode: ExclusionMode.Ignore

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  HyprlandFocusGrab {
    active: true
    windows: [win]
    onCleared: win.closePopup()
  }

  Component.onCompleted: {
    win.shown = true
    win.syncInputs()
    Qt.callLater(function() {
      nameInput.forceActiveFocus()
      nameInput.selectAll()
    })
  }

  // Click-away backdrop.
  MouseArea {
    anchors.fill: parent
    onClicked: win.closePopup()
  }

  // Anchored compact edit card matching dock glass/theme styling.
  Rectangle {
    id: card

    readonly property int padH: Style.space(16)
    readonly property int padV: Style.space(14)
    readonly property int contentW: Style.space(320)

    width: Math.min(parent.width - 24, contentW + padH * 2)
    height: Math.min(parent.height - 24, cardCol.implicitHeight + padV * 2)

    readonly property real anchorCoord: (win.popupState && win.popupState.anchorCoord >= 0)
      ? Number(win.popupState.anchorCoord)
      : (win.position === "left" || win.position === "right" ? parent.height / 2 : parent.width / 2)
    readonly property real edgeOffset: (win.popupState && win.popupState.dockEdgeOffset >= 0)
      ? Number(win.popupState.dockEdgeOffset)
      : Style.space(64)

    x: {
      if (win.position === "left") return Math.min(parent.width - width - 12, edgeOffset + 10)
      if (win.position === "right") return Math.max(12, parent.width - edgeOffset - width - 10)
      return Math.max(12, Math.min(parent.width - width - 12, Math.round(anchorCoord - width / 2)))
    }
    y: {
      if (win.position === "top") return Math.min(parent.height - height - 12, edgeOffset + 10)
      if (win.position === "bottom") return Math.max(12, parent.height - edgeOffset - height - 10)
      return Math.max(12, Math.min(parent.height - height - 12, Math.round(anchorCoord - height / 2)))
    }

    radius: win.surfaceRadius
    color: win.surfaceColor
    border.width: win.appearance.showBorder && win.appearance.background !== "none" ? 1 : 0
    border.color: Util.alpha(Commons.Color.foreground, 0.16)
    opacity: win.shown ? 1.0 : 0.0
    scale: win.shown ? 1.0 : 0.96
    transformOrigin: win.position === "top" ? Item.Top
      : win.position === "left" ? Item.Left
      : win.position === "right" ? Item.Right
      : Item.Bottom

    Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    Keys.onEscapePressed: win.closePopup()

    // Swallow clicks inside the card so they don't dismiss the popover.
    MouseArea { anchors.fill: parent; onClicked: function() {} }

    Column {
      id: cardCol
      x: card.padH
      y: card.padV
      width: card.width - card.padH * 2
      spacing: Style.space(12)

      // Header: vector folder icon + title + close button.
      Item {
        width: parent.width
        height: Style.space(28)

        DirectoryVectorIcon {
          id: headerIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          size: Style.space(24)
          badgeKind: win.activeBadgeKind
        }

        PlainText {
          anchors.left: headerIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.right: closeBtn.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: win.tr("directory.editTitle")
          color: Commons.Color.foreground
          font.pixelSize: Style.font.heading
          font.bold: true
        }

        Rectangle {
          id: closeBtn
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(26)
          height: Style.space(26)
          radius: width / 2
          color: closeMouse.containsMouse
            ? Util.alpha(Commons.Color.foreground, 0.16)
            : Util.alpha(Commons.Color.foreground, 0.08)

          PlainText {
            anchors.centerIn: parent
            text: "✕"
            color: Commons.Color.foreground
            font.pixelSize: Style.font.caption
          }

          MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.closePopup()
          }
        }
      }

      // Display name input.
      Column {
        width: parent.width
        spacing: Style.space(4)

        PlainText {
          text: win.tr("directory.namePlaceholder")
          color: Util.alpha(Commons.Color.foreground, 0.60)
          font.pixelSize: Math.max(10, Style.font.caption - 1)
        }

        TextField {
          id: nameInput
          width: parent.width
          implicitHeight: Style.space(30)
          placeholderText: win.tr("directory.namePlaceholder")
          color: Commons.Color.foreground
          placeholderTextColor: Util.alpha(Commons.Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          maximumLength: 40
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          background: Rectangle {
            radius: win.surfaceRadius > 0 ? Math.min(8, win.surfaceRadius) : 0
            color: Util.alpha(Commons.Color.foreground, 0.08)
            border.width: 1
            border.color: nameInput.activeFocus
              ? Commons.Color.accent
              : Util.alpha(Commons.Color.foreground, 0.22)
          }
          onAccepted: win.commitEdits(false)
          onTextEdited: {
            if (win.dock && win.dirId && text.trim().length > 0) {
              win.dock.updateDirectory(win.dirId, { name: text })
            }
          }
        }
      }

      // Directory path input + XDG preset chips.
      Column {
        width: parent.width
        spacing: Style.space(6)

        PlainText {
          text: win.tr("directory.pathPlaceholder")
          color: Util.alpha(Commons.Color.foreground, 0.60)
          font.pixelSize: Math.max(10, Style.font.caption - 1)
        }

        TextField {
          id: pathInput
          width: parent.width
          implicitHeight: Style.space(30)
          placeholderText: "~/Downloads"
          color: Commons.Color.foreground
          placeholderTextColor: Util.alpha(Commons.Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          background: Rectangle {
            radius: win.surfaceRadius > 0 ? Math.min(8, win.surfaceRadius) : 0
            color: Util.alpha(Commons.Color.foreground, 0.08)
            border.width: 1
            border.color: win.pathError.length > 0
              ? Commons.Color.urgent
              : (pathInput.activeFocus
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.foreground, 0.22))
          }
          onTextEdited: win.pathError = ""
          onAccepted: win.commitEdits(false)
        }

        PlainText {
          visible: win.pathError.length > 0
          width: parent.width
          text: win.pathError
          color: Commons.Color.urgent
          font.pixelSize: Math.max(9, Style.font.caption - 1)
          wrapMode: Text.WordWrap
        }

        Flow {
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: win.dock ? win.dock.presetDirectories() : []
            delegate: Rectangle {
              required property var modelData
              readonly property bool isCurrent: win.storedPath === modelData.path
              width: presetText.implicitWidth + Style.space(14)
              height: Style.space(24)
              radius: win.surfaceRadius > 0 ? Math.min(12, win.surfaceRadius) : 0
              color: isCurrent
                ? Util.alpha(Commons.Color.accent, 0.24)
                : (presetMouse.containsMouse ? Util.alpha(Commons.Color.foreground, 0.14) : Util.alpha(Commons.Color.foreground, 0.07))
              border.width: 1
              border.color: isCurrent ? Util.alpha(Commons.Color.accent, 0.55) : Util.alpha(Commons.Color.foreground, 0.14)

              PlainText {
                id: presetText
                anchors.centerIn: parent
                text: modelData.label
                color: isCurrent ? Commons.Color.accent : Commons.Color.foreground
                font.pixelSize: Math.max(9, Style.font.caption - 1)
              }

              MouseArea {
                id: presetMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (!win.dock || !win.dirId || win.checkingPath) return
                  win.checkingPath = true
                  win.pathError = ""
                  win.dock.updateDirectoryVerified(win.dirId, modelData.label, modelData.path, function(ok, reason) {
                    win.checkingPath = false
                    if (!ok) {
                      win.pathError = reason === "not-found"
                        ? win.tr("directory.notFound")
                        : win.tr("directory.invalidPath")
                      return
                    }
                    pathInput.text = modelData.path
                    nameInput.text = modelData.label
                  })
                }
              }
            }
          }
        }
      }

      // Footer actions: Remove (2-step confirm) and Done.
      Item {
        width: parent.width
        height: Style.space(30)

        Button {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: win.confirmRemove ? win.tr("directory.confirmRemove") : win.tr("directory.remove")
          onClicked: {
            if (!win.confirmRemove) {
              win.confirmRemove = true
            } else if (win.dock) {
              win.dock.removeDirectory(win.dirId)
            }
          }
        }

        Button {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          enabled: !win.checkingPath
          text: win.tr("directory.done")
          onClicked: win.commitEdits(true)
        }
      }
    }
  }
}
