# Pixel Island

An opaque medieval pixel-art island for Omarchy 4, built with Qt Quick and Quickshell. Dock a knight at any of the four screen edges. The island switches between what is playing, what needs your attention and how much time is left on your watch.

![Idle music strip, Keep and Music panels with sample data](preview.png)

## Install

On Omarchy 4 with Hyprland and omarchy-shell, run

```bash
omarchy plugin add https://github.com/Har2yQn78/PixelattedDynamicIsland.git
omarchy plugin enable io.github.har2yqn78.pixel-island
```

This is an early release. The UI previews use Qt with simulated data. Live integration testing on an Omarchy desktop is still pending. If another island occupies the same area, move or disable it first. Pixel Island leaves your bar configuration alone.

The plugin uses the desktop's Python 3, Bash, jq, procps, wl-clipboard, notify-send and xdg-open. ImageMagick and curl handle cover artwork. Install cava for a 12-band PipeWire visualizer. Terminal interaction uses tmux or wtype where available. Player actions depend on MPRIS support.

## Make it yours

Right-click the compact island to open **Settings**. Enter a knight name and press **Save** or Enter. The default is **Knight**. The example name in the screenshots is local to the preview.

Choose **Legion** (burgundy and gold, the default), **Frost** (blue and white), **Grove** (green and mint) or **Iris** (violet and pink). Each preset changes the panels, controls, knight and castle immediately.

![All four themes](themes.png)

Choose top, bottom, left or right. Earlier corner settings now dock at the center of the corresponding top or bottom edge. Left and right use a vertical strip. Click the monitor button to cycle through connected displays and Follow focus. A missing pinned screen falls back to the first display until it reconnects. Gap adjusts the edge offset in eight-pixel steps. Turn off motion for a still knight and no visualizer.

Click **Minimal** on any open panel to leave a thin handle at the selected edge. Hover to highlight it, click to restore the compact strip or right-click to open Settings. This choice survives restarts. Pending permissions and timer alarms temporarily bring the island back. **Close** returns to the selected mode.

![Minimal handle, Settings and Agents panels with sample data](settings.png)

Preferences are stored in ~/.config/omarchy/pixel-island.json. Manual edits reload automatically. An optional configuration might look like this

```json
{
  "knightName": "Ser Harry",
  "edge": "bottom",
  "theme": "frost",
  "minimal": false,
  "screen": "",
  "gap": 8,
  "reduceMotion": false,
  "autoOpen": true
}
```

## Controls

- **Left click** opens the current activity. Middle click toggles playback. Scroll over the compact music strip for system volume. Use Close or Escape to collapse.
- **Keep** shows the local clock, date, session count, shelf count and current track. Start a 25-minute focus session or stop a detected Omarchy recording.
- **Music** shows artwork and metadata. Scrub the segmented timeline, skip ten seconds, cycle players or open the player. Previous restarts the current song after four seconds. Press it again to go back. Set A, let at least one second play and set B to repeat a section. Changing tracks or players resets the loop. Loop timing follows the player's reported position and is approximate.
- **Agents** lists local sessions one at a time. Click the project name to cycle. Use Terminal to jump back, Send for supported prompts, or review a pending request and choose Allow once or Deny. Scroll details before deciding. If context is missing, use the terminal.
- **Watch** offers a stopwatch and 5, 15, 25 and 50 minute timers.
- **Shelf** accepts dropped files and clipboard items. Click a name to open it. Removing a reference leaves the original file alone. Clipboard snapshots live under the local state directory.

Pending permissions take priority over timer alerts, input requests, recording, track changes, busy agents, playback and ordinary timers. The island does not switch tabs while you are working in an open panel. Permission requests can open a collapsed panel unless autoOpen is false.

## Optional agent hooks

On startup the local bridge checks for running sessions. Hook installation is separate. Only connect agents you want to control. These commands modify agent settings or add an OpenCode plugin symlink. Remove any older island hooks first to avoid duplicate prompts.

```bash
bridge="$HOME/.config/omarchy/plugins/io.github.har2yqn78.pixel-island/bin/pixel-island-agent-setup"
"$bridge" claude codex
"$bridge" --status
```

OpenCode and Antigravity are also supported by the helper. Connect individual agents with opencode or antigravity. Restart connected clients after setup. Hook support varies by client version. Permissions travel through a local Unix socket. Antigravity can use terminal key forwarding. Messages may be typed into the target terminal, so check the session first.

## Shortcuts and removal

```bash
omarchy-shell pixelisland toggle
omarchy-shell pixelisland toggleMinimal
omarchy-shell pixelisland open Music
omarchy-shell pixelisland dock left
omarchy-shell pixelisland timer 1500
```

To remove the plugin, disconnect the hooks you enabled before removing their helper

```bash
~/.config/omarchy/plugins/io.github.har2yqn78.pixel-island/bin/pixel-island-agent-setup --remove all
omarchy plugin remove io.github.har2yqn78.pixel-island
```

## Development

Island.qml connects Quickshell to the UI in ui/Board.qml. New activity, placement, naming and loop rules live in src/logic.ts. Run `node tools/build.mjs` with Node 24 to regenerate ui/Logic.js. Quickshell loads the generated script. Node is only needed for development. QML bindings and the OpenCode adapter use JavaScript. Python handles agent hooks, discovery, setup and transcript processing. No separate daemon is required.

Run `bash tests/check.sh` and `omarchy-plugin-validate .` before contributing. Run tools/Preview.qml and tools/Themes.qml with a Qt 6 QML runner from the repository root to regenerate the previews. Rebuild art with `node tools/art.cjs` using sharp and the font with `python3 tools/typeface.py` using fontTools and Python 3.10+.

## Credits

MIT license. The panel, activity rules, knight, castle and Legion Pixel font were built for this project. The services, helper scripts, OpenCode adapter and text-safety check adapt [Ömer Faruk Altıntaş’s Dynamic Island for Omarchy](https://github.com/ofa14-prog/omarchy-dynamic-island/tree/aaad069e18ce97d32909acbb7e8d2ef2f29796d8). See [LICENSE](LICENSE).

Interaction references include [Islet](https://github.com/Claritys11/islet), [Not Boring Notch](https://github.com/AllenReder/not-boring-notch) and [NotchMe](https://github.com/linggameidianza/NotchMe).
