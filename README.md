# Gemma 4 Local — by disaster

Self-contained, offline-ready local chat UI for **macOS (13-inch M1 & M4 MacBook Airs)**, including 8 GB M1 models and school-managed student accounts without admin/`sudo` permissions.

Powered by Ollama (`gemma4-local:latest`) running 100% locally on Apple Silicon Metal GPU.

> **Automatic hardware tuning:** `setup.command` automatically detects your Mac's chip and unified memory capacity:
> - **M1 (8 GB) & <16 GB M2/M3 Macs:** Selects `gemma4:e2b-it-qat` (~4.3 GB download) with a **4K context window** (`num_ctx 4096`) to stay fast in unified memory without swap pauses.
> - **M4 (or M2/M3 with 16 GB+ RAM):** Selects `gemma4:e4b-it-qat` with an **8K context window** (`num_ctx 8192`).
>
> Your first setup needs an internet connection once to download the model weights; after that, everything runs completely offline.

## Quick Start (First Time)

1. Unzip the `gemma4-local-chat` folder anywhere (for example, in `Downloads` or `Documents`).
2. **Right-click `setup.command` → Open** (then click **Open** if macOS Gatekeeper asks to confirm).
   - No admin password or `sudo` is required—Ollama downloads via `~/.cache`, installs into `~/Applications/Ollama.app`, strips quarantine flags, and links into `~/.local/bin/ollama`.
   - `setup.command` configures `OLLAMA_ORIGINS="*"`, `OLLAMA_FLASH_ATTENTION="1"`, `OLLAMA_KV_CACHE_TYPE="q8_0"`, and `OLLAMA_MAX_LOADED_MODELS="1"`, starts `ollama serve` in the background, generates `Modelfile` for your Mac, builds `gemma4-local`, and opens `gemma-chat.html`.
3. Wait for the first-time model download to finish, then start chatting offline.

## Files

- `setup.command` — Double-clickable macOS installer, hardware detector, environment configurator, dynamic `Modelfile` generator, and browser launcher (no `sudo` required).
- `Modelfile` — Ollama model definition (updated automatically by `setup.command` for your Mac's chip & RAM, with `PARAMETER temperature 0.3`).
- `gemma-chat.html` — Monochrome browser chat UI (Obsidian, Charcoal, and Clean White themes, Settings `⚙` popover with model selector, Load/Unload toggle, System Prompt editor, and Export `.md`, plus Markdown tables, code blocks, `New Thread`, and automatic `/api/pull` setup).

## Everyday Use

- **Reopening after a restart:** Double-click `setup.command` once to start the background server and open `gemma-chat.html` (or run `ollama serve` in Terminal and open `gemma-chat.html`).
- **Freeing RAM when done:** Open **Settings (`⚙`)** and click **Unload** to immediately release unified memory (`keep_alive: 0`), or **Load** to warm the model back up (`keep_alive: "20m"`).
- **Updating to the latest version:** Double-click `update.command` (or run this one-liner in Terminal inside your `gemma4-local-chat` folder):
  ```shell
  curl -fsSL https://raw.githubusercontent.com/xd1s4st3r/gemma4-local-chat/main/update.command | bash
  ```
