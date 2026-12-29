import QtQuick
import qs.Commons
import qs.Commons as Commons

// Orientation-aware divider separating pinned apps, unpinned running apps,
// and the Trash slot.
Item {
  id: root

  property bool vertical: false
  property int iconSize: 38
  property bool shown: true

  readonly property int crossLength: Math.max(18, Math.round(iconSize * 0.58))

  visible: shown
  implicitWidth: shown ? (vertical ? crossLength : 7) : 0
  implicitHeight: shown ? (vertical ? 7 : crossLength) : 0
  width: implicitWidth
  height: implicitHeight

  Rectangle {
    anchors.centerIn: parent
    width: root.vertical ? root.crossLength : 1
    height: root.vertical ? 1 : root.crossLength
    radius: 1
    color: Util.alpha(Commons.Color.foreground, 0.22)
  }
}
