import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Picks the player worth showing and keeps its position fresh while visible.
Item {
  id: music

  property bool tracking: false   // a view shows the progress bar
  property bool light: false      // light appearance (the accent goes deep)

  readonly property var players: Mpris.players ? Mpris.players.values : []
  // The player you picked on the music page. It stays the shown one while it
  // exists, whatever else starts or stops; when it goes away the choice
  // falls back to automatic (the one playing).
  property string preferredKey: ""
  // The player that most recently started playing. When a player starts,
  // it takes over: an earlier pick is dropped, so switching from one app to
  // another just works (art, colors and controls follow the new one).
  property string lastStartedKey: ""
  Instantiator {
    model: Mpris.players
    // A pick whose player went away must not come back to life if the same
    // D-Bus name returns later (Spotify, mpv…).
    onObjectRemoved: (index, object) => {
      if (object && object.target && music.keyOf(object.target) === music.preferredKey) music.preferredKey = ""
    }
    delegate: Connections {
      required property var modelData
      target: modelData
      function onIsPlayingChanged() {
        if (!modelData.isPlaying) return
        var key = music.keyOf(modelData)
        music.lastStartedKey = key
        if (music.preferredKey && music.preferredKey !== key) music.preferredKey = ""
      }
    }
  }

  function keyOf(p) { return p ? (p.dbusName || p.identity || "") : "" }
  function hasTrack(p) { return p && (p.trackTitle || p.trackArtist) }

  // Every player with something loaded, playing ones first. Browsers may
  // also expose a playerctld proxy that mirrors a real player: left out.
  readonly property var choices: {
    var list = players.filter(p => hasTrack(p) && keyOf(p).indexOf("playerctld") === -1)
    if (!list.length) list = players.filter(p => hasTrack(p))
    return list.slice().sort((a, b) => (b.isPlaying ? 1 : 0) - (a.isPlaying ? 1 : 0))
  }
  readonly property bool pinned: preferredKey !== "" && choices.some(p => keyOf(p) === preferredKey)

  readonly property var player: {
    var list = choices
    if (list.length === 0) return null
    if (preferredKey) {
      var pref = list.filter(p => keyOf(p) === preferredKey)
      if (pref.length) return pref[0]
    }
    // Several playing at once: the one started last.
    var playing = list.filter(p => p.isPlaying)
    var newest = playing.filter(p => keyOf(p) === lastStartedKey)
    if (newest.length) return newest[0]
    return playing.length ? playing[0] : list[0]
  }

  function select(p) { preferredKey = keyOf(p) }
  function unpin() { preferredKey = "" }
  // Next player in the list (wraps), for a quick cycle.
  function cycle() {
    if (choices.length < 2) return
    var i = choices.indexOf(player)
    select(choices[(i + 1) % choices.length])
  }
  // A readable name: the app, plus the tab or track when several share it.
  function nameOf(p) {
    if (!p) return ""
    var app = p.identity || keyOf(p).replace("org.mpris.MediaPlayer2.", "").split(".")[0]
    return app.charAt(0).toUpperCase() + app.slice(1)
  }
  function iconOf(p) {
    if (!p) return ""
    void DesktopEntries.applications.values   // entries load asynchronously
    var id = p.desktopEntry || ""
    var entry = (id && (DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id)))
      || (p.identity && DesktopEntries.heuristicLookup(p.identity))
      || DesktopEntries.heuristicLookup(keyOf(p).replace("org.mpris.MediaPlayer2.", "").split(".")[0])
    return entry && entry.icon ? Quickshell.iconPath(entry.icon, true) : ""
  }

  readonly property bool available: player !== null
  readonly property bool playing: player ? player.isPlaying : false
  readonly property string title: player ? (player.trackTitle || "") : ""
  readonly property string artist: player ? (player.trackArtist || "") : ""
  readonly property string album: player ? (player.trackAlbum || "") : ""
  property bool remoteArt: false
  Binding { target: ArtCache; property: "remoteArt"; value: music.remoteArt }
  readonly property string artUrl: {
    const url = player ? (player.trackArtUrl || "") : ""
    return ArtCache.accepts(url) ? url : ""
  }
  // The artwork as the shell may decode it (services/ArtCache.qml).
  readonly property string art: ArtCache.lookup(artUrl, ArtCache.revision)
  onArtUrlChanged: ArtCache.request(artUrl)
  readonly property string identity: player ? (player.identity || "") : ""
  readonly property real length: player && player.lengthSupported ? player.length : 0
  readonly property real position: player && player.positionSupported ? player.position : 0
  readonly property bool canSeek: player ? (player.canSeek && player.positionSupported && length > 0) : false
  readonly property bool canNext: player ? player.canGoNext : false
  readonly property bool canPrevious: player ? player.canGoPrevious : false
  readonly property string trackKey: title + "\u0001" + artist

  // Last time something stopped playing, so a pause doesn't instantly drop
  // the live activity.
  property double lastPlayingAt: 0
  onPlayingChanged: lastPlayingAt = Date.now()

  // A new track is announced only once it has settled and is actually
  // playing: browsers flip metadata while you hover video previews, change
  // tabs or seek, and none of that is "the song changed".
  signal trackChanged()
  property string lastTrackKey: ""
  property string announcedKey: ""
  onTrackKeyChanged: {
    if (title === "") return
    if (lastTrackKey === "") { lastTrackKey = trackKey; announcedKey = trackKey; return }
    lastTrackKey = trackKey
    settle.restart()
  }
  Timer {
    id: settle
    interval: 1500
    onTriggered: {
      if (music.trackKey !== music.lastTrackKey || music.trackKey === music.announcedKey) return
      music.announcedKey = music.trackKey
      if (music.playing && music.length > 0 && music.length < 4 * 3600) music.trackChanged()
    }
  }

  function togglePlaying() { if (player && player.canTogglePlaying) player.togglePlaying() }
  function next() { if (player && player.canGoNext) player.next() }
  function previous() {
    if (!player) return
    // Like every media app: first press restarts, a quick second press skips back.
    if (player.positionSupported && player.position > 4 && player.canSeek) player.position = 0
    else if (player.canGoPrevious) player.previous()
  }
  function seek(seconds) { if (canSeek) player.position = Math.max(0, Math.min(length, seconds)) }
  function raise() { if (player && player.canRaise) player.raise() }

  // Position is not pushed by MPRIS; ask for it a few times a second.
  Timer {
    interval: 250
    repeat: true
    running: music.tracking && music.playing
    onTriggered: if (music.player) music.player.positionChanged()
  }
}
