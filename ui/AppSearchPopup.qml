import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../model/DockModel.js" as DockModel

// Lazy-loaded centered Raycast-inspired quick application search overlay.
// Styled 100% from Omarchy's active theme and holds zero memory when closed.
PanelWindow {
  id: win

  property var dock: null
  property int selectedIndex: 0
  property string queryText: ""
  property bool shown: false

  readonly property var allEntries: DesktopEntries.applications.values
  readonly property var filteredEntries: {
    var q = String(queryText || "").trim().toLowerCase()
    var list = []
    for (var i = 0; i < allEntries.length; i++) {
      var entry = allEntries[i]
      if (!entry || entry.noDisplay) continue
      var name = String(entry.name || "")
      var nameLow = name.toLowerCase()
      var generic = String(entry.genericName || "")
      var genericLow = generic.toLowerCase()
      var id = String(entry.id || "")
      var idLow = id.toLowerCase()

      if (!q || nameLow.indexOf(q) >= 0 || genericLow.indexOf(q) >= 0 || idLow.indexOf(q) >= 0) {
        var itemData = dock ? dock.itemFor(id) : null
        var isRunning = !!itemData && itemData.running
        var isPinned = !!dock && dock.isPinned(id)
        var score = 3
        if (q) {
          score = (nameLow.indexOf(q) === 0 || idLow.indexOf(q) === 0) ? 0 : 1
        } else {
          score = isRunning ? 0 : (isPinned ? 1 : 2)
        }
        list.push({
          entry: entry,
          name: name || id,
          generic: generic,
          running: isRunning,
          pinned: isPinned,
          score: score
        })
      }
    }
    list.sort(function(a, b) {
      if (a.score !== b.score) return a.score - b.score
      return a.name.localeCompare(b.name)
    })
    return list.slice(0, 80)
  }

  function launchSelected() {
    if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) return
    var row = filteredEntries[selectedIndex]
    if (dock && row && row.entry) {
      dock.launchKey(row.entry.id)
      closePopup()
    }
  }

  function togglePinSelected() {
    if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) return
    var row = filteredEntries[selectedIndex]
    if (!dock || !row || !row.entry) return
    if (row.pinned) dock.unpinKey(row.entry.id)
    else dock.pinKey(row.entry.id)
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

  Component.onCompleted: {
    win.shown = true
    Qt.callLater(function() { searchInput.forceActiveFocus() })
  }

  // Subtle dimmed backdrop to dismiss on outside click.
  Rectangle {
    anchors.fill: parent
    color: Util.alpha(Commons.Color.background, 0.34)
    opacity: win.shown ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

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
      } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
        win.togglePinSelected()
        event.accepted = true
      }
    }
  }

  // Wide centered Raycast-inspired overlay card.
  BorderSurface {
    id: card
    width: Math.min(parent.width - 64, Style.space(680))
    height: Math.min(parent.height - 96, Style.space(460))
    x: Math.round((parent.width - width) / 2)
    y: Math.round((parent.height - height) * 0.34)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    opacity: win.shown ? 1.0 : 0.0
    scale: win.shown ? 1.0 : 0.97

    Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    // Swallow clicks inside the card so they don't trigger backdrop dismissal.
    MouseArea { anchors.fill: parent; onClicked: function() {} }

    Item {
      id: inner
      anchors.fill: parent
      anchors.leftMargin: card.borderLeft
      anchors.rightMargin: card.borderRight
      anchors.topMargin: card.borderTop
      anchors.bottomMargin: card.borderBottom

      // Zone 1: Top search input bar.
      Item {
        id: searchHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.space(52)

        PlainText {
          id: searchGlyph
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          text: "󰍉"
          color: win.queryText.length > 0 ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.58)
          font.pixelSize: Style.font.heading
          Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
        }

        Item {
          anchors.left: searchGlyph.right
          anchors.leftMargin: Style.spacing.md
          anchors.right: escKey.left
          anchors.rightMargin: Style.spacing.md
          anchors.top: parent.top
          anchors.bottom: parent.bottom

          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            visible: searchInput.text.length === 0
            text: win.dock ? win.dock.tr("search.placeholder") : "Search applications..."
            color: Util.alpha(Commons.Color.popups.text, 0.42)
            font.pixelSize: Style.font.title
          }

          FilterInput {
            id: searchInput
            anchors.fill: parent
            verticalAlignment: TextInput.AlignVCenter
            keyHandler: keyCatcher
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            onTextChanged: win.queryText = text
          }
        }

        KeyCap {
          id: escKey
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          label: "Esc"
        }
      }

      PanelSeparator {
        id: topSep
        anchors.top: searchHeader.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        foreground: Commons.Color.popups.text
      }

      // Zone 2: Section label + scrollable wide results list.
      Item {
        id: listContainer
        anchors.top: topSep.bottom
        anchors.bottom: botSep.top
        anchors.left: parent.left
        anchors.right: parent.right

        PlainText {
          id: sectionLabel
          anchors.top: parent.top
          anchors.topMargin: Style.spacing.sm
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          text: win.dock ? win.dock.tr("search.sectionAll") : "Applications"
          color: Util.alpha(Commons.Color.popups.text, 0.50)
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        PlainText {
          anchors.centerIn: parent
          visible: win.filteredEntries.length === 0
          text: win.dock ? win.dock.tr("search.empty") : "No matching applications"
          color: Util.alpha(Commons.Color.popups.text, 0.55)
          font.pixelSize: Style.font.body
        }

        ListView {
          id: resultsList
          anchors.top: sectionLabel.bottom
          anchors.topMargin: Style.spacing.xs
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.spacing.xs
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.sm
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.sm
          clip: true
          model: win.filteredEntries
          spacing: 2
          boundsBehavior: Flickable.StopAtBounds

          WheelScroll { flickable: resultsList }

          ScrollBar.vertical: ScrollBar {
            id: searchScrollBar
            policy: ScrollBar.AsNeeded
            width: 6
            padding: 1
            background: Item {}
            contentItem: Rectangle {
              implicitWidth: 4
              radius: Style.cornerRadius > 0 ? 2 : 0
              color: Util.alpha(
                Commons.Color.popups.text,
                searchScrollBar.pressed ? 0.55 : (searchScrollBar.hovered ? 0.38 : 0.22)
              )
              opacity: searchScrollBar.size < 1.0 ? 1.0 : 0.0
              Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
            }
          }

          delegate: Rectangle {
            id: row
            required property int index
            required property var modelData
            readonly property bool isSelected: index === win.selectedIndex
            readonly property string typeText: {
              if (!win.dock) return ""
              if (modelData.running) return win.dock.tr("search.typeRunning")
              if (modelData.pinned) return win.dock.tr("search.typePinned")
              return win.dock.tr("search.typeApp")
            }

            width: resultsList.width - (resultsList.contentHeight > resultsList.height ? 8 : 0)
            height: Math.max(42, Style.spacing.popupRowHeight + 12)
            radius: Style.cornerRadius > 0
              ? Math.max(4, Math.min(Style.cornerRadius - 3, Math.round(height * 0.28)))
              : 0
            color: isSelected
              ? Style.selectedFillFor(Commons.Color.popups.text, Commons.Color.accent)
              : (rowMouse.containsMouse ? Style.hoverFill : "transparent")

            // Launch click area excluding right-side pin toggle.
            MouseArea {
              id: rowMouse
              anchors.fill: parent
              anchors.rightMargin: 38
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: win.selectedIndex = row.index
              onClicked: {
                if (!win.dock || !row.modelData.entry) return
                win.dock.launchKey(row.modelData.entry.id)
                win.closePopup()
              }
            }

            AppIcon {
              id: rowIcon
              anchors.left: parent.left
              anchors.leftMargin: Style.spacing.md
              anchors.verticalCenter: parent.verticalCenter
              width: 26
              height: 26
              decodeSize: 52
              source: win.dock ? win.dock.iconForKey(row.modelData.entry.id) : ""
            }

            Row {
              anchors.left: rowIcon.right
              anchors.leftMargin: Style.spacing.md
              anchors.right: typeLabel.left
              anchors.rightMargin: Style.spacing.md
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.spacing.sm
              clip: true

              PlainText {
                id: nameLabel
                anchors.verticalCenter: parent.verticalCenter
                text: DockModel.sanitizePlainText(row.modelData.name, 64)
                color: Commons.Color.popups.text
                font.pixelSize: Style.font.body
                font.bold: row.isSelected
                elide: Text.ElideRight
              }

              PlainText {
                anchors.verticalCenter: parent.verticalCenter
                visible: row.modelData.generic.length > 0 && nameLabel.implicitWidth < parent.width - 60
                width: Math.max(0, parent.width - nameLabel.implicitWidth - Style.spacing.sm)
                text: DockModel.sanitizePlainText(row.modelData.generic, 64)
                color: Util.alpha(Commons.Color.popups.text, 0.45)
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }
            }

            PlainText {
              id: typeLabel
              anchors.right: pinBtn.left
              anchors.rightMargin: Style.spacing.sm
              anchors.verticalCenter: parent.verticalCenter
              text: row.typeText
              color: row.modelData.running
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.popups.text, 0.45)
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              id: pinBtn
              anchors.right: parent.right
              anchors.rightMargin: Style.spacing.sm
              anchors.verticalCenter: parent.verticalCenter
              width: 26
              height: 26
              radius: Style.cornerRadius > 0 ? Math.min(6, Style.cornerRadius) : 0
              color: pinMouse.containsMouse ? Style.selectedFill : "transparent"

              PlainText {
                anchors.centerIn: parent
                text: row.modelData.pinned ? "󰐃" : "󰐄"
                color: row.modelData.pinned
                  ? Commons.Color.accent
                  : Util.alpha(Commons.Color.popups.text, 0.50)
                font.pixelSize: Style.font.body
              }

              MouseArea {
                id: pinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (!win.dock) return
                  if (row.modelData.pinned) win.dock.unpinKey(row.modelData.entry.id)
                  else win.dock.pinKey(row.modelData.entry.id)
                }
              }
            }
          }
        }
      }

      PanelSeparator {
        id: botSep
        anchors.bottom: footer.top
        anchors.left: parent.left
        anchors.right: parent.right
        foreground: Commons.Color.popups.text
      }

      // Zone 3: Raycast-style action footer with count and keycap hints.
      Item {
        id: footer
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.space(34)

        PlainText {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          text: win.dock
            ? win.dock.trn("search.resultsCount", win.filteredEntries.length).arg(Commons.I18n.formatNumber(win.filteredEntries.length))
            : ""
          color: Util.alpha(Commons.Color.popups.text, 0.50)
          font.pixelSize: Style.font.caption
        }

        Row {
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.panelPadding
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.md

          Row {
            spacing: Style.spacing.xs
            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              text: win.dock ? win.dock.tr("search.hintOpen") : "Open"
              color: Commons.Color.popups.text
              font.pixelSize: Style.font.caption
              font.bold: true
            }
            KeyCap { label: "↵" }
          }

          Row {
            spacing: Style.spacing.xs
            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              text: win.dock ? win.dock.tr("search.hintPin") : "Pin"
              color: Util.alpha(Commons.Color.popups.text, 0.65)
              font.pixelSize: Style.font.caption
            }
            KeyCap { label: "Ctrl+P" }
          }

          Row {
            spacing: Style.spacing.xs
            PlainText {
              anchors.verticalCenter: parent.verticalCenter
              text: win.dock ? win.dock.tr("search.hintClose") : "Close"
              color: Util.alpha(Commons.Color.popups.text, 0.65)
              font.pixelSize: Style.font.caption
            }
            KeyCap { label: "Esc" }
          }
        }
      }
    }
  }

  component KeyCap: Rectangle {
    property string label: ""
    height: 20
    width: Math.max(22, keyText.implicitWidth + 10)
    radius: Style.cornerRadius > 0 ? Math.min(5, Style.cornerRadius) : 0
    color: Util.alpha(Commons.Color.popups.text, 0.08)
    border.width: 1
    border.color: Util.alpha(Commons.Color.popups.text, 0.14)

    PlainText {
      id: keyText
      anchors.centerIn: parent
      text: label
      color: Util.alpha(Commons.Color.popups.text, 0.72)
      font.pixelSize: Math.max(9, Style.font.caption - 1)
    }
  }
}
