# Omarchy Sidebar Dock

A lightweight, customizable, floating-island dock plugin for [Omarchy](https://omarchy.org/) inspired by macOS Sidebar (without clock/date or volume controls).

Built as a **100% native `omarchy-shell` (Quickshell C++/Qt6) plugin**: zero extra background daemons, zero polling timers, instant live theme inheritance, and minimal RAM footprint.

![Omarchy Sidebar Dock preview](preview.png?raw=1)

## Features

- **Live Omarchy theme inheritance** — automatically follows `colors.toml`, `shell.toml`, dark/light modes, font family/scale, animations toggle, Hyprland blur (`omarchy-dock` layer namespace), and Hyprland `decoration:rounding` (`border-radius`) without hardcoded colors.
- **Floating-island layout** — centered along `bottom`, `top`, `left`, or `right` edges, adapting cleanly to horizontal and vertical orientations.
- **App search trigger** — opens a lazy-loaded centered Raycast-inspired search overlay `PanelWindow` by default (`search.action: "popup"`, `search.icon: "grid"`), with running/pinned prioritization, inline descriptions, status tags, keyboard navigation, and `Ctrl+P` to pin/unpin. Optionally switch to `omarchy-menu`.
- **Pinned vs. unpinned separation** — separates pinned applications from running unpinned applications with an orientation-aware divider bar, plus drag-and-drop reordering and drag-to-pin promotion.
- **App Folders (Sidebar-style)** — group apps into compact 2x2 preview folders that open a lazy-loaded popover card with inline renaming, add/remove app search, running/focused indicators, ungroup, and delete. Right-click any app (`New Folder with App...` / `Move to "..."`) or the dock background (`New Folder...`).
- **Pinned Directories (Dock Folders)** — pin real filesystem folders (`~/Downloads`, `~/Documents`, `~/Pictures`, `~/Videos`, `~/Music`, `~/Projects`, `~`, or any custom path) with razor-sharp GPU vector folder icons (`QtQuick.Shapes` `CurveRenderer`) inspired by Omarchy's Files icon. Validates that the directory exists before pinning. Left-clicking opens your default file manager directly at that path; right-click to edit the name, path, or preset, or remove it from the dock.
- **App-specific `.desktop` actions** — right-click menus natively surface each app's freedesktop `[Desktop Action ...]` entries (e.g., Brave's `New Window` / `New Incognito Window`, Zed's `Open a new workspace`) directly from `Quickshell.DesktopEntry.actions` with zero extra background overhead.
- **macOS-style magnification** — customizable smooth raised-cosine bell magnification wave (`enabled`, `scale`, `radius`) scoped strictly to App icons (excluding Search, Now Playing, and Trash, and pausing cleanly while a context menu is open).
- **Focused window title pill** — optionally expands the currently focused app or App Folder into a Sidebar-inspired `[Icon + Title]` pill on horizontal docks, fed directly by Wayland `ToplevelManager` with zero extra IPC. Automatically hides when the focused app is actively playing media inside the visible Now Playing card, and stays hidden for a short grace period after a pause (`nowPlaying.pauseTitleDelay`, default `1s`) so repeated play/pause presses never flash the window title.
- **macOS-style window previews** — resting the pointer on a running app slot opens a lazy popover with a still preview of each window (up to `previews.maxWindows`), a close button per window, and click-to-focus. Capture buffers and the surface are released as soon as the pointer leaves; `previews.enabled`, `previews.delay`, and `previews.maxWindows` control the behavior.
- **Multi-window indicators** — lightweight `dots`, numeric `badge`, `both`, or `off` indicators (zero GPU screencopy overhead) with a subtle animated active-pill transition when switching focus between windows of the same app, plus a right-click open-window switcher listing every window's workspace and title.
- **Window space reservation** — automatically sets Wayland `exclusiveZone` (including configurable `windowGap`) when `visibility` is `"always"` so tiled windows adjust cleanly around the dock.
- **Now Playing card** — MPRIS-powered media card with album art (plus app-icon fallback), scrolling track title, `Previous` / `Play-Pause` / `Next` buttons, scroll-wheel track skipping, multi-player switching, click-to-focus player window, and configurable auto-hide when paused (default `60s`).
- **Functional themed Trash slot** — flat geometric vector icon styled from the live Omarchy palette (no magnification), separated by a divider at the end of the dock, backed by event-driven `gio monitor trash:///`, animated lid for empty/full state, left-click to open, and right-click with two-step confirmed Empty Trash.
- **Lazy-loaded Settings Window** — visual customization powered by Omarchy's native `qs.Ui` components; holds zero scene-graph or Wayland surface memory when closed.
- **IPC CLI control** — script every setting, pin, search, Trash, and status query through `omarchy-shell`.

## Installation

Disable the built-in dock if enabled, then install and enable this plugin:

```bash
omarchy plugin disable omarchy.dock
omarchy plugin add https://github.com/jotajulio0/omarchy-sidebar-dock --enable --yes
```

On first run (if `~/.config/omarchy/sidebar-dock.json` does not exist), the plugin automatically imports `dock.pinned` from `~/.config/omarchy/shell.json`.

## Removal

```bash
omarchy plugin disable jotajulio0.sidebar-dock
omarchy plugin remove jotajulio0.sidebar-dock --yes
```

To re-enable Omarchy's built-in dock and optionally remove saved settings:

```bash
omarchy plugin enable omarchy.dock
rm -f ~/.config/omarchy/sidebar-dock.json
```

## Dependencies

No additional packages are required beyond a standard Omarchy desktop installation:

- `omarchy-shell` / Quickshell (Qt 6.12+)
- `gio` (`glib2`) — event-driven XDG Trash monitoring, listing, and emptying
- `uwsm-app` / `gtk-launch` — launching applications and desktop actions
- `omarchy-menu` — optional, used when `search.action` is set to `omarchy-menu`

## Configuration

Settings persist atomically to `~/.config/omarchy/sidebar-dock.json` (mode `0600`) and hot-reload on save. Saves pipe the new JSON over `stdin` to a short-lived `bash` helper, so pinned directory paths and folder labels never appear in process arguments (`ps`, `/proc/<pid>/cmdline`), which other local accounts can read.

```json
{
  "version": 1,
  "position": "bottom",
  "visibility": "always",
  "monitors": "all",
  "appearance": {
    "background": "auto",
    "opacity": 0.7,
    "radiusMode": "theme",
    "showBorder": true,
    "iconSize": 34,
    "edgeMargin": 1,
    "windowGap": 0,
    "itemSpacing": 8
  },
  "magnify": {
    "enabled": true,
    "scale": 2.2,
    "radius": 3.0
  },
  "search": {
    "enabled": true,
    "action": "popup",
    "icon": "grid"
  },
  "apps": {
    "pinned": [],
    "folders": [],
    "directories": [],
    "showUnpinned": true,
    "showSeparator": true,
    "indicatorStyle": "pill",
    "indicatorColor": "foreground",
    "showFocusedTitle": true,
    "focusedTitleMaxWidth": 90,
    "multiWindowIndicator": "both"
  },
  "nowPlaying": {
    "visibility": "auto",
    "maxWidth": 190,
    "showAlbumArt": true,
    "scrollText": true,
    "hideWhenPaused": true,
    "pauseHideDelay": 60,
    "pauseTitleDelay": 1
  },
  "previews": {
    "enabled": true,
    "delay": 400,
    "maxWindows": 3
  },
  "trash": {
    "enabled": true,
    "showSeparator": true
  }
}
```

### Key options

| Section | Key | Values | Description |
| --- | --- | --- | --- |
| Root | `position` | `bottom`, `top`, `left`, `right` | Screen edge for the floating island |
| Root | `visibility` | `always`, `first-app`, `hidden`, `dodge-maximized` | When the dock stays visible or auto-hides |
| Root | `monitors` | `all`, `focused`, `primary` | Which monitor(s) map a dock surface |
| `appearance` | `background` | `glassy`, `opaque`, `auto`, `none` | Surface style; `glassy` and `auto` use Hyprland blur |
| `appearance` | `radiusMode` | `theme`, `rounded`, `pill`, `sharp` | `theme` inherits Hyprland `decoration:rounding` directly |
| `appearance` | `windowGap` | `0–24` | Extra spacing between the dock and tiled windows in `always` mode |
| `magnify` | `enabled` / `scale` / `radius` | `bool` / `1.0–3.0` / `1.5–4.0` | macOS-style cosine magnification wave (app icons only) |
| `apps` | `folders` | `[{ id, name, apps }]` | App Folder definitions referenced in `apps.pinned` via `"folder:<id>"` tokens |
| `apps` | `directories` | `[{ id, name, path }]` | Pinned filesystem directory definitions referenced in `apps.pinned` via `"dir:<id>"` tokens |
| `apps` | `showFocusedTitle` / `focusedTitleMaxWidth` | `bool` / `80–220` | Sidebar-style expanded pill showing the focused window title |
| `apps` | `multiWindowIndicator` | `dots`, `badge`, `both`, `off` | Lightweight multi-window indicator style |
| `search` | `action` | `omarchy-menu`, `popup` | Trigger Omarchy menu or built-in quick search popup |
| `search` | `icon` | `search`, `omarchy`, `grid` | Search button icon: vector lens, Omarchy logo, or themed Windows 11-style 2×2 grid |
| `nowPlaying` | `visibility` | `auto`, `always`, `off` | Media card display behavior |
| `nowPlaying` | `hideWhenPaused` / `pauseHideDelay` | `bool` / `5–600` | Automatically hide the media card in `auto` mode after being paused for `pauseHideDelay` seconds (default `60`) |
| `nowPlaying` | `pauseTitleDelay` | `0–5` | Seconds the focused title stays hidden after a pause so the media card never flickers back to the window title (default `1`) |
| `previews` | `enabled` / `delay` / `maxWindows` | `bool` / `0–2000` / `1–4` | macOS-style hover window previews: one still frame per window with a close button; `delay` in ms and the number of windows shown |
| `trash` | `enabled` / `showSeparator` | `bool` | XDG Trash icon and divider at the end of the dock |

## CLI / IPC Reference

```bash
omarchy-shell jotajulio0.sidebar-dock toggleSettings
omarchy-shell jotajulio0.sidebar-dock openSearch
omarchy-shell jotajulio0.sidebar-dock pin <desktop-id>
omarchy-shell jotajulio0.sidebar-dock unpin <desktop-id>
omarchy-shell jotajulio0.sidebar-dock createFolder "Creative" '["gimp","inkscape"]'
omarchy-shell jotajulio0.sidebar-dock openFolder f-1
omarchy-shell jotajulio0.sidebar-dock deleteFolder f-1
omarchy-shell jotajulio0.sidebar-dock addDirectory "~/Downloads" "Downloads"
omarchy-shell jotajulio0.sidebar-dock openDirectory d-1
omarchy-shell jotajulio0.sidebar-dock removeDirectory d-1
omarchy-shell jotajulio0.sidebar-dock set appearance.iconSize 42
omarchy-shell jotajulio0.sidebar-dock set magnify.scale 1.55
omarchy-shell jotajulio0.sidebar-dock set position left
omarchy-shell jotajulio0.sidebar-dock reset
omarchy-shell jotajulio0.sidebar-dock emptyTrash
omarchy-shell jotajulio0.sidebar-dock status
```

## Development & Testing

`scripts/install-local.sh` is a developer convenience only: the marketplace install (`omarchy plugin add ...`) copies the plugin into `~/.config/omarchy/plugins/jotajulio0.sidebar-dock/` and never runs it. When invoked by hand it touches exactly that one directory — it stages the working tree in a sibling temp directory, refuses symlinks or a directory belonging to another plugin, validates the staged copy with `omarchy plugin validate`, swaps it in with rollback on failure, reloads plugins through `omarchy-shell`, and removes its backup and temp directories. It writes nothing outside `~/.config/omarchy/plugins/`, never runs `sudo`, and never edits packaged Omarchy files under `/usr/share/omarchy/`.

```bash
# Run pure JS model unit tests
node --test tests/*.test.mjs

# Validate plugin manifest and structure (no symlinks allowed)
omarchy plugin validate .

# Static QML lint
/usr/lib/qt6/bin/qmllint --unqualified disable *.qml ui/*.qml

# Copy local working tree into ~/.config/omarchy/plugins/ and reload
bash scripts/install-local.sh

# Inspect current omarchy-shell RAM usage (RSS, PSS, Private_Dirty)
bash scripts/check-ram.sh
```

## Architecture & RAM Efficiency

- Runs inside the single long-lived `omarchy-shell` process — no extra daemon or runtime.
- Pure JavaScript models under `model/` isolate config normalization, window matching, drag-and-drop pinning, magnification math, and MPRIS player ranking.
- Event-driven data sources only: `Quickshell.Hyprland`, `Quickshell.Services.Mpris`, `FileView`, and `gio monitor trash:///`.
- `SettingsWindow.qml`, `AppSearchPopup.qml`, `FolderPopup.qml`, `DirectoryPopup.qml`, and `ContextMenuPopup.qml` are instantiated behind lazy `Loader`s and destroyed immediately when closed, minimizing Wayland layer surface height and GPU VRAM.
- Custom vector icons (`DirectoryVectorIcon.qml`, `TrashSlot.qml`, `SearchButton.qml`, `StackedLayersIcon.qml`) use GPU `QtQuick.Shapes` (`CurveRenderer`) and native QML primitives with zero 2D `Canvas` contexts.
- Icons and album art enforce bounded `sourceSize` values with `asynchronous: true` and `cache: true`.

See [AGENTS.md](AGENTS.md) for maintainer guidelines intended for future AI coding agents.

## License

[MIT](LICENSE) © 2026 Júlio César
