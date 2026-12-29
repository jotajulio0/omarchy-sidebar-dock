import QtQuick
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

      // Scrollable controls.
      Flickable {
        id: scroll
        width: parent.width
        height: parent.height - headerCol.implicitHeight - footerRow.height - Style.spacing.md * 4 - 2
        contentWidth: width
        contentHeight: form.implicitHeight + Style.spacing.sm
        clip: true

        WheelScroll { flickable: scroll }

        Column {
          id: form
          width: scroll.width - Style.spacing.xs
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

    Dropdown {
      id: drop
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(Style.space(230), Math.round(form.width * 0.48))
      showLabel: false
      value: dRow.value
      options: dRow.options
      onChanged: function(v) { dRow.selected(v) }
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
