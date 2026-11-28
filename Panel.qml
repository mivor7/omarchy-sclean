import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.mivor7.sclean"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null

  readonly property string scriptPath: {
    var url = String(Qt.resolvedUrl("sclean"))
    return url.indexOf("file://") === 0 ? url.slice(7) : url
  }
  // User-space default categories. Root tasks stay in the terminal UI.
  readonly property string userCategories: "mise-cache,desktop-cache,app-cache,browser-cache,gpu-cache,dev-caches,flatpak,flatpak-data,flatpak-cache,temp-files,user-cache,thumbnails,trash,broken-symlinks,crash-reports,recent-files"

  property double reclaimableBytes: -1
  property string reclaimableLabel: ""
  property string diskLine: ""
  property string memoryLine: ""
  property string message: ""
  property string previewText: ""
  property bool busy: false
  property bool cleanArmed: false
  property double lastStatusMs: 0

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function open() {
    root.controller.show()
    root.refreshIfStale()
  }

  function formatBytes(n) {
    var value = Math.max(0, Number(n) || 0)
    var units = ["B", "KB", "MB", "GB", "TB"]
    var index = 0
    while (value >= 1024 && index < units.length - 1) {
      value /= 1024
      index++
    }
    return Commons.I18n.formatNumber(value, index === 0 ? 0 : 1) + " " + units[index]
  }

  function parsePayload(text) {
    var raw = String(text || "")
    var start = raw.indexOf("{")
    var end = raw.lastIndexOf("}")
    if (start < 0 || end <= start) return null
    try {
      return JSON.parse(raw.slice(start, end + 1))
    } catch (e) {
      return null
    }
  }

  function clip(text) {
    var value = String(text || "").replace(/\s+/g, " ").trim()
    return value.length > 90 ? value.slice(0, 89) + "…" : value
  }

  function disarm() {
    root.cleanArmed = false
  }

  function refreshIfStale() {
    if (root.busy) return
    if (root.lastStatusMs !== 0 && Date.now() - root.lastStatusMs < 600000) return
    root.runStatus()
  }

  function runStatus() {
    if (root.busy) return
    root.disarm()
    root.busy = true
    root.message = strings.t("scanning")
    statusProc.collected = ""
    statusProc.command = ["python3", "-B", root.scriptPath, "--status", "--json"]
    statusProc.running = true
  }

  function runPreview() {
    if (root.busy) return
    root.disarm()
    root.busy = true
    root.message = strings.t("working")
    previewProc.collected = ""
    previewProc.command = ["python3", "-B", root.scriptPath, "--dry-run", "--no-sudo", "--only", root.userCategories, "--json"]
    previewProc.running = true
  }

  function runClean() {
    if (root.busy) return
    root.busy = true
    root.message = strings.t("working")
    cleanProc.collected = ""
    cleanProc.command = ["python3", "-B", root.scriptPath, "-y", "--no-sudo", "--only", root.userCategories, "--json"]
    cleanProc.running = true
  }

  function openFullCleanup() {
    if (root.busy) return
    root.disarm()
    root.close()
    Quickshell.execDetached([
      "omarchy-launch-or-focus-tui",
      "--app-id=io.github.mivor7.sclean",
      "python3",
      root.scriptPath
    ])
  }

  function applyStatus(exitCode, text) {
    root.busy = false
    var payload = root.parsePayload(text)
    if (exitCode !== 0 || !payload) {
      root.message = strings.t("failed")
      return
    }
    root.lastStatusMs = Date.now()
    var disk = payload.disk || {}
    var memory = payload.memory || {}
    root.reclaimableBytes = Math.max(0, Number(payload.reclaimable_kb) || 0) * 1024
    root.reclaimableLabel = root.formatBytes(root.reclaimableBytes)
    root.diskLine = strings.t("disk")
      .arg(Commons.I18n.formatNumber(Number(disk.pct) || 0, 0))
      .arg(root.formatBytes(disk.free))
    root.memoryLine = strings.t("memory")
      .arg(Commons.I18n.formatNumber(Number(memory.pct) || 0, 0))
      .arg(root.formatBytes(memory.avail))
    root.message = strings.t("junk").arg(root.reclaimableLabel)
  }

  function applyPreview(exitCode, text) {
    root.busy = false
    var payload = root.parsePayload(text)
    if (exitCode !== 0 || !payload) {
      root.message = strings.t("failed")
      return
    }
    var rows = []
    var results = payload.results || {}
    for (var key in results) {
      var row = results[key]
      var kb = row ? Number(row.freed_kb) || 0 : 0
      if (kb > 0) rows.push({ kb: kb, detail: row.detail || key })
    }
    rows.sort(function(a, b) { return b.kb - a.kb })
    var lines = []
    for (var i = 0; i < rows.length && i < 6; i++)
      lines.push(root.clip(rows[i].detail))
    root.previewText = lines.join("\n")
    var total = Math.max(0, Number(payload.freed_kb) || 0) * 1024
    root.message = total > 0
      ? strings.t("junk").arg(root.formatBytes(total))
      : strings.t("previewEmpty")
  }

  function applyClean(exitCode, text) {
    root.busy = false
    root.disarm()
    var payload = root.parsePayload(text)
    if (exitCode !== 0 || !payload) {
      root.message = strings.t("failed")
      return
    }
    var freed = Math.max(0, Number(payload.freed_kb) || 0) * 1024
    root.previewText = ""
    root.message = freed > 0 ? strings.t("freed").arg(root.formatBytes(freed)) : strings.t("nothing")
    root.lastStatusMs = 0
  }

  Timer {
    interval: 8000
    running: true
    repeat: false
    onTriggered: root.runStatus()
  }

  onOpenedChanged: {
    if (!root.opened) root.disarm()
  }

  Process {
    id: statusProc
    property string collected: ""
    command: ["python3", "-B", "--version"]
    stdout: SplitParser {
      onRead: function(data) { statusProc.collected += data + "\n" }
    }
    onExited: function(exitCode) {
      root.applyStatus(exitCode, statusProc.collected)
    }
  }

  Process {
    id: previewProc
    property string collected: ""
    command: ["python3", "-B", "--version"]
    stdout: SplitParser {
      onRead: function(data) { previewProc.collected += data + "\n" }
    }
    onExited: function(exitCode) {
      root.applyPreview(exitCode, previewProc.collected)
    }
  }

  Process {
    id: cleanProc
    property string collected: ""
    command: ["python3", "-B", "--version"]
    stdout: SplitParser {
      onRead: function(data) { cleanProc.collected += data + "\n" }
    }
    onExited: function(exitCode) {
      root.applyClean(exitCode, cleanProc.collected)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(300))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: content
        width: parent.width
        spacing: Style.space(8)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("title")
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        Text {
          width: parent.width
          visible: root.diskLine !== ""
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.diskLine
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          width: parent.width
          visible: root.memoryLine !== ""
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.memoryLine
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.message !== "" ? root.message : strings.t("junkUnknown")
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          width: parent.width
          visible: root.previewText !== ""
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.previewText
          color: root.barForeground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: strings.t("fullHint")
          color: root.barForeground
          opacity: 0.72
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
        }

        Button {
          width: parent.width
          enabled: !root.busy
          bordered: true
          text: strings.t("refresh")
          foreground: root.barForeground
          onClicked: root.runStatus()
        }

        Button {
          width: parent.width
          enabled: !root.busy
          bordered: true
          text: strings.t("preview")
          foreground: root.barForeground
          onClicked: root.runPreview()
        }

        Button {
          width: parent.width
          enabled: !root.busy
          bordered: true
          text: root.cleanArmed ? strings.t("cleanConfirm") : strings.t("clean")
          foreground: root.barForeground
          onClicked: {
            if (!root.cleanArmed) {
              root.cleanArmed = true
              root.message = strings.t("cleanHint")
              return
            }
            root.cleanArmed = false
            root.runClean()
          }
        }

        Button {
          width: parent.width
          enabled: !root.busy
          bordered: true
          text: strings.t("openTui")
          foreground: root.barForeground
          onClicked: root.openFullCleanup()
        }
      }
    }
  }
}
