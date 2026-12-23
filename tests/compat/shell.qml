import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

// Hosts the plugin the way Omarchy's bar does, visits each screen and saves a
// picture of it. panel.py reads the log and decides whether the run passed.
ShellRoot {
  id: root

  readonly property string plugin: Quickshell.env("PLUGIN_URL")
  readonly property string shots: Quickshell.env("SHOTS")
  property var service: null
  property var widget: null
  property int step: -1

  readonly property var steps: [
    { name: "home", go: function() { widget.open() },
      ok: function() { return widget.opened && widget.phoneLive && widget.heroPhraseText.indexOf("76") > 0 } },
    { name: "previews", go: function() { widget.togglePeek() }, ok: function() { return widget.peek } },
    { name: "messages", go: function() { widget.runAction({ id: "messages" }) }, ok: function() { return widget.view === "sms" } },
    { name: "thread", go: function() { widget.activateCursor() }, ok: function() { return widget.view === "sms" } },
    { name: "notifications", go: function() { widget.goBack(); widget.goBack(); widget.runAction({ id: "notifications" }) },
      ok: function() { return widget.view === "notifications" } },
    { name: "settings", go: function() { widget.goBack(); widget.openSettings() }, ok: function() { return widget.view === "settings" } },
    { name: "tailscale", go: function() { widget.openTailnet() }, ok: function() { return widget.view === "tailscale" } }
  ]

  function create(file, parent, properties) {
    var component = Qt.createComponent(plugin + "/" + file)
    if (component.status !== Component.Ready) {
      console.error("COMPAT_FAIL " + component.errorString())
      Qt.exit(1)
      return null
    }
    return component.createObject(parent, properties)
  }

  function next() {
    step++
    if (step === steps.length) {
      console.info("COMPAT_DONE")
      Qt.exit(0)
      return
    }
    steps[step].go()
    settle.restart()
  }

  Ui.PluginBarApi {
    id: api
    pluginId: "io.github.astorrer.konnectarchy"
    moduleName: pluginId
    shell: ({ serviceFor: function() { return root.service }, updateEntryInline: function() {} })
    foreground: Commons.Color.foreground
    barForeground: Commons.Color.foreground
    background: Commons.Color.background
    urgent: Commons.Color.urgent
    fontFamily: Style.font.family
    barSize: Style.bar.sizeHorizontal
  }

  PanelWindow {
    anchors { top: true; left: true; right: true }
    implicitHeight: Style.bar.sizeHorizontal
    color: Commons.Color.background
    Item { id: host; anchors.centerIn: parent; width: 60; height: parent.height }
  }

  Timer {
    interval: 500
    running: true
    onTriggered: {
      root.service = root.create("Monitor.qml", host, {})
      root.widget = root.create("Panel.qml", host, { bar: api, height: host.height })
      if (root.widget) start.start()
    }
  }
  Timer { id: start; interval: 1500; onTriggered: root.next() }
  Timer {
    id: settle
    interval: 1200
    onTriggered: {
      var current = root.steps[root.step]
      if (!current.ok()) console.error("COMPAT_FAIL " + current.name + " did not open")
      grim.command = ["grim", root.shots + "/" + (root.step + 1) + "-" + current.name + ".png"]
      grim.running = true
    }
  }
  Process {
    id: grim
    onExited: function(code) {
      if (code !== 0) console.error("COMPAT_FAIL no screenshot")
      root.next()
    }
  }
}
