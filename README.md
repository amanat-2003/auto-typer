# AutoTyper (macOS)

A lightweight native macOS app that types out a message character by character into whichever text box is focused — useful when copy-paste is unavailable or disabled.

Built with Swift, AppKit, and CoreGraphics with **zero external dependencies**.

## Download

Download the latest universal macOS app (`arm64` + `x86_64`, **macOS 13.0+**) from the [**Releases**](https://github.com/amanat-2003/auto-typer/releases/latest) page:

- **`AutoTyper-macOS.zip`** (~71 KB)

## Installation & First-Time Setup

1. Download and unzip `AutoTyper-macOS.zip`, then move `AutoTyper.app` to `/Applications` (or run it directly).
2. Because the app is ad-hoc signed (not notarized), macOS Gatekeeper may block the first launch:
   - Right-click `AutoTyper.app` → **Open** → **Open** (or go to **System Settings → Privacy & Security** and click **Open Anyway**).
   - Alternatively, clear the quarantine flag in Terminal:
     ```bash
     xattr -dr com.apple.quarantine /path/to/AutoTyper.app
     ```
3. Grant Accessibility permission so AutoTyper can send keystrokes:
   - Click **Grant Access…** inside the app (or open **System Settings → Privacy & Security → Accessibility** and toggle **AutoTyper** ON).
   - The app status switches automatically to `Accessibility: Granted (ready to send keys)`.

## Features

- **Multi-line message input** with live character count and standard editing shortcuts (`Cmd+V`, `Cmd+C`, `Cmd+X`, `Cmd+A`, `Cmd+Z`).
- **Start / Stop controls** with a configurable countdown delay (`0s`–`10s`, default `3s`) so you can click into the target text box before typing begins.
- **Global Esc stop** — press `Esc` from any app (or click **Stop (Esc)**) to halt typing immediately.
- **Adjustable typing speed** (`1 ms`–`150 ms` per key, default `15 ms` / ~800 WPM) with optional **Natural variance** jitter.
- **Keep on top** floating window toggle (enabled by default) and live progress bar.
- **Unicode & control key support** — handles newlines (`Return`), tabs (`Tab`), spaces, and arbitrary Unicode characters via `CGEvent`.

## Usage

1. Paste or type your text into the **Message to type** box.
2. Pick a **Start delay** (default `3s`) and **Delay/key** (raise to `30–60 ms` if a web text box drops characters).
3. Click **Start**, then click inside your target text box during the countdown.
4. Click **Stop (Esc)** or press **Esc** anywhere to stop early.

## Build from Source

Requires Xcode Command Line Tools (`swiftc`).

```bash
git clone https://github.com/amanat-2003/auto-typer.git
cd auto-typer
chmod +x build.sh
./build.sh
open AutoTyper.app
```

`build.sh` compiles a universal (`arm64` + `x86_64`) binary targeting macOS 13.0+ when both targets are supported by your toolchain (otherwise falls back to your host architecture) and ad-hoc signs the bundle.

## Project Structure

- `main.swift` — AppKit UI and CoreGraphics keystroke engine
- `Info.plist` — macOS app bundle metadata
- `build.sh` — Builds and signs `AutoTyper.app`

## Troubleshooting

- **Nothing gets typed:** Make sure **AutoTyper** is enabled under **System Settings → Privacy & Security → Accessibility**. If you rebuild or replace `AutoTyper.app`, toggle it OFF and back ON (or remove and re-add it) so macOS updates the code signature permission.
- **Characters are dropped or out of order:** Increase **Delay/key** (e.g. `30–60 ms`) — some browser inputs struggle with very fast synthetic key events.
