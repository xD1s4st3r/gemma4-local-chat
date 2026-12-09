# Gemma 4 Local — by disaster

100% offline local AI chat for **macOS Apple Silicon** (M1–M4 MacBook Airs), with zero admin/`sudo` required.

## Quick Start

1. Unzip and **Right-click `setup.command` → Open**.
2. It installs onto `~/Desktop/gemma4-local-chat`, sets up Ollama, downloads the model for your Mac, and opens `gemma-chat.html`.

## Features

- **100% Offline & Private** — Runs locally on Apple Silicon Metal GPU via `localhost:11434`.
- **Auto Hardware Tuning** — Selects `gemma4:e2b-it-qat` (4K context) on 8 GB M1s or `gemma4:e4b-it-qat` (8K context) on M4 / 16 GB+ Macs.
- **No Admin Required** — Installs cleanly into `~/Applications` and `~/Desktop/gemma4-local-chat`.
- **Photo & Video Support** — Drag-and-drop, paste (`Cmd+V`), or `+` attach images and short videos (auto-samples 4 keyframes).
- **Smooth Monochrome UI** — Obsidian, Charcoal, and Clean White themes, gliding caret, smooth token streaming, Markdown tables & code copy, and optional Winter Snowfall.
- **Memory Control** — Auto-warms on startup and lets you **Unload** RAM anytime in **Settings (`⚙`)**.
- **Quick Updates** — Double-click `update.command` on your Desktop (or run `cd ~/Desktop/gemma4-local-chat && ./update.command`).
