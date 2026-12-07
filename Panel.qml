import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "jarohull.prism-term"
  ipcTarget: "jarohull.prism-term"
  manageIpc: false
  property string fixedEdge: "center"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.48)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  // User settings declared in manifest.json.
  readonly property bool showCount: setting("showCount", true) === true
  readonly property bool showThemeChip: setting("showThemeChip", false) === true
  readonly property string workDir: String(setting("workDir", "~/Work") || "~/Work")

  property bool cursorActive: false
  property int cursorIndex: 0
  property bool centredOnBar: false

  readonly property var cfg: service.config
  readonly property int windowCount: service.windowCount
  readonly property bool hasWindows: windowCount > 0
  readonly property string activeViewLabel: strings.t("view." + cfg.defaultView, cfg.defaultView)

  readonly property color prismBarColor: hasWindows ? accent : Qt.darker(barForeground, 1.4)
  readonly property color prismPanelColor: hasWindows ? accent : foreground

  readonly property string barLabelText: {
    if (vertical) {
      return (showCount && windowCount > 0) ? fmtNum(windowCount, 0) : ""
    }
    return Model.barLabel(windowCount, cfg.activeTheme, {
      showCount: showCount,
      showThemeChip: showThemeChip
    }, fmtNum)
  }

  readonly property string barTooltipText: Model.tooltipSummary(
    windowCount,
    cfg.activeTheme,
    cfg.defaultView,
    function(k) { return strings.t(k) },
    fmtNum
  )

  readonly property var actionStops: ["newWindow", "launchDefault", "launchSingle", "launchWork"]
  readonly property string focusedAction: cursorActive && actionStops.length > 0
    ? actionStops[Math.max(0, Math.min(cursorIndex, actionStops.length - 1))]
    : ""

  readonly property string liveNoticeText: {
    var c = service.noticeCode
    if (c === "") return ""
    if (c === "launched") {
      return service.noticeArg !== ""
        ? strings.t("notice.launchedTheme").arg(service.noticeArg)
        : strings.t("notice.launched")
    }
    if (c === "themeSaved") return strings.t("notice.themeSaved").arg(service.noticeArg)
    if (c === "viewSaved") return strings.t("notice.viewSaved").arg(strings.t("view." + service.noticeArg, service.noticeArg))
    if (c === "panelsSaved") {
      var n = Number(service.noticeArg) || 1
      return strings.tn("notice.panelsSaved", n).arg(fmtNum(n, 0))
    }
    if (c === "focused") return strings.t("notice.focused")
    return strings.t("notice.launchFailed")
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function fmtNum(value, decimals) {
    var d = decimals !== undefined ? decimals : 0
    return Commons.I18n.formatNumber(Number(value || 0), d)
  }

  function inMiddleOfBar() {
    var window = root.QsWindow.window
    if (!window) return false
    var at = root.mapToItem(null, root.width / 2, root.height / 2)
    var span = root.vertical ? window.height : window.width
    var middle = root.vertical ? at.y : at.x
    return span > 0 && middle > span / 3 && middle < span * 2 / 3
  }

  function openPanel() {
    centredOnBar = inMiddleOfBar()
    root.open()
    if (centredOnBar) Qt.callLater(function() {
      if (root.opened && root.bar && typeof root.bar.setCenterHoverRevealSuppressed === "function")
        root.bar.setCenterHoverRevealSuppressed(true)
    })
  }

  function togglePanel() {
    if (root.opened) root.close()
    else root.openPanel()
  }

  function moveCursor(dy) {
    if (actionStops.length === 0) return
    cursorIndex = (cursorIndex + dy + actionStops.length) % actionStops.length
  }

  function activateCursor() {
    var id = focusedAction
    if (id === "newWindow" || id === "launchDefault") service.launchPrism({})
    else if (id === "launchSingle") service.launchPrism({ single: true })
    else if (id === "launchWork") service.launchPrism({ cwd: root.workDir })
  }

  onOpenedChanged: {
    if (!opened && centredOnBar && bar && typeof bar.setCenterHoverRevealSuppressed === "function") {
      bar.setCenterHoverRevealSuppressed(false)
    } else if (opened) {
      cursorActive = false
      cursorIndex = 0
      panelFlick.contentY = 0
      service.refreshAll()
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Service {
    id: service
  }

  property alias prismService: service

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.openPanel() }
    function close(): void { root.close() }
    function show(): void { root.openPanel() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function launch(): string { service.launchPrism({}); return "ok" }
    function launchSingle(): string { service.launchPrism({ single: true }); return "ok" }
    function focusOrLaunch(): string { service.focusOrLaunch(root.workDir); return "ok" }
    function status(): string {
      return JSON.stringify({
        windowCount: root.windowCount,
        activeTheme: root.cfg.activeTheme,
        defaultView: root.cfg.defaultView,
        startupPanels: root.cfg.startupPanels,
        themesCount: service.themes.length
      })
    }
  }

  // ---- Geometric PRISM Crystal Icon ----------------------------------------
  component PrismCrystal: Item {
    property real iconSize: Style.space(13)
    property color tint: root.prismBarColor
    property bool activeGlow: root.hasWindows

    implicitWidth: iconSize
    implicitHeight: iconSize

    Rectangle {
      anchors.centerIn: parent
      width: Math.round(parent.iconSize * 0.72)
      height: Math.round(parent.iconSize * 0.72)
      rotation: 45
      radius: Math.max(1, Style.space(2))
      color: Qt.rgba(parent.tint.r, parent.tint.g, parent.tint.b, parent.activeGlow ? 0.24 : 0.08)
      border.width: Math.max(1, Math.round(parent.iconSize * 0.11))
      border.color: parent.tint
      Behavior on border.color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    }

    Rectangle {
      anchors.centerIn: parent
      width: Math.max(3, Math.round(parent.iconSize * 0.28))
      height: Math.max(3, Math.round(parent.iconSize * 0.28))
      rotation: 45
      color: parent.tint
      opacity: parent.activeGlow ? 1.0 : 0.45
      Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    }
  }

  // ---- Bar Widget -----------------------------------------------------------
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    tooltipText: root.barTooltipText

    fixedWidth: root.vertical
      ? -1
      : Math.max(Style.bar.iconSlot, barContentRow.implicitWidth + Style.space(14))
    fixedHeight: root.vertical
      ? Math.max(Style.bar.iconSlot, barContentCol.implicitHeight + Style.space(10))
      : -1

    Row {
      id: barContentRow
      visible: !root.vertical
      anchors.centerIn: parent
      spacing: Style.space(6)
      scale: button.pressScale

      PrismCrystal {
        anchors.verticalCenter: parent.verticalCenter
        iconSize: Style.space(14)
        tint: root.prismBarColor
        activeGlow: root.hasWindows
      }

      PlainText {
        visible: root.barLabelText !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: root.barLabelText
        color: root.hasWindows ? root.barForeground : Qt.darker(root.barForeground, 1.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: root.hasWindows
        renderType: Text.NativeRendering
      }
    }

    Column {
      id: barContentCol
      visible: root.vertical
      anchors.centerIn: parent
      spacing: Style.space(3)
      scale: button.pressScale

      PrismCrystal {
        anchors.horizontalCenter: parent.horizontalCenter
        iconSize: Style.space(13)
        tint: root.prismBarColor
        activeGlow: root.hasWindows
      }

      PlainText {
        visible: root.barLabelText !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.barLabelText
        color: root.hasWindows ? root.barForeground : Qt.darker(root.barForeground, 1.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        renderType: Text.NativeRendering
      }
    }

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) service.launchPrism({})
      else if (buttonCode === Qt.MiddleButton) service.focusOrLaunch(root.workDir)
      else root.togglePanel()
    }
  }

  // ---- Slide-Out KeyboardPanel ---------------------------------------------
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    centerOnBar: root.centredOnBar
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(410))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(760))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        var step = dy !== 0 ? dy : dx
        if (step === 0) return
        if (!root.cursorActive) {
          root.cursorActive = true
          return
        }
        root.moveCursor(step > 0 ? 1 : -1)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(10)

          // ---- Hero Header ----
          PanelHero {
            width: parent.width
            title: strings.t("panel.title")
            meta: root.hasWindows
              ? strings.tn("panel.meta.running", root.windowCount)
                  .arg(root.fmtNum(root.windowCount, 0))
                  .arg(root.activeViewLabel)
              : strings.t("panel.meta.idle").arg(root.activeViewLabel)
            foreground: root.foreground
            fontFamily: root.fontFamily

            iconComponent: Component {
              PrismCrystal {
                iconSize: Style.space(26)
                tint: root.prismPanelColor
                activeGlow: root.hasWindows
              }
            }

            trailingControl: Component {
              Button {
                text: Model.neutralizeMarkup(strings.t("panel.newWindow"), 32)
                tooltipText: Model.neutralizeMarkup(strings.t("panel.newWindowHint"), 96)
                bordered: true
                selected: true
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                hasCursor: root.focusedAction === "newWindow"
                onClicked: service.launchPrism({})
              }
            }
          }

          // ---- Notice Banner ----
          BorderSurface {
            visible: root.liveNoticeText !== ""
            width: parent.width
            implicitHeight: visible ? noticeLabel.implicitHeight + Style.space(12) : 0
            radius: Style.cornerRadius
            color: service.noticeError
              ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.18)
              : Style.selectedFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec(service.noticeError ? "focus" : "selected",
              service.noticeError ? root.urgent : root.foreground,
              service.noticeError ? root.urgent : root.accent)

            PlainText {
              id: noticeLabel
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(8)
              text: root.liveNoticeText
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          // ---- Quick Launch Section ----
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: strings.t("section.launch")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          RowLayout {
            width: parent.width
            spacing: Style.space(6)

            Button {
              Layout.fillWidth: true
              text: Model.neutralizeMarkup(strings.t("launch.default"), 24)
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              hasCursor: root.focusedAction === "launchDefault"
              onClicked: service.launchPrism({})
            }

            Button {
              Layout.fillWidth: true
              text: Model.neutralizeMarkup(strings.t("launch.single"), 24)
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              hasCursor: root.focusedAction === "launchSingle"
              onClicked: service.launchPrism({ single: true })
            }

            Button {
              Layout.fillWidth: true
              text: Model.neutralizeMarkup(strings.t("launch.work"), 24)
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              hasCursor: root.focusedAction === "launchWork"
              onClicked: service.launchPrism({ cwd: root.workDir })
            }
          }

          // ---- Active Hyprland Windows Section ----
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: strings.t("section.windows")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          BorderSurface {
            visible: !root.hasWindows
            width: parent.width
            implicitHeight: visible ? emptyWinText.implicitHeight + Style.space(14) : 0
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            PlainText {
              id: emptyWinText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(10)
              text: strings.t("windows.empty")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }
          }

          Column {
            visible: root.hasWindows
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: service.windows
              delegate: BorderSurface {
                id: winRow
                required property var modelData
                width: column.width
                implicitHeight: winRowLayout.implicitHeight + Style.space(12)
                radius: Style.cornerRadius
                color: winArea.containsMouse
                  ? Style.hoverFillFor(root.foreground, root.accent)
                  : (modelData.focused
                    ? Style.selectedFillFor(root.foreground, root.accent)
                    : Style.normalFillFor(root.foreground, root.accent))
                borderSpec: Border.controlSpec(
                  winArea.containsMouse ? "hover-cursor" : (modelData.focused ? "selected" : "normal"),
                  root.foreground,
                  root.accent
                )

                RowLayout {
                  id: winRowLayout
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(8)

                  BorderSurface {
                    implicitWidth: wsBadgeText.implicitWidth + Style.space(10)
                    implicitHeight: wsBadgeText.implicitHeight + Style.space(4)
                    radius: Style.cornerRadius
                    color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.16)
                    borderSpec: Border.controlSpec("normal", root.accent, root.accent)

                    PlainText {
                      id: wsBadgeText
                      anchors.centerIn: parent
                      text: strings.t("windows.workspace").arg(modelData.workspaceName)
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                  }

                  PlainText {
                    Layout.fillWidth: true
                    text: modelData.title
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    elide: Text.ElideRight
                  }

                  PlainText {
                    visible: modelData.focused
                    text: strings.t("windows.active")
                    color: root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                }

                MouseArea {
                  id: winArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: service.focusWindow(modelData.address)
                }
              }
            }
          }

          // ---- Default 3D View & Startup Config ----
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: strings.t("section.view")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          RowLayout {
            width: parent.width
            spacing: Style.space(6)

            Repeater {
              model: Model.VIEW_MODES
              delegate: Button {
                required property string modelData
                Layout.fillWidth: true
                text: Model.neutralizeMarkup(strings.t("view." + modelData, modelData), 20)
                bordered: true
                selected: root.cfg.defaultView === modelData
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                fontSize: Style.font.caption
                onClicked: service.setDefaultView(modelData)
              }
            }
          }

          BorderSurface {
            width: parent.width
            implicitHeight: profileCol.implicitHeight + Style.space(14)
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            Column {
              id: profileCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(10)
              spacing: Style.space(6)

              RowLayout {
                width: parent.width
                spacing: Style.space(6)

                PlainText {
                  Layout.fillWidth: true
                  text: strings.t("profile.panels")
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                Button {
                  text: "−"
                  bordered: true
                  enabled: root.cfg.startupPanels > 1
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(2)
                  onClicked: service.setStartupPanels(root.cfg.startupPanels - 1)
                }

                PlainText {
                  text: root.fmtNum(root.cfg.startupPanels, 0)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  horizontalAlignment: Text.AlignHCenter
                  Layout.preferredWidth: Style.space(22)
                }

                Button {
                  text: "+"
                  bordered: true
                  enabled: root.cfg.startupPanels < 6
                  foreground: root.foreground
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Style.font.caption
                  horizontalPadding: Style.space(8)
                  verticalPadding: Style.space(2)
                  onClicked: service.setStartupPanels(root.cfg.startupPanels + 1)
                }
              }

              PlainText {
                width: parent.width
                text: strings.t("profile.glass")
                  .arg(root.fmtNum(Math.round(root.cfg.glassDensity * 100), 0))
                  .arg(root.fmtNum(Math.round(root.cfg.windowOpacity * 100), 0))
                  .arg(root.fmtNum(root.cfg.fontSize, 0))
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }
          }

          // ---- Glass Themes Section ----
          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: strings.t("section.themes")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          BorderSurface {
            width: parent.width
            implicitHeight: themesCol.implicitHeight + Style.space(14)
            radius: Style.cornerRadius
            color: Style.normalFillFor(root.foreground, root.accent)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            Column {
              id: themesCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(10)
              spacing: Style.space(6)

              Repeater {
                model: service.themes
                delegate: RowLayout {
                  required property var modelData
                  readonly property bool isActiveTheme: root.cfg.activeTheme === modelData.slug
                  width: themesCol.width
                  spacing: Style.space(6)

                  Rectangle {
                    width: Style.space(6)
                    height: Style.space(6)
                    radius: width / 2
                    color: isActiveTheme ? root.accent : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.25)
                  }

                  PlainText {
                    Layout.fillWidth: true
                    text: modelData.slug
                    color: isActiveTheme ? root.foreground : root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: isActiveTheme
                    elide: Text.ElideRight
                  }

                  PlainText {
                    text: modelData.builtin ? strings.t("themes.builtin") : strings.t("themes.custom")
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }

                  Button {
                    text: Model.neutralizeMarkup(strings.t("themes.launch"), 20)
                    bordered: true
                    foreground: root.foreground
                    accent: root.accent
                    fontFamily: root.fontFamily
                    fontSize: Style.font.caption
                    horizontalPadding: Style.space(8)
                    verticalPadding: Style.space(3)
                    onClicked: service.launchPrism({ theme: modelData.slug })
                  }

                  Button {
                    text: Model.neutralizeMarkup(
                      isActiveTheme ? strings.t("themes.active") : strings.t("themes.setDefault"),
                      20
                    )
                    bordered: true
                    selected: isActiveTheme
                    enabled: !isActiveTheme
                    foreground: root.foreground
                    accent: root.accent
                    fontFamily: root.fontFamily
                    fontSize: Style.font.caption
                    horizontalPadding: Style.space(8)
                    verticalPadding: Style.space(3)
                    onClicked: service.setDefaultTheme(modelData.slug)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
