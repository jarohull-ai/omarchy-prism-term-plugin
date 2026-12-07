import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root

  readonly property string homeDir: String(Quickshell.env("HOME") || "").trim()
  readonly property string configDir: homeDir !== "" ? homeDir + "/.config/prism-term" : ""
  readonly property string configPath: configDir !== "" ? configDir + "/config.toml" : ""
  readonly property string themesDir: configDir !== "" ? configDir + "/themes" : ""
  readonly property string localBin: homeDir !== "" ? homeDir + "/.local/bin/prism-term" : "prism-term"

  property var config: Model.defaultConfig()
  property var customThemes: []
  readonly property var themes: Model.buildThemeList(customThemes, config.activeTheme)
  property var windows: []
  readonly property int windowCount: windows.length

  // Structured notice for live re-translation when Omarchy language switches.
  // code: "", "launched", "themeSaved", "viewSaved", "panelsSaved", "focused", "launchFailed"
  property string noticeCode: ""
  property string noticeArg: ""
  property bool noticeError: false

  property string _rawConfigText: ""
  property string _clientsBuf: ""
  property string _themesBuf: ""
  property var _pendingLaunchArgs: []

  function _clearNotice() {
    noticeCode = ""
    noticeArg = ""
    noticeError = false
  }

  function _setNotice(code, arg, isError) {
    noticeCode = String(code || "")
    noticeArg = Model.neutralizeMarkup(arg || "", 80)
    noticeError = isError === true
    noticeTimer.restart()
  }

  function refreshWindows() {
    if (clientsProc.running) return
    _clientsBuf = ""
    clientsProc.running = true
  }

  function refreshThemes() {
    if (themesDir === "" || themesProc.running) return
    _themesBuf = ""
    themesProc.running = true
  }

  function refreshAll() {
    configFile.reload()
    refreshThemes()
    refreshWindows()
  }

  function launchPrism(opts) {
    var options = opts || {}
    var args = []
    if (options.single === true) args.push("--single")
    if (options.theme && Model.isValidThemeSlug(options.theme)) {
      args.push("--theme")
      args.push(options.theme)
    }
    if (options.cwd) {
      var expanded = Model.expandHome(options.cwd, homeDir)
      if (expanded !== "") {
        args.push("--cwd")
        args.push(expanded)
      }
    }
    _pendingLaunchArgs = args
    launchProc.command = [localBin].concat(args)
    launchProc.running = true
    _setNotice("launched", options.theme || "", false)
    postActionRefresh.restart()
  }

  function focusWindow(address) {
    var addr = String(address || "")
    if (!Model.isValidHyprAddress(addr)) return
    focusProc.command = ["hyprctl", "dispatch", "focuswindow", "address:" + addr]
    focusProc.running = true
    _setNotice("focused", "", false)
    postActionRefresh.restart()
  }

  function focusOrLaunch(defaultCwd) {
    if (windows.length > 0) {
      focusWindow(windows[0].address)
    } else {
      launchPrism(defaultCwd ? { cwd: defaultCwd } : ({}))
    }
  }

  function setDefaultTheme(slug) {
    if (!Model.isValidThemeSlug(slug) || configPath === "") return
    var updated = Model.updateConfigKey(_rawConfigText, "active_theme", slug)
    if (updated === null) return
    _rawConfigText = updated
    config = Model.parseConfigToml(updated)
    configFile.setText(updated)
    _setNotice("themeSaved", slug, false)
  }

  function setDefaultView(mode) {
    if (!Model.isValidViewMode(mode) || configPath === "") return
    var updated = Model.updateConfigKey(_rawConfigText, "default_view", mode)
    if (updated === null) return
    _rawConfigText = updated
    config = Model.parseConfigToml(updated)
    configFile.setText(updated)
    _setNotice("viewSaved", mode, false)
  }

  function setStartupPanels(count) {
    var n = Math.max(1, Math.min(6, Math.round(Number(count) || 3)))
    if (configPath === "") return
    var updated = Model.updateConfigKey(_rawConfigText, "startup_panels", n)
    if (updated === null) return
    _rawConfigText = updated
    config = Model.parseConfigToml(updated)
    configFile.setText(updated)
    _setNotice("panelsSaved", String(n), false)
  }

  FileView {
    id: configFile
    path: root.configPath
    watchChanges: true
    printErrors: false
    blockLoading: false
    onFileChanged: reload()
    onLoaded: {
      var raw = String(text() || "")
      root._rawConfigText = raw
      root.config = Model.parseConfigToml(raw)
    }
    onLoadFailed: {
      root._rawConfigText = ""
      root.config = Model.defaultConfig()
    }
  }

  Process {
    id: clientsProc
    command: ["hyprctl", "clients", "-j"]
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        if (root._clientsBuf.length < Model.MAX_CLIENTS_BYTES) {
          root._clientsBuf += line + "\n"
        }
      }
    }
    onExited: function(code) {
      if (code === 0) {
        root.windows = Model.parseHyprlandClients(root._clientsBuf)
      }
      root._clientsBuf = ""
    }
  }

  Process {
    id: themesProc
    command: ["ls", "-1", root.themesDir]
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        if (root._themesBuf.length < 8192) {
          root._themesBuf += line + "\n"
        }
      }
    }
    onExited: function(code) {
      root.customThemes = code === 0 ? Model.parseCustomThemeListing(root._themesBuf) : []
      root._themesBuf = ""
    }
  }

  Process {
    id: launchProc
    command: [root.localBin]
    onExited: function(code) {
      if (code !== 0 && !launchFallbackProc.running) {
        launchFallbackProc.command = ["prism-term"].concat(root._pendingLaunchArgs)
        launchFallbackProc.running = true
      }
    }
  }

  Process {
    id: launchFallbackProc
    command: ["prism-term"]
    onExited: function(code) {
      if (code !== 0) root._setNotice("launchFailed", "", true)
    }
  }

  Process {
    id: focusProc
    command: ["hyprctl", "dispatch", "focuswindow", "class:prism-term"]
  }

  Timer {
    id: pollTimer
    interval: 3500
    running: true
    repeat: true
    onTriggered: root.refreshWindows()
  }

  Timer {
    id: postActionRefresh
    interval: 750
    repeat: false
    onTriggered: root.refreshWindows()
  }

  Timer {
    id: noticeTimer
    interval: 4500
    repeat: false
    onTriggered: root._clearNotice()
  }

  Component.onCompleted: {
    refreshAll()
  }
}
