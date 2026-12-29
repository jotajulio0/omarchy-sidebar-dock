import QtQuick
import qs.Commons
import qs.Commons as Commons

// Safe plain-text wrapper used for all plugin-owned text sinks so untrusted
// window titles, app names, and MPRIS metadata can never trigger rich-text parsing.
Text {
  textFormat: Text.PlainText
  color: Commons.Color.foreground
  font.family: Style.font.family
  font.pixelSize: Style.font.body
}
