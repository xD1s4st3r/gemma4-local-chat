#!/usr/bin/env bash
set -euo pipefail

main() {
  cd "$(dirname "$0")"

  local REPO_RAW="https://raw.githubusercontent.com/xd1s4st3r/gemma4-local-chat/main"
  echo "=== Zero by disaster — Quick Update ==="
  echo ""

  if [[ -d ".git" ]] && command -v git >/dev/null 2>&1; then
    echo "Fetching latest main branch via git..."
    git fetch origin main
    git reset --hard origin/main
  else
    echo "Downloading latest files from GitHub..."
    local CACHE_BUST
    CACHE_BUST="$(date +%s)"
    for file in gemma-chat.html Modelfile setup.command update.command README.md; do
      curl -fsSL -H "Cache-Control: no-cache" "$REPO_RAW/$file?cb=$CACHE_BUST" -o "$file.tmp"
      mv -f "$file.tmp" "$file"
    done
  fi

  chmod +x setup.command update.command
  xattr -dr com.apple.quarantine setup.command update.command gemma-chat.html 2>/dev/null || true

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
    echo "Refreshing gemma4-local from Modelfile..."
    "$OLLAMA_BIN" create gemma4-local -f Modelfile
  fi

  echo ""
  echo "Updated Zero by disaster to latest version!"
  open gemma-chat.html
}

main "$@"
