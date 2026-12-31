import QtQuick
import QtQuick.Controls
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/ConfigModel.js" as ConfigModel
import "../model/DockModel.js" as DockModel

// Lazy-loaded Sidebar-style filesystem directory popover overlay.
// Uses Qt.labs.folderlistmodel with virtualized GridView/ListView and
// non-cached bounded image thumbnails so closing frees all scene memory.
PanelWindow {
  id: win

  property var dock: null
  property var popupState: null
  property bool editMode: false
  property bool confirmRemove: false
  property bool shown: false
  property string filterQuery: ""
  property string currentPath: ""
  property var pathStack: []

  readonly property string dirId: popupState ? String(popupState.dirId || "") : ""
  readonly property var dirDef: (dock && dirId) ? dock.directoryById(dirId) : null
  readonly property string dirName: dirDef ? String(dirDef.name || "Folder") : "Folder"
  readonly property string storedPath: dirDef ? String(dirDef.path || "") : ""
  readonly property string rootPath: (dock && storedPath) ? dock.expandPath(storedPath) : ""
  readonly property string dirViewMode: dirDef ? String(dirDef.viewMode || "grid") : "grid"
  readonly property string dirSortBy: dirDef ? String(dirDef.sortBy || "name") : "name"
  readonly property bool dirSortReversed: !!dirDef && !!dirDef.sortReversed
  readonly property bool dirShowHidden: !!dirDef && !!dirDef.showHidden
  readonly property string activePath: currentPath || rootPath
  readonly property string activeTitle: pathStack.length > 0
    ? DockModel.defaultDirName(activePath)
    : dirName
  readonly property string activeBadgeKind: DockModel.directoryBadgeKind(
    activePath,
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

  function sortFieldEnum(sortBy) {
    if (sortBy === "modified") return FolderListModel.Time
    if (sortBy === "size") return FolderListModel.Size
    if (sortBy === "type") return FolderListModel.Type
    return FolderListModel.Name
  }

  function sortLabel(sortBy) {
    if (sortBy === "modified") return tr("directory.sortModified")
    if (sortBy === "size") return tr("directory.sortSize")
    if (sortBy === "type") return tr("directory.sortType")
    return tr("directory.sortName")
  }

  function cycleSort() {
    if (!dock || !dirId) return
    var order = ["name", "modified", "size", "type"]
    var idx = order.indexOf(dirSortBy)
    var next = order[(idx + 1) % order.length]
    dock.updateDirectory(dirId, { sortBy: next })
  }

  function navigateInto(folderPath) {
    var next = String(folderPath || "").trim()
    if (!next) return
    pathStack = pathStack.concat([win.activePath])
    currentPath = next
    filterQuery = ""
    filterInput.text = ""
  }

  function navigateBack() {
    if (pathStack.length === 0) return
    var copy = pathStack.slice()
    var prev = copy.pop()
    pathStack = copy
    currentPath = prev || rootPath
    filterQuery = ""
    filterInput.text = ""
  }

  function commitEdits() {
    if (!dock || !dirId) return
    var patch = {}
    var nextName = nameInput.text.trim()
    var nextPath = pathInput.text.trim()
    if (nextName.length > 0 && nextName !== dirName) {
      patch.name = nextName
    }
    if (nextPath.length > 0 && nextPath !== storedPath) {
      const clean = DockModel.contractHomePath(nextPath, dock.dockConfig.home)
      if (clean) {
        patch.path = clean
        pathStack = []
        currentPath = dock.expandPath(clean)
      }
    }
    if (Object.keys(patch).length > 0) {
      dock.updateDirectory(dirId, patch)
    }
  }

  function syncEditInputs() {
    nameInput.text = win.dirName
    pathInput.text = win.storedPath
  }

  onPopupStateChanged: {
    if (popupState) {
      pathStack = []
      currentPath = ""
      filterQuery = ""
      filterInput.text = ""
      editMode = !!popupState.editMode
      confirmRemove = false
      if (editMode) {
        Qt.callLater(function() {
          win.syncEditInputs()
          nameInput.forceActiveFocus()
          nameInput.selectAll()
        })
      }
    }
  }

  onDirDefChanged: {
    if (dock && dirId && !dirDef) {
      closePopup()
    }
  }

  onEditModeChanged: {
    confirmRemove = false
    if (editMode) {
      syncEditInputs()
      Qt.callLater(function() {
        nameInput.forceActiveFocus()
        nameInput.selectAll()
      })
    }
  }

  FolderListModel {
    id: dirModel
    folder: win.activePath ? Util.fileUrl(win.activePath) : ""
    rootFolder: win.rootPath ? Util.fileUrl(win.rootPath) : ""
    showDirs: true
    showFiles: true
    showDirsFirst: true
    showDotAndDotDot: false
    showHidden: win.dirShowHidden
    showOnlyReadable: true
    caseSensitive: false
    sortCaseSensitive: false
    sortField: win.sortFieldEnum(win.dirSortBy)
    sortReversed: win.dirSortReversed
    nameFilters: win.filterQuery.length > 0 ? ["*" + win.filterQuery + "*"] : []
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
      syncEditInputs()
      Qt.callLater(function() {
        nameInput.forceActiveFocus()
        nameInput.selectAll()
      })
    }
  }

  // Click-away backdrop.
  MouseArea {
    anchors.fill: parent
    onClicked: win.closePopup()
  }

  // Anchored Sidebar-style directory card matching the dock's glass/theme surface.
  Rectangle {
    id: card

    readonly property int padH: Style.space(16)
    readonly property int padV: Style.space(14)
    readonly property int gridCols: 4
    readonly property int tileWidth: Style.space(96)
    readonly property int tileHeight: Style.space(92)
    readonly property int contentW: Style.space(404)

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
      if (win.editMode) {
        win.commitEdits()
        win.editMode = false
      } else if (win.pathStack.length > 0) {
        win.navigateBack()
      } else {
        win.closePopup()
      }
    }

    // Swallow clicks inside the card so they don't close the popover.
    MouseArea { anchors.fill: parent; onClicked: function() {} }

    Column {
      id: cardCol
      x: card.padH
      y: card.padV
      width: card.width - card.padH * 2
      spacing: Style.space(12)

      // Header: optional back button + vector folder icon + title + view toggle + edit toggle.
      Item {
        width: parent.width
        height: Style.space(30)

        Rectangle {
          id: backBtn
          visible: !win.editMode && win.pathStack.length > 0
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: visible ? Style.space(26) : 0
          height: Style.space(26)
          radius: width / 2
          color: backMouse.containsMouse
            ? Util.alpha(Commons.Color.foreground, 0.14)
            : Util.alpha(Commons.Color.foreground, 0.07)

          PlainText {
            anchors.centerIn: parent
            text: "←"
            color: Commons.Color.foreground
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: backMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.navigateBack()
          }
        }

        DirectoryVectorIcon {
          id: headerIcon
          anchors.left: backBtn.visible ? backBtn.right : parent.left
          anchors.leftMargin: backBtn.visible ? Style.space(8) : 0
          anchors.verticalCenter: parent.verticalCenter
          size: Style.space(24)
          badgeKind: win.activeBadgeKind
        }

        PlainText {
          anchors.left: headerIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.right: viewToggleBtn.visible ? viewToggleBtn.left : editBtn.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: DockModel.sanitizePlainText(win.activeTitle, 40)
          color: Commons.Color.foreground
          font.pixelSize: Style.font.heading
          font.bold: true
        }

        // View mode toggle (Grid / List).
        Rectangle {
          id: viewToggleBtn
          visible: !win.editMode
          anchors.right: editBtn.left
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(28)
          height: Style.space(28)
          radius: width / 2
          color: viewMouse.containsMouse
            ? Util.alpha(Commons.Color.foreground, 0.16)
            : Util.alpha(Commons.Color.foreground, 0.08)
          border.width: 1
          border.color: Util.alpha(Commons.Color.foreground, 0.16)

          PlainText {
            anchors.centerIn: parent
            text: win.dirViewMode === "grid" ? "󰕮" : "󰕰"
            color: Commons.Color.foreground
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: viewMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (!win.dock || !win.dirId) return
              win.dock.updateDirectory(win.dirId, {
                viewMode: win.dirViewMode === "grid" ? "list" : "grid"
              })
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
              if (win.editMode) win.commitEdits()
              win.editMode = !win.editMode
            }
          }
        }
      }

      // Filter input (browse mode).
      TextField {
        id: filterInput
        visible: !win.editMode
        width: parent.width
        implicitHeight: Style.space(30)
        placeholderText: win.tr("directory.filterPlaceholder")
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
          border.color: filterInput.activeFocus
            ? Commons.Color.accent
            : Util.alpha(Commons.Color.foreground, 0.18)
        }
        onTextChanged: win.filterQuery = text.trim()
      }

      // Browse content area (virtualized GridView or ListView).
      Item {
        id: browseArea
        visible: !win.editMode
        width: parent.width
        readonly property int gridRows: Math.max(1, Math.ceil(dirModel.count / card.gridCols))
        readonly property int desiredHeight: dirModel.count === 0
          ? Style.space(96)
          : (win.dirViewMode === "grid"
            ? Math.min(Style.space(340), gridRows * card.tileHeight + Style.space(8))
            : Math.min(Style.space(340), dirModel.count * Style.space(34) + Style.space(4)))
        height: Math.max(Style.space(96), desiredHeight)

        PlainText {
          anchors.centerIn: parent
          visible: dirModel.count === 0
          text: win.filterQuery.length > 0 ? win.tr("directory.noMatches") : win.tr("directory.empty")
          color: Util.alpha(Commons.Color.foreground, 0.55)
          font.pixelSize: Style.font.caption
        }

        // Grid View.
        GridView {
          id: gridView
          visible: win.dirViewMode === "grid" && dirModel.count > 0
          anchors.fill: parent
          clip: true
          readonly property bool needsScrollbar: browseArea.gridRows * card.tileHeight > height
          cellWidth: Math.floor((width - (needsScrollbar ? 8 : 0)) / card.gridCols)
          cellHeight: card.tileHeight
          model: dirModel
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: gridView }

          ScrollBar.vertical: ScrollBar {
            id: gridScrollBar
            policy: ScrollBar.AsNeeded
            width: 6
            padding: 1
            background: Item {}
            contentItem: Rectangle {
              implicitWidth: 4
              radius: Style.cornerRadius > 0 ? 2 : 0
              color: Util.alpha(
                Commons.Color.foreground,
                gridScrollBar.pressed ? 0.55 : (gridScrollBar.hovered ? 0.38 : 0.22)
              )
              opacity: gridScrollBar.size < 1.0 ? 1.0 : 0.0
              Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
            }
          }

          delegate: Item {
            id: gTile
            required property string fileName
            required property string filePath
            required property string fileSuffix
            required property url fileUrl
            required property bool fileIsDir
            required property real fileSize
            readonly property bool isImage: !fileIsDir && DockModel.isImageSuffix(fileSuffix)

            width: gridView.cellWidth
            height: gridView.cellHeight

            Rectangle {
              anchors.fill: parent
              anchors.margins: 2
              radius: win.surfaceRadius > 0 ? Math.min(10, win.surfaceRadius) : 0
              color: gMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.20) : "transparent"
              border.width: gMouse.containsMouse ? 1 : 0
              border.color: Util.alpha(Commons.Color.accent, 0.36)
              Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
            }

            // Icon / thumbnail slot.
            Item {
              id: gIconSlot
              anchors.top: parent.top
              anchors.topMargin: Style.space(8)
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.space(42)
              height: Style.space(42)

              DirectoryVectorIcon {
                anchors.centerIn: parent
                visible: gTile.fileIsDir
                size: Style.space(40)
                badgeKind: gTile.fileIsDir
                  ? DockModel.directoryBadgeKind(gTile.filePath, win.dock && win.dock.dockConfig ? win.dock.dockConfig.home : "")
                  : "folder"
                peeking: gTile.fileIsDir && gMouse.containsMouse
              }

              ClippingRectangle {
                anchors.fill: parent
                visible: gTile.isImage
                radius: win.surfaceRadius > 0 ? Math.min(8, win.surfaceRadius) : 0
                color: Util.alpha(Commons.Color.foreground, 0.08)

                Image {
                  id: gThumb
                  anchors.fill: parent
                  visible: status === Image.Ready
                  source: gTile.isImage ? gTile.fileUrl : ""
                  sourceSize: Qt.size(96, 96)
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  cache: false
                }

                AppIcon {
                  anchors.fill: parent
                  anchors.margins: 4
                  visible: gThumb.status !== Image.Ready
                  decodeSize: 64
                  source: win.dock ? win.dock.iconForFile(gTile.fileName, gTile.fileSuffix) : ""
                }
              }

              AppIcon {
                anchors.fill: parent
                visible: !gTile.fileIsDir && !gTile.isImage
                decodeSize: 80
                source: win.dock ? win.dock.iconForFile(gTile.fileName, gTile.fileSuffix) : ""
              }
            }

            PlainText {
              anchors.top: gIconSlot.bottom
              anchors.topMargin: Style.space(4)
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: Style.space(4)
              anchors.rightMargin: Style.space(4)
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
              maximumLineCount: 2
              wrapMode: Text.WrapAnywhere
              text: DockModel.sanitizePlainText(gTile.fileName, 80)
              color: Commons.Color.foreground
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: gMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.MiddleButton
              onClicked: function(event) {
                if (!win.dock) return
                if (gTile.fileIsDir && event.button === Qt.LeftButton) {
                  win.navigateInto(gTile.filePath)
                  return
                }
                win.dock.openPath(gTile.filePath)
                win.closePopup()
              }
            }
          }
        }

        // List View.
        ListView {
          id: listView
          visible: win.dirViewMode === "list" && dirModel.count > 0
          anchors.fill: parent
          clip: true
          spacing: 2
          model: dirModel
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: listView }

          ScrollBar.vertical: ScrollBar {
            id: listScrollBar
            policy: ScrollBar.AsNeeded
            width: 6
            padding: 1
            background: Item {}
            contentItem: Rectangle {
              implicitWidth: 4
              radius: Style.cornerRadius > 0 ? 2 : 0
              color: Util.alpha(
                Commons.Color.foreground,
                listScrollBar.pressed ? 0.55 : (listScrollBar.hovered ? 0.38 : 0.22)
              )
              opacity: listScrollBar.size < 1.0 ? 1.0 : 0.0
              Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
            }
          }

          delegate: Rectangle {
            id: lRow
            required property string fileName
            required property string filePath
            required property string fileSuffix
            required property url fileUrl
            required property bool fileIsDir
            required property real fileSize
            readonly property bool isImage: !fileIsDir && DockModel.isImageSuffix(fileSuffix)

            width: listView.width - (listView.contentHeight > listView.height ? 8 : 0)
            height: Style.space(32)
            radius: win.surfaceRadius > 0 ? Math.min(7, win.surfaceRadius) : 0
            color: lMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.18) : "transparent"

            Item {
              id: lIconSlot
              anchors.left: parent.left
              anchors.leftMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(22)
              height: Style.space(22)

              DirectoryVectorIcon {
                anchors.centerIn: parent
                visible: lRow.fileIsDir
                size: Style.space(22)
                badgeKind: lRow.fileIsDir
                  ? DockModel.directoryBadgeKind(lRow.filePath, win.dock && win.dock.dockConfig ? win.dock.dockConfig.home : "")
                  : "folder"
              }

              ClippingRectangle {
                anchors.fill: parent
                visible: lRow.isImage
                radius: win.surfaceRadius > 0 ? Math.min(4, win.surfaceRadius) : 0
                color: Util.alpha(Commons.Color.foreground, 0.08)

                Image {
                  id: lThumb
                  anchors.fill: parent
                  visible: status === Image.Ready
                  source: lRow.isImage ? lRow.fileUrl : ""
                  sourceSize: Qt.size(96, 96)
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  cache: false
                }

                AppIcon {
                  anchors.fill: parent
                  anchors.margins: 2
                  visible: lThumb.status !== Image.Ready
                  decodeSize: 44
                  source: win.dock ? win.dock.iconForFile(lRow.fileName, lRow.fileSuffix) : ""
                }
              }

              AppIcon {
                anchors.fill: parent
                visible: !lRow.fileIsDir && !lRow.isImage
                decodeSize: 44
                source: win.dock ? win.dock.iconForFile(lRow.fileName, lRow.fileSuffix) : ""
              }
            }

            PlainText {
              anchors.left: lIconSlot.right
              anchors.leftMargin: Style.space(8)
              anchors.right: lMeta.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              maximumLineCount: 1
              text: DockModel.sanitizePlainText(lRow.fileName, 80)
              color: Commons.Color.foreground
              font.pixelSize: Style.font.caption
            }

            PlainText {
              id: lMeta
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: lRow.fileIsDir ? "›" : DockModel.formatFileSize(lRow.fileSize)
              color: Util.alpha(Commons.Color.foreground, 0.55)
              font.pixelSize: lRow.fileIsDir ? Style.font.body : Math.max(9, Style.font.caption - 1)
            }

            MouseArea {
              id: lMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.MiddleButton
              onClicked: function(event) {
                if (!win.dock) return
                if (lRow.fileIsDir && event.button === Qt.LeftButton) {
                  win.navigateInto(lRow.filePath)
                  return
                }
                win.dock.openPath(lRow.filePath)
                win.closePopup()
              }
            }
          }
        }
      }

      // Browse footer: item count + sort pill + Open in Files button.
      Item {
        visible: !win.editMode
        width: parent.width
        height: Style.space(30)

        Row {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: win.dock
              ? win.dock.trn("directory.itemsCount", dirModel.count).arg(Commons.I18n.formatNumber(dirModel.count))
              : ""
            color: Util.alpha(Commons.Color.foreground, 0.55)
            font.pixelSize: Style.font.caption
          }

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: sortPillText.implicitWidth + Style.space(12)
            height: Style.space(22)
            radius: win.surfaceRadius > 0 ? Math.min(11, win.surfaceRadius) : 0
            color: sortPillMouse.containsMouse
              ? Util.alpha(Commons.Color.accent, 0.22)
              : Util.alpha(Commons.Color.foreground, 0.08)
            border.width: 1
            border.color: Util.alpha(Commons.Color.foreground, 0.14)

            PlainText {
              id: sortPillText
              anchors.centerIn: parent
              text: win.sortLabel(win.dirSortBy) + (win.dirSortReversed ? " ↓" : " ↑")
              color: Commons.Color.foreground
              font.pixelSize: Math.max(9, Style.font.caption - 1)
            }

            MouseArea {
              id: sortPillMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: win.cycleSort()
            }
          }
        }

        Button {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: win.tr("directory.openInFiles")
          onClicked: {
            if (win.dock) win.dock.openPath(win.activePath)
            win.closePopup()
          }
        }
      }

      // Edit mode panel.
      Column {
        visible: win.editMode
        width: parent.width
        spacing: Style.space(10)

        Rectangle {
          width: parent.width
          height: 1
          color: Util.alpha(Commons.Color.foreground, 0.16)
        }

        // Name field.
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
            onAccepted: win.commitEdits()
            onTextEdited: {
              if (win.dock && win.dirId && text.trim().length > 0) {
                win.dock.updateDirectory(win.dirId, { name: text })
              }
            }
          }
        }

        // Path field + preset chips.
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
              border.color: pathInput.activeFocus
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.foreground, 0.22)
            }
            onAccepted: win.commitEdits()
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
                    pathInput.text = modelData.path
                    nameInput.text = modelData.label
                    if (win.dock && win.dirId) {
                      win.dock.updateDirectory(win.dirId, {
                        path: modelData.path,
                        name: modelData.label
                      })
                      win.pathStack = []
                      win.currentPath = win.dock.expandPath(modelData.path)
                    }
                  }
                }
              }
            }
          }
        }

        // View mode buttons.
        Row {
          spacing: Style.space(6)
          Button {
            bordered: true
            text: (win.dirViewMode === "grid" ? "● " : "") + win.tr("directory.viewGrid")
            onClicked: if (win.dock && win.dirId) win.dock.updateDirectory(win.dirId, { viewMode: "grid" })
          }
          Button {
            bordered: true
            text: (win.dirViewMode === "list" ? "● " : "") + win.tr("directory.viewList")
            onClicked: if (win.dock && win.dirId) win.dock.updateDirectory(win.dirId, { viewMode: "list" })
          }
        }

        // Sort field buttons + reverse toggle.
        Flow {
          width: parent.width
          spacing: Style.space(6)
          Repeater {
            model: [
              { id: "name", label: win.tr("directory.sortName") },
              { id: "modified", label: win.tr("directory.sortModified") },
              { id: "size", label: win.tr("directory.sortSize") },
              { id: "type", label: win.tr("directory.sortType") }
            ]
            delegate: Button {
              required property var modelData
              bordered: true
              text: (win.dirSortBy === modelData.id ? "● " : "") + modelData.label
              onClicked: if (win.dock && win.dirId) win.dock.updateDirectory(win.dirId, { sortBy: modelData.id })
            }
          }
          Button {
            bordered: true
            text: win.tr("directory.sortReversed") + (win.dirSortReversed ? " ↓" : " ↑")
            onClicked: if (win.dock && win.dirId) win.dock.updateDirectory(win.dirId, { sortReversed: !win.dirSortReversed })
          }
        }

        // Show hidden toggle row.
        Item {
          width: parent.width
          height: Style.space(32)
          PlainText {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: win.tr("directory.showHidden")
            color: Commons.Color.foreground
            font.pixelSize: Style.font.caption
          }
          ToggleSwitch {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: win.dirShowHidden
            foreground: Commons.Color.foreground
            accent: Commons.Color.accent
            onToggled: if (win.dock && win.dirId) win.dock.updateDirectory(win.dirId, { showHidden: !win.dirShowHidden })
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
            text: win.tr("directory.done")
            onClicked: {
              win.commitEdits()
              win.editMode = false
            }
          }
        }
      }
    }
  }
}
