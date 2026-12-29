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

// Lazy-loaded Sidebar-style App Folder popover overlay.
// Holds zero scene-graph and Wayland framebuffer memory when closed.
PanelWindow {
  id: win

  property var dock: null
  property var popupState: null
  property bool editMode: false
  property bool confirmDelete: false
  property bool shown: false
  property string addQuery: ""

  readonly property string folderId: popupState ? String(popupState.folderId || "") : ""
  readonly property var folderDef: (dock && folderId) ? dock.folderById(folderId) : null
  readonly property var folderItem: (dock && folderId) ? dock.folderItemById(folderId) : null
  readonly property string folderName: folderDef ? String(folderDef.name || "Folder") : "Folder"
  readonly property var memberApps: (folderDef && Array.isArray(folderDef.apps)) ? folderDef.apps : []
  readonly property var memberSummary: (folderItem && folderItem.memberSummary) ? folderItem.memberSummary : ({})
  readonly property string position: dock ? dock.dockConfig.position : "bottom"
  readonly property var appearance: dock ? dock.dockConfig.appearance : ConfigModel.DEFAULTS.appearance
  readonly property int gridCols: memberApps.length > 6 ? 4 : 3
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

  // Candidate apps built lazily only when Edit Mode is open.
  readonly property var addCandidates: {
    if (!editMode) return []
    var q = String(addQuery || "").trim().toLowerCase()
    var inFolder = {}
    for (let i = 0; i < memberApps.length; i++) inFolder[memberApps[i]] = true
    var values = DesktopEntries.applications.values
    var out = []
    for (let j = 0; j < values.length; j++) {
      const entry = values[j]
      if (!entry || entry.noDisplay) continue
      const id = String(entry.id || "")
      if (!id || inFolder[id]) continue
      const name = String(entry.name || id)
      const nameLow = name.toLowerCase()
      const idLow = id.toLowerCase()
      if (!q || nameLow.indexOf(q) >= 0 || idLow.indexOf(q) >= 0) {
        out.push({ id: id, name: DockModel.sanitizePlainText(name, 60) })
      }
    }
    out.sort(function(a, b) { return a.name.localeCompare(b.name) })
    return out.slice(0, 40)
  }

  function tr(key) {
    return dock ? dock.tr(key) : key
  }

  function closePopup() {
    if (dock) dock.closeFolderPopup()
  }

  function commitRename() {
    if (!dock || !folderId) return
    var nextName = nameInput.text.trim()
    if (nextName.length > 0 && nextName !== folderName) {
      dock.renameFolder(folderId, nextName)
    }
  }

  onPopupStateChanged: {
    if (popupState) {
      editMode = !!popupState.editMode
      confirmDelete = false
      addQuery = ""
      if (editMode) {
        Qt.callLater(function() {
          nameInput.text = win.folderName
          nameInput.forceActiveFocus()
          nameInput.selectAll()
        })
      }
    }
  }

  onFolderDefChanged: {
    if (dock && folderId && !folderDef) {
      closePopup()
    }
  }

  onEditModeChanged: {
    confirmDelete = false
    if (editMode) {
      nameInput.text = win.folderName
      Qt.callLater(function() { nameInput.forceActiveFocus(); nameInput.selectAll() })
    } else {
      addQuery = ""
    }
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
    if (popupState && popupState.editMode) {
      editMode = true
      nameInput.text = win.folderName
      Qt.callLater(function() { nameInput.forceActiveFocus(); nameInput.selectAll() })
    }
  }

  // Click-away backdrop.
  MouseArea {
    anchors.fill: parent
    onClicked: win.closePopup()
  }

  // Anchored Sidebar-style folder card matching the dock's glass/theme surface.
  Rectangle {
    id: card

    readonly property int padH: Style.space(16)
    readonly property int padV: Style.space(14)
    readonly property int tileWidth: Style.space(96)
    readonly property int tileGap: Style.space(10)
    readonly property int contentW: Math.max(
      Style.space(312),
      win.gridCols * tileWidth + (win.gridCols - 1) * tileGap
    )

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

    Keys.onEscapePressed: {
      if (win.editMode) win.editMode = false
      else win.closePopup()
    }

    // Swallow clicks inside the card so they don't close the popover.
    MouseArea { anchors.fill: parent; onClicked: function() {} }

    Column {
      id: cardCol
      x: card.padH
      y: card.padV
      width: card.width - card.padH * 2
      spacing: Style.space(14)

      // Header: stacked-layers icon + folder title (or rename input) + circular edit toggle.
      Item {
        width: parent.width
        height: Style.space(30)

        Canvas {
          id: headerIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(20)
          height: Style.space(20)
          property color strokeColor: Commons.Color.foreground
          onStrokeColorChanged: requestPaint()
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var w = width
            var h = height
            ctx.strokeStyle = strokeColor
            ctx.lineWidth = Math.max(1.5, w * 0.085)
            ctx.lineJoin = "round"
            ctx.lineCap = "round"

            ctx.beginPath()
            ctx.moveTo(w * 0.5, h * 0.14)
            ctx.lineTo(w * 0.88, h * 0.34)
            ctx.lineTo(w * 0.5, h * 0.54)
            ctx.lineTo(w * 0.12, h * 0.34)
            ctx.closePath()
            ctx.stroke()

            ctx.beginPath()
            ctx.moveTo(w * 0.14, h * 0.56)
            ctx.lineTo(w * 0.5, h * 0.74)
            ctx.lineTo(w * 0.86, h * 0.56)
            ctx.stroke()

            ctx.beginPath()
            ctx.moveTo(w * 0.14, h * 0.73)
            ctx.lineTo(w * 0.5, h * 0.91)
            ctx.lineTo(w * 0.86, h * 0.73)
            ctx.stroke()
          }
        }

        PlainText {
          visible: !win.editMode
          anchors.left: headerIcon.right
          anchors.leftMargin: Style.space(10)
          anchors.right: editBtn.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: win.folderName
          color: Commons.Color.foreground
          font.pixelSize: Style.font.heading
          font.bold: true
        }

        TextField {
          id: nameInput
          visible: win.editMode
          anchors.left: headerIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.right: editBtn.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          implicitHeight: Style.space(28)
          placeholderText: win.tr("folder.namePlaceholder")
          color: Commons.Color.foreground
          placeholderTextColor: Util.alpha(Commons.Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          maximumLength: 40
          leftPadding: Style.space(8)
          rightPadding: Style.space(8)
          background: Rectangle {
            radius: win.surfaceRadius > 0 ? Math.min(8, win.surfaceRadius) : 0
            color: Util.alpha(Commons.Color.foreground, 0.08)
            border.width: 1
            border.color: nameInput.activeFocus
              ? Commons.Color.accent
              : Util.alpha(Commons.Color.foreground, 0.22)
          }
          onAccepted: win.commitRename()
          onTextEdited: {
            if (win.dock && win.folderId && text.trim().length > 0) {
              win.dock.renameFolder(win.folderId, text)
            }
          }
        }

        // Circular Edit / Done toggle button.
        Rectangle {
          id: editBtn
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(28)
          height: Style.space(28)
          radius: width / 2
          color: editMouse.containsMouse
            ? Util.alpha(Commons.Color.accent, win.editMode ? 0.28 : 0.24)
            : Util.alpha(Commons.Color.accent, win.editMode ? 0.22 : 0.14)
          border.width: 1
          border.color: Util.alpha(Commons.Color.accent, win.editMode ? 0.55 : 0.36)

          Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

          PlainText {
            anchors.centerIn: parent
            text: win.editMode ? "✓" : "✎"
            color: win.editMode ? Commons.Color.accent : Commons.Color.foreground
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: editMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (win.editMode) win.commitRename()
              win.editMode = !win.editMode
            }
          }
        }
      }

      // Empty state message.
      PlainText {
        visible: win.memberApps.length === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: win.tr("folder.empty")
        color: Util.alpha(Commons.Color.foreground, 0.55)
        font.pixelSize: Style.font.caption
        topPadding: Style.space(10)
        bottomPadding: Style.space(10)
      }

      // App tiles grid.
      Grid {
        visible: win.memberApps.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        columns: win.gridCols
        columnSpacing: card.tileGap
        rowSpacing: Style.space(12)

        Repeater {
          model: win.memberApps
          delegate: Item {
            id: tile
            required property var modelData
            readonly property string appKey: String(modelData)
            readonly property var appState: win.memberSummary[appKey] || null
            readonly property bool appRunning: !!appState && !!appState.running
            readonly property bool appFocused: !!appState && !!appState.focused
            readonly property string appLabel: win.dock ? win.dock.nameForKey(appKey) : appKey

            width: card.tileWidth
            height: Style.space(80)

            Rectangle {
              anchors.fill: parent
              radius: win.surfaceRadius > 0 ? Math.min(10, win.surfaceRadius) : 0
              color: tileMouse.containsMouse && !win.editMode
                ? Util.alpha(Commons.Color.accent, 0.20)
                : "transparent"
              border.width: tileMouse.containsMouse && !win.editMode ? 1 : 0
              border.color: Util.alpha(Commons.Color.accent, 0.36)
              Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
            }

            AppIcon {
              id: tileIcon
              anchors.top: parent.top
              anchors.topMargin: Style.space(6)
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.space(42)
              height: Style.space(42)
              decodeSize: 84
              source: win.dock ? win.dock.iconForKey(tile.appKey) : ""
            }

            PlainText {
              anchors.top: tileIcon.bottom
              anchors.topMargin: Style.space(5)
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: 4
              anchors.rightMargin: 4
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
              maximumLineCount: 1
              text: tile.appLabel
              color: Commons.Color.foreground
              font.pixelSize: Style.font.caption
            }

            // Running / focused dot below label.
            Rectangle {
              visible: tile.appRunning
              anchors.bottom: parent.bottom
              anchors.bottomMargin: 2
              anchors.horizontalCenter: parent.horizontalCenter
              width: tile.appFocused ? 10 : 4
              height: 4
              radius: 2
              color: tile.appFocused
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.foreground, 0.65)
            }

            MouseArea {
              id: tileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: win.editMode ? Qt.ArrowCursor : Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
              onClicked: function(event) {
                if (win.editMode) return
                if (!win.dock) return
                if (event.button === Qt.RightButton) {
                  win.dock.removeAppFromFolder(win.folderId, tile.appKey)
                  return
                }
                if (event.button === Qt.MiddleButton) {
                  win.dock.launchKey(tile.appKey)
                } else {
                  win.dock.activateAppByKey(tile.appKey)
                }
                win.closePopup()
              }
            }

            // Edit mode remove badge.
            Rectangle {
              visible: win.editMode
              anchors.top: tileIcon.top
              anchors.right: tileIcon.right
              anchors.topMargin: -4
              anchors.rightMargin: -6
              width: Style.space(18)
              height: Style.space(18)
              radius: width / 2
              color: removeMouse.containsMouse
                ? Commons.Color.accent
                : Commons.Color.background
              border.width: 1
              border.color: Util.alpha(Commons.Color.foreground, 0.35)

              PlainText {
                anchors.centerIn: parent
                text: "×"
                color: removeMouse.containsMouse
                  ? Commons.Color.background
                  : Commons.Color.foreground
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              MouseArea {
                id: removeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (win.dock) win.dock.removeAppFromFolder(win.folderId, tile.appKey)
                }
              }
            }
          }
        }
      }

      // Edit mode section: filterable app adder + folder actions.
      Column {
        visible: win.editMode
        width: parent.width
        spacing: Style.space(8)

        Rectangle {
          width: parent.width
          height: 1
          color: Util.alpha(Commons.Color.foreground, 0.16)
        }

        TextField {
          id: addSearchInput
          width: parent.width
          implicitHeight: Style.space(30)
          placeholderText: win.tr("folder.searchAdd")
          color: Commons.Color.foreground
          placeholderTextColor: Util.alpha(Commons.Color.foreground, 0.45)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          leftPadding: Style.space(10)
          rightPadding: Style.space(10)
          background: Rectangle {
            radius: win.surfaceRadius > 0 ? Math.min(8, win.surfaceRadius) : 0
            color: Util.alpha(Commons.Color.foreground, 0.06)
            border.width: 1
            border.color: addSearchInput.activeFocus
              ? Commons.Color.accent
              : Util.alpha(Commons.Color.foreground, 0.20)
          }
          onTextChanged: win.addQuery = text
        }

        Flickable {
          width: parent.width
          height: Math.min(Style.space(144), addListCol.implicitHeight)
          contentWidth: width
          contentHeight: addListCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          Column {
            id: addListCol
            width: parent.width
            spacing: 2

            Repeater {
              model: win.addCandidates
              delegate: Rectangle {
                required property var modelData
                width: addListCol.width
                height: Style.space(32)
                radius: win.surfaceRadius > 0 ? Math.min(6, win.surfaceRadius) : 0
                color: addRowMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.16) : "transparent"

                AppIcon {
                  id: candIcon
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(20)
                  height: Style.space(20)
                  decodeSize: 40
                  source: win.dock ? win.dock.iconForKey(modelData.id) : ""
                }

                PlainText {
                  anchors.left: candIcon.right
                  anchors.leftMargin: Style.space(8)
                  anchors.right: addGlyph.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  elide: Text.ElideRight
                  text: modelData.name
                  color: Commons.Color.foreground
                  font.pixelSize: Style.font.caption
                }

                PlainText {
                  id: addGlyph
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(10)
                  anchors.verticalCenter: parent.verticalCenter
                  text: "+"
                  color: Commons.Color.accent
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                MouseArea {
                  id: addRowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (win.dock) win.dock.addAppToFolder(win.folderId, modelData.id, true)
                  }
                }
              }
            }
          }
        }

        // Footer actions: Ungroup, Delete (2-step confirm), Done.
        Item {
          width: parent.width
          height: Style.space(30)

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Button {
              text: win.tr("folder.ungroup")
              onClicked: if (win.dock) win.dock.ungroupFolder(win.folderId)
            }

            Button {
              text: win.confirmDelete ? win.tr("folder.confirmDelete") : win.tr("folder.delete")
              onClicked: {
                if (!win.confirmDelete) {
                  win.confirmDelete = true
                } else if (win.dock) {
                  win.dock.deleteFolder(win.folderId)
                }
              }
            }
          }

          Button {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: win.tr("folder.done")
            onClicked: {
              win.commitRename()
              win.editMode = false
            }
          }
        }
      }
    }
  }
}
