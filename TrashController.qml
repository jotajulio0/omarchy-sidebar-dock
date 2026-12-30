import QtQuick
import Quickshell.Io
import qs.Commons

// Event-driven XDG Trash controller backed by `gio`.
// Uses `gio monitor trash:///` with debounced, bounded streaming counts and
// a hard deadline so huge or stalled trash listings cannot block memory.
Item {
  id: root

  readonly property int maxCountedItems: 999
  readonly property int listTimeoutMs: 5000

  property int itemCount: 0
  readonly property bool isEmpty: itemCount <= 0
  property bool emptying: false
  property int _monitorFailures: 0
  property bool _refreshPending: false
  property int _streamCount: 0
  property bool _countCapped: false
  property bool _listTimedOut: false

  function refresh() {
    if (listProc.running) {
      _refreshPending = true
      return
    }
    _streamCount = 0
    _countCapped = false
    _listTimedOut = false
    listDeadlineTimer.restart()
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
    id: listDeadlineTimer
    interval: root.listTimeoutMs
    repeat: false
    onTriggered: {
      if (listProc.running) {
        root._listTimedOut = true
        listProc.running = false
        console.warn("sidebar-dock: trash listing timed out")
      }
    }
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
    stdout: SplitParser {
      onRead: function(line) {
        if (root._countCapped || root._listTimedOut) return
        if (String(line || "").trim().length === 0) return
        root._streamCount += 1
        if (root._streamCount >= root.maxCountedItems) {
          root._countCapped = true
          listDeadlineTimer.stop()
          listProc.running = false
        }
      }
    }
    onExited: function(exitCode) {
      listDeadlineTimer.stop()
      if (root._countCapped) {
        root.itemCount = root.maxCountedItems
      } else if (!root._listTimedOut && exitCode === 0) {
        root.itemCount = root._streamCount
      }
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
    listDeadlineTimer.stop()
    monitorRetryTimer.stop()
    debounceTimer.stop()
    if (listProc.running) listProc.running = false
    if (monitorProc.running) monitorProc.running = false
  }
}
