#!/usr/bin/env bash
set -euo pipefail

main() {
  local SCRIPT_DIR
  SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
  cd "$SCRIPT_DIR"

  echo "Downloading latest Zero by disaster..."
  local TMP_ZIP="/tmp/zero-update-$$.zip"
  local TMP_DIR="/tmp/zero-update-$$"
  curl -fsSL "https://codeload.github.com/xD1s4st3r/gemma4-local-chat/zip/refs/heads/main" -o "$TMP_ZIP"
  mkdir -p "$TMP_DIR"
  unzip -q "$TMP_ZIP" -d "$TMP_DIR"

  cp -Rf "$TMP_DIR/gemma4-local-chat-main/"* ./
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

start_local_server() {
  local serve_dir="$1"
  if curl -fsS "http://127.0.0.1:8765/zero.html" >/dev/null 2>&1; then
    return 0
  fi
  if lsof -iTCP:8765 -sTCP:LISTEN >/dev/null 2>&1; then
    return 0
  fi

  local py_bin=""
  if [[ -x "/opt/homebrew/bin/python3" ]]; then
    py_bin="/opt/homebrew/bin/python3"
  elif [[ -x "/usr/local/bin/python3" ]]; then
    py_bin="/usr/local/bin/python3"
  elif xcode-select -p >/dev/null 2>&1 && [[ -x "/usr/bin/python3" ]]; then
    py_bin="/usr/bin/python3"
  fi

  if [[ -n "$py_bin" ]]; then
    nohup "$py_bin" -m http.server 8765 --bind 127.0.0.1 --directory "$serve_dir" >/dev/null 2>&1 &
    local tries=0
    while [[ $tries -lt 20 ]]; do
      if curl -fsS "http://127.0.0.1:8765/zero.html" >/dev/null 2>&1; then
        return 0
      fi
      sleep 0.15
      tries=$((tries + 1))
    done
  fi
  return 1
}

  echo "Updated Zero by disaster to the latest version!"
  if start_local_server "$SCRIPT_DIR"; then
    open "http://localhost:8765/zero.html"
  else
    open "$SCRIPT_DIR/zero.html"
  fi
}

main "$@"
