import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/DockModel.js" as DockModel

// Lazy-loaded quick app search popup anchored near the Search button when
// search.action is set to "popup". Holds zero memory while closed.
BorderSurface {
  id: root

  property var dock: null
  property var dockWindow: null
  property int selectedIndex: 0

  readonly property var allEntries: DesktopEntries.applications.values
  readonly property var filteredEntries: {
    var q = String(searchInput.text || "").trim().toLowerCase()
    var list = []
    for (var i = 0; i < allEntries.length; i++) {
      var entry = allEntries[i]
      if (!entry || entry.noDisplay) continue
      var name = String(entry.name || "")
      var generic = String(entry.genericName || "")
      var id = String(entry.id || "")
      if (!q || name.toLowerCase().indexOf(q) >= 0 || generic.toLowerCase().indexOf(q) >= 0 || id.toLowerCase().indexOf(q) >= 0) {
        list.push(entry)
      }
    }
    list.sort(function(a, b) {
      return String(a.name || a.id).localeCompare(String(b.name || b.id))
    })
    return list.slice(0, 40)
  }

  function launchSelected() {
    if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) return
    var entry = filteredEntries[selectedIndex]
    if (dock && entry) {
      dock.launchKey(entry.id)
      dock.closeSearchPopup()
    }
  }

  function closePopup() {
    if (dock) dock.closeSearchPopup()
  }

  width: Style.space(320)
  height: Style.space(332)
  radius: Style.cornerRadius
  color: Commons.Color.popups.background
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
  padding: Style.spacing.md
  z: 60

  onFilteredEntriesChanged: selectedIndex = 0
  Component.onCompleted: Qt.callLater(function() { searchInput.forceActiveFocus() })

  Item {
    id: keyCatcher
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) {
        root.closePopup()
        event.accepted = true
      } else if (event.key === Qt.Key_Down) {
        if (root.filteredEntries.length > 0) {
          root.selectedIndex = Math.min(root.filteredEntries.length - 1, root.selectedIndex + 1)
          resultsList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
        }
        event.accepted = true
      } else if (event.key === Qt.Key_Up) {
        if (root.filteredEntries.length > 0) {
          root.selectedIndex = Math.max(0, root.selectedIndex - 1)
          resultsList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
        }
        event.accepted = true
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        root.launchSelected()
        event.accepted = true
      }
    }
  }

  Column {
    anchors.fill: parent
    anchors.leftMargin: root.contentLeftInset
    anchors.rightMargin: root.contentRightInset
    anchors.topMargin: root.contentTopInset
    anchors.bottomMargin: root.contentBottomInset
    spacing: Style.spacing.sm

    BorderSurface {
      width: parent.width
      height: Style.spacing.controlHeight + 4
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.foreground, 0.06)
      borderSpec: Border.controlSpec("normal", Commons.Color.foreground, Commons.Color.accent)
      padding: Style.spacing.sm

      Row {
        anchors.fill: parent
        anchors.margins: 2
        spacing: Style.spacing.sm

        PlainText {
          anchors.verticalCenter: parent.verticalCenter
          text: "󰍉"
          color: Util.alpha(Commons.Color.foreground, 0.65)
          font.pixelSize: Style.font.icon
        }

        Item {
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - Style.space(26)
          height: parent.height

          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            visible: searchInput.text.length === 0
            text: root.dock ? root.dock.tr("search.placeholder") : "Search applications..."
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
          }
        }
      }
    }

    Item {
      width: parent.width
      height: parent.height - Style.spacing.controlHeight - 4 - Style.spacing.sm

      PlainText {
        anchors.centerIn: parent
        visible: root.filteredEntries.length === 0
        text: root.dock ? root.dock.tr("search.empty") : "No matching applications"
        color: Util.alpha(Commons.Color.popups.text, 0.55)
        font.pixelSize: Style.font.bodySmall
      }

      ListView {
        id: resultsList
        anchors.fill: parent
        clip: true
        model: root.filteredEntries
        spacing: 2

        WheelScroll { flickable: resultsList }

        delegate: Rectangle {
          id: row
          required property int index
          required property var modelData
          readonly property bool isSelected: index === root.selectedIndex
          readonly property bool isPinned: !!root.dock && root.dock.isPinned(modelData.id)

          width: resultsList.width
          height: Style.spacing.popupRowHeight + 6
          radius: Style.cornerRadius
          color: isSelected || rowMouse.containsMouse ? Style.hoverFill : "transparent"

          Row {
            anchors.fill: parent
            anchors.leftMargin: Style.spacing.sm
            anchors.rightMargin: Style.spacing.sm
            spacing: Style.spacing.sm

            AppIcon {
              anchors.verticalCenter: parent.verticalCenter
              width: 22
              height: 22
              decodeSize: 44
              source: root.dock ? root.dock.iconForKey(row.modelData.id) : ""
            }

            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - 56
              elide: Text.ElideRight
              text: DockModel.sanitizePlainText(row.modelData.name || row.modelData.id, 80)
              color: Commons.Color.popups.text
              font.pixelSize: Style.font.body
            }

            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: 24
              height: 24
              radius: Style.cornerRadius
              color: pinMouse.containsMouse ? Style.selectedFill : "transparent"

              PlainText {
                anchors.centerIn: parent
                text: row.isPinned ? "󰐃" : "󰐄"
                color: row.isPinned ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.55)
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: pinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (!root.dock) return
                  if (row.isPinned) root.dock.unpinKey(row.modelData.id)
                  else root.dock.pinKey(row.modelData.id)
                }
              }
            }
          }

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            anchors.rightMargin: 30
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.selectedIndex = row.index
            onClicked: {
              if (!root.dock) return
              root.dock.launchKey(row.modelData.id)
              root.closePopup()
            }
          }
        }
      }
    }
  }
}
