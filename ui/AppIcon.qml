import QtQuick
import qs.Commons

// Asynchronous, mipmapped app icon with bounded decode size and crossfade on
// theme/icon-pack switches so icons never flash blank.
Item {
  id: root

  property url source
  property int decodeSize: 76

  function reveal() {
    if (current.status !== Image.Loading && previous.source.toString() !== "") {
      fadeIn.restart()
    }
  }

  onSourceChanged: {
    fadeIn.stop()
    if (current.status === Image.Ready) previous.source = current.source
    current.opacity = previous.source.toString() !== "" ? 0 : 1
    current.source = root.source
    root.reveal()
  }

  Component.onCompleted: current.source = root.source

  Image {
    id: previous
    anchors.fill: parent
    sourceSize: current.sourceSize
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    cache: true
    smooth: true
    mipmap: true
  }

  Image {
    id: current
    anchors.fill: parent
    sourceSize: Qt.size(Math.max(32, root.decodeSize), Math.max(32, root.decodeSize))
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    cache: true
    smooth: true
    mipmap: true
    onStatusChanged: root.reveal()
  }

  NumberAnimation {
    id: fadeIn
    target: current
    property: "opacity"
    to: 1
    duration: Style.duration(220)
    easing.type: Easing.OutCubic
    onFinished: previous.source = ""
  }
}
