import QtQuick
import Quickshell
import Quickshell.Io

// Agent activity arrives over the local Unix socket. Permission decisions
// stay in the agent. Track outstanding prompts only to prevent typing into
// a terminal menu and to keep that session out of compact activity selection.
Item {
  id: bridge

  property string pluginDir: ""
  // No XDG_RUNTIME_DIR: no bridge at all (a /tmp fallback is predictable, and
  // the hooks would look under /run/user/<uid> anyway).
  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ? Quickshell.env("XDG_RUNTIME_DIR") + "/pixel-island" : ""
  readonly property string socketPath: runtimeDir + "/agents.sock"
  readonly property string home: Quickshell.env("HOME") || ""
  property string defaultAgent: ""   // Omarchy's default agent id
  // Usage records written by Omarchy's agents panel (claude.json, codex.json…).
  // The agent whose usage is shown (the AI page's agent). Omarchy's agents
  // panel writes usage records for Claude and Codex; Antigravity's comes
  // from `agy -p /usage` (see below).
  property string usageAgent: ""
  readonly property string usageFor: usageAgent || defaultAgent || "claude"
  // Agents whose usage is wanted at once (Home shows every running agent).
  property var usageAgents: []
  readonly property var noUsage: ({ session: -1, weekly: -1, sessionResets: "", weeklyResets: "" })
  readonly property string usageDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/omarchy/agents/usage/"
  // agent id → { session, weekly, sessionResets, weeklyResets } (0..1 used)
  property var usageByAgent: ({})
  function usageOf(id) { return usageByAgent[id] || noUsage }
  function setUsage(id, u) {
    var next = {}
    for (var k in usageByAgent) next[k] = usageByAgent[k]
    next[id] = u
    usageByAgent = next
  }

  // A busy turn with no event and no transcript write for this long is shown
  // as "quiet". Long enough for a slow model to think without tools.
  property int quietAfterMs: 180000

  // Session objects are mutated in place, which QML cannot see. Every change
  // bumps `revision`, and every helper that reads a session's state touches
  // it, so bindings that call them (labels, spinners, the live activity)
  // re-evaluate on each event instead of keeping a stale state.
  property int revision: 0

  property var sessions: ({})
  property var sessionList: []
  property var pending: []          // oldest first
  readonly property var usage: usageOf(usageFor)

  readonly property bool listening: server.active
  readonly property var busySessions: sessionList.filter(s => isBusy(s) && !hasPending(s.id))
  readonly property var attentionSessions: sessionList.filter(s => needsYou(s) && !hasPending(s.id))
  readonly property bool busy: busySessions.length > 0
  readonly property bool live: busy || attentionSessions.length > 0
  readonly property var focusSession: {
    if (attentionSessions.length > 0) return attentionSessions[0]
    if (busySessions.length > 0) return busySessions[0]
    return sessionList.length > 0 ? sessionList[0] : null
  }

  signal sessionFinished(var session)
  signal sessionFailed(var session)
  signal sessionNeedsInput(var session, string message)

  readonly property var busyStates: ["thinking", "tool", "compacting"]

  function isBusy(s) {
    void revision
    return !!s && (busyStates.indexOf(s.state) !== -1 || hasPending(s.id))
  }

  function needsYou(s) {
    void revision
    return !!s && s.state === "input"
  }

  function hasPending(sessionId) {
    for (var i = 0; i < pending.length; i++) if (pending[i].session === sessionId) return true
    return false
  }

  function displayState(s) {
    void revision
    return s && !hasPending(s.id) ? s.state : "ready"
  }

  // ---------------------------------------------------------------- socket

  Process {
    id: prepare
    command: ["sh", "-c", "mkdir -p -m 700 \"$1\" && chmod 700 \"$1\" && rm -f \"$2\"", "sh", bridge.runtimeDir, bridge.socketPath]
    running: bridge.runtimeDir !== ""
    onExited: code => server.active = code === 0
  }

  SocketServer {
    id: server
    active: false
    path: bridge.socketPath

    handler: Socket {
      id: connection

      parser: SplitParser {
        onRead: line => bridge.receive(line, connection)
      }

    }
  }

  // ---------------------------------------------------------------- events

  function now() { return Date.now() }

  // Recent events help diagnose session state when
  // something looks wrong. Kept small and in memory only.
  property var eventLog: []
  function logEvent(msg, note) {
    var s = sessions[msg.session]
    var entry = { at: now(), ts: msg.ts || 0, event: msg.event, session: (msg.session || "").substring(0, 8),
      agent: msg.agent || "", tool: msg.tool || "", entry: msg.entry || "", before: s ? s.state : "", note: note || "" }
    eventLog = eventLog.concat([entry]).slice(-80)
  }

  // The path comes off the socket and is handed to stat/tail and the preview
  // helper: only files under the agents' own folders in $HOME.
  function validTranscript(path) {
    var p = String(path)
    return home !== "" && p.indexOf(home + "/") === 0 && p.indexOf("/../") === -1
      && /\/\.(claude|codex|gemini)[^/]*\//.test(p.substring(home.length))
  }

  function sessionFor(msg) {
    var id = msg.session || "unknown"
    var s = sessions[id]
    if (!s && msg.agentPid) {
      // A placeholder from the scan (no id yet) for this same process.
      for (var k in sessions) {
        var o = sessions[k]
        // (or the idle row of a conversation this process has moved on from:
        // /new, /clear, a new Codex thread; a SessionEnd can get lost)
        if (o.agentPid === msg.agentPid && o.agent === msg.agent && k !== id && (/-\d+$/.test(k) || !isBusy(o))) {
          var next = {}
          for (var j in sessions) if (j !== k) next[j] = sessions[j]
          sessions = next
        }
      }
    }
    if (!s) {
      s = {
        id: id, agent: msg.agent || "", state: "ready", project: msg.project || "", cwd: msg.cwd || "",
        tool: "", title: "", detail: "", prompt: "", message: "", error: "",
        turnStartedAt: 0, updatedAt: now(), createdAt: now(), lastEventAt: now(), toolCount: 0,
        pids: [], agentPid: 0, mode: "", transcript: "", compactTrigger: "", lastTs: 0
      }
    }
    if (msg.project) s.project = msg.project
    if (msg.cwd) s.cwd = msg.cwd
    if (msg.pids && msg.pids.length) s.pids = msg.pids
    if (msg.agentPid) s.agentPid = msg.agentPid
    if (msg.mode) s.mode = msg.mode
    if (msg.entry) s.entry = msg.entry
    if (msg.transcript && validTranscript(msg.transcript)) s.transcript = msg.transcript
    s.updatedAt = now()
    s.lastEventAt = now()
    return s
  }

  function commit(s) {
    var next = {}
    for (var k in sessions) next[k] = sessions[k]
    if (s) next[s.id] = s
    sessions = next
    rebuild()
  }

  function rebuild() {
    revision++
    var list = []
    for (var k in sessions) list.push(sessions[k])
    list.sort((a, b) => b.updatedAt - a.updatedAt)
    sessionList = list
  }

  function startTurn(s) {
    s.state = "thinking"
    s.turnStartedAt = now()
    s.toolCount = 0
    s.tool = ""; s.title = ""; s.detail = ""; s.message = ""; s.error = ""
  }

  function endTurn(s, state) {
    s.state = state
    s.finishedAt = now()
    s.lastDuration = s.turnStartedAt ? now() - s.turnStartedAt : 0
  }

  // Events that move a turn along; an older one never rewinds a newer one.
  readonly property var orderedEvents: ["UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
    "PermissionDenied", "PreCompact", "PostCompact", "Stop", "StopFailure", "Interrupt", "Question"]

  function receive(line, socket) {
    var msg
    try { msg = JSON.parse(line) } catch (e) { msg = null }
    // Release legacy hooks immediately with no decision. Never hold a socket
    // or route a request to the panel, including after a live update.
    const ev = msg && msg.event
    socket.write(ev === "PermissionRequest" ? '{"behavior":"pass"}\n' : 'ok\n')
    socket.flush()
    socket.connected = false
    if (!ev || !msg.agent || String(msg.entry || "").startsWith("sdk")) return
    if (ev === "PermissionRequest" || ev === "PermissionNotice" ||
        (ev === "Notification" && msg.kind === "permission_prompt")) {
      const id = msg.request || ("terminal-" + msg.session)
      if (msg.session && !pending.some(r => r.id === id))
        pending = pending.concat([{id: id, session: msg.session, tool: msg.tool || ""}])
      return
    }
    settleAnswered(msg)
    if (ev === "PermissionResolved") {
      logEvent(msg)
      dropRequest(msg.request)
      return
    }
    if (ev === "SessionEnd") {
      logEvent(msg)
      removeSession(msg.session)
      return
    }

    var s = sessionFor(msg)
    var ts = Number(msg.ts) || 0
    if (orderedEvents.indexOf(ev) !== -1) {
      if (ts && s.lastTs && ts < s.lastTs) {
        logEvent(msg, "older than last event, skipped")
        commit(s)
        return
      }
      if (ts) s.lastTs = ts
    }
    logEvent(msg)

    switch (ev) {
    case "SessionStart":
      // `compact` arrives in the middle of a compaction: leave the state to
      // PreCompact/PostCompact. Anything else is a fresh, idle session
      // (unless an out-of-order turn event already got here first).
      if (msg.source === "compact") {
        if (s.state === "compacting") s.state = s.compactTrigger === "manual" ? "ready" : "thinking"
      } else if (!isBusy(s)) {
        s.state = "ready"
      }
      break

    case "UserPromptSubmit":
      startTurn(s)
      s.prompt = msg.prompt || ""
      break

    case "PreToolUse":
      // Work after the turn ended without a new prompt (background agents
      // reporting back) is a new turn; keeping the old turnStartedAt let the
      // transcript check re-read the previous turn's end and flash "done"
      // again on every tool call.
      if (["done", "interrupted", "error", "ready"].indexOf(s.state) !== -1) startTurn(s)
      s.state = "tool"
      s.tool = msg.tool || ""
      s.title = msg.title || ""
      s.detail = msg.detail || ""
      s.toolCount += 1
      if (!s.turnStartedAt) s.turnStartedAt = now()
      if (msg.agent === "antigravity") {
        // A new step means any earlier prompt of this session was answered.
        pending.filter(r => r.session === s.id && r.step !== msg.step).forEach(r => dropRequest(r.id))
        s.agyStep = msg.gated ? { step: msg.step, at: now(), quiet: 0 } : null
      }
      break

    case "PostToolUse":
      if (s.state === "tool" || s.state === "input") s.state = "thinking"
      s.agyStep = null
      break

    case "PostToolUseFailure":
      if (msg.interrupt) endTurn(s, "interrupted")
      else if (s.state === "tool") s.state = "thinking"
      break

    case "PermissionDenied":
      // Auto mode turned a tool down; Claude keeps going.
      if (s.state === "tool") s.state = "thinking"
      break

    case "Interrupt":
      endTurn(s, "interrupted")
      break

    case "Question":
    case "Elicitation":
      s.state = "input"
      s.message = msg.message || ""
      commit(s)
      sessionNeedsInput(s, s.message)
      return

    case "Notification": {
      // Only "the agent is waiting for you" kinds deserve attention.
      // Permission prompts arrive as PermissionRequest; the rest
      // (auth_success, …) are not about you.
      var wantsYou = msg.kind === "idle_prompt" || msg.kind === "elicitation_dialog"
        || (msg.kind === "" && /waiting for your input/i.test(msg.message || ""))
      if (wantsYou && !hasPending(s.id) && busyStates.indexOf(s.state) === -1) {
        s.state = "input"
        s.message = msg.message || ""
        commit(s)
        sessionNeedsInput(s, s.message)
        return
      }
      break
    }

    case "PreCompact":
      s.compactTrigger = msg.trigger || ""
      s.state = "compacting"
      break

    case "PostCompact":
      // /compact by hand leaves Claude idle; an automatic one continues the turn.
      s.state = (msg.trigger || s.compactTrigger) === "manual" ? "ready" : "thinking"
      s.compactTrigger = ""
      break

    case "Stop":
      s.agyStep = null
      endTurn(s, "done")
      commit(s)
      sessionFinished(s)
      return

    case "StopFailure":
      endTurn(s, "error")
      s.error = msg.error || ""
      commit(s)
      sessionFailed(s)
      return

    }
    commit(s)
  }

  // ---------------------------------------------------------------- Antigravity prompts

  // Detect terminal menus only to suspend messaging and background status.
  property var agyBackoff: ({})
  readonly property var agyWatch: sessionList.filter(s => s.agent === "antigravity" && s.agentPid
    && ((s.agyStep && s.state === "tool") || hasPending(s.id)))
  Timer {
    interval: 400
    repeat: true
    running: bridge.agyWatch.length > 0
    onTriggered: {
      if (agyProbe.running) return
      var due = bridge.agyWatch.filter(s => bridge.hasPending(s.id) || bridge.now() - s.agyStep.at > 300)
      // Back off while nothing happens: 400 ms for the first few looks, then
      // up to 5 s (1 s with an island request open, to notice it was
      // answered in the terminal).
      var t = bridge.now()
      due = due.filter(s => {
        var w = bridge.agyBackoff[s.id]
        var key = s.agyStep ? String(s.agyStep.step) : "req"
        if (!w || w.key !== key) { w = { key: key, n: 0, next: 0 }; bridge.agyBackoff[s.id] = w }
        if (t < w.next) return false
        w.n += 1
        w.next = t + Math.min(bridge.hasPending(s.id) ? 1000 : 5000, w.n <= 4 ? 0 : 400 * Math.pow(2, w.n - 4))
        return true
      })
      if (!due.length) return
      agyProbe.ids = due.map(s => s.id)
      // Per session: "<pid>\t<children>\t<last confirmation line>".
      agyProbe.command = ["sh", "-c",
        "for p; do log=$(ls -l /proc/$p/fd 2>/dev/null | grep -o '/[^ ]*/log/cli-[^ ]*[.]log' | head -n 1); " +
        "last=; [ -n \"$log\" ] && last=$(tail -c 16384 \"$log\" | grep -E 'Surfacing tool confirmation|Responding to tool confirmation|Interrupt cleared pending tool confirmation|Cancelling conversation' | tail -n 1); " +
        "printf '%s\\t%s\\t%s\\t%s\\n' \"$p\" \"$(pgrep -c -P \"$p\")\" \"${log:+log}\" \"$last\"; done", "sh"]
        .concat(due.map(s => String(s.agentPid)))
      agyProbe.running = true
    }
  }
  Process {
    id: agyProbe
    property var ids: []
    stdout: StdioCollector {
      onStreamFinished: {
        var byPid = {}
        text.split("\n").forEach(l => {
          var p = l.split("\t")
          if (p.length >= 4) byPid[p[0]] = { children: Number(p[1]) || 0, hasLog: p[2] === "log", last: p.slice(3).join("\t") }
        })
        agyProbe.ids.forEach(id => {
          var s = bridge.sessions[id]
          var info = s ? byPid[String(s.agentPid)] : null
          if (!s || !info) return
          var req = bridge.pending.find(r => r.session === id && r.via === "keys")
          if (info.hasLog) {
            var asking = info.last.match(/Surfacing tool confirmation: .* at step (\d+)/)
            var answered = info.last.indexOf("Responding to tool confirmation") !== -1
            var cancelled = info.last.indexOf("Interrupt cleared pending") !== -1 || info.last.indexOf("Cancelling conversation") !== -1
            if (asking && !req && s.agyStep && s.state === "tool" && String(asking[1]) === String(s.agyStep.step)) {
              bridge.openKeyRequest(s)
            } else if (req && answered) {
              bridge.logEvent({ event: "(request answered in terminal)", session: id, agent: s.agent, tool: req.tool }, "agy log")
              bridge.dropRequest(req.id)
            } else if (req && cancelled) {
              bridge.logEvent({ event: "(request cancelled in terminal)", session: id, agent: s.agent, tool: req.tool }, "agy log")
              bridge.dropRequest(req.id)
              s.agyStep = null
              bridge.setState(id, "interrupted", "agy: cancelled at its prompt")
            }
            return
          }
          // No log: infer from the process tree.
          if (req || !s.agyStep || s.state !== "tool") return
          if (info.children > 0) { s.agyStep.quiet = 0; return }
          s.agyStep.quiet += 1
          if (s.agyStep.quiet >= 3) bridge.openKeyRequest(s)
        })
      }
    }
  }

  function openKeyRequest(s) {
    pending = pending.concat([{
      id: "agy-" + s.id + "-" + s.agyStep.step,
      session: s.id, tool: s.tool, via: "keys", step: s.agyStep.step
    }])
  }

  readonly property var settlingEvents: ["PostToolUse", "PostToolUseFailure", "PermissionDenied",
    "Stop", "StopFailure", "UserPromptSubmit", "Interrupt"]
  function settleAnswered(msg) {
    if (settlingEvents.indexOf(msg.event) === -1) return
    var sameTool = msg.event === "PostToolUse" || msg.event === "PostToolUseFailure" || msg.event === "PermissionDenied"
    pending.filter(r => r.session === msg.session && (!sameTool || !msg.tool || r.tool === msg.tool)).forEach(r => {
      logEvent({ event: "(request answered in terminal)", session: r.session, agent: r.agent, tool: r.tool }, "settled by " + msg.event)
      dropRequest(r.id)
    })
  }

  function dropRequest(requestId) {
    pending = pending.filter(r => r.id !== requestId)
  }

  function removeSession(id) {
    pending = pending.filter(r => r.session !== id)
    if (!sessions[id]) return
    var next = {}
    for (var k in sessions) if (k !== id) next[k] = sessions[k]
    sessions = next
    rebuild()
  }

  function reset() {
    pending = []
    sessions = ({})
    sessionList = []
    logEvent({ event: "(reset)", session: "", agent: "" }, "refresh from the island")
    refreshInstalled()
  }

  function clearFinished() {
    var next = {}
    for (var k in sessions) if (isBusy(sessions[k]) || needsYou(sessions[k])) next[k] = sessions[k]
    sessions = next
    rebuild()
  }

  function setState(id, state, note) {
    var s = sessions[id]
    if (!s || s.state === state) return
    logEvent({ event: "(" + state + ")", session: id, agent: s.agent }, note)
    endTurn(s, state)
    s.updatedAt = now()
    commit(s)
  }

  // ---------------------------------------------------------------- transcript watch

  // Catches what no hook reports, by reading the end of the transcript:
  //   "[Request interrupted by user…]"  Esc while writing, or a permission
  //                                      rejected in the terminal → interrupted
  //   system "turn_duration"             the turn is over; if no Stop came
  //                                      within a few seconds → done
  //   nothing new for quietAfterMs       → quiet (Esc before any output
  //                                      leaves no trace at all)
  // Runs only while some session with a transcript is busy.

  // Reads the last turn's ending from transcript lines (oldest first).
  function transcriptEnding(lines, since) {
    var textOf = c => typeof c === "string" ? c : (Array.isArray(c) ? c.map(p => p && p.text ? p.text : "").join("") : "")
    var ended = 0, interrupted = 0
    for (var i = lines.length - 1; i >= 0; i--) {
      var e
      try { e = JSON.parse(lines[i]) } catch (err) { continue }   // partial first line
      // Only conversation entries matter; Claude Code interleaves many
      // bookkeeping types (snapshots, titles, modes, …) and adds new ones.
      if (!e || (e.type !== "user" && e.type !== "assistant" && e.type !== "system")) continue
      var at = Date.parse(e.timestamp || "") || 0
      if (at && at < since - 1000) break                            // previous turn
      // A turn's end is always written after it started; one from before
      // (within the 1 s slack above) belongs to the previous turn.
      if (e.type === "system" && e.subtype === "turn_duration") { if (!at || at >= since) ended = ended || at || 1; continue }
      if (e.type === "system") continue
      var content = e.message ? e.message.content : null
      if (e.type === "user" && textOf(content).indexOf("[Request interrupted by user") === 0) { interrupted = at || 1; break }
      break   // a prompt, an assistant message or a tool result: the turn's real content
    }
    return { ended: ended, interrupted: interrupted }
  }

  Process {
    id: transcriptProbe
    stdout: StdioCollector {
      onStreamFinished: {
        var blocks = text.split("\u001e")
        for (var b = 0; b < blocks.length; b++) {
          var lines = blocks[b].split("\n").filter(l => l !== "")
          if (lines.length < 1) continue
          var head = lines[0].split("\t")
          var s = bridge.sessions[head[0]]
          if (!s || !bridge.isBusy(s) || bridge.hasPending(s.id)) continue
          var mtime = Number(head[1]) * 1000
          var end = bridge.transcriptEnding(lines.slice(1), s.turnStartedAt)
          if (end.interrupted) {
            bridge.setState(s.id, "interrupted", "transcript: interrupted by user")
          } else if (end.ended && bridge.now() - end.ended > 3000) {
            // Stop normally lands first; this only catches a lost one.
            bridge.setState(s.id, "done", "transcript: turn ended without Stop")
          } else if (s.state !== "tool" && bridge.now() - Math.max(s.lastEventAt, mtime) > bridge.quietAfterMs) {
            // Tools may legitimately run for a long time; thinking may not.
            bridge.setState(s.id, "quiet", "no event or transcript write for " + Math.round(bridge.quietAfterMs / 1000) + "s")
          }
        }
      }
    }
  }

  Timer {
    id: transcriptCheck
    interval: 4000
    repeat: true
    running: bridge.busySessions.some(s => s.transcript)
    triggeredOnStart: true
    onTriggered: {
      if (transcriptProbe.running) return
      var watch = bridge.sessionList.filter(s => s.transcript && bridge.isBusy(s))
      if (!watch.length) return
      var args = []
      watch.forEach(s => { args.push(s.id); args.push(s.transcript) })
      // Per session: "id<TAB>mtime" then the last lines of the transcript,
      // blocks separated by an ASCII record separator.
      transcriptProbe.command = ["sh", "-c",
        "while [ $# -gt 1 ]; do if [ -f \"$2\" ]; then printf '%s\\t%s\\n' \"$1\" \"$(stat -c %Y \"$2\")\"; tail -c 32768 \"$2\" | tail -n 16; printf '\\036'; fi; shift 2; done",
        "sh"].concat(args)
      transcriptProbe.running = true
    }
  }

  // ---------------------------------------------------------------- live preview

  // The agent page's terminal-style feed: the last prompts, replies, tool
  // calls and their output, summarised from the session's transcript by
  // bin/pixel-island-transcript. Claude Code and Codex only, the two that
  // hand their hooks a transcript path. It is read only while someone looks
  // at it (`previewId` is set by the agent page while it is open).
  readonly property var previewAgents: ["claude", "codex", "antigravity"]
  property string previewId: ""
  property var previewItems: []
  property string previewOf: ""        // session the items belong to
  property int previewCount: 40        // transcript items to fetch (scrollback)
  property int previewLines: 2         // output lines shown per tool result

  function canPreview(s) { return !!s && !!s.transcript && previewAgents.indexOf(s.agent) !== -1 }

  onPreviewIdChanged: {
    if (previewOf !== previewId) previewItems = []
    previewFeed.restart()
  }

  Process {
    id: previewProbe
    property string forId: ""
    stdout: StdioCollector {
      onStreamFinished: {
        if (previewProbe.forId !== bridge.previewId) return
        try {
          var items = JSON.parse(text)
          if (Array.isArray(items) && JSON.stringify(items) !== JSON.stringify(bridge.previewItems)) bridge.previewItems = items
          bridge.previewOf = previewProbe.forId
        } catch (e) {}
      }
    }
  }

  Timer {
    id: previewFeed
    // Quick while the session works, lazy when it sits idle.
    interval: bridge.isBusy(bridge.sessions[bridge.previewId]) ? 1200 : 4000
    repeat: true
    triggeredOnStart: true
    running: bridge.previewId !== ""
    onTriggered: {
      var s = bridge.sessions[bridge.previewId]
      if (!bridge.canPreview(s) || previewProbe.running) return
      previewProbe.forId = s.id
      previewProbe.command = [bridge.pluginDir + "/bin/pixel-island-transcript", s.agent, s.transcript, String(bridge.previewCount), String(bridge.previewLines)]
      previewProbe.running = true
    }
  }

  // ---------------------------------------------------------------- actions

  function focusTerminal(session) {
    var s = session || focusSession
    var argv = [pluginDir + "/bin/pixel-island-focus"]
    if (s && s.pids) for (var i = 0; i < s.pids.length; i++) argv.push(String(s.pids[i]))
    Quickshell.execDetached(argv)
  }

  // Types a message at the session's prompt (bin/pixel-island-send): in
  // the background through tmux when the session runs there, otherwise by
  // focusing its terminal and typing. A busy Claude Code queues it for after
  // the current step. Not while a permission or question is open there: its
  // terminal shows a menu, and typing would pick from it.
  signal messageSent(string sessionId, bool ok)
  function canMessage(s) { return canPreview(s) && s.state !== "input" && !hasPending(s.id) }
  function sendMessage(session, text) {
    var s = session || focusSession
    var line = String(text || "").replace(/\s*\n\s*/g, " ").trim()
    if (!canMessage(s) || !line || sender.running) return false
    // The text goes over stdin, never on a command line: process arguments
    // are visible to every local user.
    sender.forId = s.id
    sender.text = line.substring(0, 16000)
    sender.command = [pluginDir + "/bin/pixel-island-send"].concat((s.pids || []).map(String))
    sender.stdinEnabled = true
    sender.running = true
    return true
  }
  Process {
    id: sender
    property string forId: ""
    property string text: ""
    onStarted: {
      write(text)
      text = ""
      stdinEnabled = false     // closes stdin: the helper sees end of input
    }
    onExited: code => bridge.messageSent(forId, code === 0)
  }

  function openInEditor(session) {
    var s = session || focusSession
    if (s && s.cwd) Quickshell.execDetached(["omarchy-launch-editor", s.cwd])
  }

  // Opens a new session of the island's agent: Omarchy's own launcher when it
  // is Omarchy's default agent, otherwise the same kind of terminal window
  // (in ~/Work when it exists, as Omarchy does).
  property string omarchyAgent: ""
  function newSession() { Quickshell.execDetached(["omarchy-agent", "--pick"]) }

  // ---------------------------------------------------------------- scan

  // Finds the agent sessions open right now (bin/pixel-island-scan), for
  // when no hook has spoken yet: after a shell restart, or a session started
  // before the island. Run at start and from the AI page's refresh button.
  // Known sessions only get missing details; new ones come in idle (or
  // working, when Claude Code says it is busy). A session found without an
  // id ("agy-<pid>"…) is replaced by the real one at its first hook event.
  signal scanned(int found, int added)
  property bool scanning: scanner.running
  function scan() { if (!scanner.running) scanner.running = true }
  Process {
    id: scanner
    command: [bridge.pluginDir + "/bin/pixel-island-scan"]
    stdout: StdioCollector {
      onStreamFinished: {
        var found = 0, added = 0
        text.split("\n").forEach(line => {
          var m
          try { m = JSON.parse(line) } catch (e) { return }
          if (!m || !m.session || !m.agent) return
          found++
          var known = bridge.sessions[m.session]
          var s = bridge.sessionFor({ session: m.session, agent: m.agent, cwd: m.cwd, project: m.project,
                                      pids: m.pids, agentPid: m.agentPid, transcript: m.transcript })
          if (!known) {
            added++
            if (m.busy) { bridge.startTurn(s) } else { s.state = "ready" }
            bridge.logEvent({ event: "(found by scan)", session: m.session, agent: m.agent })
          }
          bridge.commit(s)
        })
        bridge.scanned(found, added)
      }
    }
  }
  Timer { running: bridge.pluginDir !== ""; interval: 1500; onTriggered: bridge.scan() }

  // ---------------------------------------------------------------- liveness

  // A session whose agent process is gone (terminal closed, crash) never
  // sends SessionEnd. Sweep them out.
  Process {
    id: livenessCheck
    property var checked: []
    stdout: StdioCollector {
      onStreamFinished: {
        var dead = text.split("\n").filter(l => l !== "")
        for (var i = 0; i < livenessCheck.checked.length; i++) {
          var s = livenessCheck.checked[i]
          if (dead.indexOf(String(s.agentPid)) !== -1) bridge.removeSession(s.id)
        }
      }
    }
  }

  Timer {
    interval: 15000
    repeat: true
    running: bridge.sessionList.length > 0
    onTriggered: {
      var stale = Date.now() - 6 * 3600 * 1000
      bridge.sessionList.filter(s => s.updatedAt < stale && !bridge.isBusy(s)).forEach(s => bridge.removeSession(s.id))
      // No transcript to watch (OpenCode): a lost Stop would spin forever.
      // Tools may run long, so they get a lot longer than thinking.
      var t = Date.now()
      bridge.sessionList.filter(s => !s.transcript && !bridge.hasPending(s.id) && (
        (s.state === "thinking" && t - s.lastEventAt > bridge.quietAfterMs) ||
        (s.state === "tool" && t - s.lastEventAt > 15 * 60000))).forEach(s =>
        bridge.setState(s.id, "quiet", "no event for " + Math.round((t - s.lastEventAt) / 1000) + "s"))
      var withPid = bridge.sessionList.filter(s => s.agentPid > 0)
      if (withPid.length === 0 || livenessCheck.running) return
      livenessCheck.checked = withPid
      livenessCheck.command = ["sh", "-c", "for p; do [ -d /proc/$p ] || echo $p; done", "sh"].concat(withPid.map(s => String(s.agentPid)))
      livenessCheck.running = true
    }
  }

  // ---------------------------------------------------------------- setup

  // Which agents are wired to the island: { claude: true, codex: false, … }.
  property var installed: ({})
  readonly property bool hooksInstalled: installed[defaultAgent] === true
  Process {
    id: statusProbe
    command: [bridge.pluginDir + "/bin/pixel-island-agent-setup", "--status"]
    running: bridge.pluginDir !== ""
    stdout: StdioCollector {
      onStreamFinished: { try { bridge.installed = JSON.parse(text) } catch (e) {} }
    }
  }
  Timer {
    interval: 30000
    repeat: true
    running: true
    onTriggered: bridge.refreshInstalled()
  }
  function refreshInstalled() { if (!statusProbe.running) statusProbe.running = true }

  function installHooks(agent) {
    installer.command = [pluginDir + "/bin/pixel-island-agent-setup", agent || defaultAgent || "claude"]
    installer.running = true
  }
  Process {
    id: installer
    onExited: bridge.refreshInstalled()
  }

  function openUsage() {
    if (usageFor === "antigravity") { agyUsageRefresh(); return }
    Quickshell.execDetached(["omarchy-shell", "-q", "omarchy.agents", "open"])
  }

  // ---------------------------------------------------------------- usage

  // Omarchy's agents panel keeps a usage record per agent it knows
  // (claude.json, codex.json); each is watched.
  Instantiator {
    model: ["claude", "codex"]
    delegate: FileView {
      required property string modelData
      path: bridge.usageDir + modelData + ".json"
      watchChanges: true
      printErrors: false
      onFileChanged: reload()
      onLoadFailed: bridge.setUsage(modelData, bridge.noUsage)
      onLoaded: {
        try {
          var rec = JSON.parse(text())
          var out = { session: -1, weekly: -1, sessionResets: "", weeklyResets: "" }
          var limits = rec.limits || []
          for (var i = 0; i < limits.length; i++) {
            var l = limits[i]
            var label = String(l.label || "").toLowerCase()
            if (label.indexOf("session") !== -1 || label.indexOf("5-hour") !== -1) {
              out.session = Number(l.percent); out.sessionResets = l.resetsAt || ""
            } else if (label.indexOf("week") !== -1) {
              out.weekly = Number(l.percent); out.weeklyResets = l.resetsAt || ""
            }
          }
          bridge.setUsage(modelData, out)
        } catch (e) {}
      }
    }
  }
  // ---- Antigravity: `agy -p /usage` prints one tab-separated line per
  // limit ("Gemini Models<TAB>Five Hour Limit Remaining<TAB>97%<TAB><reset>"),
  // locally, without a model call or a new conversation. The group shown is
  // the one of the model agy is set to (its settings.json), else the first.
  // Read while Antigravity's usage is on screen, every 30 minutes while a
  // session exists, and after each of its turns.
  function agyUsageRefresh() { if (!agyUsageProbe.running) agyUsageProbe.running = true }
  Process {
    id: agyUsageProbe
    workingDirectory: bridge.home || "/tmp"
    command: ["sh", "-c", "command -v agy >/dev/null || exit 0; " +
      "m=$(sed -n 's/.*\"model\": *\"\\([^\"]*\\)\".*/\\1/p' \"$HOME/.gemini/antigravity-cli/settings.json\" 2>/dev/null | head -n 1); " +
      "printf 'model\\t%s\\n' \"$m\"; timeout 30 agy -p /usage 2>/dev/null | head -c 8192"]
    stdout: StdioCollector {
      onStreamFinished: {
        var model = "", rows = []
        text.split("\n").forEach(l => {
          var c = l.split("\t")
          if (c[0] === "model") model = (c[1] || "").toLowerCase()
          else if (c.length >= 4 && /\d+%/.test(c[2])) rows.push({ group: c[0], label: c[1].toLowerCase(), left: parseFloat(c[2]) / 100, reset: c[3] })
        })
        if (!rows.length) return
        var groups = rows.map(r => r.group).filter((g, i, a) => a.indexOf(g) === i)
        var group = groups.find(g => model && model.indexOf(g.split(" ")[0].toLowerCase()) !== -1) || groups[0]
        var out = { session: -1, weekly: -1, sessionResets: "", weeklyResets: "", group: group }
        rows.filter(r => r.group === group).forEach(r => {
          if (r.label.indexOf("five hour") !== -1 || r.label.indexOf("5") !== -1) { out.session = Math.max(0, 1 - r.left); out.sessionResets = r.reset }
          else if (r.label.indexOf("week") !== -1) { out.weekly = Math.max(0, 1 - r.left); out.weeklyResets = r.reset }
        })
        bridge.setUsage("antigravity", out)
      }
    }
  }
  Timer {
    interval: 1800000
    repeat: true
    // Each run starts a full agy process (and a log file of its own): only
    // while an Antigravity session exists. Its turns refresh it too.
    running: bridge.sessionList.some(s => s.agent === "antigravity")
    triggeredOnStart: true
    onTriggered: bridge.agyUsageRefresh()
  }
  // First look at Antigravity's usage when its page opens.
  onUsageForChanged: if (usageFor === "antigravity" && !usageByAgent.antigravity) agyUsageRefresh()
  onSessionFinished: session => { if (session && session.agent === "antigravity") agyUsageRefresh() }

}
