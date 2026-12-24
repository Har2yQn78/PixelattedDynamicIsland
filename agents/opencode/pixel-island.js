// OpenCode -> Pixel Island bridge.
//
// Installed by `pixel-island-agent-setup opencode` as a symlink in
// ~/.config/opencode/plugins/. Only OpenCode handles permission decisions.

import fs from "node:fs"
import net from "node:net"
import path from "node:path"

const runtime = process.env.XDG_RUNTIME_DIR || `/run/user/${process.getuid?.() ?? 1000}`
const SOCK = path.join(runtime, "pixel-island", "agents.sock")

function send(msg) {
  return new Promise((resolve) => {
    let buf = ""
    let settled = false
    const finish = (value) => {
      if (settled) return
      settled = true
      socket.destroy()
      resolve(value)
    }
    const socket = net.createConnection(SOCK)
    socket.setEncoding("utf8")
    socket.on("error", () => finish(null))
    socket.on("close", () => finish(null))
    socket.on("connect", () => socket.write(JSON.stringify(msg) + "\n"))
    socket.on("data", (chunk) => {
      buf += chunk
      const nl = buf.indexOf("\n")
      if (nl === -1) return
      const line = buf.slice(0, nl)
      finish(line)
    })
    setTimeout(() => finish(null), 1000)
  })
}

// PID chain from this process up to init (the same walk as bin/pixel-island-hook),
// so the island can find the terminal window and notice when the session exits.
function ancestors(limit = 16) {
  const pids = [process.pid]
  let pid = process.ppid
  while (pid > 1 && pids.length < limit) {
    pids.push(pid)
    try {
      const stat = fs.readFileSync(`/proc/${pid}/stat`, "utf8")
      pid = parseInt(stat.slice(stat.lastIndexOf(")") + 2).split(" ")[1], 10)
    } catch { break }
  }
  return pids
}

// Everything is capped: the island reads each line whole.
const cap = (v, n) => String(v ?? "").slice(0, n)
const lines = (v, n) => cap(v, 4000).split("\n").slice(0, n)

function describe(tool, args = {}) {
  if (tool === "bash") return [cap(args.description || "Command", 80), cap(args.command, 600)]
  if (tool === "edit") return [cap(args.filePath, 160), cap(`- ${lines(args.oldString, 6).join("\n- ")}\n+ ${lines(args.newString, 6).join("\n+ ")}`, 700)]
  if (tool === "write") return [cap(args.filePath, 160), cap(lines(args.content, 8).join("\n"), 600)]
  if (tool === "read") return [cap(args.filePath, 160), ""]
  if (tool === "glob" || tool === "grep") return [cap(args.pattern, 160), cap(args.path, 160)]
  if (tool === "webfetch") return [cap(args.url, 160), ""]
  const first = Object.values(args).find((v) => typeof v === "string") || ""
  return [cap(first, 160), cap(JSON.stringify(args), 400)]
}

export const DynamicIsland = async ({ directory }) => {
  const cwd = directory || process.cwd()
  const pids = ancestors()
  const children = new Set()   // subagent sessions: parts of their parent, not rows of their own
  const base = () => ({
    agent: "opencode",
    cwd,
    project: path.basename(cwd) || cwd,
    pids,
    agentPid: process.pid,
    ts: Math.round(performance.timeOrigin * 1000 + performance.now() * 1000),
  })
  const busy = new Set()

  return {
    event: async ({ event }) => {
      const p = event.properties || {}
      const sid = p.sessionID || p.info?.id
      if (sid && children.has(sid) && event.type !== "permission.updated" && event.type !== "permission.asked" && event.type !== "permission.replied") return
      switch (event.type) {
        case "session.created":
          if (p.info?.parentID) children.add(p.info.id)
          else send({ ...base(), event: "SessionStart", session: p.info?.id || p.sessionID })
          break
        case "session.deleted":
          send({ ...base(), event: "SessionEnd", session: p.info?.id || p.sessionID })
          break
        case "session.status":
          if (p.status?.type === "busy" && !busy.has(p.sessionID)) {
            busy.add(p.sessionID)
            send({ ...base(), event: "UserPromptSubmit", session: p.sessionID })
          } else if (p.status?.type === "idle" && busy.has(p.sessionID)) {
            busy.delete(p.sessionID)
            send({ ...base(), event: "Stop", session: p.sessionID })
          }
          break
        case "session.error":
          // Without this a failed turn would spin until the process exits.
          if (busy.has(p.sessionID)) {
            busy.delete(p.sessionID)
            send({ ...base(), event: "StopFailure", session: p.sessionID, error: cap(p.error?.data?.message || p.error?.name, 200) })
          }
          break
        case "session.idle":
          if (busy.has(p.sessionID)) {
            busy.delete(p.sessionID)
            send({ ...base(), event: "Stop", session: p.sessionID })
          }
          break
        case "permission.updated":
        case "permission.asked":
          if (p.sessionID && p.id) send({ ...base(), event: "PermissionNotice",
            session: p.sessionID, request: `opencode-${p.id}` })
          break
        case "permission.replied":
          // Answered in OpenCode itself: close the island's request.
          send({ ...base(), event: "PermissionResolved", session: p.sessionID,
            request: `opencode-${p.permissionID || p.requestID || p.id}` })
          break
      }
    },
    "tool.execute.before": async (input, output) => {
      if (children.has(input.sessionID)) return
      const [title, detail] = describe(input.tool, output?.args || {})
      send({ ...base(), event: "PreToolUse", session: input.sessionID, tool: input.tool, title, detail })
    },
    "tool.execute.after": async (input) => {
      if (children.has(input.sessionID)) return
      send({ ...base(), event: "PostToolUse", session: input.sessionID, tool: input.tool })
    },
  }
}
