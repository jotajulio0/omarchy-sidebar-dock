#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_ID="jotajulio0.sidebar-dock"
PLUGINS_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins"
TARGET_DIR="$PLUGINS_ROOT/$PLUGIN_ID"

mkdir -p "$PLUGINS_ROOT"

# Guard against replacing a symlink or another plugin's directory.
if [[ -L "$TARGET_DIR" ]]; then
  echo "install-local: refusing to replace symlink at $TARGET_DIR" >&2
  exit 1
fi
if [[ -d "$TARGET_DIR" ]]; then
  if [[ -f "$TARGET_DIR/manifest.json" ]]; then
    EXISTING_ID="$(jq -r '.id // ""' "$TARGET_DIR/manifest.json" 2>/dev/null || true)"
    if [[ "$EXISTING_ID" != "$PLUGIN_ID" ]]; then
      echo "install-local: refusing to replace unrelated plugin '$EXISTING_ID' at $TARGET_DIR" >&2
      exit 1
    fi
  else
    echo "install-local: refusing to replace directory without manifest.json at $TARGET_DIR" >&2
    exit 1
  fi
fi

# Stage the replacement on the same filesystem and validate BEFORE touching TARGET_DIR.
STAGE_DIR="$(mktemp -d "$PLUGINS_ROOT/.${PLUGIN_ID}.stage.XXXXXX")"
BACKUP_DIR=""
SWAPPED=0

cleanup() {
  local status=$?
  if [[ $status -ne 0 && $SWAPPED -eq 1 ]]; then
    echo "install-local: activation failed, rolling back to previous installation" >&2
    rm -rf "$TARGET_DIR"
    if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
      mv "$BACKUP_DIR" "$TARGET_DIR"
      omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
    fi
  fi
  if [[ -d "$STAGE_DIR" ]]; then
    rm -rf "$STAGE_DIR"
  fi
  exit "$status"
}
trap cleanup EXIT

cp -r "$REPO_DIR"/{manifest.json,preview.png,Dock.qml,DockConfig.qml,MediaController.qml,TrashController.qml,LICENSE,README.md,AGENTS.md,i18n,model,ui,tests,scripts} "$STAGE_DIR/"

# Refuse any symlinks in the staged copy and validate schema before swap.
omarchy plugin validate "$STAGE_DIR"

# Atomically swap staged copy into place while retaining the prior installation.
if [[ -d "$TARGET_DIR" ]]; then
  BACKUP_DIR="$(mktemp -u "$PLUGINS_ROOT/.${PLUGIN_ID}.backup.XXXXXX")"
  mv "$TARGET_DIR" "$BACKUP_DIR"
fi
mv "$STAGE_DIR" "$TARGET_DIR"
SWAPPED=1

# Activate and verify the plugin loads cleanly before discarding the backup.
if pgrep -x quickshell >/dev/null 2>&1; then
  omarchy-shell shell reloadPlugins >/dev/null 2>&1 || omarchy-shell shell rescanPlugins >/dev/null 2>&1
  sleep 0.5
  omarchy plugin list --json | jq -e --arg id "$PLUGIN_ID" 'any(.[]; .id == $id)' >/dev/null
else
  omarchy plugin validate "$TARGET_DIR"
fi

SWAPPED=0
if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
  rm -rf "$BACKUP_DIR"
fi

echo "Installed and validated $PLUGIN_ID at $TARGET_DIR"
