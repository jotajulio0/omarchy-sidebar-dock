import QtQuick
import Quickshell.Io
import qs.Commons

// Event-driven XDG Trash controller backed by `gio`.
// Uses `gio monitor trash:///` with coalesced debouncing and zero polling.
Item {
  id: root

  property int itemCount: 0
  readonly property bool isEmpty: itemCount <= 0
  property bool emptying: false
  property int _monitorFailures: 0
  property bool _refreshPending: false

  function refresh() {
    if (listProc.running) {
      _refreshPending = true
      return
    }
    listProc.running = true
  }

  function openTrash() {
    Util.execArgv(["uwsm-app", "--", "gio", "open", "trash:///"])
  }

  function emptyTrash() {
    if (emptyProc.running || isEmpty) return
    emptying = true
    emptyProc.running = true
  }

  Timer {
    id: debounceTimer
    interval: 150
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    id: monitorRetryTimer
    interval: 3000
    repeat: false
    onTriggered: {
      if (!monitorProc.running && root._monitorFailures < 3) {
        monitorProc.running = true
      }
    }
  }

  Process {
    id: listProc
    command: ["gio", "list", "trash:///"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "")
        if (!raw.trim()) {
          root.itemCount = 0
          return
        }
        var lines = raw.split(/\r?\n/)
        var count = 0
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].trim().length > 0) count += 1
        }
        root.itemCount = count
      }
    }
    onExited: {
      if (root._refreshPending) {
        root._refreshPending = false
        Qt.callLater(root.refresh)
      }
    }
  }

  Process {
    id: monitorProc
    command: ["gio", "monitor", "trash:///"]
    stdout: SplitParser {
      onRead: debounceTimer.restart()
    }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root._monitorFailures = 0
      } else {
        root._monitorFailures += 1
      }
      if (root._monitorFailures < 3) monitorRetryTimer.restart()
    }
  }

  Process {
    id: emptyProc
    command: ["gio", "trash", "--empty"]
    onExited: {
      root.emptying = false
      root.refresh()
    }
  }

  Component.onCompleted: {
    refresh()
    monitorProc.running = true
  }

  Component.onDestruction: {
    monitorRetryTimer.stop()
    debounceTimer.stop()
    if (monitorProc.running) monitorProc.running = false
  }
}
