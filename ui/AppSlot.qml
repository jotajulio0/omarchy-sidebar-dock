import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../model/DockModel.js" as DockModel

// One application slot in either the pinned or unpinned section of the dock.
// Supports macOS-style magnification, Sidebar-style focused window title pill,
// lightweight multi-window indicators (dots / count badge), launch pulse,
// tooltips, context menus, and drag-and-drop reordering/pinning.
Item {
  id: root

  required property int index
  required property string key

  property var dock: null
  property var dockWindow: null
  property bool isPinnedSection: true
  property bool vertical: false
  property int iconSize: 38
  property int baseSlot: 42
  property real targetScale: 1.0
  property real maxMagnifyScale: 1.45
  property int popOrigin: Item.Bottom
  property real dockRadius: 0
  property string indicatorStyle: "pill"
  property string indicatorColorMode: "accent"
  property bool showFocusedTitle: true
  property int focusedTitleMaxWidth: 130
  property string multiWindowIndicator: "dots"
  property bool nowPlayingVisible: false
  property bool previewEnabled: false
  property int previewDelay: 400
  property bool dragActive: false

  readonly property var itemData: dock ? dock.itemFor(key) : null
  readonly property bool running: !!itemData && itemData.running
  readonly property bool focused: !!itemData && itemData.focused
  readonly property int windowCount: itemData ? itemData.windowCount : 0
  readonly property int focusedIndex: itemData ? itemData.focusedIndex : -1
  readonly property string focusedAddress: itemData ? itemData.focusedAddress : ""
  readonly property int activeDotIdx: focused ? DockModel.activeDotIndex(focusedIndex, windowCount) : -1
  readonly property bool launching: !!dock && dock.isLaunching(key)
  readonly property string appName: dock ? dock.nameForKey(key) : key
  readonly property string focusedTitle: dock && itemData ? dock.focusedTitleFor(itemData, nowPlayingVisible) : ""
  readonly property bool hovered: mouse.containsMouse && !dragActive
  readonly property bool previewEligible: previewEnabled && running && windowCount > 0 && !dragActive

  // Tracks window-to-window focus switches strictly within this app when it
  // has 2+ open windows, triggering a subtle one-shot pill animation.
  property string _lastFocusedAddr: ""
  property bool _wasFocused: false

  onFocusedChanged: {
    _wasFocused = focused
    _lastFocusedAddr = focusedAddress
  }
  onFocusedAddressChanged: {
    if (focused && _wasFocused && windowCount >= 2 && focusedAddress !== "" && focusedAddress !== _lastFocusedAddr && !Style.reduceMotion) {
      focusSwitchAnim.restart()
    }
    _wasFocused = focused
    _lastFocusedAddr = focusedAddress
  }

  readonly property bool titlePillActive: !vertical
    && showFocusedTitle
    && focused
    && focusedTitle.length > 0
    && !dragActive

  readonly property real measuredTitleWidth: titlePillActive
    ? Math.min(focusedTitleMaxWidth, Math.ceil(titleMetrics.advanceWidth))
    : 0
  readonly property real pillExtraWidth: titlePillActive
    ? Math.max(0, measuredTitleWidth + 18)
    : 0

  // Velocity-preserving SmoothedAnimation keeps magnify fluid as the pointer glides across icons.
  property real displayScale: (dragActive || titlePillActive) ? 1.0 : targetScale
  Behavior on displayScale {
    enabled: !Style.reduceMotion && !root.dragActive
    SmoothedAnimation {
      duration: Style.duration(130)
      velocity: -1
      reversingMode: SmoothedAnimation.Immediate
    }
  }

  property real displayedPillExtra: pillExtraWidth
  Behavior on displayedPillExtra {
    enabled: !Style.reduceMotion && !root.dragActive
    NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
  }

  readonly property real extraMagnifyAxis: (displayScale - 1.0) * iconSize * 0.92
  readonly property real slotWidth: vertical ? baseSlot : baseSlot + extraMagnifyAxis + displayedPillExtra
  readonly property real slotHeight: vertical ? baseSlot + extraMagnifyAxis : baseSlot

  readonly property int dotCount: (windowCount > 1 && (multiWindowIndicator === "dots" || multiWindowIndicator === "both"))
    ? DockModel.multiWindowDotCount(windowCount)
    : (running ? 1 : 0)
  readonly property bool showBadge: windowCount > 1
    && (multiWindowIndicator === "badge" || multiWindowIndicator === "both")
  readonly property string tooltipLabel: {
    if (!dock) return appName
    if (windowCount <= 1) return appName
    return dock.trn("app.windowsTooltip", windowCount).arg(appName).arg(Commons.I18n.formatNumber(windowCount))
  }

  property point _pressInWindow: Qt.point(0, 0)
  property point _pointerInWindow: Qt.point(0, 0)
  property bool _dragged: false
  property bool _isLifted: false
  property real _pulse: 1.0

  readonly property real _slotCenterAxisInWindow: {
    if (!root._isLifted || !root.dockWindow) return 0
    const _dep = root.dockWindow.islandContentOriginX
      + root.dockWindow.islandContentOriginY
      + root.x + root.y + root.width + root.height
      + (root.parent ? root.parent.x + root.parent.y : 0)
      + (root.parent && root.parent.parent ? root.parent.parent.x + root.parent.parent.y : 0)
    if (_dep !== _dep) return 0
    const c = root.mapToItem(root.dockWindow.contentItem, root.width / 2, root.height / 2)
    return root.vertical ? c.y : c.x
  }
  readonly property real _dragOffset: root._isLifted
    ? ((root.vertical ? root._pointerInWindow.y : root._pointerInWindow.x) - root._slotCenterAxisInWindow)
    : 0

  readonly property color indicatorColor: indicatorColorMode === "foreground"
    ? Commons.Color.foreground : Commons.Color.accent

  TextMetrics {
    id: titleMetrics
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
    text: root.focusedTitle
  }

  implicitWidth: slotWidth
  implicitHeight: slotHeight
  z: _isLifted ? 20 : (hovered ? 4 : Math.round((displayScale - 1.0) * 10))

  // Focused window pill backdrop (Sidebar style).
  Rectangle {
    id: pillBg
    visible: root.displayedPillExtra > 1
    anchors.fill: parent
    anchors.topMargin: 1
    anchors.bottomMargin: 1
    radius: root.dockRadius > 0
      ? Math.min(Math.round(height * 0.34), Math.max(4, root.dockRadius - 2))
      : 0
    color: Util.alpha(Commons.Color.accent, root.hovered ? 0.24 : 0.18)
    border.width: 1
    border.color: Util.alpha(Commons.Color.accent, 0.36)
    opacity: root.titlePillActive ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  }

  // App icon with magnification transform anchored at the dock edge.
  Item {
    id: iconWrap
    x: (root.titlePillActive ? 6 : Math.round((root.width - width) / 2))
      + (root._isLifted && !root.vertical ? Math.round(root._dragOffset) : 0)
    y: Math.round((root.height - height) / 2)
      + (root._isLifted && root.vertical ? Math.round(root._dragOffset) : 0)
    width: root.iconSize
    height: root.iconSize
    scale: root._isLifted ? 1.12 : root.displayScale
    transformOrigin: root._isLifted ? Item.Center : root.popOrigin
    opacity: root._isLifted ? 0.85 : (root.launching ? root._pulse : 1.0)

    AppIcon {
      anchors.fill: parent
      decodeSize: Math.min(192, Math.round(root.iconSize * Math.max(2, root.maxMagnifyScale)))
      source: root.dock ? root.dock.iconForKey(root.key) : ""
    }

    // Lightweight multi-window count badge (pure Rectangle, zero GPU overhead).
    Rectangle {
      visible: root.showBadge
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: -3
      anchors.rightMargin: -4
      width: Math.max(14, badgeText.implicitWidth + 6)
      height: 14
      radius: 7
      color: Commons.Color.accent
      border.width: 1
      border.color: Commons.Color.background

      PlainText {
        id: badgeText
        anchors.centerIn: parent
        text: root.windowCount > 9 ? "9+" : String(root.windowCount)
        color: Commons.Color.background
        font.pixelSize: Math.max(8, Style.font.caption - 2)
        font.bold: true
      }
    }
  }

  // Focused window title text inside expanded pill.
  PlainText {
    id: titleLabel
    visible: root.titlePillActive && root.displayedPillExtra > 12
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: iconWrap.right
    anchors.leftMargin: 7
    anchors.right: parent.right
    anchors.rightMargin: 9
    elide: Text.ElideRight
    maximumLineCount: 1
    text: root.focusedTitle
    color: Commons.Color.foreground
    font.pixelSize: Style.font.caption
    font.bold: true
    opacity: root.titlePillActive ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
  }

  // Running / focused / multi-window dot indicators.
  // Stays visible on focused title pills when 2+ windows are open so the
  // user can see which window slot is active.
  Grid {
    id: indicatorRow
    visible: root.dotCount > 0 && (!root.titlePillActive || root.windowCount >= 2)
    spacing: 3
    flow: root.vertical ? Grid.TopToBottom : Grid.LeftToRight
    rows: root.vertical ? -1 : 1
    columns: root.vertical ? 1 : -1

    x: root.vertical
      ? (root.dockWindow && root.dockWindow.position === "right" ? root.width - width + 2 : -2)
      : Math.round((root.width - width) / 2)
    y: root.vertical
      ? Math.round((root.height - height) / 2)
      : (root.dockWindow && root.dockWindow.position === "top" ? -2 : root.height - height + 2)

    SequentialAnimation {
      id: focusSwitchAnim
      NumberAnimation { target: indicatorRow; property: "scale"; to: 1.38; duration: Style.duration(90); easing.type: Easing.OutCubic }
      NumberAnimation { target: indicatorRow; property: "scale"; to: 1.0; duration: Style.duration(130); easing.type: Easing.OutCubic }
    }

    Repeater {
      model: root.dotCount
      delegate: Rectangle {
        required property int index
        readonly property bool isActiveDot: root.focused
          ? (root.activeDotIdx >= 0 ? index === root.activeDotIdx : index === 0)
          : (index === 0)
        readonly property bool pillShape: isActiveDot && root.indicatorStyle === "pill" && root.focused

        color: (isActiveDot && root.focused)
          ? root.indicatorColor
          : Util.alpha(Commons.Color.foreground, isActiveDot ? 0.72 : 0.45)

        width: root.vertical
          ? (pillShape ? 3 : 4)
          : (pillShape ? (root.dotCount > 1 ? 10 : Math.max(12, Math.round(root.iconSize * 0.36))) : 4)
        height: root.vertical
          ? (pillShape ? (root.dotCount > 1 ? 10 : Math.max(12, Math.round(root.iconSize * 0.36))) : 4)
          : (pillShape ? 3 : 4)
        radius: Math.min(width, height) / 2

        Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      }
    }
  }

  SequentialAnimation {
    running: root.launching && !Style.reduceMotion
    loops: Animation.Infinite
    onRunningChanged: if (!running) root._pulse = 1.0
    NumberAnimation { target: root; property: "_pulse"; from: 1.0; to: 0.62; duration: Style.duration(480); easing.type: Easing.InOutSine }
    NumberAnimation { target: root; property: "_pulse"; to: 1.0; duration: Style.duration(480); easing.type: Easing.InOutSine }
  }

  // macOS-style window preview: opens only once the pointer rests on the slot.
  Timer {
    id: previewTimer
    interval: root.previewDelay
    repeat: false
    onTriggered: {
      if (!root.hovered || !root.previewEligible || !root.dockWindow || !root.dock) return
      root.dockWindow.openWindowPreview(root.itemData, root)
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root._isLifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    onEntered: {
      if (root.dockWindow && !root.dragActive) root.dockWindow.showTooltip(root, root.tooltipLabel)
      if (root.dock) root.dock.keepWindowPreviewOpen(root.key)
      if (root.previewEligible && root.dockWindow) previewTimer.restart()
    }
    onExited: {
      previewTimer.stop()
      if (root.dockWindow) root.dockWindow.hideTooltip(root)
      if (root.dock) root.dock.scheduleWindowPreviewClose()
    }

    onPressed: function(event) {
      root._dragged = false
      if (event.button === Qt.LeftButton && root.dockWindow) {
        const wPt = root.mapToItem(root.dockWindow.contentItem, event.x, event.y)
        root._pressInWindow = wPt
        root._pointerInWindow = wPt
      }
    }

    onPositionChanged: function(event) {
      if (!(pressedButtons & Qt.LeftButton) || !root.dockWindow) return
      const wPt = root.mapToItem(root.dockWindow.contentItem, event.x, event.y)
      root._pointerInWindow = wPt
      const pressDelta = root.vertical
        ? wPt.y - root._pressInWindow.y
        : wPt.x - root._pressInWindow.x
      if (!root._isLifted) {
        if (Math.abs(pressDelta) < Style.space(6)) return
        root._dragged = true
        root._isLifted = true
        root.dockWindow.hideTooltip(root)
        root.dockWindow.closeMenu()
        if (root.dock) {
          root.dock.closeFolderPopup()
          root.dock.closeDirPopup()
          root.dock.closeWindowPreview()
        }
        root.dockWindow.beginAppDrag(root.key, root.isPinnedSection, root.index)
      }
      root.dockWindow.updateAppDragFromWindow(wPt)
    }

    onReleased: function(event) {
      if (!root._isLifted) return
      const wPt = root.dockWindow
        ? root.mapToItem(root.dockWindow.contentItem, event.x, event.y)
        : root._pointerInWindow
      root._isLifted = false
      if (root.dockWindow) root.dockWindow.finishAppDragFromWindow(wPt)
    }

    onCanceled: {
      if (root._isLifted) {
        root._isLifted = false
        if (root.dockWindow) root.dockWindow.cancelAppDrag()
      }
    }

    onClicked: function(event) {
      if (root._dragged) {
        root._dragged = false
        return
      }
      if (root.dock) root.dock.closeWindowPreview()
      if (root.dockWindow) root.dockWindow.hideTooltip(root)
      if (event.button === Qt.RightButton) {
        if (root.dockWindow && root.itemData) root.dockWindow.openAppMenu(root.itemData, root)
        return
      }
      if (root.dockWindow) root.dockWindow.closeMenu()
      if (!root.dock || !root.itemData) return
      if (event.button === Qt.MiddleButton) root.dock.launchKey(root.key)
      else root.dock.activateItem(root.itemData)
    }
  }
}
