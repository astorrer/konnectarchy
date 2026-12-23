import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Model.js" as Model

Column {
  id: root
  required property var service
  required property color foreground
  required property color dim
  property var peers: []
  property string status: ""
  property int cursor: 0
  property var pending: null
  spacing: Style.space(8)
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  onVisibleChanged: {
    pending = null
    peers = []
    if (visible) refresh()
  }

  function refresh(args) {
    if (process.running) return
    pending = null
    cursor = 0
    peers = []
    status = "tailnet.loading"
    process.action = args ? args[0] : ""
    process.command = service.helper(["tailnet"].concat(args || []))
    process.running = true
  }

  function moveCursor(delta) {
    pending = null
    cursor = Math.max(0, Math.min(peers.length - 1, cursor + delta))
  }

  function currentItem() { return rows.itemAt(cursor) }

  function choose(index) {
    var peer = peers[index]
    if (!peer || process.running) return
    cursor = index
    pending = peer
  }

  function confirm() {
    var peer = pending
    if (!peer || process.running) return
    refresh([peer.saved ? "remove" : "add", peer.id, peer.ip])
  }

  Process {
    id: process
    property string action: ""
    stdout: StdioCollector { id: output; waitForEnd: true }
    onExited: function(code) {
      if (!root.visible) return
      var result = Model.parseStatus(output.text)
      if (code || !result.ok || !Array.isArray(result.peers)) {
        root.status = result.error || "tailnet.unavailable"
        return
      }
      root.peers = result.peers
      if (action) {
        root.status = action === "add" ? "tailnet.added" : "tailnet.removed"
        return
      }
      root.status = result.limited ? "tailnet.limited" : (root.peers.length ? "" : "tailnet.empty")
    }
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: strings.t("tailnet.help")
    color: root.foreground
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
  Text {
    visible: root.status !== ""
    width: parent.width
    textFormat: Text.PlainText
    text: visible ? strings.t(root.status) : ""
    color: root.dim
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
  Repeater {
    id: rows
    model: root.peers
    Ui.CursorSurface {
      id: row
      required property int index
      required property var modelData
      width: parent.width
      implicitHeight: content.implicitHeight + Style.space(12)
      foreground: root.foreground
      hasCursor: root.cursor === index
      RowLayout {
        id: content
        anchors.centerIn: parent
        width: parent.width - Style.space(20)
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(2)
          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: row.modelData.name
            color: root.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }
          Text {
            textFormat: Text.PlainText
            text: row.modelData.ip + "  ·  " + strings.t(row.modelData.online ? "tailnet.online" : "tailnet.offline")
            color: root.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
        Text {
          textFormat: Text.PlainText
          text: strings.t(row.modelData.saved ? "tailnet.remove" : "tailnet.add")
          color: root.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: root.cursor = row.index
        onClicked: root.choose(row.index)
      }
    }
  }
}
