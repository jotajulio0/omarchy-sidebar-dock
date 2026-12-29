import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Lazy-loaded settings window for Sidebar Dock.
// Built entirely from Omarchy's qs.Ui kit and live theme palette.
PanelWindow {
  id: win

  property var dock: null
  property var dockConfig: null
  readonly property var cfg: dockConfig ? dockConfig.data : null

  function tr(key) {
    return dock ? dock.tr(key) : key
  }
  function setVal(path, value) {
    if (dockConfig) dockConfig.setValue(path, value)
  }
  function closeWindow() {
    if (dock) dock.closeSettings()
  }

  readonly property var positionOptions: {
    var barEdge = dock ? dock.barEdge : ""
    var all = [
      { value: "bottom", label: tr("settings.layout.position.bottom") },
      { value: "top", label: tr("settings.layout.position.top") },
      { value: "left", label: tr("settings.layout.position.left") },
      { value: "right", label: tr("settings.layout.position.right") }
    ]
    return all.filter(function(item) { return item.value !== barEdge })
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
    onCleared: win.closeWindow()
  }

  // Soft theme-matched backdrop click target to close on outside click.
  Rectangle {
    anchors.fill: parent
    color: Util.alpha(Commons.Color.background, 0.35)
    MouseArea {
      anchors.fill: parent
      onClicked: win.closeWindow()
    }
  }

  BorderSurface {
    id: card
    anchors.centerIn: parent
    width: Math.min(parent.width - 48, Style.space(520))
    height: Math.min(parent.height - 64, Style.space(660))
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.panelPadding
    focus: true

    Keys.onEscapePressed: win.closeWindow()

    // Swallow clicks on the card so they don't trigger backdrop dismiss.
    MouseArea { anchors.fill: parent; onClicked: function() {} }

    Column {
      anchors.fill: parent
      anchors.leftMargin: card.contentLeftInset
      anchors.rightMargin: card.contentRightInset
      anchors.topMargin: card.contentTopInset
      anchors.bottomMargin: card.contentBottomInset
      spacing: Style.spacing.md

      // Header.
      Item {
        width: parent.width
        height: headerCol.implicitHeight

        Column {
          id: headerCol
          width: parent.width - Style.space(36)
          spacing: 2

          PlainText {
            text: win.tr("settings.title")
            color: Commons.Color.popups.text
            font.pixelSize: Style.font.heading
            font.bold: true
          }
          PlainText {
            text: win.tr("settings.subtitle")
            color: Util.alpha(Commons.Color.popups.text, 0.65)
            font.pixelSize: Style.font.caption
          }
        }

        Button {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: "✕"
          horizontalPadding: Style.spacing.sm
          verticalPadding: Style.spacing.xs
          onClicked: win.closeWindow()
        }
      }

      PanelSeparator { foreground: Commons.Color.popups.text }

      // Scrollable controls with Omarchy-styled vertical scrollbar.
      Flickable {
        id: scroll
        width: parent.width
        height: parent.height - headerCol.implicitHeight - footerRow.height - Style.spacing.md * 4 - 2
        contentWidth: width
        contentHeight: form.implicitHeight + Style.spacing.sm
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        WheelScroll { flickable: scroll }

        ScrollBar.vertical: ScrollBar {
          id: settingsScrollBar
          policy: ScrollBar.AsNeeded
          width: 6
          padding: 1
          background: Item {}
          contentItem: Rectangle {
            implicitWidth: 4
            radius: Style.cornerRadius > 0 ? 2 : 0
            color: Util.alpha(
              Commons.Color.popups.text,
              settingsScrollBar.pressed ? 0.55 : (settingsScrollBar.hovered ? 0.38 : 0.22)
            )
            opacity: settingsScrollBar.size < 1.0 ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
          }
        }

        Column {
          id: form
          width: scroll.width - (scroll.contentHeight > scroll.height ? 12 : 0)
          spacing: Style.spacing.md

          // APPEARANCE
          PanelSectionHeader { text: win.tr("settings.section.appearance"); foreground: Commons.Color.popups.text }

          DropdownRow {
            label: win.tr("settings.appearance.background")
            value: win.cfg ? win.cfg.appearance.background : "glassy"
            options: [
              { value: "glassy", label: win.tr("settings.appearance.background.glassy") },
              { value: "opaque", label: win.tr("settings.appearance.background.opaque") },
              { value: "auto", label: win.tr("settings.appearance.background.auto") },
              { value: "none", label: win.tr("settings.appearance.background.none") }
            ]
            onSelected: function(v) { win.setVal("appearance.background", v) }
          }

          SliderRow {
            label: win.tr("settings.appearance.opacity")
            displayValue: Math.round((win.cfg ? win.cfg.appearance.opacity : 0.72) * 100) + "%"
            minimum: 0.2
            maximum: 1.0
            step: 0.02
            integer: false
            value: win.cfg ? win.cfg.appearance.opacity : 0.72
            onValueEdited: function(v) { win.setVal("appearance.opacity", Math.round(v * 100) / 100) }
          }

          DropdownRow {
            label: win.tr("settings.appearance.radiusMode")
            value: win.cfg ? win.cfg.appearance.radiusMode : "theme"
            options: [
              { value: "theme", label: win.tr("settings.appearance.radiusMode.theme") },
              { value: "rounded", label: win.tr("settings.appearance.radiusMode.rounded") },
              { value: "pill", label: win.tr("settings.appearance.radiusMode.pill") },
              { value: "sharp", label: win.tr("settings.appearance.radiusMode.sharp") }
            ]
            onSelected: function(v) { win.setVal("appearance.radiusMode", v) }
          }

          ToggleRow {
            label: win.tr("settings.appearance.showBorder")
            checked: win.cfg ? win.cfg.appearance.showBorder : true
            onToggled: win.setVal("appearance.showBorder", !(win.cfg && win.cfg.appearance.showBorder))
          }

          SliderRow {
            label: win.tr("settings.appearance.iconSize")
            displayValue: (win.cfg ? win.cfg.appearance.iconSize : 38) + "px"
            minimum: 28
            maximum: 56
            step: 2
            integer: true
            value: win.cfg ? win.cfg.appearance.iconSize : 38
            onValueEdited: function(v) { win.setVal("appearance.iconSize", Math.round(v)) }
          }

          SliderRow {
            label: win.tr("settings.appearance.edgeMargin")
            displayValue: (win.cfg ? win.cfg.appearance.edgeMargin : 8) + "px"
            minimum: 0
            maximum: 24
            step: 1
            integer: true
            value: win.cfg ? win.cfg.appearance.edgeMargin : 8
            onValueEdited: function(v) { win.setVal("appearance.edgeMargin", Math.round(v)) }
          }

          SliderRow {
            label: win.tr("settings.appearance.windowGap")
            displayValue: (win.cfg ? win.cfg.appearance.windowGap : 6) + "px"
            minimum: 0
            maximum: 24
            step: 1
            integer: true
            value: win.cfg ? win.cfg.appearance.windowGap : 6
            onValueEdited: function(v) { win.setVal("appearance.windowGap", Math.round(v)) }
          }

          SliderRow {
            label: win.tr("settings.appearance.itemSpacing")
            displayValue: (win.cfg ? win.cfg.appearance.itemSpacing : 4) + "px"
            minimum: 0
            maximum: 12
            step: 1
            integer: true
            value: win.cfg ? win.cfg.appearance.itemSpacing : 4
            onValueEdited: function(v) { win.setVal("appearance.itemSpacing", Math.round(v)) }
          }

          PanelSeparator { foreground: Commons.Color.popups.text }

          // MAGNIFICATION
          PanelSectionHeader { text: win.tr("settings.section.magnify"); foreground: Commons.Color.popups.text }

          ToggleRow {
            label: win.tr("settings.magnify.enabled")
            checked: win.cfg ? win.cfg.magnify.enabled : true
            onToggled: win.setVal("magnify.enabled", !(win.cfg && win.cfg.magnify.enabled))
          }

          SliderRow {
            label: win.tr("settings.magnify.scale")
            displayValue: (win.cfg ? win.cfg.magnify.scale.toFixed(2) : "1.45") + "×"
            minimum: 1.0
            maximum: 1.8
            step: 0.05
            integer: false
            value: win.cfg ? win.cfg.magnify.scale : 1.45
            onValueEdited: function(v) { win.setVal("magnify.scale", Math.round(v * 20) / 20) }
          }

          SliderRow {
            label: win.tr("settings.magnify.radius")
            displayValue: (win.cfg ? win.cfg.magnify.radius.toFixed(1) : "2.5")
            minimum: 1.5
            maximum: 4.0
            step: 0.5
            integer: false
            value: win.cfg ? win.cfg.magnify.radius : 2.5
            onValueEdited: function(v) { win.setVal("magnify.radius", Math.round(v * 2) / 2) }
          }

          PanelSeparator { foreground: Commons.Color.popups.text }

          // POSITION & VISIBILITY
          PanelSectionHeader { text: win.tr("settings.section.layout"); foreground: Commons.Color.popups.text }

          DropdownRow {
            label: win.tr("settings.layout.position")
            value: win.cfg ? win.cfg.position : "bottom"
            options: win.positionOptions
            onSelected: function(v) { win.setVal("position", v) }
          }

          DropdownRow {
            label: win.tr("settings.layout.visibility")
            value: win.cfg ? win.cfg.visibility : "always"
            options: [
              { value: "always", label: win.tr("settings.layout.visibility.always") },
              { value: "first-app", label: win.tr("settings.layout.visibility.first-app") },
              { value: "hidden", label: win.tr("settings.layout.visibility.hidden") },
              { value: "dodge-maximized", label: win.tr("settings.layout.visibility.dodge-maximized") }
            ]
            onSelected: function(v) { win.setVal("visibility", v) }
          }

          DropdownRow {
            label: win.tr("settings.layout.monitors")
            value: win.cfg ? win.cfg.monitors : "all"
            options: [
              { value: "all", label: win.tr("settings.layout.monitors.all") },
              { value: "focused", label: win.tr("settings.layout.monitors.focused") },
              { value: "primary", label: win.tr("settings.layout.monitors.primary") }
            ]
            onSelected: function(v) { win.setVal("monitors", v) }
          }

          PanelSeparator { foreground: Commons.Color.popups.text }

          // APPS & SEARCH
          PanelSectionHeader { text: win.tr("settings.section.apps"); foreground: Commons.Color.popups.text }

          ToggleRow {
            label: win.tr("settings.search.enabled")
            checked: win.cfg ? win.cfg.search.enabled : true
            onToggled: win.setVal("search.enabled", !(win.cfg && win.cfg.search.enabled))
          }

          DropdownRow {
            label: win.tr("settings.search.action")
            value: win.cfg ? win.cfg.search.action : "omarchy-menu"
            options: [
              { value: "omarchy-menu", label: win.tr("settings.search.action.omarchy-menu") },
              { value: "popup", label: win.tr("settings.search.action.popup") }
            ]
            onSelected: function(v) { win.setVal("search.action", v) }
          }

          ToggleRow {
            label: win.tr("settings.apps.showUnpinned")
            checked: win.cfg ? win.cfg.apps.showUnpinned : true
            onToggled: win.setVal("apps.showUnpinned", !(win.cfg && win.cfg.apps.showUnpinned))
          }

          ToggleRow {
            label: win.tr("settings.apps.showSeparator")
            checked: win.cfg ? win.cfg.apps.showSeparator : true
            onToggled: win.setVal("apps.showSeparator", !(win.cfg && win.cfg.apps.showSeparator))
          }

          DropdownRow {
            label: win.tr("settings.apps.indicatorStyle")
            value: win.cfg ? win.cfg.apps.indicatorStyle : "pill"
            options: [
              { value: "pill", label: win.tr("settings.apps.indicatorStyle.pill") },
              { value: "dot", label: win.tr("settings.apps.indicatorStyle.dot") }
            ]
            onSelected: function(v) { win.setVal("apps.indicatorStyle", v) }
          }

          DropdownRow {
            label: win.tr("settings.apps.indicatorColor")
            value: win.cfg ? win.cfg.apps.indicatorColor : "accent"
            options: [
              { value: "accent", label: win.tr("settings.apps.indicatorColor.accent") },
              { value: "foreground", label: win.tr("settings.apps.indicatorColor.foreground") }
            ]
            onSelected: function(v) { win.setVal("apps.indicatorColor", v) }
          }

          ToggleRow {
            label: win.tr("settings.apps.showFocusedTitle")
            checked: win.cfg ? win.cfg.apps.showFocusedTitle : true
            onToggled: win.setVal("apps.showFocusedTitle", !(win.cfg && win.cfg.apps.showFocusedTitle))
          }

          SliderRow {
            label: win.tr("settings.apps.focusedTitleMaxWidth")
            displayValue: (win.cfg ? win.cfg.apps.focusedTitleMaxWidth : 130) + "px"
            minimum: 80
            maximum: 220
            step: 10
            integer: true
            value: win.cfg ? win.cfg.apps.focusedTitleMaxWidth : 130
            onValueEdited: function(v) { win.setVal("apps.focusedTitleMaxWidth", Math.round(v)) }
          }

          DropdownRow {
            label: win.tr("settings.apps.multiWindowIndicator")
            value: win.cfg ? win.cfg.apps.multiWindowIndicator : "dots"
            options: [
              { value: "dots", label: win.tr("settings.apps.multiWindowIndicator.dots") },
              { value: "badge", label: win.tr("settings.apps.multiWindowIndicator.badge") },
              { value: "both", label: win.tr("settings.apps.multiWindowIndicator.both") },
              { value: "off", label: win.tr("settings.apps.multiWindowIndicator.off") }
            ]
            onSelected: function(v) { win.setVal("apps.multiWindowIndicator", v) }
          }

          PanelSeparator { foreground: Commons.Color.popups.text }

          // NOW PLAYING
          PanelSectionHeader { text: win.tr("settings.section.nowPlaying"); foreground: Commons.Color.popups.text }

          DropdownRow {
            label: win.tr("settings.nowPlaying.visibility")
            value: win.cfg ? win.cfg.nowPlaying.visibility : "auto"
            options: [
              { value: "auto", label: win.tr("settings.nowPlaying.visibility.auto") },
              { value: "always", label: win.tr("settings.nowPlaying.visibility.always") },
              { value: "off", label: win.tr("settings.nowPlaying.visibility.off") }
            ]
            onSelected: function(v) { win.setVal("nowPlaying.visibility", v) }
          }

          SliderRow {
            label: win.tr("settings.nowPlaying.maxWidth")
            displayValue: (win.cfg ? win.cfg.nowPlaying.maxWidth : 220) + "px"
            minimum: 160
            maximum: 320
            step: 10
            integer: true
            value: win.cfg ? win.cfg.nowPlaying.maxWidth : 220
            onValueEdited: function(v) { win.setVal("nowPlaying.maxWidth", Math.round(v)) }
          }

          ToggleRow {
            label: win.tr("settings.nowPlaying.showAlbumArt")
            checked: win.cfg ? win.cfg.nowPlaying.showAlbumArt : true
            onToggled: win.setVal("nowPlaying.showAlbumArt", !(win.cfg && win.cfg.nowPlaying.showAlbumArt))
          }

          ToggleRow {
            label: win.tr("settings.nowPlaying.scrollText")
            checked: win.cfg ? win.cfg.nowPlaying.scrollText : true
            onToggled: win.setVal("nowPlaying.scrollText", !(win.cfg && win.cfg.nowPlaying.scrollText))
          }

          PanelSeparator { foreground: Commons.Color.popups.text }

          // TRASH
          PanelSectionHeader { text: win.tr("settings.section.trash"); foreground: Commons.Color.popups.text }

          ToggleRow {
            label: win.tr("settings.trash.enabled")
            checked: win.cfg ? win.cfg.trash.enabled : true
            onToggled: win.setVal("trash.enabled", !(win.cfg && win.cfg.trash.enabled))
          }

          ToggleRow {
            label: win.tr("settings.trash.showSeparator")
            checked: win.cfg ? win.cfg.trash.showSeparator : true
            onToggled: win.setVal("trash.showSeparator", !(win.cfg && win.cfg.trash.showSeparator))
          }
        }
      }

      PanelSeparator { foreground: Commons.Color.popups.text }

      // Footer.
      Item {
        id: footerRow
        width: parent.width
        height: Style.spacing.controlHeight + 6

        Button {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          bordered: true
          text: win.tr("settings.reset")
          onClicked: if (win.dockConfig) win.dockConfig.resetDefaults()
        }

        Button {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          bordered: true
          text: win.tr("settings.close")
          onClicked: win.closeWindow()
        }
      }
    }
  }

  component ToggleRow: Item {
    id: tRow
    property string label: ""
    property bool checked: false
    signal toggled()

    width: form.width
    height: Math.max(Style.spacing.controlHeight, tSwitch.implicitHeight)

    PlainText {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - tSwitch.implicitWidth - Style.spacing.md
      elide: Text.ElideRight
      text: tRow.label
      color: Commons.Color.popups.text
      font.pixelSize: Style.font.body
    }

    ToggleSwitch {
      id: tSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: tRow.checked
      foreground: Commons.Color.popups.text
      accent: Commons.Color.accent
      onToggled: tRow.toggled()
    }
  }

  component DropdownRow: Item {
    id: dRow
    property string label: ""
    property string value: ""
    property var options: []
    signal selected(string value)

    width: form.width
    height: Style.spacing.controlHeight + 2

    PlainText {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - drop.width - Style.spacing.md
      elide: Text.ElideRight
      text: dRow.label
      color: Commons.Color.popups.text
      font.pixelSize: Style.font.body
    }

    ThemedDropdown {
      id: drop
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(Style.space(230), Math.round(form.width * 0.48))
      value: dRow.value
      options: dRow.options
      onChanged: function(v) { dRow.selected(v) }
    }
  }

  // Omarchy-styled dropdown whose popup rows inherit Style.cornerRadius so
  // hover/selection highlights match rounded system themes cleanly.
  component ThemedDropdown: Item {
    id: dd

    property string value: ""
    property var options: []
    property color foreground: Commons.Color.popups.text
    property color background: Commons.Color.popups.background
    property color accent: Commons.Color.accent
    property int rowHeight: Style.spacing.controlHeight
    property int popupRowHeight: Style.spacing.popupRowHeight
    readonly property int rowRadius: Style.cornerRadius > 0
      ? Math.max(4, Math.min(Style.cornerRadius - 3, Math.round(popupRowHeight * 0.35)))
      : 0

    signal changed(string value)

    function optionValue(o) { return (o && typeof o === "object") ? String(o.value) : String(o) }
    function optionLabel(o) { return (o && typeof o === "object") ? String(o.label) : String(o) }
    function currentLabel() {
      for (var i = 0; i < options.length; i++) {
        if (optionValue(options[i]) === value) return optionLabel(options[i])
      }
      return value
    }

    implicitWidth: Style.spacing.dropdownWidth
    implicitHeight: rowHeight

    BorderSurface {
      id: trigger
      anchors.fill: parent
      radius: Style.cornerRadius
      color: Style.controlFill(trigger.activeFocus, triggerHover.hovered, dd.foreground, dd.accent)
      borderSpec: Border.controlSpec(trigger.activeFocus ? "focus" : (triggerHover.hovered ? "hover-cursor" : "normal"), dd.foreground, dd.accent)
      activeFocusOnTab: true

      HoverHandler { id: triggerHover }

      PlainText {
        anchors.left: parent.left
        anchors.right: chevron.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: trigger.borderLeft + Style.spacing.controlPaddingX
        anchors.rightMargin: Style.spacing.sm
        text: dd.currentLabel()
        color: dd.foreground
        elide: Text.ElideRight
      }

      PlainText {
        id: chevron
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: trigger.borderRight + Style.spacing.controlGap
        text: "󰅀"
        color: Qt.darker(dd.foreground, 1.2)
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          trigger.forceActiveFocus()
          menuPopup.opened ? menuPopup.close() : menuPopup.open()
        }
      }

      Popup {
        id: menuPopup
        x: 0
        y: trigger.height + Style.spacing.xxs
        width: trigger.width
        closePolicy: Popup.CloseOnPressOutsideParent | Popup.CloseOnEscape
        padding: Style.spacing.xs
        focus: true
        implicitHeight: Math.min(
          dd.options.length * dd.popupRowHeight + Math.max(0, dd.options.length - 1) * 2,
          dd.popupRowHeight * 8 + 14
        ) + topPadding + bottomPadding

        background: BorderSurface {
          color: dd.background
          radius: Style.cornerRadius
          borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
        }

        onOpened: {
          optList.currentIndex = Math.max(0, optList.indexOfValue(dd.value))
          optList.forceActiveFocus()
        }

        contentItem: ListView {
          id: optList
          spacing: 2
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: dd.options
          currentIndex: -1

          WheelScroll { flickable: optList; stepHeight: dd.popupRowHeight }

          Keys.priority: Keys.BeforeItem
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) { menuPopup.close(); event.accepted = true }
            else if (event.key === Qt.Key_Down || event.text === "j") {
              optList.currentIndex = Math.min(dd.options.length - 1, optList.currentIndex + 1)
              event.accepted = true
            } else if (event.key === Qt.Key_Up || event.text === "k") {
              optList.currentIndex = Math.max(0, optList.currentIndex - 1)
              event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              optList.selectCurrent()
              event.accepted = true
            }
          }

          function indexOfValue(v) {
            for (var i = 0; i < dd.options.length; i++) {
              if (dd.optionValue(dd.options[i]) === v) return i
            }
            return -1
          }

          function selectCurrent() {
            if (currentIndex < 0 || currentIndex >= dd.options.length) return
            var v = dd.optionValue(dd.options[currentIndex])
            dd.value = v
            dd.changed(v)
            menuPopup.close()
          }

          delegate: Rectangle {
            id: optRow
            required property var modelData
            required property int index
            width: optList.width
            height: dd.popupRowHeight
            radius: dd.rowRadius
            color: index === optList.currentIndex
              ? Style.hoverFillFor(dd.foreground, dd.accent)
              : "transparent"

            PlainText {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.spacing.controlPaddingX
              anchors.rightMargin: Style.spacing.controlPaddingX
              text: dd.optionLabel(optRow.modelData)
              color: optRow.index === optList.currentIndex
                ? Style.hoverStateColor(dd.foreground, dd.accent)
                : dd.foreground
              elide: Text.ElideRight
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: optList.currentIndex = optRow.index
              onClicked: {
                optList.currentIndex = optRow.index
                optList.selectCurrent()
              }
            }
          }
        }
      }
    }
  }

  component SliderRow: Item {
    id: sRow
    property string label: ""
    property string displayValue: ""
    property real minimum: 0
    property real maximum: 1
    property real step: 0.1
    property bool integer: false
    property real value: 0
    signal valueEdited(real value)

    width: form.width
    height: labelRow.implicitHeight + slider.implicitHeight + 2

    Item {
      id: labelRow
      width: parent.width
      implicitHeight: Math.max(sLbl.implicitHeight, sVal.implicitHeight)

      PlainText {
        id: sLbl
        anchors.left: parent.left
        text: sRow.label
        color: Commons.Color.popups.text
        font.pixelSize: Style.font.body
      }
      PlainText {
        id: sVal
        anchors.right: parent.right
        text: sRow.displayValue
        color: Commons.Color.accent
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    PanelSlider {
      id: slider
      anchors.top: labelRow.bottom
      anchors.topMargin: 2
      width: parent.width
      minimum: sRow.minimum
      maximum: sRow.maximum
      step: sRow.step
      integer: sRow.integer
      value: sRow.value
      fillColor: Commons.Color.accent
      knobColor: Commons.Color.popups.text
      trackColor: Util.alpha(Commons.Color.popups.text, 0.16)
      onMoved: function(v) { sRow.valueEdited(v) }
      onReleased: function(v) { sRow.valueEdited(v) }
    }
  }
}
