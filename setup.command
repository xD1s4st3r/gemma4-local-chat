#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTALL_DIR="$SCRIPT_DIR"
cd "$INSTALL_DIR"

WITH_PHONON=false
for arg in "$@"; do
  if [[ "$arg" == "--with-phonon" ]]; then
    WITH_PHONON=true
  fi
done

echo "=== Zero by disaster Setup (macOS Apple Silicon) ==="
echo ""

chmod +x "$INSTALL_DIR/setup.command" "$INSTALL_DIR/update.command" 2>/dev/null || true
xattr -dr com.apple.quarantine "$SCRIPT_DIR" 2>/dev/null || true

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

extract_manifest_blobs() {
  local manifest_file="$1"
  local py_bin=""
  if [[ -x "/opt/homebrew/bin/python3" ]]; then
    py_bin="/opt/homebrew/bin/python3"
  elif [[ -x "/usr/local/bin/python3" ]]; then
    py_bin="/usr/local/bin/python3"
  elif xcode-select -p >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    py_bin="$(command -v python3)"
  fi

  if [[ -n "$py_bin" ]]; then
    "$py_bin" - "$manifest_file" <<'PYEOF'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    m = json.load(f)
items = ([m["config"]] if isinstance(m.get("config"), dict) else []) + (m.get("layers") or [])
for it in items:
    if it.get("digest"):
        print(f"{it['digest']} {it.get('size', 0)}")
PYEOF
  else
    osascript -l JavaScript - "$manifest_file" <<'JSEOF'
function run(argv) {
  ObjC.import("Foundation");
  var data = $.NSData.dataWithContentsOfFile(argv[0]);
  var str = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js;
  var m = JSON.parse(str);
  var items = [];
  if (m.config && m.config.digest) items.push(m.config);
  if (Array.isArray(m.layers)) items = items.concat(m.layers);
  return items.filter(function(it) { return it && it.digest; })
    .map(function(it) { return it.digest + " " + (it.size || 0); })
    .join("\n");
}
JSEOF
  fi
}

pull_model_ipv4() {
  local model="$1"
  local model_name="${model%%:*}"
  local model_tag="latest"
  if [[ "$model" == *:* ]]; then
    model_tag="${model#*:}"
  fi

  local models_dir="${OLLAMA_MODELS:-$HOME/.ollama/models}"
  local blobs_dir="$models_dir/blobs"
  local manifest_dir="$models_dir/manifests/registry.ollama.ai/library/$model_name"
  local manifest_path="$manifest_dir/$model_tag"
  local manifest_tmp="$manifest_path.partial"

  mkdir -p "$blobs_dir" "$manifest_dir"

  echo "Falling back to IPv4 (curl -4) download for $model..."
  curl -4 -fsSL \
    -H "Accept: application/vnd.docker.distribution.manifest.v2+json" \
    "https://registry.ollama.ai/v2/library/$model_name/manifests/$model_tag" \
    -o "$manifest_tmp"

  local blob_list
  blob_list="$(extract_manifest_blobs "$manifest_tmp")"
  if [[ -z "$blob_list" ]]; then
    rm -f "$manifest_tmp"
    echo "ERROR: Could not parse model manifest for $model." >&2
    return 1
  fi

  local digest expected_size blob_file blob_tmp actual_size dl_ok
  while read -r digest expected_size; do
    [[ -z "$digest" ]] && continue
    blob_file="$blobs_dir/${digest/:/-}"
    blob_tmp="$blob_file.partial"

    if [[ -f "$blob_file" ]]; then
      actual_size="$(wc -c < "$blob_file" | tr -d ' ')"
      if [[ "$expected_size" -gt 0 && "$actual_size" -eq "$expected_size" ]]; then
        echo "  Cached blob $digest ($actual_size bytes)"
        continue
      fi
    fi

    echo "  Downloading $digest (${expected_size:-0} bytes) via IPv4..."
    dl_ok=false
    for attempt in 1 2 3; do
      if curl -4 -fL -# -C - \
        "https://registry.ollama.ai/v2/library/$model_name/blobs/$digest" \
        -o "$blob_tmp"; then
        actual_size="$(wc -c < "$blob_tmp" | tr -d ' ')"
        if [[ "$expected_size" -le 0 || "$actual_size" -eq "$expected_size" ]]; then
          dl_ok=true
          break
        fi
        rm -f "$blob_tmp"
      fi
      if (( attempt < 3 )); then
        echo "  Retrying blob $digest in 3s (attempt $attempt/3)..."
        sleep 3
      fi
    done

    if [[ "$dl_ok" != "true" ]]; then
      rm -f "$manifest_tmp"
      echo "ERROR: Failed to download blob $digest over IPv4." >&2
      return 1
    fi

    mv -f "$blob_tmp" "$blob_file"
  done <<< "$blob_list"

  mv -f "$manifest_tmp" "$manifest_path"
  echo "IPv4 download complete for $model."
}

pull_model_github_release() {
  local model="$1"
  local release_base="https://github.com/xD1s4st3r/gemma4-local-chat/releases/download/models-v1"
  local models_dir="${OLLAMA_MODELS:-$HOME/.ollama/models}"
  local tmp_dir="$HOME/.cache/zero-model-dl"

  mkdir -p "$models_dir" "$tmp_dir"
  local index_file="$tmp_dir/models-v1-manifest.txt"

  echo "Checking GitHub Releases (models-v1) for $model..."
  if ! curl -fL --retry 3 -sS "$release_base/models-v1-manifest.txt" -o "$index_file"; then
    echo "ERROR: Could not fetch $release_base/models-v1-manifest.txt" >&2
    return 1
  fi

  local entries=()
  while IFS='|' read -r entry_model entry_asset entry_sha entry_size; do
    [[ -z "$entry_model" ]] && continue
    if [[ "$entry_model" == "$model" ]]; then
      entries+=("${entry_asset}|${entry_sha}|${entry_size}")
    fi
  done < "$index_file"

  if (( ${#entries[@]} == 0 )); then
    echo "No pre-packaged archive found in models-v1 for $model."
    return 1
  fi

  echo "Downloading $model from GitHub Releases (${#entries[@]} file(s))..."
  local part_paths=()
  local entry asset_name expected_sha expected_size part_path actual_size actual_sha
  for entry in "${entries[@]}"; do
    IFS='|' read -r asset_name expected_sha expected_size <<< "$entry"
    part_path="$tmp_dir/$asset_name"

    local need_download=true
    if [[ -f "$part_path" && -n "$expected_size" && "$expected_size" -gt 0 ]]; then
      actual_size="$(wc -c < "$part_path" | tr -d ' ')"
      if [[ "$actual_size" -eq "$expected_size" ]]; then
        need_download=false
      fi
    fi

    if [[ "$need_download" == "true" ]]; then
      echo "  Fetching $asset_name..."
      if ! curl -fL --retry 3 -C - "$release_base/$asset_name" -o "$part_path"; then
        echo "ERROR: Failed to download $asset_name from GitHub Releases." >&2
        return 1
      fi
    else
      echo "  Using cached $asset_name ($expected_size bytes)"
    fi

    if [[ -n "$expected_size" && "$expected_size" -gt 0 ]]; then
      actual_size="$(wc -c < "$part_path" | tr -d ' ')"
      if [[ "$actual_size" -ne "$expected_size" ]]; then
        echo "  Size mismatch on $asset_name (got $actual_size, expected $expected_size); re-downloading..."
        rm -f "$part_path"
        if ! curl -fL --retry 3 "$release_base/$asset_name" -o "$part_path"; then
          echo "ERROR: Failed to re-download $asset_name." >&2
          return 1
        fi
      fi
    fi

    if [[ -n "$expected_sha" ]] && command -v shasum >/dev/null 2>&1; then
      actual_sha="$(shasum -a 256 "$part_path" | awk '{print $1}')"
      if [[ "$actual_sha" != "$expected_sha" ]]; then
        echo "ERROR: SHA-256 mismatch for $asset_name (expected $expected_sha, got $actual_sha)." >&2
        rm -f "$part_path"
        return 1
      fi
    fi

    part_paths+=("$part_path")
  done

  echo "Extracting $model into $models_dir..."
  if (( ${#part_paths[@]} == 1 )); then
    tar -xzf "${part_paths[0]}" -C "$models_dir"
  else
    local combined_tar="$tmp_dir/${model//:/-}.tar.gz"
    cat "${part_paths[@]}" > "$combined_tar"
    tar -xzf "$combined_tar" -C "$models_dir"
    rm -f "$combined_tar"
  fi

  rm -f "${part_paths[@]}" "$index_file"
  echo "GitHub Release fallback complete for $model."
}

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
  echo "ollama pull failed after 3 attempts — trying direct IPv4 fallback..."
  if pull_model_ipv4 "$BASE_MODEL"; then
    PULL_SUCCESS=true
  fi
fi

if [[ "$PULL_SUCCESS" != "true" ]]; then
  echo "Direct Ollama registry download failed — switching to GitHub Releases fallback..."
  if pull_model_github_release "$BASE_MODEL"; then
    PULL_SUCCESS=true
  elif [[ "$BASE_MODEL" != "gemma4:e2b-it-qat" ]]; then
    echo "Falling back to packaged gemma4:e2b-it-qat archive from GitHub Releases..."
    if pull_model_github_release "gemma4:e2b-it-qat"; then
      BASE_MODEL="gemma4:e2b-it-qat"
      CTX_SIZE=4096
      PULL_SUCCESS=true
    fi
  fi
fi

if [[ "$PULL_SUCCESS" != "true" ]]; then
  echo "ERROR: Failed to pull $BASE_MODEL via ollama pull, IPv4 fallback, and GitHub Releases." >&2
  echo "Try toggling Wi-Fi off/on (or switching networks) and re-running ./setup.command." >&2
  exit 1
fi

if ! "$OLLAMA_BIN" list 2>/dev/null | grep -q "$BASE_MODEL"; then
  echo "ERROR: $BASE_MODEL did not register in ollama list." >&2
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

if [[ "$WITH_PHONON" != "true" && -t 0 ]]; then
  echo ""
  read -r -p "Install optional Phonon local TTS voice (~100 MB)? [y/N]: " PHONON_REPLY || true
  if [[ "$PHONON_REPLY" =~ ^[Yy]$ ]]; then
    WITH_PHONON=true
  fi
fi

if [[ "$WITH_PHONON" == "true" ]]; then
  echo ""
  echo "Pulling optional Phonon local TTS voice (~100 MB)..."
  PHONON_OK=false
  for attempt in 1 2 3; do
    if "$OLLAMA_BIN" pull phonon; then
      PHONON_OK=true
      break
    fi
    if (( attempt < 3 )); then
      sleep 2
    fi
  done
  if [[ "$PHONON_OK" != "true" ]]; then
    pull_model_ipv4 "phonon" || echo "Warning: Could not pull phonon right now; you can download it anytime in Zero Settings."
  fi
fi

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

echo "Verification passed! Installed to $INSTALL_DIR"
if start_local_server "$INSTALL_DIR"; then
  echo "Opening http://localhost:8765/zero.html..."
  open "http://localhost:8765/zero.html"
else
  echo "Opening zero.html..."
  open "$INSTALL_DIR/zero.html"
fi

if [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" ]]; then
  osascript -e 'tell application "Terminal" to close front window' >/dev/null 2>&1 &
fi
