import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "model/ConfigModel.js" as ConfigModel

// Reactive configuration store backed by ~/.config/omarchy/sidebar-dock.json.
// Reads config files through bounded subprocess caps with deadlines (never
// buffering arbitrary files in memory) and saves updates atomically over stdin,
// so pinned paths, labels, and the rest of the JSON never appear in argv
// (which every local account can read through ps or /proc).
QtObject {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string configPath: home + "/.config/omarchy/sidebar-dock.json"
  readonly property string omarchyShellConfigPath: home + "/.config/omarchy/shell.json"

  readonly property int maxConfigBytes: 65536
  readonly property int maxFallbackBytes: 262144
  readonly property int readTimeoutMs: 2000

  property var data: ConfigModel.defaultConfig()
  property bool loaded: false
  property string _lastSavedJson: ""
  property string _pendingJson: ""
  property var _fallbackPins: []
  property bool _fallbackReadDone: false
  property bool _configReadPending: false
  property bool _configTimedOut: false
  property bool _fallbackTimedOut: false

  readonly property string position: data.position
  readonly property bool vertical: ConfigModel.isVertical(data.position)
  readonly property string visibility: data.visibility
  readonly property string monitors: data.monitors
  readonly property var appearance: data.appearance
  readonly property var magnify: data.magnify
  readonly property var search: data.search
  readonly property var apps: data.apps
  readonly property var nowPlaying: data.nowPlaying
  readonly property var previews: data.previews
  readonly property var trash: data.trash
  readonly property bool blurRequested: appearance.background === "glassy" || appearance.background === "auto"

  signal configChanged()

  onBlurRequestedChanged: syncGlass()

  function syncGlass() {
    if (blurRequested) Util.execArgv(["omarchy-dock", "sync-glass"])
  }

  function scheduleConfigRead() {
    reloadTimer.restart()
  }

  function startConfigRead() {
    if (_configReadProc.running) {
      _configReadPending = true
      return
    }
    _configTimedOut = false
    _configReadProc.command = [
      "bash", "-c",
      '[ -f "$1" ] && [ ! -p "$1" ] || exit 2; size=$(stat -c%s -- "$1" 2>/dev/null) || exit 2; [ "$size" -le "$2" ] || exit 3; head -c "$2" -- "$1"',
      "read-config",
      root.configPath,
      String(root.maxConfigBytes)
    ]
    _configReadDeadline.restart()
    _configReadProc.running = true
  }

  function startFallbackRead() {
    if (_fallbackReadProc.running) return
    _fallbackTimedOut = false
    _fallbackReadProc.command = [
      "bash", "-c",
      '[ -f "$1" ] && [ ! -p "$1" ] || exit 2; size=$(stat -c%s -- "$1" 2>/dev/null) || exit 2; [ "$size" -le "$2" ] || exit 3; head -c "$2" -- "$1"',
      "read-fallback",
      root.omarchyShellConfigPath,
      String(root.maxFallbackBytes)
    ]
    _fallbackReadDeadline.restart()
    _fallbackReadProc.running = true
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
    if (trimmed.length > maxConfigBytes) {
      console.warn("sidebar-dock: config JSON exceeds " + maxConfigBytes + " byte cap; ignoring")
      if (!loaded) {
        data = ConfigModel.normalizeConfig({}, _fallbackPins)
        loaded = true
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
    if (trimmed && trimmed.length <= maxFallbackBytes) {
      try {
        const parsed = JSON.parse(trimmed)
        if (parsed && parsed.dock && Array.isArray(parsed.dock.pinned)) {
          _fallbackPins = ConfigModel.normalizePinnedList(parsed.dock.pinned, [])
        }
      } catch (e) {
        // Leave fallback empty if shell.json cannot be parsed.
      }
    } else if (trimmed.length > maxFallbackBytes) {
      console.warn("sidebar-dock: shell.json exceeds " + maxFallbackBytes + " byte cap; skipping fallback import")
    }
    if (!loaded && !_configReadProc.running) {
      data = ConfigModel.normalizeConfig({}, _fallbackPins)
      loaded = true
      configChanged()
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
    _saveProc.payload = _pendingJson
    _pendingJson = ""
    // The JSON travels over stdin, never argv: argv is world-readable and would
    // expose pinned directory paths and labels to other local accounts.
    _saveProc.command = [
      "bash", "-c",
      'dir=$(dirname -- "$1") && mkdir -p -- "$dir" && tmp=$(mktemp -- "$1.XXXXXX") && trap \'rm -f -- "$tmp"\' EXIT && { cat; printf "\\n"; } > "$tmp" && mv -f -- "$tmp" "$1"',
      "save",
      root.configPath
    ]
    _saveProc.stdinEnabled = true
    _saveProc.running = true
  }

  function setValue(dottedPath, value) {
    queueSave(ConfigModel.setPath(data, dottedPath, value))
  }

  function setPinned(pins) {
    queueSave(ConfigModel.setPath(data, "apps.pinned", ConfigModel.normalizePinnedList(pins, [], validFolderIdsMap(), validDirIdsMap())))
  }

  function validFolderIdsMap() {
    var map = {}
    var list = (data.apps && Array.isArray(data.apps.folders)) ? data.apps.folders : []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].id) map[list[i].id] = true
    }
    return map
  }

  function validDirIdsMap() {
    var map = {}
    var list = (data.apps && Array.isArray(data.apps.directories)) ? data.apps.directories : []
    for (let i = 0; i < list.length; i++) {
      if (list[i] && list[i].id) map[list[i].id] = true
    }
    return map
  }

  function setAppsState(pins, folders, directories) {
    var nextApps = Object.assign({}, data.apps, {
      pinned: pins,
      folders: folders !== undefined ? folders : data.apps.folders,
      directories: directories !== undefined ? directories : data.apps.directories
    })
    queueSave(ConfigModel.normalizeConfig(Object.assign({}, data, { apps: nextApps })))
  }

  function resetDefaults() {
    queueSave(ConfigModel.normalizeConfig({}, _fallbackPins))
  }

  // Zero-buffer change watcher (never calls reload()/text() on FileView).
  property FileView configWatcher: FileView {
    id: _configWatcher
    path: root.configPath
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: root.scheduleConfigRead()
  }

  property Timer reloadTimer: Timer {
    id: reloadTimer
    interval: 50
    repeat: false
    onTriggered: root.startConfigRead()
  }

  property Timer configReadDeadline: Timer {
    id: _configReadDeadline
    interval: root.readTimeoutMs
    repeat: false
    onTriggered: {
      if (_configReadProc.running) {
        root._configTimedOut = true
        _configReadProc.running = false
        console.warn("sidebar-dock: config read timed out")
      }
    }
  }

  property Timer fallbackReadDeadline: Timer {
    id: _fallbackReadDeadline
    interval: root.readTimeoutMs
    repeat: false
    onTriggered: {
      if (_fallbackReadProc.running) {
        root._fallbackTimedOut = true
        _fallbackReadProc.running = false
        console.warn("sidebar-dock: shell.json fallback read timed out")
      }
    }
  }

  property Process configReadProc: Process {
    id: _configReadProc
    stdout: StdioCollector {
      id: _configCollector
      waitForEnd: true
    }
    onExited: function(exitCode) {
      _configReadDeadline.stop()
      if (!root._configTimedOut) {
        if (exitCode === 0) {
          root.applyRawJson(_configCollector.text, true)
        } else if (exitCode === 3) {
          console.warn("sidebar-dock: config file exceeds " + root.maxConfigBytes + " byte cap; ignoring")
          if (!root.loaded) {
            root.data = ConfigModel.normalizeConfig({}, root._fallbackPins)
            root.loaded = true
            root.configChanged()
          }
        } else if (root._fallbackReadDone && !root.loaded) {
          root.data = ConfigModel.normalizeConfig({}, root._fallbackPins)
          root.loaded = true
          root.configChanged()
        }
      }
      if (root._configReadPending) {
        root._configReadPending = false
        Qt.callLater(root.startConfigRead)
      }
    }
  }

  property Process fallbackReadProc: Process {
    id: _fallbackReadProc
    stdout: StdioCollector {
      id: _fallbackCollector
      waitForEnd: true
    }
    onExited: function(exitCode) {
      _fallbackReadDeadline.stop()
      if (!root._fallbackTimedOut && exitCode === 0) {
        root.parseOmarchyFallback(_fallbackCollector.text)
      } else {
        if (exitCode === 3) {
          console.warn("sidebar-dock: shell.json exceeds " + root.maxFallbackBytes + " byte cap; skipping fallback import")
        }
        root.parseOmarchyFallback("")
      }
    }
  }

  property Process saveProc: Process {
    id: _saveProc
    property string payload: ""
    onStarted: {
      if (stdinEnabled) {
        write(payload)
        payload = ""
        stdinEnabled = false
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("sidebar-dock: failed to save config (exit " + exitCode + ")")
      }
      Qt.callLater(root.flushSave)
    }
  }

  Component.onCompleted: {
    syncGlass()
    startFallbackRead()
    startConfigRead()
  }

  Component.onDestruction: {
    reloadTimer.stop()
    _configReadDeadline.stop()
    _fallbackReadDeadline.stop()
    if (_configReadProc.running) _configReadProc.running = false
    if (_fallbackReadProc.running) _fallbackReadProc.running = false
  }
}
