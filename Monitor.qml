import QtQuick
import Quickshell.Io

// One status stream for the shell. Drafts and actions stay with their panel.
Item {
  id: root

  property int refreshIntervalSec: 60
  property bool refreshing: false
  property string monitorState: "starting"
  property string latest: ""
  readonly property string helperPath: decodeURIComponent(Qt.resolvedUrl("connect.py").toString().replace(/^file:\/\//, ""))

  signal snapshot(string raw)
  signal failed()

  function refresh() {
    if (refreshing || helperPath === "") return
    refreshing = true
    if (statusProcess.running) statusProcess.write("refresh\n")
    else statusProcess.running = true
  }

  Timer {
    id: refreshTimer
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: statusProcess
    command: ["/usr/bin/python3", root.helperPath, "watch"]
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) {
        root.refreshing = false
        root.monitorState = "live"
        root.latest = line
        root.snapshot(line)
      }
    }
    onExited: {
      root.refreshing = false
      root.monitorState = "retrying"
      root.failed()
      retryTimer.restart()
    }
  }

  Timer {
    id: retryTimer
    interval: 5000
    onTriggered: if (!statusProcess.running) root.refresh()
  }
}
