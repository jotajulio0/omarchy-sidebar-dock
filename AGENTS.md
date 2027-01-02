# AGENTS.md

Guide for AI coding agents working on `jotajulio0.sidebar-dock`.

## Project Overview

`jotajulio0.sidebar-dock` is a native `omarchy-shell` (Quickshell C++/Qt6) `service` plugin that renders a floating-island dock inspired by macOS Sidebar (without clock/date or volume controls). Everything in this repository — code, comments, UI catalogs, commits, and docs — must be written in **English**.

## Architecture & File Map

```text
manifest.json            Plugin manifest (schemaVersion: 1, kind: "service")
Dock.qml                 Service root: Hyprland/DesktopEntries matching, ListModels, launch/focus, ShellIpc, lazy Settings loader
DockConfig.qml           FileView watcher for ~/.config/omarchy/sidebar-dock.json + atomic stdin saves + blur sync
MediaController.qml      Reactive Quickshell.Services.Mpris wrapper (zero polling, Instantiator signal wiring)
TrashController.qml      Event-driven XDG Trash state using `gio list` + `gio monitor` (debounced, bounded retries)

model/
  ConfigModel.js         Pure config defaults, clamping, immutable setPath, theme-aware resolveRadius()
  DockModel.js           Pure pinned/unpinned splitting, Omarchy TUI/WebApp matching, drag/pin math, magnifyScale(), sanitizePlainText()
  MediaModel.js          Pure MPRIS player ranking, proxy deprioritization, safe formatTrackLine()

ui/
  DockWindow.qml         Per-monitor PanelWindow ("omarchy-dock" layer namespace), constant popupRoom, exclusiveZone + windowGap in always mode, centered dividers, right-click window switcher, tooltip
  SearchButton.qml       App search trigger (excluded from magnification)
  AppSlot.qml            App icon slot with magnification, media-aware focused title pill, animated multi-window dots/badge, hover window preview, launch pulse, drag-and-drop
  FolderSlot.qml         App Folder dock slot (2x2 member icon grid, lazy empty vector fallback, focused title pill, magnification, drag-and-drop, running dot/pill)
  FolderPopup.qml        Lazy-loaded Sidebar-style App Folder popover PanelWindow with inline edit mode (rename, add/remove apps, ungroup, delete)
  ContextMenuPopup.qml   Lazy-loaded right-click context menu PanelWindow (app/folder/directory/trash/media/dock menus)
  StackedLayersIcon.qml  GPU vector stacked-layers glyph (QtQuick.Shapes CurveRenderer) used by FolderSlot and FolderPopup
  DirectoryVectorIcon.qml GPU vector folder icon (QtQuick.Shapes CurveRenderer + native gradients + SDF Nerd Font emblems, Files-inspired)
  DirectorySlot.qml      Pinned filesystem directory dock slot (left-click opens default file manager, magnification, drag-and-drop, context menu)
  DirectoryPopup.qml     Lazy-loaded edit popover PanelWindow for pinned directories (rename, path/XDG presets, 2-step remove)
  AppIcon.qml            Async mipmapped icon loader with bounded decodeSize and crossfade on theme change
  DockSeparator.qml      Orientation-aware centered divider bar
  NowPlayingCard.qml     Horizontal/vertical MPRIS media card with album art, marquee title, transport controls
  WindowPreviewPopup.qml Lazy-loaded macOS-style hover window preview popover (one still screencopy per window + close button)
  TrashSlot.qml          Omarchy-themed vector Trash icon (no magnification), full/empty animated lid, 2-step empty confirmation
  AppSearchPopup.qml     Lazy-loaded centered Raycast-inspired search overlay PanelWindow (Ctrl+P pins)
  SettingsWindow.qml     Lazy-loaded settings panel with Omarchy-styled scrollbar and rounded dropdowns
  PlainText.qml          Text wrapper enforcing textFormat: Text.PlainText

i18n/en.json             Translation catalog loaded by Commons.Translations
tests/*.test.mjs         Node.js unit tests covering all pure models in model/
scripts/
  install-local.sh       Copies repo (no symlinks) into ~/.config/omarchy/plugins/ and reloads plugins
  check-ram.sh           Reports RSS/PSS/Private_Clean/Private_Dirty of the running quickshell process
```

## Non-Negotiable Invariants

1. **Zero symlinks inside the plugin folder.** `omarchy plugin validate` rejects symlinks anywhere outside `.git/`. Use `scripts/install-local.sh` when testing local changes.
2. **Never modify `/usr/share/omarchy/`.** All customization lives in the plugin directory and `~/.config/omarchy/sidebar-dock.json`.
3. **100% live Omarchy theme inheritance.** Never hardcode hex colors. Use `Commons.Color` (`background`, `foreground`, `accent`, `popups.*`, `tooltip.*`) and `Util.alpha(...)`. In `radiusMode: "theme"`, `ConfigModel.resolveRadius` must return `Style.cornerRadius` directly.
4. **Motion discipline.** Wrap every animation duration in `Style.duration(ms)` and prefer `Easing.OutCubic` / `Style.easeOut` so `omarchy toggle animations` disables motion cleanly.
5. **Security & UI safety.**
   - Render all dynamic text with `PlainText` (`textFormat: Text.PlainText`).
   - Never interpolate untrusted strings into shell commands. Always use `Util.execArgv([...])` or `Process.command = [...]` (each value as its own positional argument, never spliced into the script text).
   - Keep private or user-identifying data out of `argv`: every local account can read process arguments through `ps` or `/proc/<pid>/cmdline`. Config JSON (including pinned directory paths and folder labels), secrets, and tokens travel over `stdin` (`stdinEnabled: true` + `write()`), never as a `Process.command` element. `tests/config-save-safety.test.mjs` guards the config save path.
   - Bound and sanitize user/metadata strings via `sanitizePlainText` / `formatTrackLine`.
   - Guard dotted config mutations in `ConfigModel.setPath` against prototype keys and unknown schema leaves.
6. **Memory efficiency & surface stability.**
   - Keep `SettingsWindow.qml`, `AppSearchPopup.qml`, `FolderPopup.qml`, `DirectoryPopup.qml`, and `ContextMenuPopup.qml` behind lazy `Loader { active: ... }` overlays as their own `PanelWindow`s (eliminating `260px` of permanently reserved `DockWindow` surface height).
   - Read `DesktopEntry.actions` on demand only when opening an app context menu (zero persistent memory).
   - Folders live as `"folder:<id>"` tokens inside `apps.pinned` paired with definitions in `apps.folders`; window claiming routes member windows to the folder without duplicating them in unpinned running apps. Pinned filesystem directories live as `"dir:<id>"` tokens inside `apps.pinned` paired with `{ id, name, path }` definitions in `apps.directories`.
   - Render all custom vector icons (`DirectoryVectorIcon.qml`, `TrashSlot.qml`, `SearchButton.qml`, `StackedLayersIcon.qml`, `FolderSlot.qml`, `FolderPopup.qml`) with GPU vector `QtQuick.Shapes` (`CurveRenderer`) / native `Rectangle`s / SDF Nerd Font glyphs and lazy `Loader`s — zero 2D `Canvas` contexts so icons stay crisp at up to 3x magnification with minimal surface memory.
   - Keep `DockWindow.qml`'s `popupRoom` constant so opening menus never resizes the layer-shell surface mid-click.
   - Reserve `exclusiveZone` (including `appearance.windowGap`) only when `visibility === "always"`.
   - Represent multi-window apps with lightweight QML `Rectangle`s (dots/count badge) + right-click window switcher. Window previews are allowed only as on-demand stills inside `WindowPreviewPopup.qml`: lazy `Loader`, one non-live `ScreencopyView` per visible window, capped by `previews.maxWindows`, released when the pointer leaves, and `keyboardFocus: None` with a card-only input mask so hover never grabs focus. Never add live or always-on screencopy thumbnails, which consume significant VRAM/RAM and CPU.
   - Exclude `SearchButton.qml` and `TrashSlot.qml` from magnification; scope `magnifyZoneStart..magnifyZoneEnd` strictly to app icons and account for any expanded focused-title pill width in `restCenter*()`.
   - Never introduce polling `Timer`s for Hyprland, MPRIS, config, or Trash state. Timers are allowed only for short one-shot debounces (`40–150ms`), auto-hide delays, the configured hover-preview delay (`previews.delay`), the paused-media title grace (`nowPlaying.pauseTitleDelay`), or bounded launch-pulse settling while launches are actively in flight.
   - Always cap `Image.sourceSize` (`iconSize * 2` for icons, `96x96` for album art) and set `asynchronous: true`.
7. **Layer-shell blur namespace.** `DockWindow.qml` intentionally sets `WlrLayershell.namespace: "omarchy-dock"` so it automatically picks up Omarchy's built-in `no_anim` and `dock-glassy.lua` blur rules. Note that `omarchy-dock sync-glass` inspects `~/.config/omarchy/shell.json`'s `dock.background` and `dock.visibility` fields (not `sidebar-dock.json`).
8. **Pure JS compatibility.** Files in `model/` must remain ES5 + trailing `if (typeof module !== "undefined") module.exports = { ... }` so they work in both QML JS imports and `node --test`.

## Common Workflows

### Adding a New Configuration Option
1. Add the default value and validation/clamping rules in `model/ConfigModel.js`.
2. Add unit test assertions in `tests/config-model.test.mjs`.
3. Add UI strings to `i18n/en.json`.
4. Wire the option into the relevant component under `ui/` and add a control row in `ui/SettingsWindow.qml`.
5. Document it in `README.md`.

### Adding a New Dock Slot or Section
1. If it participates in macOS magnification, add its rest-center calculation to `DockWindow.qml` (`restCenter*` helpers) so `scaleAt()` remains oscillation-free (never compute magnification from live expanded coordinates).
2. Respect `vertical` orientation (`bottom`/`top` vs. `left`/`right`).
3. Ensure `DockWindow.qml`'s strict `mask: Region` includes any new clickable overlay.

## Verification Checklist

Run before finishing any change:

```bash
node --test tests/*.test.mjs
/usr/lib/qt6/bin/qmllint --unqualified disable *.qml ui/*.qml
omarchy plugin validate .
bash scripts/install-local.sh
omarchy-shell jotajulio0.sidebar-dock status
journalctl --user -u omarchy-shell --since "2 minutes ago" --no-pager | tail -n 60
bash scripts/check-ram.sh
```

Check `journalctl` specifically for QML/JS errors referencing `jotajulio0.sidebar-dock`, `Dock.qml`, or `ui/*.qml`.

## Commit Style

Use short, imperative, atomic commits in English (e.g., `feat(ui): ...`, `fix(media): ...`, `docs: ...`).
