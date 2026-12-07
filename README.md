# PRISM Terminal — Omarchy Shell Plugin (`jarohull.prism-term`)

Native [Omarchy](https://omarchy.org/) shell (`omarchy-shell`) bar widget and control panel for **[PRISM Terminal](https://github.com/jarohull-ai/prism-term)** — the 3D beveled-glass Vulkan terminal in Rust.

![PRISM Terminal Omarchy shell plugin preview](preview.png)

## Features

- **Bar widget (`right` section by default):**
  - Geometric PRISM crystal emblem that lights up in your active Omarchy accent when PRISM Terminal windows are running.
  - Optional running-window counter and active glass theme chip (adapts to horizontal and vertical bars).
  - Left-click opens the panel, right-click launches a fresh PRISM window, middle-click focuses a running window (or launches one if idle).
- **Native `KeyboardPanel`:**
  - **Quick Launch:** launch default 3D Orbit, single-panel (`--single`), or project directory (`--cwd`) instances in one click.
  - **Active Hyprland Windows:** live list of open `prism-term` windows with workspace badges — click any row to jump directly to that window.
  - **Default 3D View & Startup Panels:** live-watched from `~/.config/prism-term/config.toml`; switch `Orbit 3D`, `Flip 3D`, `Grid`, or `Focus` and adjust startup panels (`1`–`6`) without losing comments or other settings.
  - **Glass Theme Switcher:** built-in presets (`omarchy-ice`, `obsidian-smoke`, `amber-hud`, `high-contrast`) plus custom themes discovered in `~/.config/prism-term/themes/` — launch with `--theme <slug>` or set as default.
- **Omarchy-native conventions:**
  - Follows active Omarchy theme colors and animation settings (`Style.duration()`).
  - Live EN/PL localization via `Commons.Translations` (`i18n/en.json`, `i18n/pl.json`).
  - Strict `Text.PlainText` rendering, markup neutralization on dynamic text and tooltips, and zero shell command interpolation.

## Requirements

- [Omarchy](https://omarchy.org/) with `omarchy-shell` and Hyprland (`hyprctl`)
- [PRISM Terminal](https://github.com/jarohull-ai/prism-term) installed on `PATH` or `~/.local/bin/prism-term`

## Installation

```bash
omarchy plugin add https://github.com/jarohull-ai/omarchy-prism-term-plugin.git --enable
```

Or install via the Omarchy menu: **Setup → Plugins → Add Plugin**.

## Removal

```bash
omarchy plugin remove jarohull.prism-term
```

Or remove via the Omarchy menu: **Setup → Plugins → Remove Plugin**. Removing the plugin leaves PRISM Terminal and `~/.config/prism-term/` untouched.

## Settings

Customize via `omarchy bar set` or `~/.config/omarchy/shell.json`:

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `showCount` | boolean | `true` | Show running PRISM window count on the bar |
| `showThemeChip` | boolean | `false` | Show active theme slug beside the bar icon |
| `workDir` | path | `~/Work` | Directory passed to `--cwd` by the **Open Work** button |

Example:

```bash
omarchy bar set jarohull.prism-term showThemeChip true
```

## IPC / Keybindings

Toggle the panel or focus/launch PRISM Terminal from Hyprland keybindings:

```bash
omarchy-shell jarohull.prism-term toggle
omarchy-shell jarohull.prism-term focusOrLaunch
```

Available IPC methods: `open`, `close`, `show`, `hide`, `toggle`, `launch`, `launchSingle`, `focusOrLaunch`, `status`.

## Security

This plugin runs inside `omarchy-shell` without sandboxing (as all Omarchy shell plugins do). It makes zero outbound network requests, performs no service management or privilege escalation, validates all Hyprland addresses and theme slugs strictly, uses `Text.PlainText` everywhere, neutralizes markup on every dynamic text and tooltip sink, and writes to `~/.config/prism-term/config.toml` only when the user explicitly clicks a view, panel count, or default theme control.

## Verification & Tests

```bash
node tests/test_plugin.mjs
omarchy plugin validate .
```

## License

MIT — see [LICENSE](LICENSE).
