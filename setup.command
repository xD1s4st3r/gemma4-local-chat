#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$SCRIPT_DIR"
cd "$INSTALL_DIR"

echo "=== Zero by disaster Setup (macOS Apple Silicon) ==="
echo ""

chmod +x "$INSTALL_DIR/setup.command" "$INSTALL_DIR/update.command" 2>/dev/null || true

# Detect Apple Silicon chip and unified memory (no sudo/admin required)
CHIP_BRAND="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "Apple Silicon")"
MEM_BYTES="$(sysctl -n hw.memsize 2>/dev/null || echo 8589934592)"
MEM_GB=$((MEM_BYTES / 1024 / 1024 / 1024))

if [[ "$CHIP_BRAND" == *M4* ]] || { [[ "$CHIP_BRAND" == *M3* || "$CHIP_BRAND" == *M2* ]] && (( MEM_GB >= 16 )); }; then
  BASE_MODEL="gemma4:e4b-it-qat"
  CTX_SIZE=8192
else
  BASE_MODEL="gemma4:e2b-it-qat"
  CTX_SIZE=4096
fi

CTX_K="$((CTX_SIZE / 1024))K"
echo "Detected: $CHIP_BRAND (${MEM_GB} GB RAM) -> Selecting $BASE_MODEL ($CTX_K context)"
echo ""

find_ollama() {
  local path_bin
  path_bin="$(command -v ollama 2>/dev/null || true)"
  local candidates=(
    "$path_bin"
    "$HOME/.local/bin/ollama"
    "$HOME/Applications/Ollama.app/Contents/Resources/ollama"
    "/Applications/Ollama.app/Contents/Resources/ollama"
  )
  for bin in "${candidates[@]}"; do
    if [[ -n "$bin" && -x "$bin" ]]; then
      echo "$bin"
      return 0
    fi
  done
  return 1
}

OLLAMA_BIN="$(find_ollama || true)"

if [[ -z "$OLLAMA_BIN" ]]; then
  echo "Ollama not found. Downloading official macOS build (no admin/sudo required)..."
  CACHE_DIR="$HOME/.cache"
  ZIP_PATH="$CACHE_DIR/Ollama-darwin.zip"
  EXTRACT_DIR="$CACHE_DIR/ollama-extract"

  mkdir -p "$HOME/Applications" "$HOME/.local/bin" "$CACHE_DIR"
  rm -rf "$ZIP_PATH" "$EXTRACT_DIR"

  curl -fsSL "https://ollama.com/download/Ollama-darwin.zip" -o "$ZIP_PATH"
  ditto -xk "$ZIP_PATH" "$EXTRACT_DIR"

  rm -rf "$HOME/Applications/Ollama.app"
  mv "$EXTRACT_DIR/Ollama.app" "$HOME/Applications/Ollama.app"
  xattr -dr com.apple.quarantine "$HOME/Applications/Ollama.app" 2>/dev/null || true
  ln -sf "$HOME/Applications/Ollama.app/Contents/Resources/ollama" "$HOME/.local/bin/ollama"
  rm -rf "$ZIP_PATH" "$EXTRACT_DIR"

  OLLAMA_BIN="$HOME/.local/bin/ollama"
fi

if [[ -z "$OLLAMA_BIN" || ! -x "$OLLAMA_BIN" ]]; then
  echo "ERROR: Could not locate or install the ollama binary." >&2
  exit 1
fi

echo "Using Ollama binary: $OLLAMA_BIN"

ensure_export() {
  local file="$1"
  local var_name="$2"
  local export_line="$3"
  touch "$file"
  if ! grep -qE "^[[:space:]]*export[[:space:]]+${var_name}=" "$file"; then
    printf '\n%s\n' "$export_line" >> "$file"
  fi
}

echo "Configuring environment variables for Apple Silicon & browser CORS..."
launchctl setenv OLLAMA_ORIGINS "*"
launchctl setenv OLLAMA_FLASH_ATTENTION "1"
launchctl setenv OLLAMA_KV_CACHE_TYPE "q8_0"
launchctl setenv OLLAMA_MAX_LOADED_MODELS "1"

for rc_file in "$HOME/.zshrc" "$HOME/.zprofile"; do
  touch "$rc_file"
  if ! grep -q '\.local/bin' "$rc_file"; then
    printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc_file"
  fi
  ensure_export "$rc_file" "OLLAMA_ORIGINS" 'export OLLAMA_ORIGINS="*"'
  ensure_export "$rc_file" "OLLAMA_FLASH_ATTENTION" 'export OLLAMA_FLASH_ATTENTION="1"'
  ensure_export "$rc_file" "OLLAMA_KV_CACHE_TYPE" 'export OLLAMA_KV_CACHE_TYPE="q8_0"'
  ensure_export "$rc_file" "OLLAMA_MAX_LOADED_MODELS" 'export OLLAMA_MAX_LOADED_MODELS="1"'
done

export PATH="$HOME/.local/bin:$PATH"
export OLLAMA_ORIGINS="*"
export OLLAMA_FLASH_ATTENTION="1"
export OLLAMA_KV_CACHE_TYPE="q8_0"
export OLLAMA_MAX_LOADED_MODELS="1"

echo "Starting Ollama server cleanly in the background..."
pkill -x "Ollama" 2>/dev/null || true
pkill -x "ollama" 2>/dev/null || true
sleep 1

mkdir -p "$HOME/.ollama"
nohup "$OLLAMA_BIN" serve > "$HOME/.ollama/server.log" 2>&1 &
disown

echo "Waiting for Ollama server on http://localhost:11434/api/tags..."
for _ in $(seq 1 20); do
  if curl -fsS "http://localhost:11434/api/tags" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

if ! curl -fsS "http://localhost:11434/api/tags" >/dev/null 2>&1; then
  echo "ERROR: Ollama server did not respond on http://localhost:11434/api/tags. Check ~/.ollama/server.log." >&2
  exit 1
fi

echo ""
echo "Pulling $BASE_MODEL (first run downloads model weights)..."
PULL_SUCCESS=false
for attempt in 1 2 3; do
  if "$OLLAMA_BIN" pull "$BASE_MODEL"; then
    PULL_SUCCESS=true
    break
  fi
  if (( attempt < 3 )); then
    echo "Network hiccup while pulling $BASE_MODEL (attempt $attempt/3). Retrying in 3s..."
    sleep 3
  fi
done

if [[ "$PULL_SUCCESS" != "true" ]]; then
  echo "ERROR: Failed to pull $BASE_MODEL after 3 attempts (network/IPv6 drop)." >&2
  echo "Try toggling Wi-Fi off/on (or switching networks) and re-running ./setup.command." >&2
  exit 1
fi

echo ""
echo "Generating Modelfile ($BASE_MODEL, num_ctx $CTX_SIZE)..."
cat > "$INSTALL_DIR/Modelfile" <<EOF
FROM $BASE_MODEL
PARAMETER num_ctx $CTX_SIZE
PARAMETER temperature 0.3
SYSTEM "You are Zero, running 100% locally and offline via Ollama with zero internet access. Never claim to browse websites, fetch live links, or access online data."
EOF

echo "Building gemma4-local from Modelfile..."
"$OLLAMA_BIN" create gemma4-local -f "$INSTALL_DIR/Modelfile"

echo "Pre-warming gemma4-local:latest into local GPU memory..."
curl -s "http://localhost:11434/api/generate" -H "Content-Type: application/json" -d '{"model":"gemma4-local:latest","keep_alive":"45m"}' > /dev/null || true

echo ""
echo "Verifying installation..."
if ! curl -fsS "http://localhost:11434/api/tags" | grep -q "gemma4-local"; then
  echo "ERROR: gemma4-local was not found in Ollama /api/tags." >&2
  exit 1
fi
if ! "$OLLAMA_BIN" ps | grep -q "gemma4-local"; then
  echo "Warning: gemma4-local is installed; it will load on first open."
fi
if [[ ! -f "$INSTALL_DIR/zero.html" ]]; then
  echo "ERROR: $INSTALL_DIR/zero.html is missing." >&2
  exit 1
fi

echo "Verification passed! Installed to $INSTALL_DIR"
echo "Opening zero.html..."
open "$INSTALL_DIR/zero.html"

if [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" ]]; then
  osascript -e 'tell application "Terminal" to close front window' >/dev/null 2>&1 &
fi
