#!/bin/bash
set -euo pipefail
node tests/logic.mjs
node --check agents/opencode/pixel-island.js
python3 tests/check_qml.py
python3 tests/permissions.py
python3 tests/review.py
for file in bin/*; do
  [[ -f "$file" ]] || continue
  if grep -q '^#!/usr/bin/env python3' "$file"; then python3 -m py_compile "$file"; else bash -n "$file"; fi
done
export HOME=$(mktemp -d)
trap 'rm -rf -- "$HOME"' EXIT
export CODEX_HOME="$HOME/.codex" CLAUDE_CONFIG_DIR="$HOME/.claude" XDG_CONFIG_HOME="$HOME/.config"
bin/pixel-island-agent-setup claude codex opencode
bin/pixel-island-agent-setup --status | jq -e '.codex and .claude and .opencode'
bin/pixel-island-agent-setup --remove claude codex opencode
bin/pixel-island-agent-setup --status | jq -e '(.codex or .claude or .opencode) | not'
