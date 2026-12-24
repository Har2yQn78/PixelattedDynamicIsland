import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "services"
import "ui"
import "ui/Logic.js" as Logic

Item {
  id: app
  property var shell: null
  property var manifest: null
  property string omarchyPath: ""
  property var config: ({})
  property bool hidden: false
  property string alert: ""
  readonly property string edge: Logic.placement(config.edge || "top")
  readonly property int gap: Math.max(0, Math.min(120, Number(config.gap) || 0))
  readonly property var monitors: Quickshell.screens.map(s => s.name)
  readonly property string dir: decodeURIComponent(String(Qt.resolvedUrl(".")).slice(7)).replace(/\/$/, "")
  FileView {
    id: file
    path: Quickshell.env("HOME") + "/.config/omarchy/pixel-island.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { app.config = JSON.parse(text()) || {} }
      catch (e) { console.warn("Pixel Island settings",e) }
    }
  }
  function save(key, val) {
    let next = Object.assign({}, config)
    next[key] = val
    config = next
    file.setText(JSON.stringify(next,null,2) + "\n")
  }
  function announce(line) { alert = line; clearAlert.restart() }
  Timer { id: clearAlert; interval: 3800; onTriggered: app.alert = "" }
  Timer { id: peek; interval: 3500 }
  Timer { id: pauseGrace; interval: 9000 }
  MusicService {
    id: music
    tracking: app.loopB >= 0 || (!app.hidden && board.expanded && board.page === "Music")
    onTrackChanged: peek.restart()
    onPlayingChanged: if (!playing) pauseGrace.restart()
    onTrackKeyChanged: app.resetLoop()
    onPlayerChanged: app.resetLoop()
    onPositionChanged: {
      const start = Logic.loopStart(position, app.loopA, app.loopB)
      if (playing && canSeek && start >= 0) seek(start)
    }
  }
  property real loopA: -1
  property real loopB: -1
  function resetLoop() { loopA = -1; loopB = -1 }
  function mark() {
    if (loopB >= 0) resetLoop()
    else if (loopA < 0) loopA = music.position
    else if (music.position >= loopA + 1) loopB = music.position
    else announce("Set B at least a second after A")
  }
  VolumeWheel { id: volume }
  function wheel(event) { volume.feed(event) }
  AudioLevel { id: sound; active: music.playing && !app.hidden && !board.minimal && !app.config.reduceMotion && (!board.expanded || board.page === "Music") }
  TimerService { id: watch; onFinished: app.announce("Time is up") }
  RecordingService { id: rec }
  ShelfService { id: files }
  AgentBridge {
    id: agents
    pluginDir: app.dir
    onPermissionArrived: request => { if (!board.expanded && app.config.autoOpen !== false) board.open("Agents") }
    onSessionFinished: session => app.announce(session.agent + " finished · " + session.project)
    onSessionFailed: session => app.announce(session.agent + " stopped · " + session.project)
    onMessageSent: (sessionId, ok) => app.announce(ok ? "Message sent" : "Check the terminal")
  }
  readonly property string current: Logic.activity({
    approval: !!agents.currentRequest, alarm: watch.ringing, attention: agents.attentionSessions.length > 0,
    recording: rec.active, track: peek.running && music.playing, busy: agents.busy,
    playing: music.playing, timer: watch.active, paused: pauseGrace.running && music.available
  })
  IpcHandler {
    target: "pixelisland"
    function toggle(): void { app.hidden = false; if (board.expanded) board.expanded = false; else board.open(app.current) }
    function toggleMinimal(): void { app.hidden = false; board.minimize() }
    function open(page: string): void { app.hidden = false; board.open(page) }
    function hide(): void { app.hidden = true }
    function show(): void { app.hidden = false }
    function timer(seconds: int): void { watch.startCountdown(seconds) }
    function dock(edge: string): void { app.save("edge",Logic.placement(edge)) }
    function shelfAdd(path: string): void { files.addUrls([path]) }
  }
  PanelWindow {
    id: panel
    visible: !app.hidden
    screen: {
      let displays = Quickshell.screens
      let preferred = app.config.screen || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")
      return displays.find(s => s.name === preferred) || displays[0] || null
    }
    anchors {
      top: app.edge === "top"
      bottom: app.edge === "bottom"
      left: app.edge === "left"
      right: app.edge === "right"
    }
    margins { left: app.gap; top: app.gap; bottom: app.gap; right: app.gap }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "pixel-island"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: board.expanded ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    implicitWidth: board.implicitWidth
    implicitHeight: board.implicitHeight
    color: board.ink.base
    Board {
      id: board
      anchors.fill: parent
      focus: true
      host: app
      player: music
      bridge: agents
      clockwork: watch
      shelf: files
      recording: rec
      bars: sound.active && sound.available ? sound.spectrum : []
      peeking: peek.running
    }
  }
}
