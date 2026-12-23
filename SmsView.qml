import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

ColumnLayout {
  id: root
  property var service: null
  property var device: null
  property string page: "inbox"
  property var thread: null
  property color foreground: Commons.Color.foreground
  property color dim: Qt.darker(foreground, 1.55)
  property string fontFamily: Style.font.family
  property bool cursorActive: false
  property int listIndex: 0
  property string draft: ""
  property var drafts: []
  property string draftKey: ""
  property string failedKey: ""
  readonly property bool sending: !!service && service.sending
  readonly property string recipient: composeNumber || composeTo.trim()
  readonly property var submission: composing && deviceId && service && deviceId === service.detailDeviceId
    && draftKey === keyFor(thread) && (page !== "thread" || thread)
    ? Model.smsPayload(deviceId, thread, recipient, draft) : null

  function keyFor(conversation) {
    return deviceId + "/" + (conversation ? String(conversation.threadId) : "new")
  }

  function saveDraft() {
    if (!draftKey || draftKey !== keyFor(thread)) return
    drafts = Model.updateDrafts(drafts, draftKey, {
      text: draft, to: composeTo, name: composeName, number: composeNumber
    })
  }

  function restoreDraft() {
    draftKey = keyFor(thread)
    var entry = drafts.find(function(item) { return item.key === root.draftKey })
    var saved = entry ? entry.value : {}
    composeName = saved.name || ""
    composeNumber = saved.number || ""
    composeTo = saved.to || ""
    draft = saved.text || ""
  }
  property string composeTo: ""
  property string composeNumber: ""
  property string composeName: ""
  property bool pinToNewest: true
  property real _savedY: 0
  property real _savedH: 0
  property bool _keepScroll: false
  property int _lastConvCount: 0
  property string copiedHint: ""

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var allConversations: service ? (service.conversations || []) : []
  readonly property var conversations: Model.filterConversations(allConversations, search.text)
  readonly property var messages: service ? (service.messages || []) : []
  readonly property bool loading: service ? service.smsLoading === true : false
  readonly property string deviceId: device ? String(device.id || "") : ""
  readonly property bool composing: page === "compose" || page === "thread"
  readonly property bool editorFocused: search.activeFocus || toField.activeFocus || draftField.activeFocus
  readonly property int inboxToolStart: conversations.length
  readonly property bool inboxToolsFocused: page === "inbox" && listIndex >= inboxToolStart
  readonly property var contactMatches: Model.filterContacts(service ? service.contacts : [], composeTo)

  signal backRequested()
  signal releaseEditor()

  spacing: Style.space(10)

  function focusSearch() {
    search.forceActiveFocus()
    search.selectAll()
  }

  function openInbox() {
    search.clear()
    draftKey = ""
    page = "inbox"
    thread = null
    listIndex = 0
    _lastConvCount = conversations.length
    cursorActive = true
    pinToNewest = true
    if (deviceId !== "") service.loadConversations(deviceId)
    releaseEditor()
    scrollToTop()
  }

  function openThread(conversation) {
    thread = conversation
    page = "thread"
    restoreDraft()
    cursorActive = true
    pinToNewest = true
    if (deviceId !== "" && conversation) service.loadThread(deviceId, conversation.threadId, conversation)
    listIndex = Math.max(0, (service.messages || []).length)
    releaseEditor()
    scrollToNewest()
  }

  function loadOlder() {
    if (!service || !thread || service.smsLoading) return
    if (service.smsHasMore === false) return
    pinToNewest = false
    _savedY = threadFlick.contentY
    _savedH = threadFlick.contentHeight
    _keepScroll = true
    service.loadOlder(deviceId, thread.threadId)
  }

  function openCompose() {
    page = "compose"
    thread = null
    restoreDraft()
    cursorActive = true
    listIndex = 0
    if (deviceId !== "") {
      service.loadContacts(deviceId)
      service.loadConversations(deviceId)
    }
    Qt.callLater(function() { if (toField) toField.forceActiveFocus() })
  }

  function pickContact(contact) {
    if (!contact || sending) return
    composeName = Model.contactLabel(contact)
    composeNumber = String(contact.phone || "")
    composeTo = composeName || composeNumber
    saveDraft()
    listIndex = 0
    Qt.callLater(function() { if (draftField) draftField.forceActiveFocus() })
  }

  function scrollToNewest() {
    Qt.callLater(function() {
      Qt.callLater(function() {
        if (root.page !== "thread") return
        threadFlick.contentY = Math.max(0, threadFlick.contentHeight - threadFlick.height)
      })
    })
  }

  function scrollToTop() {
    Qt.callLater(function() {
      Qt.callLater(function() {
        if (root.page !== "inbox") return
        threadFlick.contentY = 0
      })
    })
  }

  function copySnippet(item) {
    if (!item || !item.value || !service) return
    var hint = item.kind === "code" ? "Copied " + item.value : "Copied link"
    service.copyToClipboard(item.value, hint)
    copiedHint = hint
    copyHintTimer.restart()
  }

  function copyPrimary() {
    if (page !== "thread") return
    if (listIndex < 0 || listIndex >= messages.length) return
    copySnippet(Model.primaryCopySnippet(Model.messageCopySnippets(messages[listIndex])))
  }

  function scrollCursorIntoView() {
    var item = currentItem()
    if (!item || item === draftField || item === toField || item === backButton || item === newRow || item === appRow) return
    Qt.callLater(function() { Model.scrollFlickToItem(threadFlick, item, Style.space(8)) })
  }

  function threadMax() {
    return messages.length
  }

  function currentItem() {
    if (page === "inbox") {
      if (listIndex === inboxToolStart) return newRow
      if (listIndex === inboxToolStart + 1) return appRow
      if (convRepeater) return convRepeater.itemAt(listIndex)
    }
    if (page === "thread") {
      if (listIndex < messages.length && msgRepeater) return msgRepeater.itemAt(listIndex)
      return draftField
    }
    if (page === "compose") {
      if (!toField.activeFocus && !draftField.activeFocus && contactRepeater)
        return contactRepeater.itemAt(listIndex)
      return toField.activeFocus ? toField : draftField
    }
    return backButton
  }

  function moveList(dx, dy) {
    cursorActive = true
    if (page === "compose") {
      if (toField.activeFocus) {
        if (dy > 0 && contactMatches.length > 0) {
          listIndex = Math.min(contactMatches.length - 1, listIndex + 1)
          return
        }
        if (dy > 0) draftField.forceActiveFocus()
        return
      }
      if (dy < 0) {
        if (contactMatches.length > 0 && listIndex > 0) {
          listIndex = listIndex - 1
          return
        }
        toField.forceActiveFocus()
        return
      }
      if (dy > 0) draftField.forceActiveFocus()
      return
    }
    if (page === "thread") {
      if (dx !== 0 || dy === 0) return
      if (dy < 0 && listIndex === 0) {
        loadOlder()
        return
      }
      var tMax = threadMax()
      listIndex = Math.max(0, Math.min(tMax, listIndex + dy))
      if (listIndex === tMax) {
        pinToNewest = true
        draftField.forceActiveFocus()
      } else {
        pinToNewest = false
        draftField.focus = false
        releaseEditor()
      }
      return
    }
    if (dx !== 0 && dy === 0) {
      if (listIndex === inboxToolStart && dx > 0) listIndex = inboxToolStart + 1
      else if (listIndex === inboxToolStart + 1 && dx < 0) listIndex = inboxToolStart
      return
    }
    if (dy === 0) return
    if (listIndex >= inboxToolStart) {
      if (dy < 0 && inboxToolStart > 0) listIndex = inboxToolStart - 1
      return
    }
    var next = listIndex + dy
    if (next < 0) listIndex = 0
    else if (next >= inboxToolStart) listIndex = inboxToolStart
    else listIndex = next
  }

  function activateList() {
    if (page === "compose") {
      if (toField.activeFocus || (contactMatches.length > 0 && listIndex < contactMatches.length && !draftField.activeFocus)) {
        if (!composeNumber && contactMatches.length > 0 && !Model.looksLikePhone(composeTo)) {
          pickContact(contactMatches[Math.max(0, Math.min(listIndex, contactMatches.length - 1))])
          return
        }
        draftField.forceActiveFocus()
        return
      }
      sendDraft()
      return
    }
    if (page === "thread") {
      if (listIndex >= messages.length) {
        if (draftField.activeFocus) sendDraft()
        else draftField.forceActiveFocus()
      }
      return
    }
    if (listIndex === inboxToolStart) {
      openCompose()
      return
    }
    if (listIndex === inboxToolStart + 1) {
      if (service) service.smsApp(deviceId)
      return
    }
    var conv = conversations[listIndex]
    if (conv) openThread(conv)
  }

  function sendDraft() {
    if (!submission || sending) return
    failedKey = ""
    service.submitSms(draftKey, submission)
  }

  Connections {
    target: root.service
    function onSendFinished(key, accepted) {
      if (!accepted) {
        root.failedKey = key
        return
      }
      root.drafts = Model.updateDrafts(root.drafts, key, null)
      if (root.draftKey !== key) return
      root.draft = ""
      if (root.page === "compose") root.openInbox()
      else {
        root.pinToNewest = true
        root.listIndex = root.messages.length
        root.scrollToNewest()
      }
    }
    function onConversationsChanged() {
      var n = (root.conversations || []).length
      if (root.page === "inbox") {
        if (root._lastConvCount === 0 && n > 0 && root.listIndex <= 1)
          root.listIndex = 0
        else if (root.listIndex >= root._lastConvCount)
          root.listIndex = n + Math.min(1, Math.max(0, root.listIndex - root._lastConvCount))
        else if (root.listIndex >= n)
          root.listIndex = Math.max(0, n - 1)
      }
      root._lastConvCount = n
    }
    function onMessagesChanged() {
      if (root.page !== "thread") return
      if (root.pinToNewest) {
        root.listIndex = Math.max(root.listIndex, (root.messages || []).length)
        root.scrollToNewest()
      } else if (root._keepScroll) {
        Qt.callLater(function() {
          threadFlick.contentY = Math.max(0, root._savedY + (threadFlick.contentHeight - root._savedH))
          root._keepScroll = false
        })
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.space(8)

    Button {
      id: backButton
      text: root.page === "inbox" ? "Devices" : "Inbox"
      iconText: "󰁍"
      bordered: true
      foreground: root.foreground
      fontFamily: root.fontFamily
      onClicked: {
        if (root.page === "inbox") root.backRequested()
        else root.openInbox()
      }
    }

    Text {
      textFormat: Text.PlainText
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignRight
      text: root.page === "compose" ? (root.composeName || "New message") : (root.page === "thread" ? Model.conversationTitle(root.thread) : "Messages")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
    }
  }

  RowLayout {
    visible: root.page === "inbox"
    Layout.fillWidth: true
    spacing: Style.space(6)
    TextField {
      id: search
      Layout.fillWidth: true
      foreground: root.foreground
      placeholderText: strings.t("search")
      maximumLength: 128
      onTextChanged: {
        root.listIndex = 0
        root._lastConvCount = root.conversations.length
        root.scrollToTop()
      }
      onAccepted: {
        if (root.conversations[root.listIndex]) root.openThread(root.conversations[root.listIndex])
      }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          event.accepted = true
          clear()
          root.releaseEditor()
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
          event.accepted = true
          root.listIndex = Math.max(0, Math.min(root.conversations.length - 1,
            root.listIndex + (event.key === Qt.Key_Down ? 1 : -1)))
          root.scrollCursorIntoView()
        }
      }
    }
    PanelActionButton {
      iconText: "󰅖"
      tooltipText: strings.t("search.clear")
      visible: search.text.length > 0
      onClicked: { search.clear(); search.forceActiveFocus() }
    }
  }

  PanelSeparator {
    Layout.fillWidth: true
    foreground: root.foreground
  }

  Text {
    textFormat: Text.PlainText
    visible: root.loading && root.page === "inbox"
    Layout.fillWidth: true
    text: "Loading…"
    color: root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  Text {
    textFormat: Text.PlainText
    visible: root.copiedHint !== ""
    Layout.fillWidth: true
    text: root.copiedHint
    color: root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  Timer {
    id: copyHintTimer
    interval: 1800
    repeat: false
    onTriggered: root.copiedHint = ""
  }

  Flickable {
    id: threadFlick
    Layout.fillWidth: true
    Layout.fillHeight: true
    contentWidth: width
    contentHeight: bodyColumn.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    onContentYChanged: {
      if (root.page === "thread" && contentY < 48) root.loadOlder()
    }

    Column {
      id: bodyColumn
      width: threadFlick.width
      spacing: Style.space(6)

      Column {
        visible: root.page === "inbox"
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          visible: !root.loading && root.conversations.length === 0
          width: parent.width
          text: search.text.trim() ? strings.t("search.empty") : "No conversations yet. SMS needs to be enabled in KDE Connect on the phone."
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Repeater {
          id: convRepeater
          model: root.conversations
          CursorSurface {
            id: convRow
            required property var modelData
            required property int index
            width: parent.width
            hasCursor: root.cursorActive && root.page === "inbox" && root.listIndex === index
            foreground: root.foreground
            implicitHeight: convInner.implicitHeight + Style.spacing.rowPaddingX
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.listIndex = convRow.index }
              onClicked: root.openThread(convRow.modelData)
            }
            RowLayout {
              id: convInner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(8)
              Rectangle {
                Layout.preferredWidth: Style.space(34)
                Layout.preferredHeight: Style.space(34)
                color: Style.selectedFillFor(root.foreground, Commons.Color.accent)
                Text {
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: Model.initials(convRow.modelData)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  color: root.foreground
                }
                Rectangle {
                  visible: convRow.modelData.read === 0
                  anchors.right: parent.right
                  anchors.top: parent.top
                  width: Style.space(8)
                  radius: width / 2
                  height: width
                  color: root.foreground
                }
              }
              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(1)
                RowLayout {
                  Layout.fillWidth: true
                  Text {
                    textFormat: Text.PlainText
                    text: Model.conversationTitle(convRow.modelData)
                    font.bold: convRow.modelData.read === 0
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                  }
                  Text {
                    textFormat: Text.PlainText
                    text: Model.formatSmsTime(convRow.modelData.date)
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }
                Text {
                  textFormat: Text.PlainText
                  text: Model.previewText(convRow.modelData)
                  color: convRow.modelData.read === 0 ? root.foreground : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }
              }
            }
          }
        }
      }

      Column {
        visible: root.page === "compose"
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          visible: !root.loading && root.contactMatches.length === 0 && !Model.looksLikePhone(root.recipient)
          width: parent.width
          text: String(root.composeTo || "").trim() === ""
            ? "No contacts yet. Grant Contacts in KDE Connect, or type a number."
            : "No matching contacts. Type a number to send anyway."
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Repeater {
          id: contactRepeater
          model: root.contactMatches
          CursorSurface {
            id: contactRow
            required property var modelData
            required property int index
            width: parent.width
            hasCursor: root.cursorActive && root.page === "compose" && root.listIndex === index
            foreground: root.foreground
            implicitHeight: contactInner.implicitHeight + Style.spacing.rowPaddingX
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: { root.cursorActive = true; root.listIndex = contactRow.index }
              onClicked: root.pickContact(contactRow.modelData)
            }
            RowLayout {
              id: contactInner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(8)
              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(1)
                Text {
                  textFormat: Text.PlainText
                  text: Model.contactLabel(contactRow.modelData)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }
                Text {
                  textFormat: Text.PlainText
                  text: String((contactRow.modelData && contactRow.modelData.phone) || "")
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }
              }
            }
          }
        }
      }

      Column {
        visible: root.page === "thread"
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          visible: root.service && root.service.smsHasMore !== false
          width: parent.width
          text: root.loading ? "Loading older…" : "Scroll up for older messages"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          MouseArea {
            anchors.fill: parent
            enabled: !root.loading
            cursorShape: Qt.PointingHandCursor
            onClicked: root.loadOlder()
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: !root.loading && root.messages.length === 0
          width: parent.width
          text: "No messages in this thread."
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Repeater {
          id: msgRepeater
          model: root.service ? root.service.messages : []
          CursorSurface {
            id: msgRow
            required property var modelData
            required property int index
            readonly property bool mine: !!modelData.fromMe
            readonly property real maxBubble: width * 0.82
            readonly property var atts: Model.messageAttachments(modelData)
            readonly property var snips: Model.messageCopySnippets(modelData)
            width: parent.width
            hasCursor: root.cursorActive && root.page === "thread" && root.listIndex === index && !root.editorFocused && msgRow.snips.length > 0
            foreground: root.foreground
            implicitHeight: bubble.implicitHeight + Style.space(8)
            BorderSurface {
              id: bubble
              anchors.left: msgRow.mine ? undefined : parent.left
              anchors.right: msgRow.mine ? parent.right : undefined
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              width: Math.min(msgRow.maxBubble, Math.max(bodyText.visible ? bodyText.implicitWidth : 0, timeText.implicitWidth, attachCol.visible ? attachCol.implicitWidth : 0, snipCol.visible ? snipCol.implicitWidth : 0) + Style.space(20))
              implicitHeight: bubbleCol.implicitHeight + Style.space(16)
              radius: Style.cornerRadius
              color: msgRow.mine
                ? Style.selectedFillFor(root.foreground, Commons.Color.accent)
                : Style.normalFillFor(root.foreground, Commons.Color.accent)
              borderSpec: msgRow.mine
                ? Border.controlSpec("selected", root.foreground, Commons.Color.accent)
                : Border.controlSpec("normal", root.foreground, Commons.Color.accent)
              Column {
                id: bubbleCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.space(8)
                spacing: Style.space(4)
                Column {
                  id: attachCol
                  visible: msgRow.atts.length > 0
                  width: Math.min(msgRow.maxBubble - Style.space(20), Style.space(200))
                  spacing: Style.space(4)
                  Repeater {
                    model: msgRow.atts
                    Item {
                      required property var modelData
                      width: attachCol.width
                      implicitHeight: thumb.visible ? thumb.height : chip.implicitHeight
                      Image {
                        id: thumb
                        visible: modelData.kind === "image" && !!modelData.thumb
                        source: modelData.thumb || ""
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        width: parent.width
                        height: Math.min(Style.space(120), implicitHeight > 0 ? implicitHeight : Style.space(80))
                      }
                      BorderSurface {
                        id: chip
                        visible: !thumb.visible
                        width: parent.width
                        implicitHeight: chipLabel.implicitHeight + Style.space(10)
                        radius: Style.cornerRadius
                        color: Style.hoverFillFor(root.foreground, Commons.Color.accent)
                        borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)
                        Text {
                          id: chipLabel
                          anchors.left: parent.left
                          anchors.right: parent.right
                          anchors.verticalCenter: parent.verticalCenter
                          anchors.margins: Style.space(6)
                          textFormat: Text.PlainText
                          text: "󰈔  " + String((modelData && modelData.label) || "File")
                          color: root.foreground
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.caption
                          elide: Text.ElideMiddle
                        }
                      }
                    }
                  }
                }
                Text {
                  id: bodyText
                  visible: Model.messageText(msgRow.modelData) !== ""
                  width: Math.min(msgRow.maxBubble - Style.space(20), implicitWidth)
                  textFormat: Text.PlainText
                  text: Model.messageText(msgRow.modelData)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  wrapMode: Text.Wrap
                  horizontalAlignment: msgRow.mine ? Text.AlignRight : Text.AlignLeft
                }
                Column {
                  id: snipCol
                  visible: msgRow.snips.length > 0
                  width: Math.min(msgRow.maxBubble - Style.space(20), Style.space(200))
                  spacing: Style.space(4)
                  Repeater {
                    model: msgRow.snips
                    CopyChip {
                      required property var modelData
                      snippet: modelData
                      width: snipCol.width
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      onActivated: {
                        root.listIndex = msgRow.index
                        root.copySnippet(modelData)
                      }
                    }
                  }
                }
                Text {
                  id: timeText
                  width: parent.width
                  textFormat: Text.PlainText
                  text: Model.formatSmsTime(msgRow.modelData.date)
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: msgRow.mine ? Text.AlignRight : Text.AlignLeft
                }
              }
            }
          }
        }
      }
    }
  }

  PanelSeparator {
    visible: root.page === "compose" || root.page === "thread" || root.page === "inbox"
    Layout.fillWidth: true
    foreground: root.foreground
  }

  Row {
    id: inboxTools
    visible: root.page === "inbox"
    Layout.fillWidth: true
    spacing: Style.space(6)

    Button {
      id: newRow
      width: (inboxTools.width - inboxTools.spacing) / 2
      text: "New message"
      iconText: "󰍩"
      bordered: true
      foreground: root.foreground
      fontFamily: root.fontFamily
      hasCursor: root.cursorActive && root.page === "inbox" && root.listIndex === root.inboxToolStart
      onClicked: root.openCompose()
      onHovered: function(on) { if (on) { root.cursorActive = true; root.listIndex = root.inboxToolStart } }
    }

    Button {
      id: appRow
      width: (inboxTools.width - inboxTools.spacing) / 2
      text: "SMS app"
      iconText: "󰏌"
      bordered: true
      foreground: root.foreground
      fontFamily: root.fontFamily
      hasCursor: root.cursorActive && root.page === "inbox" && root.listIndex === root.inboxToolStart + 1
      onClicked: if (root.service) root.service.smsApp(root.deviceId)
      onHovered: function(on) { if (on) { root.cursorActive = true; root.listIndex = root.inboxToolStart + 1 } }
    }
  }

  Column {
    visible: root.page === "compose" || root.page === "thread"
    Layout.fillWidth: true
    spacing: Style.space(6)

    TextField {
      id: toField
      enabled: !root.sending
      maximumLength: 256
      visible: root.page === "compose"
      width: parent.width
      foreground: root.foreground
      placeholderText: "Name or number"
      text: root.composeTo
      onTextChanged: {
        if (text === root.composeTo) return
        root.composeTo = text
        if (root.composeName && text !== root.composeName) {
          root.composeName = ""
          root.composeNumber = ""
        }
        root.listIndex = 0
        root.saveDraft()
      }
      onAccepted: {
        if (!root.composeNumber && root.contactMatches.length > 0 && !Model.looksLikePhone(root.composeTo))
          root.pickContact(root.contactMatches[Math.max(0, root.listIndex)])
        else
          draftField.forceActiveFocus()
      }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          event.accepted = true
          root.openInbox()
        } else if (event.key === Qt.Key_Down) {
          event.accepted = true
          if (root.contactMatches.length > 0 && root.listIndex < root.contactMatches.length - 1)
            root.listIndex += 1
          else
            draftField.forceActiveFocus()
        } else if (event.key === Qt.Key_Up) {
          event.accepted = true
          root.listIndex = Math.max(0, root.listIndex - 1)
        }
      }
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: {
        if (root.page === "thread") {
          var addresses = (root.thread && root.thread.addresses) || []
          return addresses.length > 1 ? strings.t("sms.group").arg(addresses.join(", ")) : addresses.join("")
        }
        if (Model.looksLikePhone(root.recipient)) return strings.t("sms.to").arg(root.recipient)
        return strings.t("sms.choose")
      }
      visible: text !== ""
      elide: Text.ElideRight
      maximumLineCount: 2
      wrapMode: Text.Wrap
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    Text {
      visible: root.sending || (root.failedKey !== "" && root.failedKey === root.draftKey)
      width: parent.width
      textFormat: Text.PlainText
      text: strings.t(root.sending ? "sms.sending" : "sms.failed")
      wrapMode: Text.WordWrap
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    RowLayout {
      width: parent.width
      spacing: Style.space(6)
      ScrollView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(Style.space(38), Math.min(Style.space(112), draftField.implicitHeight))
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        clip: true
        background: Rectangle {
          color: "transparent"
          border.color: draftField.activeFocus || (root.page === "thread" && root.listIndex === root.messages.length)
            ? root.foreground : root.dim
        }
        TextArea {
          id: draftField
          color: root.foreground
          placeholderTextColor: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          padding: Style.space(9)
          background: null
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.Wrap
          readOnly: root.sending
          placeholderText: strings.t("sms.placeholder")
          text: root.draft
          onTextChanged: {
            if (text === root.draft) return
            if (text.length > 4096) {
              undo()
              return
            }
            root.draft = text
            root.saveDraft()
          }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
              event.accepted = true
              draftField.focus = false
              root.openInbox()
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              event.accepted = true
              if (event.modifiers & Qt.ShiftModifier) {
                if (!readOnly) insert(cursorPosition, "\n")
              } else if (!event.isAutoRepeat) root.sendDraft()
            } else if (event.key === Qt.Key_Up && lineCount === 1) {
              event.accepted = true
              if (root.page === "compose") toField.forceActiveFocus()
              else {
                draftField.focus = false
                root.listIndex = Math.max(0, root.messages.length - 1)
                root.releaseEditor()
              }
            }
          }
        }
      }
      PanelActionButton {
        iconText: "󰒊"
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: !!root.submission && !root.sending
        onClicked: root.sendDraft()
      }
    }
  }
}
