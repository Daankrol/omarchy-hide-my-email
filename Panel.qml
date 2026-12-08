import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// iCloud Hide My Email in the bar. Left click opens a panel: type what the
// address is for and press Enter to make a new one, which lands on the
// clipboard; the same text filters the addresses you already have, and
// Up/Down + Enter (or a click) copies one of those instead. Right click makes
// a new address straight away, labelled "Omarchy". The work is done by
// bin/hme, which keeps the iCloud session; signing in runs it in a terminal.
//
//   omarchy-shell shell toggle daankrol.hidemyemail
//   omarchy-shell shell call daankrol.hidemyemail create "label"
Panel {
  id: root
  moduleName: "daankrol.hidemyemail"
  ipcTarget: "daankrol.hidemyemail"
  manageIpc: false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string hmeBin: {
    var url = String(Qt.resolvedUrl("bin/hme"))
    if (url.indexOf("file://") === 0) url = url.slice(7)
    try { url = decodeURIComponent(url) } catch (e) {}
    return url
  }

  // "unknown" until the first answer, then "ok", "login" or "error".
  property string status: "unknown"
  property string account: ""
  property string errorText: ""
  property var aliases: []
  property bool loading: false
  property bool creating: false
  property string query: ""
  property int selectedIndex: -1
  // The address just made or copied, shown at the top until the next one.
  property var lastAlias: null
  property bool lastWasNew: false
  // A create that timed out may still have made an address. Until the list
  // has been fetched again, no new create starts, so a retry can't make a
  // second one by accident, and the notice asks to look at the list first.
  property bool createUncertain: false
  property string notice: ""
  // Set when a watchdog has stopped a call, so its partial output is ignored.
  property bool listAbandoned: false
  property bool createAbandoned: false
  property bool recheckPending: false
  // Second line of defence behind bin/hme's own 45 s deadline: the first run
  // also installs pyicloud through uv, which counts against this one.
  readonly property int watchdogMs: 90000

  readonly property var matches: Model.filterAliases(aliases, query, 7)
  readonly property bool busy: loading || creating

  // One look at startup, so the icon shows whether a sign-in is needed.
  Component.onCompleted: refresh()

  function open() {
    root.controller.show()
    root.query = ""
    root.selectedIndex = -1
    if (field) field.text = ""
    if (!root.createUncertain) root.notice = ""
    root.refresh()
  }
  function toggle() { root.opened ? root.close() : root.open() }

  function refresh() {
    if (listProc.running) return
    root.listAbandoned = false
    root.loading = true
    listProc.running = true
  }

  function create(label) {
    if (createProc.running || root.createUncertain) return
    var clean = Model.cleanLabel(label)
    root.createAbandoned = false
    root.creating = true
    root.errorText = ""
    root.notice = ""
    createProc.command = [root.hmeBin, "new", clean || strings.t("defaultLabel"), "--copy"]
    createProc.running = true
  }

  function copy(alias) {
    if (!alias || !Model.isEmail(alias.email)) return
    Quickshell.execDetached(["wl-copy", "--", alias.email])
    root.lastAlias = alias
    root.lastWasNew = false
    root.close()
    notify(strings.t("copied"), alias.email)
  }

  function notify(headline, body) {
    Quickshell.execDetached(["omarchy-notification-send", "-g", "\u{F01F1}", "-t", "4000", headline, body])
  }

  function login() {
    root.close()
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "'" + root.hmeBin.replace(/'/g, "'\\''") + "' login --no-wait"])
    loginPoll.tries = 0
    loginPoll.restart()
  }

  function activate() {
    if (root.selectedIndex >= 0 && root.selectedIndex < root.matches.length) copy(root.matches[root.selectedIndex])
    else if (root.status === "login") login()
    else if (root.status === "ok") create(root.query)
  }

  function moveSelection(delta) {
    var n = root.matches.length
    if (n === 0) { root.selectedIndex = -1; return }
    var next = root.selectedIndex + delta
    root.selectedIndex = next < -1 ? n - 1 : (next >= n ? -1 : next)
  }

  // The list is fetched again before another create is allowed; the
  // uncertainty ends when that fetch ends, whichever way it goes.
  function createTimedOut() {
    root.creating = false
    root.createUncertain = true
    root.notice = strings.t("notice.createTimeout")
    // A fetch already under way may have started before the create reached
    // iCloud, so it can't settle the question: fetch once more after it.
    if (listProc.running) root.recheckPending = true
    else root.refresh()
  }

  function listFinished() {
    root.loading = false
    if (root.recheckPending) {
      root.recheckPending = false
      Qt.callLater(root.refresh)
      return
    }
    root.createUncertain = false
  }

  function handleResult(text, onOk) {
    var parsed = Model.parseResult(text)
    if (parsed.timeout) {
      root.errorText = strings.t("error.timeout")
      return parsed
    }
    if (parsed.state === "login") {
      root.status = "login"
      root.errorText = ""
    } else if (parsed.state === "ok") {
      root.status = "ok"
      root.errorText = ""
      onOk(parsed)
    } else {
      if (root.status === "unknown") root.status = "error"
      root.errorText = parsed.error || strings.t("error.generic")
    }
    return parsed
  }

  Process {
    id: listProc
    command: [root.hmeBin, "list"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.listAbandoned) return
        root.handleResult(text, function(parsed) {
          root.account = parsed.account
          root.aliases = parsed.aliases
        })
      }
    }
    onExited: if (!root.listAbandoned) root.listFinished()
  }

  Timer {
    id: listWatchdog
    interval: root.watchdogMs
    running: listProc.running
    onTriggered: {
      root.listAbandoned = true
      listProc.running = false
      root.errorText = strings.t("error.timeout")
      root.listFinished()
    }
  }

  // Whatever happens to the fetches, the panel never stays locked.
  Timer {
    interval: root.watchdogMs * 2
    running: root.createUncertain
    onTriggered: { root.recheckPending = false; root.createUncertain = false }
  }

  Process {
    id: createProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.createAbandoned) return
        var parsed = root.handleResult(text, function(parsed) {
          if (!parsed.alias) return
          root.lastAlias = parsed.alias
          root.lastWasNew = true
          root.aliases = [parsed.alias].concat(root.aliases)
          root.query = ""
          if (field) field.text = ""
          root.notify(strings.t(parsed.alias.copied ? "createdCopied" : "created"), parsed.alias.email)
        })
        if (parsed.timeout) root.createTimedOut()
      }
    }
    onExited: if (!root.createAbandoned) root.creating = false
  }

  Timer {
    id: createWatchdog
    interval: root.watchdogMs
    running: createProc.running
    onTriggered: {
      root.createAbandoned = true
      createProc.running = false
      root.createTimedOut()
    }
  }

  // After the sign-in terminal opens, look every few seconds whether it
  // worked, so the bar icon stops asking without a click.
  Timer {
    id: loginPoll
    property int tries: 0
    interval: 6000
    repeat: true
    onTriggered: {
      tries++
      if (root.status === "ok" || tries > 30) { stop(); return }
      root.refresh()
    }
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function create(label: string): void { root.create(label) }
    function state(): string {
      return JSON.stringify({ opened: root.opened, status: root.status, aliases: root.aliases.length, loading: root.loading, creating: root.creating, uncertain: root.createUncertain, notice: root.notice !== "", error: root.errorText })
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.creating ? "\u{F186F}" : "\u{F01F1}"
    active: root.status === "login"
    tooltipText: root.status === "login" ? strings.t("tooltip.login") : strings.t("tooltip")
    onPressed: function(b) {
      if (b === Qt.RightButton) {
        if (root.status === "login") root.login()
        else root.create("")
      } else root.toggle()
    }
  }

  property alias field: field

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: field
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(10)

      // ---- Title and account
      Item {
        width: parent.width
        height: title.implicitHeight

        Text {
          id: title
          anchors.left: parent.left
          textFormat: Text.PlainText
          text: "Hide My Email"
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
        Text {
          anchors.right: parent.right
          anchors.baseline: title.baseline
          width: Math.min(implicitWidth, parent.width - title.implicitWidth - Style.space(12))
          elide: Text.ElideMiddle
          textFormat: Text.PlainText
          text: root.busy ? strings.t(root.creating ? "creating" : "loading") : root.account
          color: Qt.darker(Commons.Color.popups.text, 1.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      // ---- Signed out
      Column {
        visible: root.status === "login"
        width: parent.width
        spacing: Style.space(10)

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: strings.t("login.body")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
        Button {
          bordered: true
          text: strings.t("login.button")
          onClicked: root.login()
        }
      }

      // ---- Input: filters existing addresses, Enter makes a new one
      TextField {
        id: field
        visible: root.status !== "login"
        width: parent.width
        enabled: !root.creating && !root.createUncertain
        placeholderText: strings.t("placeholder")
        onTextChanged: { root.query = text; root.selectedIndex = -1 }
        Keys.onUpPressed: root.moveSelection(-1)
        Keys.onDownPressed: root.moveSelection(1)
        Keys.onEscapePressed: root.close()
        Keys.onTabPressed: function(event) { root.switchPanel(1); event.accepted = true }
        Keys.onBacktabPressed: function(event) { root.switchPanel(-1); event.accepted = true }
        onAccepted: root.activate()
      }

      Text {
        visible: root.status === "ok" || root.status === "unknown"
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.createUncertain
          ? strings.t("hint.checking")
          : root.selectedIndex >= 0
          ? strings.t("hint.copy")
          : strings.t("hint.create").arg(Model.cleanLabel(root.query) || strings.t("defaultLabel"))
        color: Qt.darker(Commons.Color.popups.text, 1.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        visible: root.notice !== ""
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.notice
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        visible: root.errorText !== "" && root.notice === ""
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.errorText
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      // ---- The address just made
      AliasRow {
        visible: root.lastAlias !== null && root.lastWasNew && root.query === ""
        width: parent.width
        alias: root.lastAlias
        badge: strings.t("badge.new")
        emphasized: true
        onTriggered: root.copy(root.lastAlias)
      }

      // ---- Existing addresses
      PanelSectionHeader {
        visible: root.status === "ok" && root.matches.length > 0
        width: parent.width
        text: root.query === ""
          ? strings.t("section.recent")
          : strings.tn("section.matches", root.matches.length).arg(Commons.I18n.formatNumber(root.matches.length))
        foreground: Commons.Color.popups.text
      }

      Repeater {
        model: root.status === "ok" ? root.matches : []
        AliasRow {
          required property var modelData
          required property int index
          width: column.width
          alias: modelData
          highlighted: index === root.selectedIndex
          onTriggered: root.copy(modelData)
        }
      }

      Text {
        visible: root.status === "ok" && root.query !== "" && root.matches.length === 0
        width: parent.width
        textFormat: Text.PlainText
        text: strings.t("noMatches")
        color: Qt.darker(Commons.Color.popups.text, 1.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
}
