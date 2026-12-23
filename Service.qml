import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root

  property var settings: ({})

  property bool installed: false
  property bool running: false
  property string announcedName: ""
  property var devices: []
  property var conversations: []
  property var messages: []
  property var notifications: []
  property var contacts: []
  property var _smsQueue: []
  property var _actionQueue: []
  property bool smsLoading: false
  property bool smsHasMore: true
  property string smsDeviceId: ""
  property var smsThreadId: null
  property string actionStatus: ""
  property string lastError: ""
  property string statusError: ""
  property bool folioInstalled: false
  property string folioResult: ""
  readonly property bool folioBusy: folioProcess.running
  property string daemonPath: ""

  property int _desired: -1
  readonly property bool active: _desired === -1 ? running : (_desired === 1)
  readonly property var primary: Model.primaryDevice(devices)
  readonly property bool busy: refreshing || actionProcess.running || pickerProcess.running || smsProcess.running || settleTimer.running
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 3, 120)
  readonly property string helperPath: decodeURIComponent(Qt.resolvedUrl("connect.py").toString().replace(/^file:\/\//, ""))
  readonly property string setupPath: decodeURIComponent(Qt.resolvedUrl("setup.sh").toString().replace(/^file:\/\//, ""))

  property bool _reloadNotifications: false
  property string _notifyDeviceId: ""
  readonly property bool sending: sendProcess.running
  signal sendFinished(string key, bool accepted)

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    if (n < min) n = min
    if (n > max) n = max
    return n
  }

  function helper(args) {
    return ["/usr/bin/python3", helperPath].concat(args)
  }

  signal noticesUpdated()
  signal inboxUpdated(string deviceId)
  signal devicesUpdated(string previousId)
  property string detailDeviceId: ""
  property int selectedIndex: 0

  property var monitor: null
  readonly property bool refreshing: !!monitor && monitor.refreshing

  function refresh() {
    if (monitor) monitor.refresh()
  }

  function attachMonitor() {
    if (!monitor) return
    monitor.refreshIntervalSec = refreshIntervalSec
    if (monitor.latest) applyStatus(monitor.latest)
  }

  onMonitorChanged: attachMonitor()
  onRefreshIntervalSecChanged: if (monitor) monitor.refreshIntervalSec = refreshIntervalSec

  Connections {
    target: root.monitor
    function onSnapshot(raw) { root.applyStatus(raw) }
    function onFailed() { root.statusError = "Lost KDE Connect status monitor" }
  }

  function applyStatus(raw) {
    var parsed = Model.parseStatus(raw)
    if (!parsed.ok) {
      statusError = parsed.lastError || parsed.error || "Status failed"
      return
    }
    installed = parsed.installed === true
    running = parsed.running === true
    if (_desired !== -1 && running === (_desired === 1)) _desired = -1
    announcedName = String(parsed.announcedName || "")
    daemonPath = String(parsed.daemonPath || "")
    var previous = devices[selectedIndex]
    devices = parsed.devices || []
    devicesUpdated(previous ? previous.id : "")
    if (parsed.notificationsChanged) noticesUpdated()
    if (detailDeviceId && Array.isArray(parsed.inboxesChanged) && parsed.inboxesChanged.includes(detailDeviceId))
      inboxUpdated(detailDeviceId)
    statusError = String(parsed.error || "")
  }

  function runAction(args, label) {
    if (actionProcess.running) {
      _actionQueue.push({ args: args, label: label || "" })
      if (label) {
        actionStatus = label
        actionStatusTimer.restart()
      }
      return
    }
    if (label) {
      actionStatus = label
      actionStatusTimer.restart()
    }
    lastError = ""
    actionProcess.command = helper(args)
    actionProcess.running = true
  }

  function startDaemon() {
    _desired = 1
    runAction(["start"], "Starting…")
  }

  function stopDaemon() {
    _desired = 0
    runAction(["stop"], "Stopping…")
  }

  function toggleRunning() {
    if (active) stopDaemon()
    else startDaemon()
  }

  function ping(id) { runAction(["ping", id], "Pinging…") }
  function ring(id) { runAction(["ring", id], "Ringing…") }
  function pair(id) { runAction(["pair", id], "Requesting pair…") }
  function unpair(id) { runAction(["unpair", id], "Unpairing…") }
  function accept(id) { runAction(["accept", id], "Accepting…") }
  function reject(id) { runAction(["reject", id], "Declining…") }
  function sendClipboard(id) { runAction(["send-clipboard", id], "Sending clipboard…") }
  function adjustMedia(id, key, value, player) {
    // Wheel input should leave only the most recent pending value for each control.
    _actionQueue = _actionQueue.filter(function(job) {
      return job.args[0] !== "media-set" || job.args[1] !== id || job.args[2] !== key
    })
    runAction(["media-set", id, key, String(value), String(player || "")], "")
  }

  function mediaAction(id, action) { runAction(["media-action", id, action], "") }

  function openKdeConnect() {
    actionStatus = "Opening KDE Connect…"
    actionStatusTimer.restart()
    Quickshell.execDetached(["uwsm-app", "--", "kdeconnect-app"])
  }

  function copyToClipboard(text, hint) {
    var value = String(text || "")
    if (value === "") return
    Quickshell.execDetached(["wl-copy", "--", value])
    actionStatus = hint || "Copied"
    actionStatusTimer.restart()
  }

  function selectDetails(id) {
    if (detailDeviceId === id) return
    detailDeviceId = id
    _smsQueue = []
    conversations = []
    contacts = []
    notifications = []
    messages = []
    smsThreadId = null
    smsDeviceId = ""
  }

  function runSms(kind, args, seedMessages) {
    if (args[1] !== detailDeviceId) return
    lastError = ""
    if (kind === "thread" && seedMessages) messages = seedMessages
    var job = { kind: kind, args: args, threadId: String(smsThreadId || "") }
    if (smsProcess.running) {
      _smsQueue.push(job)
      smsLoading = true
      return
    }
    smsLoading = true
    smsProcess._deviceId = args[1]
    smsProcess._kind = kind
    smsProcess._threadId = job.threadId
    smsProcess.command = helper(args)
    smsProcess.running = true
  }

  function loadConversations(id) {
    if (!id) return
    runSms("conversations", ["conversations", id])
  }

  function syncInbox(id) {
    if (!_smsQueue.some(function(job) { return job.kind === "inbox-cache" }))
      runSms("inbox-cache", ["inbox-cache", id])
  }

  function loadContacts(id) {
    if (!id) return
    runSms("contacts", ["contacts", id])
  }

  function mergeMessages(incoming) {
    messages = Model.mergeSmsMessages(messages, incoming)
  }

  function appendOutgoing(text) {
    var body = String(text || "").trim()
    if (body === "") return
    var pending = {
      id: -Date.now(),
      body: body,
      fromMe: true,
      date: Date.now(),
      type: 2,
      read: 1,
      threadId: smsThreadId,
      addresses: [],
      attachmentCount: 0,
      attachments: [],
      pending: true
    }
    messages = messages.concat([pending])
  }

  function refreshThread() {
    if (!smsDeviceId || smsThreadId === undefined || smsThreadId === null || smsThreadId === "") return
    runSms("refresh", ["conversation", smsDeviceId, String(smsThreadId), "0", "12"])
  }

  function loadThread(id, threadId, seed) {
    if (!id || threadId === undefined || threadId === null || threadId === "") return
    smsDeviceId = id
    smsThreadId = threadId
    smsHasMore = true
    lastError = ""
    _smsQueue = _smsQueue.filter(function(item) { return item.kind !== "older" && item.kind !== "thread" })
    messages = (seed && (seed.body || seed.attachmentCount)) ? [seed] : []
    loadOlder(id, threadId)
  }

  function loadOlder(id, threadId) {
    if (!id || threadId === undefined || threadId === null || threadId === "") return
    if (smsHasMore === false) return
    var have = 0
    for (var i = 0; i < messages.length; i++) {
      if (messages[i] && messages[i].pending) continue
      have += 1
    }
    runSms("older", ["conversation", id, String(threadId), String(have), String(have + 12)])
  }

  function submitSms(key, payload) {
    if (sending || !payload || payload.device !== detailDeviceId) return
    sendProcess.key = key
    sendProcess.payload = payload
    sendProcess.running = true
  }

  Process {
    id: sendProcess
    property string key: ""
    property var payload
    command: root.helper(["sms-submit"])
    stdinEnabled: true
    onStarted: write(JSON.stringify(payload) + "\n")
    stdout: StdioCollector { id: sendResult; waitForEnd: true }
    onExited: function(code) {
      var accepted = false
      try { accepted = code === 0 && JSON.parse(sendResult.text).ok === true }
      catch (error) { accepted = false }
      if (accepted && payload.thread !== undefined && payload.device === root.smsDeviceId
          && payload.thread === String(root.smsThreadId)) {
        root.appendOutgoing(payload.text)
        threadRefreshTimer.restart()
      }
      payload = null
      root.sendFinished(key, accepted)
    }
  }

  function smsApp(id) {
    runAction(["sms-app", id], "Opening messages…")
  }

  function loadNotifications(id) {
    if (!id) return
    if (_smsQueue.some(function(job) { return job.kind === "notifications" && job.args[1] === id })) return
    runSms("notifications", ["notifications", id])
  }

  function dropNotification(nid) {
    var nidStr = String(nid)
    var keep = []
    for (var i = 0; i < notifications.length; i++) {
      if (String((notifications[i] && notifications[i].id) || "") !== nidStr) keep.push(notifications[i])
    }
    if (keep.length !== notifications.length) notifications = keep
  }

  function dismissNotification(id, nid) {
    if (!id || nid === undefined || nid === null || nid === "") return
    _notifyDeviceId = id
    _reloadNotifications = true
    dropNotification(nid)
    runAction(["notification-dismiss", id, String(nid)], "Dismissing…")
  }

  function dismissAllNotifications(id) {
    if (!id) return
    _notifyDeviceId = id
    _reloadNotifications = true
    notifications = []
    runAction(["notification-dismiss", id, "--all"], "Dismissing…")
  }

  function replyNotification(id, nid, text) {
    if (!id || nid === undefined || nid === null || nid === "") return
    _notifyDeviceId = id
    _reloadNotifications = true
    runAction(["notification-reply", id, String(nid), text], "Sending…")
  }

  function configureFolio(checkOnly) {
    if (folioProcess.running) return
    folioResult = ""
    folioProcess.mode = checkOnly ? "folio-status" : (folioInstalled ? "remove-folio" : "folio")
    folioProcess.command = [setupPath, folioProcess.mode]
    folioProcess.running = true
  }

  Process {
    id: folioProcess
    property string mode: ""
    onExited: function(code) {
      if (mode === "folio-status") root.folioInstalled = code === 0
      else {
        if (code === 0) root.folioInstalled = mode === "folio"
        root.folioResult = code === 0 ? "folio.reload" : "folio.failure"
      }
    }
  }

  property bool firewallBlocked: false

  function checkFirewall() {
    if (!firewallProcess.running) firewallProcess.running = true
  }

  function openFirewall() {
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", setupPath, "firewall"])
  }

  Process {
    id: firewallProcess
    command: [root.setupPath, "firewall-status"]
    onExited: function(code) { root.firewallBlocked = code === 1 }
  }

  function browse(id) {
    if (!id || browseProcess.running) return
    lastError = ""
    browseProcess.command = helper(["browse", id])
    browseProcess.running = true
  }

  readonly property bool browsing: browseProcess.running

  function shareFile(id) {
    if (pickerProcess.running || !id) return
    pickerProcess.command = ["omarchy-file-select", "--title", "Send to phone", "--multiple"]
    pickerProcess._deviceId = id
    pickerProcess.running = true
  }

  function setup() {
    if (settleTimer.running) return
    actionStatus = "Opening installer…"
    actionStatusTimer.restart()
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", setupPath])
    settleTimer.ticks = 0
    settleTimer.running = true
  }

  Timer {
    id: actionStatusTimer
    interval: 2200
    repeat: false
    onTriggered: root.actionStatus = ""
  }

  Timer {
    id: delayedRefresh
    interval: 800
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    id: threadRefreshTimer
    interval: 1200
    repeat: false
    onTriggered: root.refreshThread()
  }

  Timer {
    id: settleTimer
    interval: 2000
    repeat: true
    running: false
    property int ticks: 0
    onTriggered: {
      ticks += 1
      root.refresh()
      if ((root.installed && root.running) || ticks >= 8) {
        ticks = 0
        settleTimer.running = false
      }
    }
  }

  Process {
    id: actionProcess
    running: false
    command: []
    stdout: StdioCollector { id: actionStdout; waitForEnd: true }
    stderr: StdioCollector { id: actionStderr; waitForEnd: true }
    onExited: function() {
      var parsed = Model.parseStatus(actionStdout.text)
      if (parsed && parsed.ok === false && (parsed.error || parsed.lastError)) {
        root.lastError = String(parsed.error || parsed.lastError)
        root.actionStatus = ""
        root._desired = -1
      } else {
        root.lastError = ""
      }
      delayedRefresh.restart()
      if (root._reloadNotifications && root._notifyDeviceId) {
        root._reloadNotifications = false
        root.loadNotifications(root._notifyDeviceId)
      }
      if (root._actionQueue.length > 0) {
        var queued = root._actionQueue.shift()
        root.runAction(queued.args, queued.label)
      }
    }
  }

  Process {
    id: browseProcess
    stdout: StdioCollector { id: browseOutput; waitForEnd: true }
    onExited: {
      var result = Model.parseStatus(browseOutput.text)
      if (!result.ok) root.lastError = result.error || result.lastError
    }
  }

  Process {
    id: pickerProcess
    property string _deviceId: ""
    running: false
    command: []
    stdout: StdioCollector { id: pickerStdout; waitForEnd: true }
    onExited: function(code) {
      if (code === 1) return
      if (code !== 0) {
        root.lastError = "Could not open the file chooser."
        return
      }
      var paths = pickerStdout.text.split("\n").filter(function(path) { return path !== "" })
      if (paths.length > 100 || paths.some(function(path) { return path[0] !== "/" })) {
        root.lastError = "Choose up to 100 local files."
        return
      }
      if (paths.length) root.runAction(["share-file", pickerProcess._deviceId].concat(paths), "Sending files…")
    }
  }

  Process {
    id: smsProcess
    property string _kind: ""
    property string _deviceId: ""
    property string _threadId: ""
    running: false
    command: []
    stdout: StdioCollector { id: smsStdout; waitForEnd: true }
    onExited: function() {
      var parsed = Model.parseStatus(smsStdout.text)
      var kind = smsProcess._kind
      var staleThread = (kind === "thread" || kind === "refresh" || kind === "older")
        && String(smsProcess._threadId || "") !== String(root.smsThreadId || "")
      if (smsProcess._deviceId !== root.detailDeviceId || staleThread) {
        // Ignore replies from a previous phone or thread.
      } else if (parsed && parsed.ok === false) {
        var err = String(parsed.error || parsed.lastError || "SMS failed")
        if (err.toLowerCase().indexOf("timeout") === -1) root.lastError = err
      } else {
        root.lastError = ""
        if (kind === "inbox-cache") {
          root.conversations = parsed.conversations || []
          if (root.smsDeviceId === smsProcess._deviceId && root.smsThreadId !== null) {
            var latest = root.conversations.find(function(row) { return String(row.threadId) === String(root.smsThreadId) })
            if (latest && !root.messages.some(function(row) { return row.id === latest.id }))
              root.mergeMessages([latest])
          }
        } else if (kind === "conversations") root.conversations = parsed.conversations || []
        else if (kind === "contacts") root.contacts = parsed.contacts || []
        else if (kind === "notifications") root.notifications = parsed.notifications || []
        else if (kind === "thread") root.messages = parsed.messages || []
        else if (kind === "refresh") root.mergeMessages(parsed.messages || [])
        else if (kind === "older") {
          var before = root.messages.length
          root.mergeMessages(parsed.messages || [])
          if (root.messages.length <= before) root.smsHasMore = false
        }
      }
      if (root._smsQueue.length > 0) {
        var next = root._smsQueue.shift()
        smsProcess._deviceId = next.args[1]
        smsProcess._kind = next.kind
        smsProcess._threadId = next.threadId || ""
        smsProcess.command = root.helper(next.args)
        smsProcess.running = true
        return
      }
      root.smsLoading = false
    }
  }
}
