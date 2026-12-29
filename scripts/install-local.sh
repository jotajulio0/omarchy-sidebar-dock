#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_ID="jotajulio0.sidebar-dock"
TARGET_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/$PLUGIN_ID"

mkdir -p "$TARGET_DIR"
# Mirror repo contents without symlinks or .git internals.
find "$TARGET_DIR" -mindepth 1 -maxdepth 1 ! -name '.git' -exec rm -rf {} +
cp -r "$REPO_DIR"/{manifest.json,preview.png,Dock.qml,DockConfig.qml,MediaController.qml,TrashController.qml,LICENSE,README.md,AGENTS.md,i18n,model,ui,tests,scripts} "$TARGET_DIR/"

omarchy plugin validate "$TARGET_DIR"
omarchy-shell shell reloadPlugins >/dev/null 2>&1 || true
echo "Installed and validated $PLUGIN_ID at $TARGET_DIR"
