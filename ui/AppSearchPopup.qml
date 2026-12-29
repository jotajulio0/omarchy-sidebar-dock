import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/DockModel.js" as DockModel

// Lazy-loaded quick app search overlay PanelWindow opened when search.action
// is set to "popup". Holds zero scene-graph or Wayland surface memory when closed.
PanelWindow {
  id: win

  property var dock: null
  property int selectedIndex: 0
  property string queryText: ""

  readonly property var cfg: dock ? dock.dockConfig : null
  readonly property string dockPosition: cfg ? cfg.position : "bottom"
  readonly property int dockOffset: cfg
    ? (cfg.appearance.iconSize + 6 + Math.max(6, Math.round(cfg.appearance.iconSize * 0.2)) * 2 + cfg.appearance.edgeMargin + 12)
    : 72

  readonly property var allEntries: DesktopEntries.applications.values
  readonly property var filteredEntries: {
    var q = String(queryText || "").trim().toLowerCase()
    var list = []
    for (var i = 0; i < allEntries.length; i++) {
      var entry = allEntries[i]
      if (!entry || entry.noDisplay) continue
      var name = String(entry.name || "")
      var nameLow = name.toLowerCase()
      var generic = String(entry.genericName || "").toLowerCase()
      var id = String(entry.id || "").toLowerCase()
      if (!q || nameLow.indexOf(q) >= 0 || generic.indexOf(q) >= 0 || id.indexOf(q) >= 0) {
        var prefixScore = (!q || nameLow.indexOf(q) === 0 || id.indexOf(q) === 0) ? 0 : 1
        list.push({ entry: entry, name: name || entry.id, score: prefixScore })
      }
    }
    list.sort(function(a, b) {
      if (a.score !== b.score) return a.score - b.score
      return a.name.localeCompare(b.name)
    })
    return list.slice(0, 60).map(function(item) { return item.entry })
  }

  function launchSelected() {
    if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) return
    var entry = filteredEntries[selectedIndex]
    if (dock && entry) {
      dock.launchKey(entry.id)
      closePopup()
    }
  }

  function closePopup() {
    if (dock) dock.closeSearchPopup()
  }

  color: "transparent"
  visible: true
  WlrLayershell.namespace: "omarchy-keyboard-panel"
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

  onFilteredEntriesChanged: {
    selectedIndex = 0
    if (resultsList.count > 0) resultsList.positionViewAtBeginning()
  }

  Component.onCompleted: Qt.callLater(function() { searchInput.forceActiveFocus() })

  // Full-screen transparent backdrop to dismiss on outside click.
  Rectangle {
    anchors.fill: parent
    color: Util.alpha(Commons.Color.background, 0.22)
    MouseArea {
      anchors.fill: parent
      onClicked: win.closePopup()
    }
  }

  Item {
    id: keyCatcher
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) {
        win.closePopup()
        event.accepted = true
      } else if (event.key === Qt.Key_Down) {
        if (win.filteredEntries.length > 0) {
          win.selectedIndex = Math.min(win.filteredEntries.length - 1, win.selectedIndex + 1)
          resultsList.positionViewAtIndex(win.selectedIndex, ListView.Contain)
        }
        event.accepted = true
      } else if (event.key === Qt.Key_Up) {
        if (win.filteredEntries.length > 0) {
          win.selectedIndex = Math.max(0, win.selectedIndex - 1)
          resultsList.positionViewAtIndex(win.selectedIndex, ListView.Contain)
        }
        event.accepted = true
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        win.launchSelected()
        event.accepted = true
      }
    }
  }

  // Positioned card anchored cleanly above/beside the dock island.
  BorderSurface {
    id: card
    width: Math.min(parent.width - 32, Style.space(360))
    height: Math.min(parent.height - 48, Style.space(400))
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.md

    x: win.dockPosition === "left" ? win.dockOffset
      : (win.dockPosition === "right" ? win.width - width - win.dockOffset : Math.round((win.width - width) / 2))
    y: win.dockPosition === "top" ? win.dockOffset
      : (win.dockPosition === "bottom" ? win.height - height - win.dockOffset : Math.round((win.height - height) / 2))

    // Swallow clicks inside the card so they don't trigger backdrop dismissal.
    MouseArea { anchors.fill: parent; onClicked: function() {} }

    Item {
      id: contentBox
      anchors.fill: parent
      anchors.leftMargin: card.contentLeftInset
      anchors.rightMargin: card.contentRightInset
      anchors.topMargin: card.contentTopInset
      anchors.bottomMargin: card.contentBottomInset

      // Search input bar.
      BorderSurface {
        id: searchBar
        width: parent.width
        height: Style.spacing.controlHeight + 6
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.foreground, 0.06)
        borderSpec: Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)
        padding: Style.spacing.sm

        Row {
          anchors.fill: parent
          anchors.leftMargin: Style.spacing.sm
          anchors.rightMargin: Style.spacing.sm
          spacing: Style.spacing.sm

          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            color: Util.alpha(Commons.Color.foreground, 0.68)
            font.pixelSize: Style.font.icon
          }

          Item {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, parent.width - Style.space(28))
            height: parent.height

            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              visible: searchInput.text.length === 0
              text: win.dock ? win.dock.tr("search.placeholder") : "Search applications..."
              color: Util.alpha(Commons.Color.popups.text, 0.45)
              font.pixelSize: Style.font.body
            }

            FilterInput {
              id: searchInput
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              keyHandler: keyCatcher
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              onTextChanged: win.queryText = text
            }
          }
        }
      }

      // Results list with explicit remaining height so rows never collapse.
      Item {
        id: listContainer
        anchors.top: searchBar.bottom
        anchors.topMargin: Style.spacing.sm
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        PlainText {
          anchors.centerIn: parent
          visible: win.filteredEntries.length === 0
          text: win.dock ? win.dock.tr("search.empty") : "No matching applications"
          color: Util.alpha(Commons.Color.popups.text, 0.55)
          font.pixelSize: Style.font.bodySmall
        }

        ListView {
          id: resultsList
          anchors.fill: parent
          clip: true
          model: win.filteredEntries
          spacing: 2
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: resultsList }

          delegate: Rectangle {
            id: row
            required property int index
            required property var modelData
            readonly property bool isSelected: index === win.selectedIndex
            readonly property bool isPinned: !!win.dock && win.dock.isPinned(modelData.id)

            width: resultsList.width
            height: Math.max(34, Style.spacing.popupRowHeight + 8)
            radius: Style.cornerRadius
            color: isSelected || rowMouse.containsMouse ? Style.hoverFill : "transparent"

            // Launch click target covers row excluding pin toggle.
            MouseArea {
              id: rowMouse
              anchors.fill: parent
              anchors.rightMargin: 36
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: win.selectedIndex = row.index
              onClicked: {
                if (!win.dock) return
                win.dock.launchKey(row.modelData.id)
                win.closePopup()
              }
            }

            Row {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.leftMargin: Style.spacing.sm
              anchors.right: pinBtn.left
              anchors.rightMargin: Style.spacing.xs
              spacing: Style.spacing.sm

              AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                decodeSize: 48
                source: win.dock ? win.dock.iconForKey(row.modelData.id) : ""
              }

              PlainText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(20, parent.width - 34)
                elide: Text.ElideRight
                text: DockModel.sanitizePlainText(row.modelData.name || row.modelData.id, 80)
                color: Commons.Color.popups.text
                font.pixelSize: Style.font.body
              }
            }

            Rectangle {
              id: pinBtn
              anchors.right: parent.right
              anchors.rightMargin: Style.spacing.xs
              anchors.verticalCenter: parent.verticalCenter
              width: 26
              height: 26
              radius: Style.cornerRadius
              color: pinMouse.containsMouse ? Style.selectedFill : "transparent"

              PlainText {
                anchors.centerIn: parent
                text: row.isPinned ? "󰐃" : "󰐄"
                color: row.isPinned ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.55)
                font.pixelSize: Style.font.body
              }

              MouseArea {
                id: pinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (!win.dock) return
                  if (row.isPinned) win.dock.unpinKey(row.modelData.id)
                  else win.dock.pinKey(row.modelData.id)
                }
              }
            }
          }
        }
      }
    }
  }
}
