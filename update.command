#!/usr/bin/env bash
set -euo pipefail

main() {
  cd "$(dirname "$0")"

  echo "Downloading latest Zero by disaster..."
  local TMP_ZIP="/tmp/zero-update-$$.zip"
  local TMP_DIR="/tmp/zero-update-$$"
  curl -fsSL "https://codeload.github.com/xD1s4st3r/gemma4-local-chat/zip/refs/heads/main" -o "$TMP_ZIP"
  mkdir -p "$TMP_DIR"
  unzip -q "$TMP_ZIP" -d "$TMP_DIR"

  cp -f "$TMP_DIR/gemma4-local-chat-main/"* ./
  rm -f gemma-chat.html
  rm -rf "$TMP_ZIP" "$TMP_DIR"
  chmod +x setup.command update.command
  xattr -dr com.apple.quarantine setup.command update.command zero.html 2>/dev/null || true

  local OLLAMA_BIN=""
  for candidate in \
    "$(command -v ollama 2>/dev/null || true)" \
    "$HOME/.local/bin/ollama" \
    "$HOME/Applications/Ollama.app/Contents/Resources/ollama" \
    "/Applications/Ollama.app/Contents/Resources/ollama"; do
    if [[ -n "$candidate" && -x "$candidate" ]]; then
      OLLAMA_BIN="$candidate"
      break
    fi
  done

  if [[ -n "$OLLAMA_BIN" ]] && "$OLLAMA_BIN" list 2>/dev/null | grep -q "^gemma4-local"; then
    echo "Refreshing local gemma4-local model profile..."
    "$OLLAMA_BIN" create gemma4-local -f Modelfile >/dev/null
  fi

  echo "Updated Zero by disaster to the latest version!"
  open zero.html
}

main "$@"
