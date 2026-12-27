# Compositor Settings — Serpantinum Plugin

Comprehensive visual settings panel for Wayland compositors supported by Serpantinum: **Hyprland** (`.conf` and `.lua`), **Niri** (`config.kdl`), **Sway**, **MangoWC**, and **Umbriel** (`config.toml`).

## Features

- **14 organized sections** covering Windows & Appearance, **Display & Monitors** (resolution, refresh rate, aspect ratio filter, custom mode, scale & rotation), Layout (Dwindle / Master / Scrolling / Monocle / Stacking), Blur & Glass / Shader Variants, Effects & Shadows (Glow / Motion Blur / Wobble), Animations, Groups & Tabs, Overview & Workspaces, Keyboard, **Keybinds** (interactive shortcut recorder + custom binds editor + active config binds viewer), Mouse & Focus, Touchpad & Gestures, Cursor, and Render / XWayland / System.
- **Instant search** across all settings supported by the active compositor.
- **Deferred batch apply**: edits stay in a draft state with visual indicators and apply in one reload via the **Apply** button (`Ctrl+S` / `Ctrl+Enter`) or revert via **Discard**.
- **Safe config management**: writes only your overrides to `serpantinum-compositor.*` next to your main config and adds a single include/require line (backing up your original main config to `*.before-compositor-plugin`). Every write is validated before committing and rolled back automatically on error.
- **Smooth staged animations** for both opening and closing the popup.
- **Bilingual UI**: English and Russian (`i18n/en.json`, `i18n/ru.json`).

## Requirements

- **Serpantinum** `>= 2.8.0`
- **python3** (`>= 3.11`, uses standard library only — no third-party Python packages needed)
- Optional compositor CLI tools for live reading/validation/reloading (already shipped with each compositor): `hyprctl` (Hyprland), `niri` (Niri 25.11+), `sway` / `swaymsg` (Sway), `mmsg` (MangoWC), `umbriel` (Umbriel).

## Permissions

- `compositor` — detects the active Wayland compositor (`plugin.compositor.name`).
- `exec` — runs the bundled `engine.py` helper with `python3` to read current settings, write `serpantinum-compositor.*`, validate, and reload the compositor config.

## Installation

Install from the Serpantinum Marketplace, or via CLI:

```sh
serpantinum plugin install Chelovek231/serpantinum-compositor-settings
```

Add the **Compositor** module to your bar, or bind a shortcut to toggle the popup:

```sh
serpantinum plugin popup chelovek231.compositor-settings panel toggle
```

## How to undo changes

- Click the colored dot on the left of any setting to revert an unsaved edit or clear a saved override (then click **Apply**).
- Click **Reset all** twice in the sidebar to clear all plugin overrides.
- To completely remove the plugin's config integration, delete `serpantinum-compositor.*` and `serpantinum-compositor-state.json` from your compositor config directory and remove the include/require line from your main config (or restore `*.before-compositor-plugin`).

## Scope & limitations

- Does not manage custom window rules.
- Available options depend on the active compositor and version (Hyprland dynamically detects supported options via `hyprctl descriptions -j`). Niri requires `25.11+`.
- If your compositor config is read-only (e.g., managed directly by Nix without a writable include), changes cannot be saved.

## License

MIT
