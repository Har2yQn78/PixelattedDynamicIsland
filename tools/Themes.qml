import QtQuick
import "../ui"
import "../ui/Logic.js" as Logic

Window {
  id: gallery
  visible: true
  width: 1008; height: 316
  Rectangle {
    anchors.fill: parent; color: "#100f1a"
    Grid {
      x: 14; y: 14; columns: 2; spacing: 12
      Repeater {
        model: ["Legion","Frost","Grove","Iris"]
        Rectangle {
          id: tile
          required property string modelData
          readonly property var ink: Logic.theme(modelData.toLowerCase())
          color: ink.base
          border.color: ink.edge
          width: 484; height: 138
          Text {
            x: 12; y: 8
            textFormat: Text.PlainText
            color: tile.ink.accent; font.family: "monospace"; font.pixelSize: 15; font.bold: true
            text: tile.modelData
          }
          Standard { x: 12; y: 36; width: 460; ink: tile.ink; knightName: "Ser Harry" }
        }
      }
    }
  }
  Timer {
    running: true; interval: 450
    onTriggered: gallery.contentItem.grabToImage(function(r){r.saveToFile("themes.png");Qt.quit()})
  }
}
