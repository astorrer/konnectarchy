const fs = require("fs")
const path = require("path")
const vm = require("vm")

const source = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8")
const sandbox = {}
vm.createContext(sandbox)
vm.runInContext(source, sandbox)

function assert(cond, message) {
  if (!cond) throw new Error(message)
}

assert(sandbox.parseStatus("").ok === false, "empty status fails")
assert(sandbox.parseStatus("{").ok === false, "bad json fails")

const status = sandbox.parseStatus(JSON.stringify({
  ok: true,
  installed: true,
  running: true,
  devices: [
    { id: "b", name: "Tablet", paired: true, reachable: false, battery: 40 },
    { id: "a", name: "Phone", paired: true, reachable: true, battery: 81, charging: true }
  ]
}))
assert(status.ok === true, "status ok")
assert(sandbox.primaryDevice(status.devices).id === "a", "primary is reachable paired")
assert(sandbox.batteryText(status.devices[1]) === "81% charging", "charging battery text")
assert(sandbox.deviceMeta(status.devices[1]).indexOf("81%") !== -1, "meta includes battery")
assert(sandbox.actionRows(status.devices[1]).some((row) => row.id === "ping"), "reachable paired has ping")
assert(sandbox.actionRows(status.devices[1]).some((row) => row.id === "messages"), "reachable paired has messages")
assert(sandbox.PLUGIN_VERSION.length > 0, "version string")
assert(sandbox.actionRows(status.devices[1])[0].id === "notifications", "notifications is the first action")
assert(sandbox.actionRows(status.devices[1])[0].kind === "inbox", "inbox kind")
assert(sandbox.actionsOfKind(sandbox.actionRows(status.devices[1]), "tool").length === 4, "four tools")
const pad = sandbox.actionRows({ paired: true, reachable: true, notificationCount: 1 })
assert(sandbox.moveActionIndex(pad, 0, 1, 0) === 1, "right notifications to messages")
assert(sandbox.moveActionIndex(pad, 1, -1, 0) === 0, "left messages to notifications")
assert(sandbox.moveActionIndex(pad, 1, 1, 0) === 1, "right from last inbox stays")
assert(sandbox.moveActionIndex(pad, 0, 0, 1) === 2, "down notifications to ping")
assert(sandbox.moveActionIndex(pad, 1, 0, 1) === 3, "down messages to ring")
assert(sandbox.moveActionIndex(pad, 2, 1, 0) === 3, "right ping to ring")
assert(sandbox.moveActionIndex(pad, 5, 0, 1) === 5, "stop at last tool")
assert(sandbox.moveActionIndex(pad, 2, 0, -1) === 0, "up ping to notifications")
assert(sandbox.moveActionIndex(pad, 0, 0, -1) === -1, "up from inbox leaves the pad")
assert(sandbox.actionRows(status.devices[1]).some((row) => row.id === "notifications"), "reachable paired has notifications")
assert(sandbox.actionRows({ paired: true, reachable: true, notificationCount: 3 }).some((row) => row.label.indexOf("3") !== -1), "notification count in label")
assert(sandbox.deviceMeta({ paired: true, reachable: true, battery: 80, notificationCount: 2 }).indexOf("2 notifications") !== -1, "device meta includes notification count")
assert(sandbox.notificationBadgeCount({ notificationCount: 1, smsNotificationCount: 1, hasSms: true }, true) === 0, "hidden sms is not a badge")
assert(sandbox.notificationBadgeCount({ notificationCount: 2, smsNotificationCount: 1, hasSms: true }, true) === 1, "other notifications still badge")
assert(sandbox.notificationBadgeCount({ notificationCount: 1, smsNotificationCount: 1, hasSms: true }, false) === 1, "shown sms still badges")
assert(sandbox.actionRows({ paired: true, reachable: true, notificationCount: 1, smsNotificationCount: 1, hasSms: true }, true)[0].label === "Notifications", "pad label drops a lone sms count")
assert(sandbox.notificationTitle({ title: "Door locked", appName: "Wyze" }) === "Door locked", "notification title")
assert(sandbox.notificationPreview({ text: "  hello\nthere " }) === "hello there", "notification preview")
assert(sandbox.notificationMeta({ appName: "Messages", canReply: true }) === "Messages · reply", "replyable meta")
assert(sandbox.isSmsNotification({ appName: "Messages" }) === true, "google messages is sms")
assert(sandbox.isSmsNotification({ appName: "Google Messages" }) === true, "google messages label is sms")
assert(sandbox.isSmsNotification({ appName: "Textra" }) === true, "textra is sms")
assert(sandbox.isSmsNotification({ appName: "WhatsApp" }) === false, "whatsapp is not sms")
assert(sandbox.isSmsNotification({ appName: "Signal" }) === false, "signal is not sms")
assert(sandbox.isSmsNotification({ appName: "Wyze" }) === false, "wyze is not sms")
assert(sandbox.visibleNotifications([{ appName: "Messages" }, { appName: "Wyze" }], true).length === 1, "hide sms leaves other apps")
assert(sandbox.visibleNotifications([{ appName: "Messages" }], false).length === 1, "show sms keeps messages")
assert(sandbox.actionRows({ pairRequestedByPeer: true }).some((row) => row.id === "accept"), "incoming pair can accept")
assert(sandbox.mediaState({ paired: true, reachable: true }) === null, "no media state without payload")
assert(sandbox.mediaState({ paired: true, reachable: true, media: { hasMedia: false, title: "" } }) === null, "no media rows when idle")
const playing = { paired: true, reachable: true, media: { hasMedia: true, title: "Song", artist: "Artist", album: "Album", isPlaying: true } }
const mediaRows = sandbox.actionRows(playing)
assert(mediaRows[0].kind === "media" && mediaRows[0].id === "media-previous", "media rows lead the pad")
assert(mediaRows[1].label === "Pause" && mediaRows[1].icon === "󰏤", "pause label while playing")
assert(sandbox.actionRows({ paired: true, reachable: true, media: { hasMedia: true, title: "Song", isPlaying: false } })[1].label === "Play", "play label while paused")
assert(sandbox.actionsOfKind(mediaRows, "media").length === 3, "three media controls")
assert(sandbox.kindColumns("media", 3) === 3, "media pads to three columns")
assert(sandbox.moveActionIndex(mediaRows, 0, 1, 0) === 1 && sandbox.moveActionIndex(mediaRows, 2, 1, 0) === 2, "media row navigation")
assert(sandbox.mediaMeta(playing.media) === "Artist · Album", "media meta joins artist and album")
assert(sandbox.mediaMeta({ title: "Song" }) === "", "media meta empty without artist")
assert(sandbox.typeIcon("tablet") === "󰓹", "tablet icon")
assert(sandbox.typeIcon("smartphone") === "󰄜", "phone icon")
assert(sandbox.looksLikePhone("801-555-0100") === true, "phone-like")
assert(sandbox.looksLikePhone("Ada") === false, "name is not a phone")
assert(sandbox.contactLabel({ name: "Ada", phone: "+1" }) === "Ada", "contact label prefers name")
assert(sandbox.filterContacts([{ name: "Gabby Storrer", phone: "+1-801", phones: ["+1-801"] }, { name: "Wyze", phone: "100" }], "gabb").length === 1, "filter contacts by name")
assert(sandbox.filterContacts([{ name: "Ada", phone: "555-0100", phones: ["555-0100"] }], "555").length === 1, "filter contacts by number")
assert(sandbox.phonesMatch("+18018658491", "801-865-8491") === true, "js phone match")
assert(sandbox.phonesMatch("64241", "+18018658491") === false, "short code is not a match")
assert(sandbox.findConversationForContact(
  [{ threadId: 9, addresses: ["+1-801-865-8491"] }],
  { name: "Gabby", phone: "8018658491", phones: ["8018658491", "+18018658491"] }
).threadId === 9, "compose finds the existing thread")
assert(sandbox.findConversationForContact(
  [{ threadId: 9, addresses: ["+1-801-865-8491"] }],
  { name: "Other", phone: "+15555550100", phones: ["+15555550100"] }
) === null, "unknown number has no thread")
assert(sandbox.findConversationForContact(
  [
    { threadId: 1, addresses: ["+18018658491", "+15555550100"] },
    { threadId: 2, addresses: ["801-865-8491"] }
  ],
  { name: "Gabby", phones: ["+18018658491"] }
).threadId === 2, "compose prefers a 1:1 thread over a group")
assert(sandbox.conversationTitle({ title: "Ada" }) === "Ada", "explicit title")
assert(sandbox.conversationTitle({ names: ["Ada", "Bob"] }) === "Ada, Bob", "names title")
assert(sandbox.conversationTitle({ addresses: ["+1", "+2"] }) === "+1, +2", "group title")
assert(sandbox.previewText({ body: "  hello\nthere " }) === "hello there", "preview squashes whitespace")
assert(sandbox.messageText({ body: "" }) === "", "empty message")
assert(sandbox.previewText({ body: "", attachments: [{ kind: "image", mime: "image/jpeg" }] }) === "Photo", "photo preview")
assert(sandbox.previewText({ body: "", attachments: [{ kind: "file", label: "a.pdf" }, { kind: "file", label: "b" }] }) === "2 attachments", "multi attachment preview")
assert(sandbox.previewText({ body: "", attachmentCount: 1 }) === "Attachment", "attachment placeholder")
assert(sandbox.formatSmsTime(Date.now()).indexOf("M") !== -1, "today uses am/pm")

function snippetValues(text) {
  return sandbox.copySnippets(text).map(function(item) { return item.kind + ":" + item.value })
}

assert(snippetValues("Your verification code is 123456").indexOf("code:123456") !== -1, "labeled 6-digit code")
assert(snippetValues("G-847291 is your Google verification code").indexOf("code:847291") !== -1, "google G- code")
assert(snippetValues("123456").indexOf("code:123456") !== -1, "whole message is a code")
assert(snippetValues("123 456").indexOf("code:123456") !== -1, "whole spaced code")
assert(snippetValues("Your code is 123-456").indexOf("code:123456") !== -1, "dashed code with cue")
assert(snippetValues("123456 is your Microsoft account verification code").indexOf("code:123456") !== -1, "code before cue")
assert(snippetValues("ENTER CODE: 998877").indexOf("code:998877") !== -1, "code label with colon")
assert(snippetValues("Your PIN is 4321").indexOf("code:4321") !== -1, "labeled pin")
assert(snippetValues("Your Airbnb code is HD3K8P").indexOf("code:HD3K8P") !== -1, "mixed alphanumeric code")
assert(snippetValues("Use 11223344 as your authentication code").indexOf("code:11223344") !== -1, "labeled 8-digit code")
assert(snippetValues("Hi mom, see you at 7").length === 0, "plain chat has no snippet")
assert(snippetValues("Order 123456 shipped").length === 0, "order number is not a code")
assert(snippetValues("Call +18015550100").length === 0, "phone number is not a code")
assert(snippetValues("Happy 2024").length === 0, "year is not a code")
assert(snippetValues("invoice 20240901").length === 0, "date is not a code")
assert(snippetValues("1234").length === 0, "bare 4-digit is not a code")
assert(snippetValues("javascript:alert(1)").length === 0, "javascript url is not a link")
assert(snippetValues("www.example.com/login").length === 0, "schemeless www is not a link")
assert(snippetValues("Meet at https://example.com/join.").indexOf("link:https://example.com/join") !== -1, "strips trailing period from url")
assert(snippetValues("reset at https://example.com/login").indexOf("link:https://example.com/login") !== -1, "http link copies, does not need a code")
assert(snippetValues("code 123456 https://ex.com/a").indexOf("code:123456") !== -1, "code plus link keeps the code")
assert(snippetValues("code 123456 https://ex.com/a").indexOf("link:https://ex.com/a") !== -1, "code plus link keeps the link")
assert(snippetValues("https://evil.example/login?code=123456").indexOf("code:123456") === -1, "digits inside a url are not a code")
assert(sandbox.copySnippets("https://evil.example/login?code=123456")[0].kind === "link", "url query becomes a copy-link")
assert(sandbox.copyLinkLabel("https://www.example.com/x") === "Copy example.com", "link label uses host")
assert(sandbox.primaryCopySnippet(sandbox.copySnippets("code 123456 https://ex.com")).value === "123456", "primary snippet prefers a code")
assert(sandbox.primaryCopySnippet(sandbox.copySnippets("https://ex.com")).kind === "link", "primary snippet falls back to link")
assert(sandbox.primaryCopySnippet([]) === null, "no snippets")
assert(sandbox.notificationCopySnippets({ title: "123456", text: "is your Google verification code" })[0].value === "123456", "notification title plus body")
assert(sandbox.messageCopySnippets({ body: "Your OTP is 246810" })[0].value === "246810", "message snippets read body")
assert(sandbox.copySnippets("Your code is 123456. Order 998877.")[0].value === "123456", "prefers the code nearest the cue")

const oldOk = { id: 1, body: "ok", fromMe: true, date: 10 }
const pendingOk = { id: -99, body: "ok", fromMe: true, date: 20, pending: true }
let merged = sandbox.mergeSmsMessages([oldOk, pendingOk], [oldOk])
assert(merged.some(function(m) { return m.pending }), "pending kept when only an older same body exists")
const echoOk = { id: 2, body: "ok", fromMe: true, date: 21 }
merged = sandbox.mergeSmsMessages([oldOk, pendingOk], [oldOk, echoOk])
assert(!merged.some(function(m) { return m.pending }), "pending drops when a new from-me echo arrives")
assert(merged.some(function(m) { return m.id === 2 }), "echo is kept")
merged = sandbox.mergeSmsMessages([pendingOk], [{ id: 5, body: "hi", fromMe: false, date: 5 }])
assert(merged.some(function(m) { return m.pending }), "pending kept without an echo")

const live = { id: "a", paired: true, reachable: true, battery: 0 }
const away = { id: "b", paired: true, reachable: false, battery: 90 }
assert(sandbox.deviceIndexFor([away, live], "a") === 1, "follow selected phone after sorting")
assert(sandbox.deviceIndexFor([live, away], "b") === 1, "preserve offline selection")
assert(sandbox.deviceIndexFor([away, live], "gone") === 1, "fall back to connected phone")
assert(sandbox.deviceIndexFor([], "gone") === 0, "empty list resets cursor")
assert(sandbox.hasBattery(live) && !sandbox.hasBattery(away), "only show live readings, including zero")
for (const battery of [-1, 101, null, "<img src='private'>"])
  assert(!sandbox.hasBattery({ ...live, battery }), "reject invalid battery label")
const diagnostics = sandbox.diagnostics({
  monitor: { monitorState: "live", latest: "private" }, running: true, installed: true,
  primary: { ...live, name: "<img src='private'>", hasSms: true, media: "private" },
  messages: ["private"], lastError: "private"
}, "test")
assert(diagnostics.monitor === "live" && diagnostics.connected && diagnostics.sms, "report available phone capabilities")
assert(!JSON.stringify(diagnostics).includes("private"), "omit names, content and raw errors")
const storagePad = sandbox.actionRows({ ...live, hasStorage: true })
assert(storagePad[6].id === "browse", "offer browsing when storage is exposed")
assert(sandbox.moveActionIndex(storagePad, 3, 0, 1) === 6, "navigate to second tool row")
assert(sandbox.moveActionIndex(storagePad, 6, 0, 1) === 6, "stop on browse")
assert(!sandbox.actionRows({ ...away, hasStorage: true }).some(row => row.id === "browse"), "no offline browse")
const inbox = [{title: "Alex Reed", addresses: ["+1 (555) 123-4567"], body:"Meet at seven"}, {title:"Ali", body:"Hi"}]
for (const query of ["alex", "555123", "123-4567", "SEVEN"])
  assert(sandbox.filterConversations(inbox,query)[0] === inbox[0], "find conversation by " + query)
assert(sandbox.filterConversations(inbox,"missing").length === 0, "no unrelated threads")
assert(sandbox.initials(inbox[0]) === "AR", "sender initials")
assert(sandbox.mediaTime(62200) === "1:02" && sandbox.mediaTime(3661000) === "1:01:01", "media clock")
assert(sandbox.nextPlayer({player:"Music",players:["Radio","Music"]}) === "Radio", "wrap to first player")
assert(!storagePad.some(row => row.id === "unpair"), "no destructive home action")
assert(sandbox.actionRows({...live, hasSms:true}).some(row => row.id === "compose"), "compose shortcut")
console.log("ok")
