#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_RAW="https://raw.githubusercontent.com/xd1s4st3r/gemma4-local-chat/main"

echo "=== Gemma 4 Local — Quick Update ==="
echo ""

OLD_MODELFILE_HASH="$(shasum -a 256 "$SCRIPT_DIR/Modelfile" 2>/dev/null | awk '{print $1}' || true)"

if [[ -d "$SCRIPT_DIR/.git" ]]; then
  echo "Pulling latest updates via git..."
  git -C "$SCRIPT_DIR" pull --ff-only origin main
else
  echo "Downloading latest files from GitHub..."
  CACHE_BUST="$(date +%s)"
  for file in gemma-chat.html setup.command update.command Modelfile README.md; do
    curl -fsSL -H "Cache-Control: no-cache" "$REPO_RAW/$file?cb=$CACHE_BUST" -o "$SCRIPT_DIR/$file.tmp"
    mv "$SCRIPT_DIR/$file.tmp" "$SCRIPT_DIR/$file"
  done
fi

chmod +x "$SCRIPT_DIR/setup.command" "$SCRIPT_DIR/update.command"

NEW_MODELFILE_HASH="$(shasum -a 256 "$SCRIPT_DIR/Modelfile" 2>/dev/null | awk '{print $1}' || true)"

if [[ "$OLD_MODELFILE_HASH" != "$NEW_MODELFILE_HASH" && -n "$NEW_MODELFILE_HASH" ]]; then
  echo "Modelfile changed — updating gemma4-local..."
  OLLAMA_BIN="$(command -v ollama 2>/dev/null || echo "$HOME/.local/bin/ollama")"
  if [[ -x "$OLLAMA_BIN" ]]; then
    "$OLLAMA_BIN" create gemma4-local -f "$SCRIPT_DIR/Modelfile"
  else
    echo "Ollama not found yet; run setup.command to finish building gemma4-local."
  fi
else
  echo "Modelfile unchanged — skipping model rebuild."
fi

echo ""
echo "Update complete! Opening gemma-chat.html..."
open "$SCRIPT_DIR/gemma-chat.html"

if [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" ]]; then
  osascript -e 'tell application "Terminal" to close front window' >/dev/null 2>&1 &
fi
