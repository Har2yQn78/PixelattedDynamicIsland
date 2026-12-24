import QtQuick
import "../ui"
Window {
  id: demo
  visible: true
  width: 1032; height: 436
  property var config: ({knightName:"Ser Harry",reduceMotion:true,theme:"frost"})
  property string edge: "top"
  property int gap: 0
  property string current: "Music"
  property string alert: ""
  property int loopA: -1
  property int loopB: -1
  property var monitors: ["eDP-1","HDMI-A-1"]
  function save(key,val) { if (key === "edge") edge = val; config = Object.assign({},config,{[key]:val}) }
  QtObject {
    id: mock
    property bool playing: true
    property bool available: true
    property bool active: false
    property bool canSeek: true
    property bool canPrevious: true
    property bool canNext: true
    property bool paused: false
    property bool ringing: false
    property string identity: "Spotify"
    property string title: "The Last Standard"
    property string artist: "Aurelia"
    property string album: "Night Watch"
    property string art: ""
    property string mode: ""
    property int position: 102
    property int length: 216
    property var choices: [1,2]
    property var items: []
    property int count: 0
    property var currentRequest: null
    property var sessionList: []
    property var focusSession: null
    property bool inputLocked: false
    function canMessage(s) { return false }
  }
  component Sample: Board {
    host: demo; player: mock; clockwork: mock; bridge: mock; recording: mock; shelf: mock
    bars: [.2,.4,.7,.9,.45,.2,.4,.65,.3,.2,.4,.1]
    now: new Date(2026,11,24,22,47).getTime()
  }
  Rectangle {
    anchors.fill: parent; color: "#312538"
    Sample { id: compact; x: (parent.width-width)/2; y: 26 }
    Sample { id: left; x: 22; y: 88; expanded: true }
    Sample { id: right; x: 526; y: 88; expanded: true; page: "Music" }
  }
  Timer {
    property int step: 0
    interval: 180; repeat: true; running: true
    onTriggered: {
      if (step === 0 || step === 2) {
        const name = step === 0 ? "preview.png" : "settings.png"
        demo.contentItem.grabToImage(function(r){r.saveToFile(name)})
      } else if (step === 1) { left.open("Settings"); right.open("Agents"); demo.save("minimal",true) }
      else if (step === 3) { left.open("Watch"); right.open("Shelf"); demo.edge = "right" }
      else if (step === 4) { if (!compact.minimal || compact.width !== 8) throw Error("side handle"); mock.ringing = true }
      else if (step === 5) { if (compact.minimal) throw Error("alarm"); mock.ringing = false; compact.minimize() }
      else if (step === 6) { if (compact.minimal) throw Error("restore"); Qt.quit() }
      step++
    }
  }
}
