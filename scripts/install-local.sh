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
STAGE_INODE=""
BACKUP_DIR=""
ORIG_INODE=""
BACKED_UP=0
INSTALLED_STAGE=0

cleanup() {
  local status=$?
  if [[ $status -ne 0 ]]; then
    if [[ $INSTALLED_STAGE -eq 1 ]]; then
      local cur_inode=""
      if [[ -d "$TARGET_DIR" && ! -L "$TARGET_DIR" ]]; then
        cur_inode="$(stat -c '%d:%i' -- "$TARGET_DIR" 2>/dev/null || true)"
      fi
      if [[ -n "$STAGE_INODE" && "$cur_inode" == "$STAGE_INODE" ]]; then
        rm -rf -- "$TARGET_DIR"
      else
        echo "install-local: destination changed independently at $TARGET_DIR; preserving it" >&2
      fi
    fi

    if [[ $BACKED_UP -eq 1 && -n "$BACKUP_DIR" && -d "$BACKUP_DIR" && ! -L "$BACKUP_DIR" ]]; then
      if [[ ! -e "$TARGET_DIR" && ! -L "$TARGET_DIR" ]]; then
        echo "install-local: restoring previous installation from $BACKUP_DIR" >&2
        if mv -nT -- "$BACKUP_DIR" "$TARGET_DIR"; then
          omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
        else
          echo "install-local: failed to restore backup; retaining $BACKUP_DIR" >&2
        fi
      else
        echo "install-local: cannot restore backup because $TARGET_DIR already exists; retaining $BACKUP_DIR" >&2
      fi
    fi
  fi

  if [[ -n "$STAGE_DIR" && -d "$STAGE_DIR" ]]; then
    rm -rf -- "$STAGE_DIR"
  fi
  exit "$status"
}
trap cleanup EXIT

cp -r "$REPO_DIR"/{manifest.json,preview.png,Dock.qml,DockConfig.qml,MediaController.qml,TrashController.qml,LICENSE,README.md,AGENTS.md,i18n,model,ui,tests,scripts} "$STAGE_DIR/"

# Refuse any symlinks in the staged copy and validate schema before swap.
omarchy plugin validate "$STAGE_DIR"
STAGE_INODE="$(stat -c '%d:%i' -- "$STAGE_DIR")"

# Back up the existing installation and arm rollback immediately before moving STAGE_DIR.
if [[ -d "$TARGET_DIR" ]]; then
  ORIG_INODE="$(stat -c '%d:%i' -- "$TARGET_DIR")"
  BACKUP_DIR="$(mktemp -u "$PLUGINS_ROOT/.${PLUGIN_ID}.backup.XXXXXX")"
  mv -nT -- "$TARGET_DIR" "$BACKUP_DIR"
  if [[ -e "$TARGET_DIR" || -L "$TARGET_DIR" || ! -d "$BACKUP_DIR" || "$(stat -c '%d:%i' -- "$BACKUP_DIR" 2>/dev/null || true)" != "$ORIG_INODE" ]]; then
    echo "install-local: backup move did not complete cleanly; aborting without overwriting" >&2
    exit 1
  fi
  BACKED_UP=1
fi

# Never overwrite anything that appeared independently at TARGET_DIR after backup.
if [[ -e "$TARGET_DIR" || -L "$TARGET_DIR" ]]; then
  echo "install-local: destination appeared concurrently at $TARGET_DIR; preserving both destination and backup" >&2
  exit 1
fi

mv -nT -- "$STAGE_DIR" "$TARGET_DIR"
if [[ -e "$STAGE_DIR" || -L "$TARGET_DIR" || "$(stat -c '%d:%i' -- "$TARGET_DIR" 2>/dev/null || true)" != "$STAGE_INODE" ]]; then
  echo "install-local: staged move did not complete cleanly; rolling back" >&2
  exit 1
fi
INSTALLED_STAGE=1

# Activate and verify the plugin loads cleanly before discarding the backup.
if pgrep -x quickshell >/dev/null 2>&1; then
  omarchy-shell shell reloadPlugins >/dev/null 2>&1 || omarchy-shell shell rescanPlugins >/dev/null 2>&1
  sleep 0.5
  omarchy plugin list --json | jq -e --arg id "$PLUGIN_ID" 'any(.[]; .id == $id)' >/dev/null
else
  omarchy plugin validate "$TARGET_DIR"
fi

BACKED_UP=0
INSTALLED_STAGE=0
if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]]; then
  rm -rf -- "$BACKUP_DIR"
fi

echo "Installed and validated $PLUGIN_ID at $TARGET_DIR"
