import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/DockModel.js" as DockModel

// Lazy-loaded right-click context menu PanelWindow (App / Folder / Directory /
// Trash / Media / Dock). Destroys its scene graph and Wayland surface when closed.
PanelWindow {
  id: win

  property var dock: null
  property var popupState: null
  property bool confirmEmptyTrash: false

  readonly property string menuKind: popupState ? String(popupState.kind || "") : ""
  readonly property string itemKey: popupState ? String(popupState.itemKey || "") : ""
  readonly property var menuAppItem: (dock && itemKey) ? dock.itemFor(itemKey) : null
  readonly property string position: dock ? dock.dockConfig.position : "bottom"
  readonly property bool vertical: position === "left" || position === "right"
  readonly property string screenName: popupState ? String(popupState.screenName || "") : ""
  readonly property real anchorCoord: (popupState && popupState.anchorCoord >= 0)
    ? Number(popupState.anchorCoord)
    : (vertical ? height / 2 : width / 2)
  readonly property real dockEdgeOffset: (popupState && popupState.dockEdgeOffset >= 0)
    ? Number(popupState.dockEdgeOffset)
    : Style.space(64)

  readonly property var menuAppActions: (menuKind === "app" && menuAppItem && dock)
    ? dock.actionsForKey(menuAppItem.key) : []
  readonly property var menuAvailableFolders: {
    if (menuKind !== "app" || !menuAppItem || !dock) return []
    const folders = dock.dockConfig.apps.folders || []
    const appKey = DockModel.normalizeId(menuAppItem.key)
    const out = []
    for (let i = 0; i < folders.length && out.length < 3; i++) {
      const f = folders[i]
      if (!f || !f.id) continue
      const apps = Array.isArray(f.apps) ? f.apps : []
      if (apps.indexOf(appKey) < 0) out.push(f)
    }
    return out
  }

  onPopupStateChanged: confirmEmptyTrash = false

  function closeMenu() {
    confirmEmptyTrash = false
    if (dock) dock.closeContextMenu()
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
    onCleared: win.closeMenu()
  }

  // Click-away backdrop.
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onPressed: win.closeMenu()
  }

  // Context menu card matching DockWindow's previous inline BorderSurface styling.
  BorderSurface {
    id: contextMenu
    focus: true
    z: 10
    width: Math.max(Style.space(180), menuCol.implicitWidth) + contentLeftInset + contentRightInset
    height: Math.min(
      Math.max(Style.space(180), win.height - win.dockEdgeOffset - Style.space(24)),
      menuCol.implicitHeight + contentTopInset + contentBottomInset
    )
    x: win.position === "left"
      ? Math.min(win.width - width - 8, win.dockEdgeOffset + 8)
      : (win.position === "right"
        ? Math.max(8, win.width - win.dockEdgeOffset - 8 - width)
        : Math.max(8, Math.min(win.width - width - 8, Math.round(win.anchorCoord - width / 2))))
    y: win.position === "top"
      ? Math.min(win.height - height - 8, win.dockEdgeOffset + 8)
      : (win.position === "bottom"
        ? Math.max(8, win.height - win.dockEdgeOffset - 8 - height)
        : Math.max(8, Math.min(win.height - height - 8, Math.round(win.anchorCoord - height / 2))))
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Component.onCompleted: contextMenu.forceActiveFocus()
    Keys.onEscapePressed: win.closeMenu()

    // Swallow clicks inside the menu card so they never hit the dismiss backdrop.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onPressed: function(e) { e.accepted = true }
    }

    Flickable {
      id: menuFlick
      x: contextMenu.contentLeftInset
      y: contextMenu.contentTopInset
      width: contextMenu.width - contextMenu.contentLeftInset - contextMenu.contentRightInset
      height: contextMenu.height - contextMenu.contentTopInset - contextMenu.contentBottomInset
      contentWidth: width
      contentHeight: menuCol.implicitHeight
      clip: true
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: menuCol
        width: menuFlick.width

        // Multi-window switcher when the app has 2+ open windows.
        Repeater {
          model: (win.menuKind === "app" && win.menuAppItem && win.menuAppItem.windowCount > 1)
            ? win.menuAppItem.windows : []
          delegate: PopupMenuRow {
            required property var modelData
            readonly property string wsTag: modelData.minimized
              ? (win.dock ? win.dock.tr("app.minimized") : "Minimized")
              : (modelData.workspaceId >= 1 && win.dock
                ? win.dock.tr("app.workspaceShort").arg(modelData.workspaceId) : "")
            readonly property string baseTitle: modelData.title && modelData.title.length > 0
              ? modelData.title : (win.dock && win.menuAppItem ? win.dock.nameForKey(win.menuAppItem.key) : "")
            text: wsTag ? ("[" + wsTag + "] " + baseTitle.slice(0, 32)) : baseTitle.slice(0, 36)
            checked: !!modelData.focused
            onTriggered: {
              const d = win.dock
              if (d) {
                d.bringForward(modelData)
                d.closeContextMenu()
              } else {
                win.closeMenu()
              }
            }
          }
        }

        PanelSeparator {
          visible: win.menuKind === "app" && !!win.menuAppItem && win.menuAppItem.windowCount > 1
        }

        // App-specific .desktop actions (e.g. New Window, New Incognito Window).
        Repeater {
          model: win.menuAppActions
          delegate: PopupMenuRow {
            required property var modelData
            text: modelData.name
            onTriggered: {
              const d = win.dock
              const item = win.menuAppItem
              if (d && item) {
                d.executeDesktopAction(item.key, modelData)
                d.closeContextMenu()
              } else {
                win.closeMenu()
              }
            }
          }
        }

        PanelSeparator {
          visible: win.menuKind === "app" && win.menuAppActions.length > 0
        }

        // App menu rows.
        PopupMenuRow {
          visible: win.menuKind === "app"
            && !!win.menuAppItem
            && win.menuAppItem.running
            && !DockModel.hasNewWindowAction(win.menuAppActions)
          text: win.dock ? win.dock.tr("app.newWindow") : "New Window"
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              d.launchKey(item.key)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "app" && !!win.menuAppItem && !!win.dock && !!win.dock.entryForKey(win.menuAppItem.key)
          text: win.dock && win.menuAppItem
            ? win.dock.tr(win.menuAppItem.pinned ? "app.unpin" : "app.pin") : ""
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              if (item.pinned) d.unpinKey(item.key)
              else d.pinKey(item.key)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }

        // Folder assignment actions for apps.
        Repeater {
          model: win.menuAvailableFolders
          delegate: PopupMenuRow {
            required property var modelData
            text: win.dock ? win.dock.tr("app.addToFolder").arg(modelData.name) : ("Move to " + modelData.name)
            onTriggered: {
              const d = win.dock
              const item = win.menuAppItem
              if (d && item) {
                d.addAppToFolder(modelData.id, item.key, true)
                d.closeContextMenu()
              } else {
                win.closeMenu()
              }
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "app" && !!win.menuAppItem && !!win.dock && !!win.dock.entryForKey(win.menuAppItem.key)
          text: win.dock ? win.dock.tr("app.newFolderWithApp") : "New Folder with App..."
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            const sName = win.screenName
            const coord = win.anchorCoord
            const edgeOffset = win.dockEdgeOffset
            if (d && item) {
              const newId = d.createFolder(
                d.tr("folder.defaultName"),
                [item.key],
                -1,
                item.pinned ? item.key : ""
              )
              d.openFolderPopup(newId, sName, coord, edgeOffset, true)
            } else {
              win.closeMenu()
            }
          }
        }

        PopupMenuRow {
          visible: win.menuKind === "app" && !!win.menuAppItem && win.menuAppItem.running
          text: win.dock ? win.dock.tr("app.quit") : "Quit"
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              d.quitItem(item)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }

        // Folder context menu rows.
        PopupMenuRow {
          visible: win.menuKind === "folder" && !!win.menuAppItem
          text: win.dock ? win.dock.tr("folder.edit") : "Edit Folder..."
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            const sName = win.screenName
            const coord = win.anchorCoord
            const edgeOffset = win.dockEdgeOffset
            if (d && item) {
              d.openFolderPopup(item.folderId, sName, coord, edgeOffset, true)
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "folder" && !!win.menuAppItem
          text: win.dock ? win.dock.tr("folder.ungroup") : "Ungroup Folder"
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              d.ungroupFolder(item.folderId)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "folder" && !!win.menuAppItem
          text: win.dock ? win.dock.tr("folder.delete") : "Delete Folder"
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              d.deleteFolder(item.folderId)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }

        // Filesystem directory context menu rows.
        PopupMenuRow {
          visible: win.menuKind === "directory" && !!win.menuAppItem
          text: win.dock ? win.dock.tr("directory.openInFiles") : "Open in Files"
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              d.openPath(item.dirPath)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "directory" && !!win.menuAppItem
          text: win.dock ? win.dock.tr("directory.edit") : "Edit Directory..."
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            const sName = win.screenName
            const coord = win.anchorCoord
            const edgeOffset = win.dockEdgeOffset
            if (d && item) {
              d.openDirPopup(item.dirId, sName, coord, edgeOffset)
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "directory" && !!win.menuAppItem
          text: win.dock ? win.dock.tr("directory.remove") : "Remove from Dock"
          onTriggered: {
            const d = win.dock
            const item = win.menuAppItem
            if (d && item) {
              d.removeDirectory(item.dirId)
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }

        // Dock background menu rows.
        PopupMenuRow {
          visible: win.menuKind === "dock"
          text: win.dock ? win.dock.tr("folder.newFolder") : "New Folder..."
          onTriggered: {
            const d = win.dock
            const sName = win.screenName
            const coord = win.anchorCoord
            const edgeOffset = win.dockEdgeOffset
            if (d) {
              const newId = d.createFolder(d.tr("folder.defaultName"), [])
              d.openFolderPopup(newId, sName, coord, edgeOffset, true)
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "dock"
          text: win.dock ? win.dock.tr("directory.addDirectory") : "Add Directory..."
          onTriggered: {
            const d = win.dock
            const sName = win.screenName
            const coord = win.anchorCoord
            const edgeOffset = win.dockEdgeOffset
            if (d) {
              d.closeContextMenu()
              d.addPresetDirectoryAndEdit(sName, coord, edgeOffset)
            } else {
              win.closeMenu()
            }
          }
        }

        // Trash menu rows with 2-step empty confirmation.
        PopupMenuRow {
          visible: win.menuKind === "trash"
          text: win.dock ? win.dock.tr("menu.openTrash") : "Open Trash"
          onTriggered: {
            const d = win.dock
            if (d) {
              d.trash.openTrash()
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "trash" && !!win.dock && !win.dock.trash.isEmpty && !win.confirmEmptyTrash
          text: win.dock ? win.dock.tr("menu.emptyTrash") : "Empty Trash..."
          onTriggered: win.confirmEmptyTrash = true
        }
        PopupMenuRow {
          visible: win.menuKind === "trash" && win.confirmEmptyTrash
          highlighted: true
          text: win.dock ? win.dock.tr("menu.confirmEmptyTrash") : "Confirm Empty Trash"
          onTriggered: {
            const d = win.dock
            if (d) {
              d.trash.emptyTrash()
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }
        PopupMenuRow {
          visible: win.menuKind === "trash" && win.confirmEmptyTrash
          text: win.dock ? win.dock.tr("menu.cancel") : "Cancel"
          onTriggered: win.confirmEmptyTrash = false
        }

        // Media player switcher rows.
        PopupMenuRow {
          visible: win.menuKind === "media" && !!win.dock && win.dock.media.hasMedia
          text: win.dock ? win.dock.tr("menu.focusPlayer") : "Focus Player Window"
          onTriggered: {
            const d = win.dock
            if (d) {
              d.focusPlayerWindow()
              d.closeContextMenu()
            } else {
              win.closeMenu()
            }
          }
        }
        Repeater {
          model: (win.menuKind === "media" && win.dock) ? win.dock.media.rankedPlayers : []
          delegate: PopupMenuRow {
            required property var modelData
            text: win.dock ? win.dock.media.labelFor(modelData) : ""
            checked: !!win.dock && win.dock.media.activePlayer === modelData
            onTriggered: {
              const d = win.dock
              if (d) {
                d.media.selectPlayer(d.media.keyFor(modelData))
                d.closeContextMenu()
              } else {
                win.closeMenu()
              }
            }
          }
        }

        PanelSeparator {
          visible: true
        }

        // Always available shortcut to Dock Settings.
        PopupMenuRow {
          text: win.dock ? win.dock.tr("menu.settings") : "Dock Settings..."
          onTriggered: {
            const d = win.dock
            if (d) d.openSettings()
            else win.closeMenu()
          }
        }
      }
    }
  }
}
