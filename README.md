<div align="center">
  <img src="assets/zero-logo.gif" alt="Zero logo" width="96" />
  <h1>Z E R O</h1>
  <p><sub>by disaster</sub></p>
</div>

100% offline local AI chat for **macOS Apple Silicon** (M1–M4 MacBook Airs) and desktop GPUs, with zero admin/`sudo` required.

## Quick Start

1. Unzip (or download) the folder into `~/ZERO` and **Right-click `setup.command` → Open**.
2. Setup installs Ollama locally (no admin/`sudo`), configures GPU settings, pulls the right quantized model for your Mac, and opens `zero.html`.
3. To launch anytime later, open `~/ZERO/zero.html` in your browser.

## Features

- **100% Offline & Private** — Runs locally on Apple Silicon Metal GPU or local CUDA/Vulkan GPU via `localhost:11434`.
- **Quantized Model Library** — Built-in Settings (`⚙`) library with `qwen3.5:0.8b`, `qwen3:1.7b`, `qwen3.5:2b`, `gemma4:e2b-it-qat`, and `gemma4-local:latest` / `gemma4:e4b-it-qat`, live VRAM/RAM residency pill, and school-schedule Keep-Alive presets (`15m`, `45m`, `90m`, `Stay Loaded`).
- **Offline LaTeX Math & Markdown** — Self-contained math typography (no external CDNs), code blocks with line numbers & copy buttons, tables, and gliding streaming cursor.
- **Photo & Video Support** — Drag-and-drop, paste (`Cmd+V`), or `+` attach images and short videos (auto-samples 4 keyframes).
- **Smooth Monochrome UI** — Obsidian, Charcoal, and Clean White themes, behavior presets, Math Thinking Mode, and optional Ambient Snowfall.
- **One-Click Updates** — Double-click `~/ZERO/update.command` (or run `cd ~/ZERO && ./update.command`) to pull the latest `zero.html` without Xcode/Git popups.
