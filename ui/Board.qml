import QtQuick
import "Logic.js" as Logic

Rectangle {
  id: root
  required property var host
  required property var player
  required property var bridge
  required property var clockwork
  required property var shelf
  required property var recording
  property var bars: []
  property bool peeking: false
  readonly property var ink: Logic.theme(host.config.theme)
  // Auto-minimizing is transient. Only the explicit Minimal button sets a startup preference.
  property bool idle: false
  readonly property bool minimized: idle || host.config.minimal === true
  readonly property bool minimal: Logic.minimal(minimized, expanded, clockwork.ringing)
  readonly property int delaySeconds: Logic.idleSeconds(host.config.idleSeconds)
  HoverHandler { id: pointerWatch }
  Timer {
    id: away
    interval: root.delaySeconds * 1000
    running: root.visible && !pointerWatch.hovered && !root.minimal && !clockwork.ringing
    repeat: true
    onTriggered: {
      root.idle = true
      root.expanded = false
    }
  }
  function restore() {
    idle = false
    if (host.config.minimal) host.save("minimal", false)
  }
  function minimize() {
    if (minimized) restore()
    else host.save("minimal", true)
    expanded = false
  }
  property bool expanded: false
  property string page: "Keep"
  property string selected: ""
  readonly property var session:
    bridge.sessionList.find(s => s.id === selected) || bridge.focusSession || bridge.sessionList[0] || null
  readonly property string knight: Logic.nameOf(host.config.knightName)
  readonly property bool listening: host.current === "Music"
  readonly property string summary:
    clockwork.ringing ? "Time is up" : host.alert || (host.current === "Agents" ?
    (bridge.focusSession ? bridge.focusSession.agent + " · " + bridge.displayState(bridge.focusSession) : "Agents") :
    recording.active ? "REC · Screen" : listening ? player.title + (peeking && player.artist ? " / " + player.artist : "") :
    host.current === "Watch" ? clockwork.display : "SPQR")
  readonly property string time: Qt.formatTime(new Date(now), "HH:mm")
  property double now: Date.now()
  Timer { interval: 1000; repeat: true; running: true; onTriggered: root.now = Date.now() }
  readonly property var tabs: ["Keep","Music","Agents","Watch","Shelf","Settings"]
  function open(where) {
    page = tabs.includes(where) ? where : host.current
    expanded = true
    forceActiveFocus()
  }
  onExpandedChanged: if (expanded) forceActiveFocus()
  onSessionChanged: if (message) message.value = ""
  Keys.onEscapePressed: expanded = false
  color: root.ink.base
  border.color: root.ink.edge
  border.width: minimal ? 0 : 2
  implicitWidth: minimal ? 74 : expanded ? 484 : peeking || host.alert ? 364 : summary === "SPQR" ? 166 : 292
  implicitHeight: minimal ? 8 : expanded ? 318 : 32
  clip: true
  FontLoader { id: pixel; source: "../assets/LegionPixel.ttf" }
  component Line: Text {
    textFormat: Text.PlainText
    color: root.ink.text
    font.family: "monospace"
    font.pixelSize: 13
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    maximumLineCount: 1
  }
  component Rune: Line {
    font.family: pixel.name
    font.pixelSize: 20
    color: root.ink.accent
  }
  component Key: Rectangle {
    id: key
    required property string title
    property bool hot: false
    signal hit()
    width: 84; height: 32
    color: hot ? root.ink.hot : mouse.containsMouse ? root.ink.hover : root.ink.key
    border.color: activeFocus || mouse.containsMouse ? root.ink.text : hot ? root.ink.edge : root.ink.line
    opacity: enabled ? 1 : 0.44
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: title
    Accessible.onPressAction: hit()
    Keys.onReturnPressed: hit()
    Keys.onSpacePressed: hit()
    Line { anchors.centerIn: parent; width: parent.width - 6; horizontalAlignment: Text.AlignHCenter; text: key.title; font.pixelSize: 12; font.bold: true }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: key.hit() }
  }
  component Entry: Rectangle {
    id: entry
    property alias value: field.text
    property alias limit: field.maximumLength
    signal submit()
    height: 34; color: root.ink.inset
    border.color: field.activeFocus ? root.ink.accent : root.ink.line
    TextInput {
      id: field
      anchors.fill: parent; anchors.margins: 7
      verticalAlignment: TextInput.AlignVCenter
      clip: true; color: root.ink.text; font.family: "monospace"; font.pixelSize: 14
      selectByMouse: true
      onAccepted: entry.submit()
      Keys.onEscapePressed: root.forceActiveFocus()
    }
  }
  component Meter: Row {
    spacing: 2
    Repeater {
      model: 12
      Rectangle {
        required property int index
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: 2 + Math.floor((root.bars[index] || 0) * 9) * 2
        color: index < 8 ? root.ink.accent : root.ink.peak
      }
    }
  }
  Item {
    visible: root.minimal
    anchors.fill: parent
    Rectangle {
      anchors.centerIn: parent
      width: 64
      height: handle.containsMouse ? 4 : 2
      color: handle.containsMouse ? root.ink.text : root.ink.edge
    }
    MouseArea {
      id: handle
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      Accessible.name: "Restore Pixel Island"
      Accessible.role: Accessible.Button
      Accessible.onPressAction: root.restore()
      onClicked: e => {
        if (e.button === Qt.RightButton) root.open("Settings")
        else root.restore()
      }
    }
  }
  Item {
    visible: !root.expanded && !root.minimal
    anchors.fill: parent
    Image {
      x: 8; y: 5
      width: 22; height: 22; smooth: false
      source: root.listening && player.art ? player.art : "../assets/knight" + root.ink.suffix + ".png"
    }
    Item {
      x: 38; y: 16
      Line {
        y: -11; height: 22
        width: root.width - 107
        text: root.summary
        font.family: root.summary === "SPQR" ? pixel.name : "monospace"
        font.pixelSize: root.summary === "SPQR" ? 20 : 13
        color: root.ink.accent
      }
    }
    Line {
      visible: !(root.listening && root.bars.length)
      anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
      text: clockwork.active && root.host.current !== "Watch" ? clockwork.display : root.time
    }
    Meter { visible: root.listening && root.bars.length > 0; x: root.width - 66; y: 16 }
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: Qt.PointingHandCursor
      onClicked: e => {
        if (e.button === Qt.MiddleButton) player.togglePlaying()
        else root.open(e.button === Qt.RightButton ? "Settings" : host.current)
      }
      onWheel: e => { if (root.listening) host.wheel(e) }
    }
  }
  Item {
    visible: root.expanded
    x: 12; y: 10; width: 460; height: 298
    Row {
      spacing: 4
      Repeater {
        model: root.tabs
        Key {
          required property string modelData
          width: 73
          hot: root.page === modelData
          title: modelData
          onHit: root.open(modelData)
        }
      }
    }
    Item {
      id: body
      y: 42; width: 460; height: 218
      Standard {
        visible: root.page === "Keep"
        width: 460
        ink: root.ink
        knightName: root.knight
        animate: visible && !host.config.reduceMotion
      }
      Column {
        visible: root.page === "Keep"
        y: 98; spacing: 5
        Row {
          spacing: 12
          Rune { width: 158; text: root.time; font.pixelSize: 50 }
          Column {
            Line { width: 284; text: Qt.formatDate(new Date(root.now), "dddd, d MMMM") }
            Line { width: 284; color: root.ink.accent; text: bridge.sessionList.length + " agents    " + shelf.count + " files    " + (clockwork.active ? clockwork.display : "Watch idle") }
          }
        }
        Key { width: 460; title: player.available ? player.title + "  /  " + player.artist : "Music · Waiting for a player"; onHit: root.open("Music") }
        Key { width: 460; height: 28; hot: recording.active; title: recording.active ? "Stop screen recording" : "Start a 25 minute focus session"; enabled: recording.active || !clockwork.active; onHit: { if (recording.active) recording.stop(); else { clockwork.startCountdown(1500); root.open("Watch") } } }
      }
      Item {
        visible: root.page === "Music"
        anchors.fill: parent
        Image { width: 100; height: 100; smooth: false; fillMode: Image.PreserveAspectCrop; source: player.art || "../assets/knight" + root.ink.suffix + ".png" }
        Column {
          x: 116; spacing: 5
          Rune { width: 342; text: player.available ? (player.identity || "MPRIS").toUpperCase() : "NO PLAYER" }
          Line { width: 342; text: player.title || "Waiting for playback"; font.pixelSize: 18; font.bold: true }
          Line { width: 342; text: [player.artist,player.album].filter(Boolean).join("  /  "); color: root.ink.muted }
          Row {
            spacing: 8
            Line { width: 145; text: Logic.duration(player.position) + " / " + Logic.duration(player.length) }
            Meter { y: 10; visible: root.bars.length > 0 }
          }
        }
        Item {
          y: 104; width: 460; height: 24
          Row {
            anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Repeater {
              model: 66
              Rectangle {
                required property int index
                width: 5; height: 10
                color: player.length && index < 66 * player.position / player.length ? root.ink.accent : root.ink.line
              }
            }
          }
          MouseArea {
            anchors.fill: parent; enabled: player.canSeek
            onPressed: e => player.seek(e.x / width * player.length)
            onPositionChanged: e => { if (pressed) player.seek(e.x / width * player.length) }
          }
        }
        Row {
          y: 133; spacing: 5
          Key { width: 78; title: "Prev"; enabled: player.canPrevious || player.canSeek; onHit: player.previous() }
          Key { width: 78; title: "-10s"; enabled: player.canSeek; onHit: player.seek(player.position-10) }
          Key { width: 128; hot: true; title: player.playing ? "Pause" : "Play"; enabled: player.available; onHit: player.togglePlaying() }
          Key { width: 78; title: "+10s"; enabled: player.canSeek; onHit: player.seek(player.position+10) }
          Key { width: 78; title: "Next"; enabled: player.canNext; onHit: player.next() }
        }
        Row {
          y: 175; spacing: 5
          Key { width: 138; title: "Player " + player.choices.length + "  >"; enabled: player.choices.length > 1; onHit: player.cycle() }
          Key { width: 130; title: "Open player"; enabled: player.available; onHit: player.raise() }
          Key { width: 142; title: host.loopB >= 0 ? "Stop loop" : host.loopA >= 0 ? "Set B" : "Loop · Set A"; enabled: player.canSeek; onHit: host.mark() }
          Key { width: 35; title: "×"; enabled: host.loopA >= 0; onHit: host.resetLoop() }
        }
      }
      Column {
        visible: root.page === "Agents"
        spacing: 5
        Row {
          spacing: 6
          Key {
            width: 290
            title: root.session ? root.session.agent + " · " + root.session.project + "  >" : "No sessions · see setup in README"
            enabled: bridge.sessionList.length > 1
            onHit: root.selected = bridge.sessionList[(bridge.sessionList.indexOf(root.session)+1)%bridge.sessionList.length].id
          }
          Key { width: 72; title: "Scan"; onHit: bridge.scan() }
          Key { width: 86; title: "Terminal"; enabled: !!root.session; onHit: bridge.focusTerminal(root.session) }
        }
        Line {
          width: 460; color: root.ink.accent
          text: root.session ? bridge.hasPending(root.session.id) ? "" : bridge.displayState(root.session) + "   " + (root.session.tool || "") : "Connect an agent with pixel-island-agent-setup"
        }
        Flickable {
          id: scroll
          width: 460; height: 98; clip: true
          contentHeight: details.implicitHeight
          boundsBehavior: Flickable.StopAtBounds
          Text {
            id: details
            textFormat: Text.PlainText
            width: 450; wrapMode: Text.Wrap
            font.family: "monospace"; font.pixelSize: 13; color: root.ink.text
            text: root.session ? bridge.hasPending(root.session.id) ? "" : [root.session.title,root.session.detail,root.session.message].filter(Boolean).join("\n") : "Scan finds existing sessions. Hooks enable live session updates."
            onTextChanged: scroll.contentY = 0
          }
        }
        Row {
          spacing: 8
          Entry {
            id: message
            width: 360; limit: 1024
            enabled: bridge.canMessage(root.session)
            onSubmit: { if (bridge.sendMessage(root.session,value)) value = "" }
          }
          Key { width: 92; title: "Send"; enabled: message.enabled && message.value.trim() !== ""; onHit: message.submit() }
        }
      }
      Column {
        visible: root.page === "Watch"; spacing: 12
        Rune { width: 460; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 60; text: clockwork.active ? clockwork.display : "25:00" }
        Row {
          spacing: 5; enabled: !clockwork.active
          Repeater {
            model: [5,15,25,50]
            Key { required property int modelData; width: 82; title: modelData + " min"; onHit: clockwork.startCountdown(modelData*60) }
          }
          Key { width: 112; title: "Stopwatch"; onHit: clockwork.startStopwatch() }
        }
        Row {
          enabled: clockwork.active; spacing: 5
          Key { width: 150; title: clockwork.paused ? "Resume" : "Pause"; enabled: !clockwork.ringing; onHit: clockwork.togglePause() }
          Key { width: 150; title: "+1 minute"; enabled: clockwork.mode === "countdown" && !clockwork.ringing; onHit: clockwork.addSeconds(60) }
          Key { width: 150; title: clockwork.ringing ? "Dismiss" : "Cancel"; hot: clockwork.ringing; onHit: clockwork.cancel() }
        }
        Line { text: clockwork.ringing ? "Your watch has ended." : "Choose a duration or use the stopwatch." }
      }
      Column {
        visible: root.page === "Shelf"; spacing: 8
        Row {
          spacing: 8
          Key { width: 226; title: "Paste from clipboard"; onHit: shelf.addFromClipboard() }
          Key { width: 226; title: "Copy all paths"; enabled: shelf.count > 0; onHit: shelf.copyPaths() }
        }
        Line { text: shelf.count ? shelf.count + " items · click a name to open" : "Drop files onto the island to keep them here." }
        ListView {
          width: 460; height: 142; spacing: 4; clip: true
          model: shelf.items
          delegate: Row {
            required property var modelData
            spacing: 5
            Key { width: 304; title: modelData.name; onHit: shelf.open(modelData.path) }
            Key { width: 80; title: "Copy"; onHit: shelf.copyFile(modelData.path) }
            Key { width: 66; title: "Remove"; onHit: shelf.remove(modelData.path) }
          }
        }
      }
      Column {
        visible: root.page === "Settings"
        spacing: 5
        onVisibleChanged: if (visible) nickname.value = root.knight
        Line { text: "Knight name"; color: root.ink.accent }
        Row {
          spacing: 8
          Entry {
            id: nickname
            width: 350; limit: 32
            onSubmit: { host.save("knightName",Logic.nameOf(value)); root.open("Keep") }
          }
          Key { width: 102; hot: true; title: "Save"; onHit: nickname.submit() }
        }
        Line { text: "Minimize after pointer leaves"; color: root.ink.accent }
        Row {
          spacing: 4
          Repeater {
            model: [30,35,40,45]
            Key {
              required property int modelData
              width: 112; height: 28
              title: modelData + " sec"
              hot: root.delaySeconds === modelData
              onHit: host.save("idleSeconds",modelData)
            }
          }
        }
        Line { text: "Theme"; color: root.ink.accent }
        Row {
          spacing: 4
          Repeater {
            model: ["Legion","Frost","Grove","Iris"]
            Key {
              required property string modelData
              readonly property string themeId: modelData.toLowerCase()
              readonly property var sample: Logic.theme(themeId)
              width: 112; height: 28
              title: modelData
              hot: root.ink.suffix === sample.suffix
              Rectangle {
                x: 7; y: 9; width: 10; height: 10
                color: parent.sample.hot
                border.color: parent.sample.accent
              }
              onHit: host.save("theme", themeId)
            }
          }
        }
        Row {
          spacing: 5
          Key {
            width: 122; title: host.config.screen || "Follow focus"
            onHit: {
              let list = [""].concat(host.monitors)
              host.save("screen",list[(list.indexOf(host.config.screen || "")+1)%list.length])
            }
          }
          Key { width: 68; title: "Gap " + host.gap; onHit: host.save("gap",host.gap >= 48 ? 0 : host.gap+8) }
          Key { width: 96; title: host.config.reduceMotion ? "Motion off" : "Motion on"; onHit: host.save("reduceMotion",!host.config.reduceMotion) }
          Key {
            width: 159
            hot: host.config.remoteArt === true
            title: hot ? "Online covers on" : "Online covers off"
            onHit: host.save("remoteArt",host.config.remoteArt !== true)
          }
        }
      }
    }
    Rectangle { y: 260; width: 460; height: 1; color: root.ink.line }
    Line {
      y: 268; height: 26; width: 266
      color: root.ink.accent
      text: host.alert || (host.loopA >= 0 ? "Loop  " + Logic.duration(host.loopA) + " — " + (host.loopB >= 0 ? Logic.duration(host.loopB) : "...") :
        root.knight + "    /    " + (clockwork.active ? clockwork.display : root.time))
    }
    Key {
      x: 278; y: 266; width: 98; height: 30
      title: root.minimized ? "Restore" : "Minimal"
      onHit: root.minimize()
    }
    Key { x: 382; y: 266; width: 78; height: 30; title: "Close"; onHit: root.expanded = false }
  }
  DropArea {
    anchors.fill: parent
    onDropped: drop => {
      if (drop.hasUrls && shelf.addUrls(drop.urls)) { drop.acceptProposedAction(); root.open("Shelf") }
    }
  }
}
