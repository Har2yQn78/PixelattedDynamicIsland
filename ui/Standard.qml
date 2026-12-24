import QtQuick

Item {
  id: standard
  required property var ink
  FontLoader { id: pixel; source: "../assets/LegionPixel.ttf" }
  property string knightName: "Knight"
  property bool animate: false
  height: 88
  clip: true
  Image {
    anchors.fill: parent
    source: "../assets/keep" + standard.ink.suffix + ".png"
    smooth: false
  }
  Image {
    x: 10
    y: 10 + (breath.low ? 2 : 0)
    width: 66
    height: 66
    source: "../assets/knight" + standard.ink.suffix + ".png"
    smooth: false
    Timer {
      id: breath
      property bool low: false
      running: standard.animate && standard.visible
      repeat: true
      interval: 1100
      onTriggered: low = !low
    }
  }
  Rectangle {
    x: 84; y: 16
    width: 72; height: 22
    color: standard.ink.hot
    border.color: standard.ink.accent
    Text {
      anchors.centerIn: parent
      text: "SPQR"
      textFormat: Text.PlainText
      font.family: pixel.name
      font.pixelSize: 20
      font.letterSpacing: 2
      color: standard.ink.text
    }
  }
  Text {
    x: 84; y: 42
    width: Math.max(0, standard.width * 0.57 - x)
    text: standard.knightName.toUpperCase()
    textFormat: Text.PlainText
    font.family: pixel.name
    font.pixelSize: text.length > 10 ? 20 : 30
    color: standard.ink.text
    elide: Text.ElideRight
    maximumLineCount: 1
  }
  Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: standard.ink.edge }
}
