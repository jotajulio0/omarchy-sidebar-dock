import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "model/ConfigModel.js" as ConfigModel

// Reactive configuration store backed by ~/.config/omarchy/sidebar-dock.json.
// Imports dock.pinned from ~/.config/omarchy/shell.json on first run if no
// plugin config file exists yet, and saves updates atomically via argv.
QtObject {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string configPath: home + "/.config/omarchy/sidebar-dock.json"
  readonly property string omarchyShellConfigPath: home + "/.config/omarchy/shell.json"

  property var data: ConfigModel.defaultConfig()
  property bool loaded: false
  property string _lastSavedJson: ""
  property string _pendingJson: ""
  property var _fallbackPins: []
  property bool _fallbackReadDone: false

  readonly property string position: data.position
  readonly property bool vertical: ConfigModel.isVertical(data.position)
  readonly property string visibility: data.visibility
  readonly property string monitors: data.monitors
  readonly property var appearance: data.appearance
  readonly property var magnify: data.magnify
  readonly property var search: data.search
  readonly property var apps: data.apps
  readonly property var nowPlaying: data.nowPlaying
  readonly property var trash: data.trash
  readonly property bool blurRequested: appearance.background === "glassy" || appearance.background === "auto"

  signal configChanged()

  onBlurRequestedChanged: syncGlass()

  function syncGlass() {
    if (blurRequested) Util.execArgv(["omarchy-dock", "sync-glass"])
  }

  function applyRawJson(rawText, allowFallback) {
    var trimmed = String(rawText || "").trim()
    if (!trimmed) {
      if (allowFallback && _fallbackReadDone) {
        data = ConfigModel.normalizeConfig({}, _fallbackPins)
        loaded = true
        configChanged()
      }
      return
    }
    if (trimmed === _lastSavedJson) {
      loaded = true
      return
    }
    try {
      const parsed = JSON.parse(trimmed)
      data = ConfigModel.normalizeConfig(parsed, _fallbackPins)
      loaded = true
      configChanged()
    } catch (e) {
      console.warn("sidebar-dock: failed to parse config JSON:", e)
      if (!loaded) {
        data = ConfigModel.normalizeConfig({}, _fallbackPins)
        loaded = true
      }
    }
  }

  function parseOmarchyFallback(rawText) {
    _fallbackReadDone = true
    var trimmed = String(rawText || "").trim()
    if (trimmed) {
      try {
        const parsed = JSON.parse(trimmed)
        if (parsed && parsed.dock && Array.isArray(parsed.dock.pinned)) {
          _fallbackPins = ConfigModel.normalizePinnedList(parsed.dock.pinned, [])
        }
      } catch (e) {
        // Leave fallback empty if shell.json cannot be parsed.
      }
    }
    if (!loaded) {
      const currentRaw = String(_configFile.text() || "").trim()
      if (!currentRaw) {
        data = ConfigModel.normalizeConfig({}, _fallbackPins)
        loaded = true
        configChanged()
      } else {
        applyRawJson(currentRaw, false)
      }
    }
  }

  function queueSave(nextConfig) {
    data = nextConfig
    configChanged()
    var serialized = JSON.stringify(nextConfig, null, 2)
    _lastSavedJson = serialized
    _pendingJson = serialized
    if (!_saveProc.running) flushSave()
  }

  function flushSave() {
    if (_saveProc.running || !_pendingJson) return
    var payload = _pendingJson
    _pendingJson = ""
    _saveProc.command = [
      "bash", "-c",
      'dir=$(dirname "$1") && mkdir -p "$dir" && tmp=$(mktemp "$1.XXXXXX") && printf "%s\n" "$2" > "$tmp" && mv -f "$tmp" "$1"',
      "save",
      root.configPath,
      payload
    ]
    _saveProc.running = true
  }

  function setValue(dottedPath, value) {
    queueSave(ConfigModel.setPath(data, dottedPath, value))
  }

  function setPinned(pins) {
    queueSave(ConfigModel.setPath(data, "apps.pinned", ConfigModel.normalizePinnedList(pins, [], validFolderIdsMap())))
  }

  function validFolderIdsMap() {
    var map = {}
    var list = (data.apps && Array.isArray(data.apps.folders)) ? data.apps.folders : []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].id) map[list[i].id] = true
    }
    return map
  }

  function setAppsState(pins, folders) {
    var next = ConfigModel.normalizeConfig(Object.assign({}, data, {
      apps: Object.assign({}, data.apps, {
        pinned: pins,
        folders: folders
      })
    }))
    queueSave(next)
  }

  function resetDefaults() {
    queueSave(ConfigModel.normalizeConfig({}, _fallbackPins))
  }

  property FileView configFile: FileView {
    id: _configFile
    path: root.configPath
    watchChanges: true
    preload: true
    printErrors: false
    onLoaded: root.applyRawJson(text(), true)
    onLoadFailed: {
      if (root._fallbackReadDone) {
        root.data = ConfigModel.normalizeConfig({}, root._fallbackPins)
        root.loaded = true
        root.configChanged()
      }
    }
    onFileChanged: reload()
  }

  property FileView omarchyFallbackFile: FileView {
    id: omarchyFallbackFile
    path: root.omarchyShellConfigPath
    watchChanges: false
    preload: true
    printErrors: false
    onLoaded: root.parseOmarchyFallback(text())
    onLoadFailed: root.parseOmarchyFallback("")
  }

  property Process saveProc: Process {
    id: _saveProc
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("sidebar-dock: failed to save config (exit " + exitCode + ")")
      }
      Qt.callLater(root.flushSave)
    }
  }

  Component.onCompleted: syncGlass()
}
