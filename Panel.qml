import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

Ui.Panel {
  id: root
  moduleName: "io.github.astorrer.konnectarchy"
  ipcTarget: "io.github.astorrer.konnectarchy"
  manageIpc: false

  readonly property bool hideWhenDisconnected: !!setting("hideWhenDisconnected", false)
  readonly property bool badgeNotifications: setting("badgeNotifications", true) !== false
  readonly property bool hideSmsNotifications: setting("hideSmsNotifications", true) !== false
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.72)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color highlight: Qt.tint(foreground, Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.32))
  readonly property color softFill: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.085)
  readonly property color selectedFill: bar ? Style.selectedFillFor(bar.foreground, Commons.Color.accent) : "transparent"
  readonly property var primary: connect.primary
  readonly property bool phoneLive: !!(primary && primary.paired && primary.reachable)
  readonly property color barIconColor: phoneLive ? (bar ? bar.foreground : foreground) : dim
  readonly property bool headerHasCursor: cursorActive && focusSection === "header" && connect.installed
  readonly property string toggleHint: connect.active ? "Stop Konnectarchy" : "Start Konnectarchy"
  readonly property var selectedDevice: {
    if (connect.devices.length === 0) return null
    return connect.devices[Math.max(0, Math.min(deviceIndex, connect.devices.length - 1))]
  }
  readonly property var actions: Model.actionRows(selectedDevice, hideSmsNotifications)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property bool showBattery: setting("showBattery", false) === true

  property int settingIndex: 0
  property bool peek: false
  readonly property string selectedId: selectedDevice ? selectedDevice.id : ""
  readonly property int noticeCount: Model.notificationBadgeCount(selectedDevice, hideSmsNotifications)
  readonly property bool canUnpair: !!(selectedDevice && selectedDevice.paired)
  onSelectedIdChanged: peek = false
  onNoticeCountChanged: if (!noticeCount) peek = false
  onViewChanged: {
    peek = false
    if (panelFlick) panelFlick.contentY = 0
  }
  function togglePeek() {
    if (!selectedId || !noticeCount) return
    peek = !peek
    if (peek) {
      connect.selectDetails(selectedId)
      connect.loadNotifications(selectedId)
    }
  }

  function setMedia(key, value) {
    if (!mediaState || !selectedId || (!mediaState.player && key !== "player")) return
    if (key === "volume") player.pendingVolume = value
    connect.adjustMedia(selectedId, key, value, mediaState.player)
  }

  readonly property var inboxActions: Model.actionsOfKind(actions, "inbox")
  readonly property var mediaActions: Model.actionsOfKind(actions, "media")
  readonly property var mediaState: Model.mediaState(selectedDevice)
  readonly property var toolActions: Model.actionsOfKind(actions, "tool")
  readonly property var choiceActions: Model.actionsOfKind(actions, "choice")

  property string view: "main"
  property var smsDevice: null
  property string focusSection: "header"
  property int deviceIndex: 0
  property int actionIndex: 0
  property bool cursorActive: false
  property bool unpairConfirmOpen: false
  property var unpairDevice: null

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  visible: !hideWhenDisconnected || phoneLive || !connect.installed || connect.devices.length > 0

  function ensureCursor() {
    if (!connect.installed) {
      focusSection = "setup"
      return
    }
    if (focusSection === "devices" && connect.devices.length === 0) focusSection = "header"
    if (focusSection === "actions" && actions.length === 0) focusSection = connect.devices.length ? "devices" : "header"
    if (deviceIndex >= connect.devices.length) deviceIndex = Math.max(0, connect.devices.length - 1)
    if (actionIndex >= actions.length) actionIndex = Math.max(0, actions.length - 1)
  }

  function armCursor() {
    cursorActive = true
    if (!connect.installed) {
      focusSection = "setup"
      return
    }
    if (connect.devices.length > 0) {
      focusSection = "devices"
      if (deviceIndex < 0 || deviceIndex >= connect.devices.length) deviceIndex = 0
      return
    }
    focusSection = "header"
  }

  function goBack() {
    if (unpairConfirmOpen) {
      cancelUnpair()
      return
    }
    if (view === "sms") {
      if (smsView.page !== "inbox") smsView.openInbox()
      else {
        view = "main"
        smsDevice = null
        armCursor()
        Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
      }
      return
    }
    if (view === "notifications") {
      if (notifyView.page !== "list") notifyView.openList()
      else {
        view = "main"
        smsDevice = null
        armCursor()
        Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
      }
      return
    }
    if (view === "tailscale") {
      if (tailnet.pending) tailnet.pending = null
      else {
        view = "settings"
        scrollCursorIntoView()
      }
      return
    }
    if (view === "settings") {
      view = "main"
      armCursor()
      return
    }
    close()
  }

  function persistSettings(values) {
    var entry = { id: root.moduleName }
    for (var existing in root.settings) if (existing !== "id") entry[existing] = root.settings[existing]
    for (var key in values) entry[key] = values[key]
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function openSettings() {
    connect.configureFolio(true)
    view = "settings"
    settingIndex = 0
    cursorActive = true
    focusSection = "settings"
  }

  function openTailnet() {
    view = "tailscale"
    panelFlick.contentY = 0
    settingIndex = 6
  }

  function openProject() {
    Qt.openUrlExternally(Model.PROJECT_URL)
  }

  function bumpRefresh(delta) {
    var next = connect.refreshIntervalSec + delta
    if (next < 3) next = 3
    if (next > 120) next = 120
    persistSettings({ refreshIntervalSec: next })
  }

  function scrollItemIntoView(item) {
    if (!panelFlick || !item) return
    Qt.callLater(function() {
      if (!panelFlick || !item) return
      var margin = Style.space(8)
      var point = item.mapToItem(panelFlick.contentItem, 0, 0)
      var top = point.y
      var bottom = top + Math.max(item.height, item.implicitHeight)
      var viewTop = panelFlick.contentY
      var viewBottom = viewTop + panelFlick.height
      var maxY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
      if (top < viewTop + margin) panelFlick.contentY = Math.max(0, top - margin)
      else if (bottom > viewBottom - margin) panelFlick.contentY = Math.min(maxY, bottom + margin - panelFlick.height)
    })
  }

  function currentItem() {
    if (view === "tailscale") return tailnet.currentItem()
    if (view === "sms") return smsView.currentItem()
    if (view === "notifications") return notifyView.currentItem()
    if (focusSection === "setup") return setupButton
    if (focusSection === "header") return header
    if (focusSection === "devices" && deviceRepeater) return deviceRepeater.itemAt(deviceIndex)
    if (focusSection === "settings") {
      if (settingIndex === 0) return badgeRow
      if (settingIndex === 1) return hideRow
      if (settingIndex === 2) return hideSmsRow
      if (settingIndex === 3) return batteryRow
      if (settingIndex === 5) return folioRow
      if (settingIndex === 6) return tailnetRow
      if (settingIndex === 7) return unpairRow
      return intervalRow
    }
    if (focusSection === "actions") {
      var action = actions[actionIndex]
      if (!action) return null
      if (action.kind === "inbox" && inboxRepeater) return inboxRepeater.itemAt(Model.indexInKind(actions, "inbox", actionIndex))
      if (action.kind === "media" && mediaRepeater) return mediaRepeater.itemAt(Model.indexInKind(actions, "media", actionIndex))
      if (action.kind === "tool" && toolRepeater) return toolRepeater.itemAt(Model.indexInKind(actions, "tool", actionIndex))
      if (action.kind === "choice" && choiceRepeater) return choiceRepeater.itemAt(Model.indexInKind(actions, "choice", actionIndex))
    }
    return null
  }

  function scrollCursorIntoView() {
    if (view === "sms") {
      smsView.scrollCursorIntoView()
      return
    }
    if (view === "notifications") {
      notifyView.scrollCursorIntoView()
      return
    }
    scrollItemIntoView(currentItem())
  }

  function moveCursor(dx, dy) {
    cursorActive = true
    if (unpairConfirmOpen) {
      if (dx !== 0) unpairConfirm.selectedIndex = unpairConfirm.selectedIndex === 0 ? 1 : 0
      return
    }
    if (view === "tailscale") {
      if (tailnet.pending) {
        if (dx) peerConfirm.selectedIndex = 1 - peerConfirm.selectedIndex
      } else if (dx < 0) goBack()
      else if (dy) {
        tailnet.moveCursor(dy)
        scrollCursorIntoView()
      }
      return
    }
    if (view === "settings") {
      if (dx !== 0 && settingIndex === 4) {
        bumpRefresh(dx > 0 ? 1 : -1)
        return
      }
      if (dx < 0) {
        goBack()
        return
      }
      if (dx > 0) {
        activateCursor()
        return
      }
      settingIndex = Math.max(0, Math.min(canUnpair ? 7 : 6, settingIndex + dy))
      scrollCursorIntoView()
      return
    }
    if (view === "sms") {
      if (dx !== 0 && dy === 0) {
        if (smsView.inboxToolsFocused) {
          if (smsView.listIndex === smsView.inboxToolStart && dx < 0) {
            goBack()
            return
          }
          smsView.cursorActive = true
          smsView.moveList(dx, 0)
          scrollCursorIntoView()
          return
        }
        if (dx > 0) activateCursor()
        else goBack()
        return
      }
      smsView.cursorActive = true
      smsView.moveList(0, dy)
      scrollCursorIntoView()
      return
    }
    if (view === "notifications") {
      if (dx !== 0 && dy === 0) {
        if (dx > 0) activateCursor()
        else goBack()
        return
      }
      notifyView.cursorActive = true
      notifyView.moveList(dy)
      scrollCursorIntoView()
      return
    }
    ensureCursor()
    if (focusSection === "actions") {
      var next = Model.moveActionIndex(actions, actionIndex, dx, dy)
      if (next < 0) {
        focusSection = "devices"
      } else {
        actionIndex = next
      }
      scrollCursorIntoView()
      return
    }
    if (focusSection === "devices" && dx && connect.devices.length > 1) {
      deviceIndex = (deviceIndex + dx + connect.devices.length) % connect.devices.length
      scrollCursorIntoView()
      return
    }
    if (dx !== 0 && dy === 0) {
      if (dx > 0) activateCursor()
      else goBack()
      return
    }
    if (dy === 0) return
    if (focusSection === "setup") return
    if (focusSection === "header") {
      if (dy > 0 && connect.devices.length > 0) focusSection = "devices"
    } else if (focusSection === "devices") {
      if (dy < 0) {
        focusSection = "header"
      } else if (dy > 0 && actions.length > 0) {
        focusSection = "actions"
        actionIndex = 0
      } else {
        deviceIndex = Math.max(0, Math.min(connect.devices.length - 1, deviceIndex + dy))
      }
    }
    scrollCursorIntoView()
  }

  function activateCursor() {
    if (view === "tailscale") {
      if (!tailnet.pending) tailnet.choose(tailnet.cursor)
      else if (peerConfirm.selectedIndex === 0) tailnet.pending = null
      else tailnet.confirm()
      return
    }
    if (unpairConfirmOpen) {
      if (unpairConfirm.selectedIndex === 0) cancelUnpair()
      else confirmUnpair()
      return
    }
    if (view === "sms") {
      smsView.activateList()
      return
    }
    if (view === "notifications") {
      notifyView.activateList()
      return
    }
    ensureCursor()
    if (focusSection === "setup") {
      connect.setup()
      return
    }
    if (focusSection === "settings") {
      if (settingIndex === 0) persistSettings({ badgeNotifications: !root.badgeNotifications })
      else if (settingIndex === 1) persistSettings({ hideWhenDisconnected: !root.hideWhenDisconnected })
      else if (settingIndex === 2) persistSettings({ hideSmsNotifications: !root.hideSmsNotifications })
      else if (settingIndex === 3) persistSettings({ showBattery: !root.showBattery })
      else if (settingIndex === 5) connect.configureFolio(false)
      else if (settingIndex === 6) openTailnet()
      else if (settingIndex === 7 && canUnpair) requestUnpair(selectedDevice)
      else bumpRefresh(1)
      return
    }
    if (focusSection === "header") {
      connect.toggleRunning()
      return
    }
    if (focusSection === "devices") {
      connect.openKdeConnect()
      return
    }
    if (focusSection === "actions") runAction(actions[actionIndex])
  }

  function runAction(action) {
    if (!action || !selectedDevice) return
    var id = selectedDevice.id
    if (action.id === "messages" || action.id === "compose") {
      if (action.id === "compose" && !(selectedDevice.paired && selectedDevice.reachable && selectedDevice.hasSms)) return
      connect.selectDetails(id)
      smsDevice = selectedDevice
      view = "sms"
      if (action.id === "compose") smsView.openCompose()
      else smsView.openInbox()
      return
    }
    if (action.id === "notifications") {
      connect.selectDetails(id)
      smsDevice = selectedDevice
      view = "notifications"
      notifyView.openList()
      return
    }
    else if (action.id === "ping") connect.ping(id)
    else if (action.id === "ring") connect.ring(id)
    else if (action.id === "media-previous") connect.mediaAction(id, "previous")
    else if (action.id === "media-toggle") connect.mediaAction(id, "toggle")
    else if (action.id === "media-next") connect.mediaAction(id, "next")
    else if (action.id === "clipboard") connect.sendClipboard(id)
    else if (action.id === "browse") connect.browse(id)
    else if (action.id === "file") connect.shareFile(id)
    else if (action.id === "pair") connect.pair(id)
    else if (action.id === "accept") connect.accept(id)
    else if (action.id === "reject") connect.reject(id)
  }

  function requestUnpair(device) {
    if (!device) return
    unpairDevice = device
    unpairConfirm.selectedIndex = 0
    unpairConfirmOpen = true
  }

  function cancelUnpair() {
    unpairConfirmOpen = false
    unpairDevice = null
    Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
  }

  function confirmUnpair() {
    var device = unpairDevice
    unpairConfirmOpen = false
    unpairDevice = null
    if (device) connect.unpair(device.id)
    goBack()
    Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
  }

  function setDeviceCursor(index) {
    cursorActive = true
    focusSection = "devices"
    deviceIndex = index
  }

  function setActionCursor(index) {
    cursorActive = true
    focusSection = "actions"
    actionIndex = index
  }

  onOpenedChanged: if (opened) {
    panelFlick.contentY = 0
    view = "main"
    smsDevice = null
    unpairConfirmOpen = false
    unpairDevice = null
    armCursor()
    connect.refresh()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  } else {
    if (view === "tailscale") view = "main"
    peek = false
    unpairConfirmOpen = false
    unpairDevice = null
  }

  Service {
    id: connect
    settings: root.settings
    monitor: root.bar && root.bar.shell && typeof root.bar.shell.serviceFor === "function"
      ? root.bar.shell.serviceFor(root.moduleName) : null
    selectedIndex: root.deviceIndex
    onDevicesUpdated: function(previousId) {
      root.deviceIndex = Model.deviceIndexFor(connect.devices, previousId)
      if (root.view === "main") {
        if (root.focusSection === "setup" && connect.installed) root.armCursor()
        else root.ensureCursor()
      }
    }
    onInboxUpdated: function(deviceId) {
      if (root.opened && root.view === "sms" && root.smsDevice && root.smsDevice.id === deviceId && smsView.page !== "compose")
        connect.syncInbox(deviceId)
    }
    onNoticesUpdated: {
      if (root.opened && root.peek && root.selectedId) connect.loadNotifications(root.selectedId)
      if (root.opened && root.view === "notifications" && root.smsDevice && notifyView.page === "list")
        connect.loadNotifications(root.smsDevice.id)
    }
  }

  function openInboxForPhone(action) {
    if (!phoneLive) {
      open()
      return "No paired phone connected"
    }
    if (action === "compose" && !primary.hasSms) return "SMS unavailable"
    open()
    deviceIndex = Model.deviceIndexFor(connect.devices, primary.id)
    runAction({ id: action })
    return "ok"
  }

  Commons.ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function openSettings(): void { root.open(); root.openSettings() }
    function compose(): string { return root.openInboxForPhone("compose") }
    function messages(): string { return root.openInboxForPhone("messages") }
    function notifications(): string { return root.openInboxForPhone("notifications") }
    function browseFiles(): string {
      if (!root.phoneLive || !root.primary.hasStorage) return "Phone storage unavailable"
      root.open()
      root.deviceIndex = Model.deviceIndexFor(connect.devices, root.primary.id)
      connect.browse(root.primary.id)
      return "ok"
    }
    function diagnostics(): string {
      return JSON.stringify(Model.diagnostics(connect, Model.PLUGIN_VERSION))
    }
    function refresh(): string { connect.refresh(); return "ok" }
  }

  Ui.BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: "Konnectarchy"
    labelText: root.showBattery && !button.vertical && Model.hasBattery(root.primary)
      ? Commons.I18n.formatNumber(root.primary.battery) + "%" : ""
    iconComponent: Component {
      Item {
        ConnectIcon {
          anchors.centerIn: parent
          iconSize: Style.space(12)
          color: root.barIconColor
          dimmed: !root.phoneLive
          badge: !!(root.primary && (root.primary.pairRequestedByPeer || (root.badgeNotifications && Model.notificationBadgeCount(root.primary, root.hideSmsNotifications) > 0)))
        }
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) connect.refresh()
      else if (buttonCode === Qt.MiddleButton && root.primary) connect.ping(root.primary.id)
      else root.toggle()
    }
  }

  Ui.KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: (root.view === "sms" || root.view === "notifications")
      ? panel.fittedContentHeight(Style.space(560), Style.space(560))
      : panel.fittedContentHeight(column.implicitHeight, Style.space(560))

    Ui.PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        root.cursorActive = true
        root.moveCursor(dx, dy)
      }
      blocked: smsView.editorFocused || notifyView.editorFocused
      onActivateRequested: root.activateCursor()
      onCloseRequested: root.goBack()
      onTabRequested: function(direction) {
        if (tailnet.pending) {
          peerConfirm.selectedIndex = 1 - peerConfirm.selectedIndex
          return
        }
        if (root.unpairConfirmOpen) {
          unpairConfirm.selectedIndex = unpairConfirm.selectedIndex === 0 ? 1 : 0
          return
        }
        root.switchPanel(direction)
      }
      onTextKey: function(t) {
        if (root.view === "tailscale") {
          if (!tailnet.pending && (t === "r" || t === "R")) tailnet.refresh()
          return
        }
        if (root.unpairConfirmOpen) return
        if (t === "/" && root.view === "sms" && smsView.page === "inbox") smsView.focusSearch()
        else if (t === "r" || t === "R") {
          connect.refresh()
          if (root.view === "notifications" && root.smsDevice)
            connect.loadNotifications(root.smsDevice.id)
          else if (root.view === "sms" && smsView.page === "inbox" && root.smsDevice)
            connect.loadConversations(root.smsDevice.id)
          else if (root.view === "sms" && smsView.page === "thread")
            connect.refreshThread()
        }
        else if (root.view === "main" && t === "v") root.togglePeek()
        else if (root.view === "main" && t === "w" && root.selectedDevice && root.selectedDevice.hasSms)
          root.runAction({ id: "compose" })
        else if (root.view === "main" && root.mediaState && (t === "+" || t === "-") && root.mediaState.hasVolume)
          root.setMedia("volume", Math.max(0, Math.min(100, volume.value + (t === "+" ? 5 : -5))))
        else if (root.view === "main" && root.mediaState && (t === "<" || t === ">") && root.mediaState.canSeek)
          root.setMedia("position", Math.max(0, Math.min(player.durationMs, player.elapsed + (t === ">" ? 10000 : -10000))))
        else if (t === "m" || t === "M") {
          if (root.selectedDevice) root.runAction({ id: "messages" })
        }
        else if (t === "n" || t === "N") {
          if (root.selectedDevice) root.runAction({ id: "notifications" })
        }
        else if (t === "d" || t === "D") {
          if (root.view === "notifications") notifyView.dismissCurrent()
        }
        else if (t === "p" || t === "P") { if (root.selectedDevice) connect.ping(root.selectedDevice.id) }
        else if (t === "t" || t === "T") { if (root.selectedDevice) connect.mediaAction(root.selectedDevice.id, "toggle") }
        else if (t === "[") { if (root.selectedDevice) connect.mediaAction(root.selectedDevice.id, "previous") }
        else if (t === "]") { if (root.selectedDevice) connect.mediaAction(root.selectedDevice.id, "next") }
        else if (t === "f" || t === "F") { if (root.selectedDevice) connect.ring(root.selectedDevice.id) }
        else if (t === "y" || t === "Y") {
          if (root.view === "sms") smsView.copyPrimary()
          else if (root.view === "notifications") notifyView.copyPrimary()
        }
        else if (t === "c" || t === "C") { if (root.selectedDevice) connect.sendClipboard(root.selectedDevice.id) }
        else if (t === "b" || t === "B") {
          if (root.selectedDevice && root.selectedDevice.reachable && root.selectedDevice.paired && root.selectedDevice.hasStorage)
            connect.browse(root.selectedDevice.id)
        }
        else if (t === "s" || t === "S") { if (root.selectedDevice) connect.shareFile(root.selectedDevice.id) }
        else if (t === "i" || t === "I") connect.setup()
        else if (t === ",") root.openSettings()
      }

      ColumnLayout {
        anchors.fill: parent
        spacing: 0

        SmsView {
          id: smsView
          visible: root.view === "sms"
          Layout.fillWidth: true
          Layout.fillHeight: visible
          service: connect
          device: root.smsDevice || root.selectedDevice
          foreground: root.foreground
          dim: root.dim
          fontFamily: root.fontFamily
          cursorActive: root.cursorActive
          onBackRequested: {
            root.view = "main"
            root.smsDevice = null
            root.armCursor()
            Qt.callLater(function() { keyCatcher.forceActiveFocus() })
          }
          onReleaseEditor: Qt.callLater(function() { keyCatcher.forceActiveFocus() })
        }

        NotificationsView {
          id: notifyView
          visible: root.view === "notifications"
          Layout.fillWidth: true
          Layout.fillHeight: visible
          service: connect
          device: root.smsDevice || root.selectedDevice
          foreground: root.foreground
          dim: root.dim
          fontFamily: root.fontFamily
          cursorActive: root.cursorActive
          hideSmsNotifications: root.hideSmsNotifications
          onBackRequested: {
            root.view = "main"
            root.smsDevice = null
            root.armCursor()
            Qt.callLater(function() { keyCatcher.forceActiveFocus() })
          }
          onReleaseEditor: Qt.callLater(function() { keyCatcher.forceActiveFocus() })
        }

        Flickable {
          id: panelFlick
          visible: root.view === "main" || root.view === "settings" || root.view === "tailscale"
          Layout.fillWidth: true
          Layout.fillHeight: visible
          contentWidth: width
          contentHeight: column.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          Column {
            id: column
            width: panelFlick.width
            spacing: Style.space(12)

          RowLayout {
            id: header
            visible: connect.installed
            width: parent.width
            spacing: Style.space(8)

            Ui.PanelActionButton {
              visible: root.view !== "main"
              iconText: "󰁍"
              tooltipText: strings.t("back")
              onClicked: root.goBack()
            }
            Text {
              textFormat: Text.PlainText
              text: root.view === "tailscale" ? "Tailscale" : root.view === "settings" ? strings.t("settings") : "KONNECTARCHY"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: Style.space(1)
              Layout.fillWidth: true
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openProject()
              }
            }
            Ui.PanelActionButton {
              iconText: "󰑐"
              tooltipText: strings.t("refresh")
              foreground: root.foreground
              onClicked: root.view === "tailscale" ? tailnet.refresh() : connect.refresh()
            }
            Ui.PanelActionButton {
              visible: root.view === "main"
              iconText: "󰒓"
              tooltipText: strings.t("settings")
              foreground: root.foreground
              onClicked: root.openSettings()
            }
            Ui.ToggleSwitch {
              id: powerSwitch
              visible: root.view !== "tailscale"
              checked: connect.active
              busy: connect.busy
              hasCursor: root.headerHasCursor
              foreground: root.foreground
              onHovered: function(on) { if (on && root.view === "main") root.focusSection = "header" }
              onToggled: connect.toggleRunning()
              Ui.PanelToolTip {
                visible: powerSwitch.containsMouse
                text: root.toggleHint
                fontFamily: root.fontFamily
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: connect.installed && !connect.active && root.view === "main"
            width: parent.width
            text: strings.t("offline")
            wrapMode: Text.WordWrap
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Text {
            textFormat: Text.PlainText
            visible: text !== ""
            width: parent.width
            text: connect.browsing ? strings.t("files.opening")
              : connect.actionStatus || connect.lastError || connect.statusError
            color: !connect.browsing && !connect.actionStatus && (connect.lastError || connect.statusError) ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          SetupButton {
            id: setupButton
            visible: !connect.installed
            width: parent.width
          }

          Column {
            visible: connect.installed && connect.active && root.view === "main"
            width: parent.width
            spacing: Style.space(10)

            Text {
              textFormat: Text.PlainText
              visible: connect.devices.length === 0
              width: parent.width
              text: "Open KDE Connect on your phone, same Wi-Fi."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              wrapMode: Text.WordWrap
              horizontalAlignment: Text.AlignHCenter
            }

            Column {
              id: deviceColumn
              visible: connect.devices.length > 0
              width: parent.width
              spacing: Style.space(6)

              Repeater {
                id: deviceRepeater
                model: connect.devices
                DeviceRow {
                  required property var modelData
                  required property int index
                  width: deviceColumn.width
                  device: modelData
                  rowIndex: index
                }
              }
            }

            Ui.PanelSeparator {
              visible: root.mediaActions.length > 0
              foreground: root.foreground
            }
            Column {
              id: player
              visible: root.mediaActions.length > 0
              width: parent.width
              spacing: Style.space(3)
              readonly property var track: root.mediaState || ({})
              readonly property bool canSwitch: (track.players || []).length > 1 || (!track.player && !!Model.nextPlayer(track))
              readonly property int durationMs: Math.max(0, track.length || 0)
              property real elapsed: 0
              property int pendingVolume: -1
              readonly property string sourceKey: root.selectedId + "/" + (track.player || "")
              onSourceKeyChanged: pendingVolume = -1
              onPendingVolumeChanged: if (pendingVolume >= 0) volumeReset.restart()
              Timer {
                id: volumeReset
                interval: 1800
                onTriggered: player.pendingVolume = -1
              }
              onTrackChanged: {
                elapsed = Math.max(0, track.position || 0)
                if (pendingVolume === track.volume) pendingVolume = -1
              }
              Timer {
                interval: 1000
                running: root.opened && player.visible && !!player.track.isPlaying && player.durationMs > 0
                repeat: true
                onTriggered: player.elapsed = Math.min(player.durationMs, player.elapsed + 1000)
              }
              RowLayout {
                width: parent.width
                spacing: Style.space(6)
                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(2)
                  Text {
                    textFormat: Text.PlainText
                    text: player.track.title || player.track.player || strings.t("player.choose")
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                    color: root.foreground
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                  }
                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(6)
                    visible: player.canSwitch || (!!metadata.text && metadata.text !== player.track.title)
                    Text {
                      id: sourceName
                      textFormat: Text.PlainText
                      visible: player.canSwitch
                      text: player.track.player || Model.nextPlayer(player.track)
                      Layout.maximumWidth: metadata.visible ? parent.width * 0.4 : parent.width
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.underline: true
                      color: switchSource.containsMouse ? root.foreground : root.highlight
                      elide: Text.ElideRight
                      MouseArea {
                        id: switchSource
                        anchors.fill: parent
                        anchors.topMargin: -Style.space(3)
                        anchors.bottomMargin: -Style.space(5)
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        onClicked: root.setMedia("player", Model.nextPlayer(player.track))
                      }
                      Ui.PanelToolTip {
                        visible: switchSource.containsMouse
                        text: strings.t("player.next")
                      }
                    }
                    Text {
                      id: metadata
                      textFormat: Text.PlainText
                      text: Model.mediaMeta(player.track) || (!player.canSwitch && player.track.title ? player.track.player : "") || ""
                      visible: !!text && text !== player.track.title
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      color: root.dim
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }
                    Item { visible: !metadata.visible; Layout.fillWidth: true }
                  }
                }
                Repeater {
                  id: mediaRepeater
                  model: root.mediaActions
                  Ui.PanelActionButton {
                    required property var modelData
                    iconText: modelData.icon
                    tooltipText: modelData.label
                    enabled: !!player.track.player
                    hasCursor: root.cursorActive && root.focusSection === "actions" && root.actionIndex === modelData.index
                    foreground: modelData.id === "media-toggle" ? root.highlight : root.foreground
                    fontSize: Style.font.heading
                    onClicked: root.runAction(modelData)
                    onHovered: function(on) { if (on) root.setActionCursor(modelData.index) }
                  }
                }
              }
              RowLayout {
                visible: player.durationMs > 0
                width: parent.width
                spacing: Style.space(5)
                Text {
                  textFormat: Text.PlainText
                  text: Model.mediaTime(seek.dragging ? seek.liveValue : Math.min(player.elapsed, player.durationMs))
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
                Ui.PanelSlider {
                  id: seek
                  bar: root.bar
                  Layout.fillWidth: true
                  value: Math.min(player.elapsed, player.durationMs)
                  maximum: Math.max(1, player.durationMs)
                  step: 10000
                  integer: true
                  enabled: !!player.track.canSeek && !!player.track.player
                  fillColor: root.highlight
                  property string startedOn: ""
                  onDraggingChanged: if (dragging) startedOn = player.sourceKey
                  onReleased: function(value) {
                    if (startedOn && startedOn !== player.sourceKey) { startedOn = ""; return }
                    startedOn = ""
                    player.elapsed = value
                    root.setMedia("position", value)
                  }
                }
                Text {
                  textFormat: Text.PlainText
                  text: Model.mediaTime(player.durationMs)
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
              RowLayout {
                width: parent.width
                visible: !!player.track.hasVolume && !!player.track.player
                spacing: Style.space(6)
                Text {
                  textFormat: Text.PlainText
                  text: "󰕾"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.icon
                }
                Ui.PanelSlider {
                  id: volume
                  bar: root.bar
                  Layout.fillWidth: true
                  value: player.pendingVolume >= 0 ? player.pendingVolume : player.track.volume || 0
                  maximum: 100
                  step: 5
                  integer: true
                  property string startedOn: ""
                  onDraggingChanged: if (dragging) startedOn = player.sourceKey
                  onReleased: function(value) {
                    if (!startedOn || startedOn === player.sourceKey) root.setMedia("volume", value)
                    startedOn = ""
                  }
                }
                Text {
                  textFormat: Text.PlainText
                  text: Commons.I18n.formatNumber(volume.liveValue) + "%"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            Ui.PanelSeparator {
              visible: root.mediaActions.length > 0
              foreground: root.foreground
            }
            Row {
              id: inboxGrid
              visible: root.inboxActions.length > 0
              width: parent.width
              spacing: Style.space(8)
              Repeater {
                id: inboxRepeater
                model: root.inboxActions
                ActionTile {
                  compact: true
                  width: (inboxGrid.width - inboxGrid.spacing) / 2
                }
              }
            }

            Flow {
              id: toolRow
              readonly property int columns: Model.kindColumns("tool", root.toolActions.length)
              visible: root.toolActions.length > 0
              width: parent.width
              spacing: Style.space(7)
              Repeater {
                id: toolRepeater
                model: root.toolActions
                ActionTile {
                  readonly property int rowSize: Math.min(toolRow.columns,
                    root.toolActions.length - Math.floor(index / toolRow.columns) * toolRow.columns)
                  width: rowSize > 0 ? Math.max(0, Math.floor((toolRow.width - toolRow.spacing * (rowSize - 1)) / rowSize)) : 0
                }
              }
            }

            Column {
              visible: root.inboxActions.length > 0 && root.noticeCount > 0
              width: parent.width
              spacing: Style.space(6)
              Ui.Button {
                width: parent.width
                text: root.peek ? strings.t("peek.hide") : strings.t("peek.show")
                iconText: root.peek ? "󰅃" : "󰅀"
                fontSize: Style.font.bodySmall
                onClicked: root.togglePeek()
              }
              Repeater {
                model: root.peek && root.selectedDevice && connect.detailDeviceId === root.selectedDevice.id
                  ? Model.visibleNotifications(connect.notifications, root.hideSmsNotifications).slice(0, 3) : []
                RowLayout {
                  required property var modelData
                  id: notice
                  width: parent.width
                  spacing: Style.space(6)
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(2)
                    Text {
                      textFormat: Text.PlainText
                      text: Model.notificationTitle(notice.modelData)
                      font.family: root.fontFamily
                      font.bold: true
                      font.pixelSize: Style.font.body
                      color: root.foreground
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: [notice.modelData.appName, Model.notificationPreview(notice.modelData)].filter(Boolean).join(" · ")
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      color: root.dim
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }
                  }
                  Ui.PanelActionButton {
                    visible: !!notice.modelData.canReply
                    tooltipText: strings.t("reply")
                    iconText: "󰑚"
                    onClicked: {
                      root.smsDevice = root.selectedDevice
                      root.view = "notifications"
                      notifyView.openReply(notice.modelData)
                    }
                  }
                  Ui.PanelActionButton {
                    visible: !!notice.modelData.dismissable
                    tooltipText: strings.t("dismiss")
                    iconText: "󰅖"
                    onClicked: connect.dismissNotification(root.selectedDevice.id, notice.modelData.id)
                  }
                }
              }
            }

            Grid {
              id: choiceGrid
              visible: root.choiceActions.length > 0
              width: parent.width
              columns: Math.min(2, Math.max(1, root.choiceActions.length))
              columnSpacing: Style.space(6)
              rowSpacing: Style.space(6)
              Repeater {
                id: choiceRepeater
                model: root.choiceActions
                Ui.Button {
                  required property var modelData
                  required property int index
                  width: choiceGrid.columns === 1 ? choiceGrid.width : (choiceGrid.width - choiceGrid.columnSpacing) / 2
                  iconText: modelData.icon
                  text: modelData.label
                  bordered: true
                  fontFamily: root.fontFamily
                  foreground: root.foreground
                  hasCursor: root.cursorActive && root.focusSection === "actions" && root.actionIndex === modelData.index
                  onClicked: root.runAction(modelData)
                  onHovered: function(on) {
                    if (!on) return
                    root.cursorActive = true
                    root.focusSection = "actions"
                    root.actionIndex = modelData.index
                  }
                }
              }
            }

          }

          TailnetView {
            id: tailnet
            visible: root.view === "tailscale"
            width: parent.width
            service: connect
            foreground: root.foreground
            dim: root.dim
          }

          Column {
            visible: connect.installed && root.view === "settings"
            width: parent.width
            spacing: Style.space(10)

            Ui.Toggle {
              id: badgeRow
              width: parent.width
              label: "Badge the bar"
              titleSize: Style.font.body
              checked: root.badgeNotifications
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "settings" && root.settingIndex === 0
              onClicked: root.persistSettings({ badgeNotifications: !root.badgeNotifications })
              onHovered: function(on) {
                if (!on) return
                root.cursorActive = true
                root.focusSection = "settings"
                root.settingIndex = 0
              }
            }

            Ui.Toggle {
              id: hideRow
              width: parent.width
              label: "Hide when away"
              titleSize: Style.font.body
              checked: root.hideWhenDisconnected
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "settings" && root.settingIndex === 1
              onClicked: root.persistSettings({ hideWhenDisconnected: !root.hideWhenDisconnected })
              onHovered: function(on) {
                if (!on) return
                root.cursorActive = true
                root.focusSection = "settings"
                root.settingIndex = 1
              }
            }

            Ui.Toggle {
              id: hideSmsRow
              width: parent.width
              label: "Hide SMS notices"
              titleSize: Style.font.body
              checked: root.hideSmsNotifications
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "settings" && root.settingIndex === 2
              onClicked: root.persistSettings({ hideSmsNotifications: !root.hideSmsNotifications })
              onHovered: function(on) {
                if (!on) return
                root.cursorActive = true
                root.focusSection = "settings"
                root.settingIndex = 2
              }
            }

            Ui.Toggle {
              id: batteryRow
              width: parent.width
              label: strings.t("settings.battery")
              titleSize: Style.font.body
              checked: root.showBattery
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "settings" && root.settingIndex === 3
              onClicked: root.persistSettings({ showBattery: !root.showBattery })
              onHovered: function(on) {
                if (!on) return
                root.cursorActive = true
                root.focusSection = "settings"
                root.settingIndex = 3
              }
            }

            Ui.CursorSurface {
              id: intervalRow
              width: parent.width
              hasCursor: root.cursorActive && root.focusSection === "settings" && root.settingIndex === 4
              foreground: root.foreground
              implicitHeight: intervalInner.implicitHeight + Style.spacing.rowPaddingX
              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: { root.cursorActive = true; root.focusSection = "settings"; root.settingIndex = 4 }
              }
              RowLayout {
                id: intervalInner
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("settings.refresh").arg(Commons.I18n.formatNumber(connect.refreshIntervalSec))
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  Layout.fillWidth: true
                }
                Ui.PanelActionButton {
                  iconText: "−"
                  tooltipText: "Faster"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  onClicked: root.bumpRefresh(-1)
                }
                Ui.PanelActionButton {
                  iconText: "+"
                  tooltipText: "Slower"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  onClicked: root.bumpRefresh(1)
                }
              }
            }

            Ui.Toggle {
              id: folioRow
              width: parent.width
              label: strings.t("settings.folio")
              titleSize: Style.font.body
              checked: connect.folioInstalled
              enabled: !connect.folioBusy
              foreground: root.foreground
              fontFamily: root.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "settings" && root.settingIndex === 5
              onClicked: connect.configureFolio(false)
              onHovered: function(on) {
                if (!on) return
                root.cursorActive = true
                root.focusSection = "settings"
                root.settingIndex = 5
              }
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              visible: connect.folioResult !== ""
              text: visible ? strings.t(connect.folioResult) : ""
              color: connect.folioResult === "folio.failure" ? root.urgent : root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }

            Ui.Button {
              id: tailnetRow
              width: parent.width
              text: strings.t("tailnet.settings")
              foreground: root.foreground
              hasCursor: root.focusSection === "settings" && root.settingIndex === 6
              onClicked: root.openTailnet()
              onHovered: function(on) { if (on) root.settingIndex = 6 }
            }
            Ui.Button {
              id: unpairRow
              visible: root.canUnpair
              width: parent.width
              iconText: "󰌺"
              text: strings.t("unpair")
              foreground: root.urgent
              hasCursor: root.focusSection === "settings" && root.settingIndex === 7
              onClicked: root.requestUnpair(root.selectedDevice)
              onHovered: function(on) { if (on) root.settingIndex = 7 }
            }
            Text {
              textFormat: Text.PlainText
              text: "Konnectarchy " + Model.PLUGIN_VERSION
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              color: root.dim
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openProject()
              }
            }
          }
        }
      }
    }

      Ui.ConfirmDialog {
        id: peerConfirm
        anchors.fill: parent
        z: 20
        opened: !!tailnet.pending
        onOpenedChanged: selectedIndex = 0
        message: tailnet.pending
          ? strings.t(tailnet.pending.saved ? "tailnet.confirmRemove" : "tailnet.confirmAdd").arg(tailnet.pending.ip)
          : ""
        confirmText: strings.t(tailnet.pending && tailnet.pending.saved ? "tailnet.remove" : "tailnet.add")
        foreground: root.foreground
        fontFamily: root.fontFamily
        onCanceled: tailnet.pending = null
        onConfirmed: tailnet.confirm()
      }

      Ui.ConfirmDialog {
        id: unpairConfirm
        anchors.fill: parent
        z: 20
        opened: root.unpairConfirmOpen
        message: root.unpairDevice && root.unpairDevice.name
          ? "Unpair " + root.unpairDevice.name + "?"
          : "Unpair this phone?"
        cancelText: "Cancel"
        confirmText: "Unpair"
        background: Commons.Color.background
        foreground: root.foreground
        fontFamily: root.fontFamily
        onCanceled: root.cancelUnpair()
        onConfirmed: root.confirmUnpair()
      }
    }
  }

  component SetupButton: Ui.CursorSurface {
    id: setupButton
    hasCursor: root.cursorActive && root.focusSection === "setup"
    foreground: root.foreground
    implicitHeight: setupRow.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: {
        root.cursorActive = true
        root.focusSection = "setup"
      }
      onClicked: connect.setup()
    }

    RowLayout {
      id: setupRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(8)

      ConnectIcon {
        iconSize: Style.font.heading
        color: root.foreground
        Layout.alignment: Qt.AlignVCenter
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)
        Text {
          textFormat: Text.PlainText
          text: "Install Konnectarchy"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          Layout.fillWidth: true
        }
        Text {
          textFormat: Text.PlainText
          text: "Installs KDE Connect and starts it at login"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          Layout.fillWidth: true
        }
      }

      Ui.PanelActionButton {
        iconText: "󰏔"
        foreground: root.foreground
        fontFamily: root.fontFamily
        Layout.alignment: Qt.AlignVCenter
        onClicked: connect.setup()
      }
    }
  }

  component DeviceRow: Ui.CursorSurface {
    id: deviceRow
    required property var device
    required property int rowIndex
    readonly property bool live: device.paired && device.reachable
    readonly property bool selected: root.deviceIndex === rowIndex
    readonly property bool battery: Model.hasBattery(device)
    readonly property color energy: battery && device.battery <= 15 && !device.charging ? root.urgent : root.highlight
    hasCursor: root.cursorActive && root.focusSection === "devices" && selected
    current: selected && connect.devices.length > 1
    foreground: root.foreground
    implicitHeight: summary.implicitHeight + Style.space(20)

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        if (deviceRow.selected) connect.openKdeConnect()
        else root.setDeviceCursor(deviceRow.rowIndex)
      }
    }

    ColumnLayout {
      id: summary
      anchors.centerIn: parent
      width: parent.width - Style.space(20)
      spacing: Style.space(10)
      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(12)
        ConnectIcon {
          iconSize: Style.space(36)
          color: deviceRow.live ? root.foreground : root.dim
          badge: deviceRow.live
          badgeColor: deviceRow.energy
        }
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(3)
          Text {
            textFormat: Text.PlainText
            text: deviceRow.device.name
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.heading
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
          }
          Text {
            textFormat: Text.PlainText
            text: deviceRow.live
              ? [strings.t("connected"), deviceRow.device.networkType, deviceRow.device.charging ? strings.t("charging") : ""].filter(Boolean).join(" · ")
              : Model.deviceMeta(deviceRow.device, root.hideSmsNotifications)
            color: deviceRow.device.pairRequestedByPeer ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            Layout.fillWidth: true
          }
        }
        Text {
          textFormat: Text.PlainText
          visible: deviceRow.battery
          text: visible ? Commons.I18n.formatNumber(deviceRow.device.battery) + "%" : ""
          color: deviceRow.energy
          font.family: root.fontFamily
          font.pixelSize: Style.space(25)
          font.bold: true
        }
      }
      Rectangle {
        visible: deviceRow.battery
        Layout.fillWidth: true
        implicitHeight: Style.space(5)
        radius: height / 2
        color: root.softFill
        Rectangle {
          height: parent.height
          width: parent.width * (deviceRow.battery ? deviceRow.device.battery / 100 : 0)
          radius: parent.radius
          color: deviceRow.energy
        }
      }
    }
  }

  component ActionTile: Ui.CursorSurface {
    id: shortcut
    required property var modelData
    required property int index
    property bool compact: false
    readonly property bool highlighted: root.cursorActive && root.focusSection === "actions" && root.actionIndex === modelData.index
    hasCursor: highlighted
    bordered: false
    foreground: root.foreground
    implicitHeight: Math.max(Style.space(compact ? 42 : 56), content.implicitHeight + Style.space(14))
    color: hasCursor ? root.selectedFill : (compact ? root.softFill : "transparent")
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.setActionCursor(shortcut.modelData.index)
      onClicked: root.runAction(shortcut.modelData)
    }
    Grid {
      id: content
      anchors.centerIn: parent
      columns: shortcut.compact ? 2 : 1
      columnSpacing: Style.space(8)
      rowSpacing: Style.space(4)
      horizontalItemAlignment: Grid.AlignHCenter
      verticalItemAlignment: Grid.AlignVCenter
      Text {
        textFormat: Text.PlainText
        text: shortcut.modelData.icon
        color: shortcut.hasCursor ? root.foreground : root.highlight
        font.family: root.fontFamily
        font.pixelSize: shortcut.compact ? Style.font.heading : Style.font.title
      }
      Text {
        textFormat: Text.PlainText
        text: shortcut.modelData.id === "browse" ? strings.t("files.browse")
          : shortcut.modelData.id === "file" ? strings.t("files.send")
          : shortcut.modelData.id === "compose" ? strings.t("compose") : shortcut.modelData.label
        width: Math.min(implicitWidth, Math.max(0, shortcut.width - Style.space(shortcut.compact ? 40 : 8)))
        elide: Text.ElideRight
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: shortcut.compact ? Style.font.body : Style.font.bodySmall
      }
    }
  }
}
