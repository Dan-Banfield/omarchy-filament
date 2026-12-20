import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "dbanfi.filament"
  ipcTarget: moduleName
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var names: []
  property string selected: ""
  property var light: ({})
  property bool colourMode: false
  readonly property color glow: colourMode && light.rgb
    ? "#" + light.rgb.toString(16).padStart(6, "0")
    : Util.mix(Qt.color("#ffac55"), Qt.color("#e1efff"), Math.max(0, Math.min(1, ((light.ct || 3500) - 1700) / 4800)))
  readonly property color tint: light.power ? glow : accent
  property string page: "home"
  property string failure: ""
  property string qr: ""
  property var choices: []
  property var checked: []
  readonly property color ink: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  property bool busy: false
  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property string menu: ""
  property var pending: []
  property string operation: ""
  readonly property var levels: ["󱩎","󱩏","󱩐","󱩑","󱩒","󱩓","󱩔","󱩕","󱩖","󰛨"]

  function run(args) {
    if (busy) return
    verify.stop()
    failure = ""
    operation = args[0]
    if (operation === "select") light = {}
    worker.command = [decodeURIComponent(Qt.resolvedUrl("bin/filament").toString().slice(7)), "panel"].concat(args)
    busy = true
    worker.running = true
  }

  // Keep the newest target for each control. White and RGB share a mode.
  function send(key, value) {
    const next = Object.assign({}, light)
    next[key] = key === "rgb" ? parseInt(value, 16) : value
    light = next
    const mode = key === "rgb" || key === "ct"
    if (mode) colourMode = key === "rgb"
    pending = pending.filter(a => a[2] !== key && !(mode && ["rgb", "ct"].includes(a[2])))
    pending.push(["apply", selected, key, String(value)])
    drain()
  }
  function drain() {
    if (busy) return
    if (pending.length) run(pending.shift())
    else if (operation === "apply" && opened && !failure) verify.restart()
  }
  Timer {
    id: verify
    interval: 350
    onTriggered: if (root.opened && root.page === "home") root.run(["read"])
  }
  function reset() {
    menu = ""
    verify.stop()
    if (page === "login" || page === "pick") worker.running = false
    qr = ""
    choices = []
    checked = []
    failure = ""
    page = "home"
  }
  onOpenedChanged: {
    if (opened) run(["read"])
    else reset()
  }

  Process {
    id: worker
    stdinEnabled: true
    stdout: SplitParser {
      onRead: line => {
        const data = JSON.parse(line)
        if (data.error) {
          root.pending = []
          root.light = {}
          root.failure = data.error
          if (!root.opened) root.bar.run('omarchy-notification-send Filament "Check light connection"')
          root.qr = ""
          root.page = "home"
        } else if (data.names) {
          root.names = data.names
          if (root.selected !== data.selected) {
            root.pending = []
            root.light = {}
          }
          root.selected = data.selected
          root.page = "home"
        } else if (data.light && !root.pending.length) {
          root.colourMode = data.colourMode
          root.light = data.light
        } else if (data.qr && root.opened) {
          root.qr = "data:image/png;base64," + data.qr
        } else if (data.choices && root.opened) {
          root.qr = ""
          root.choices = data.choices
          root.page = "pick"
        }
      }
    }
    onExited: (code, status) => {
      root.busy = false
      if (code !== 0) {
        root.pending = []
        root.light = {}
        root.reset()
        root.failure = strings.t("failed")
      } else Qt.callLater(root.drain)
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    fixedWidth: vertical ? barSize : Style.bar.iconSlot
    fixedHeight: vertical ? Style.bar.iconSlot : barSize
    Label {
      anchors.centerIn: parent
      text: !root.light.power ? "󰌶" : root.levels[Math.max(0, Math.min(9, Math.round((root.light.bright || 100) / 10) - 1))]
      font.pixelSize: Math.round(Style.bar.iconSize * 0.62)
      scale: button.pressScale
      color: root.light.power ? Util.mix(root.barForeground, root.glow, 0.78) : root.barForeground
      Behavior on color { ColorAnimation { duration: Style.duration(160) } }
    }
    tooltipText: strings.t("tooltip")
    onPressed: b => {
      if (b === Qt.RightButton && root.opened && root.light.power !== undefined)
        root.send("power", !root.light.power)
      else if (b === Qt.RightButton)
        root.run(["quick"])
      else root.toggle()
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    color: root.ink
    elide: Text.ElideRight
  }
  component Action: Button {
    bordered: true
    foreground: root.ink
    height: Style.space(30)
    opacity: enabled ? 1 : 0.5
  }
  component Adjust: Item {
    id: adjust
    required property string keyName
    required property string unit
    required property int low
    required property int high
    width: parent.width
    height: Style.space(29)
    visible: root.light[keyName] !== undefined
    Label {
      anchors.verticalCenter: parent.verticalCenter
      text: adjust.keyName === "ct" ? "󰔏" : "󰃟"
      font.pixelSize: Style.space(18)
    }
    Label {
      id: amount
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: Commons.I18n.formatNumber(Math.round(slider.liveValue)) + adjust.unit
    }
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(28)
      anchors.rightMargin: Math.max(Style.space(62), amount.implicitWidth + Style.space(6))
      height: parent.height
      Rectangle {
        visible: keyName === "ct"
        anchors.centerIn: parent
        width: parent.width - slider.knobSize
        height: slider.trackHeight
        radius: height / 2
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: "#ff9839" }
          GradientStop { position: 0.54; color: "#fff1dc" }
          GradientStop { position: 1; color: "#94c8ff" }
        }
      }
      PanelSlider {
        id: slider
        anchors.fill: parent
        minimum: low
        maximum: high
        integer: true
        step: high > 100 ? 100 : 5
        value: root.light[keyName] || low
        trackHeight: Style.space(5)
        trackColor: keyName === "ct" ? "transparent" : Qt.alpha(root.ink, 0.16)
        fillColor: keyName === "ct" ? "transparent" : root.tint
        knobColor: root.ink
        onReleased: value => root.send(keyName, Math.round(value))
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    contentWidth: fittedContentWidth(Style.space(294))
    contentHeight: fittedContentHeight(content.implicitHeight)
    Column {
      id: content
      width: parent.width
      spacing: Style.space(10)
      Item {
        width: parent.width
        height: Style.space(32)
        Label {
          id: nameLabel
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, more.x - Style.space(26))
          font.bold: true
          font.pixelSize: Style.font.subtitle
          text: root.page === "home" && root.selected ? root.selected : "Filament"
        }
        Label {
          anchors.left: nameLabel.right
          anchors.leftMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          visible: choose.enabled
          text: "󰅀"
          rotation: root.menu === "lights" ? 180 : 0
        }
        MouseArea {
          id: choose
          height: parent.height
          width: more.x
          enabled: root.page === "home" && root.names.length > 1
          cursorShape: Qt.PointingHandCursor
          onClicked: root.menu = root.menu === "lights" ? "" : "lights"
        }
        Button {
          id: more
          anchors.right: power.visible ? power.left : parent.right
          anchors.rightMargin: Style.space(6)
          visible: root.page === "home" && root.names.length > 0
          width: height
          height: parent.height
          horizontalPadding: 0
          verticalPadding: 0
          iconText: "󰇘"
          foreground: root.ink
          active: root.menu === "more"
          onClicked: root.menu = root.menu === "more" ? "" : "more"
        }
        Button {
          id: power
          anchors.right: parent.right
          visible: root.page === "home" && root.light.power !== undefined
          width: height
          height: parent.height
          radius: height / 2
          horizontalPadding: 0
          verticalPadding: 0
          iconText: "󰐥"
          foreground: root.light.power ? root.glow : root.ink
          background: Qt.alpha(foreground, root.light.power ? 0.16 : 0.08)
          tooltipText: strings.t(root.light.power ? "turnOff" : "turnOn")
          onClicked: root.send("power", !root.light.power)
        }
      }
      Label {
        visible: text !== ""
        width: parent.width
        wrapMode: Text.Wrap
        text: root.failure
      }
      Column {
        width: parent.width
        spacing: Style.space(8)
        visible: root.page === "home"
        ListView {
          visible: root.menu === "lights"
          width: parent.width
          height: Math.min(contentHeight, Style.space(180))
          clip: true
          model: root.names
          delegate: Action {
            required property string modelData
            width: ListView.view.width
            text: modelData
            selected: modelData === root.selected
            enabled: !root.busy
            onClicked: {
              root.menu = ""
              root.run(["select", modelData])
            }
          }
        }
        Label {
          visible: root.busy && root.light.power === undefined
          text: strings.t("updating")
        }
        Adjust { keyName: "bright"; low: 1; high: 100; unit: "%" }
        Adjust { keyName: "ct"; low: 1700; high: 6500; unit: " K" }
        Row {
          width: parent.width
          visible: root.light.rgb !== undefined
          spacing: Style.space(13)
          Repeater {
            model: ["ff4862","ff912c","ffdb69","48d688","36c6ed","5477ff","a66aff","ff65bb"]
            Rectangle {
              required property string modelData
              width: (parent.width - parent.spacing * 7) / 8
              height: width
              radius: width / 2
              color: "#" + modelData
              border.width: hover.containsMouse || (root.colourMode && parseInt(modelData, 16) === root.light.rgb) ? 3 : 0
              border.color: root.ink
              MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.send("rgb", modelData)
              }
            }
          }
        }
        Label {
          width: parent.width
          visible: !root.names.length && !root.busy
          text: strings.t("welcome")
          wrapMode: Text.Wrap
        }
        Row {
          width: parent.width
          visible: !root.names.length || root.menu === "more" || !!root.failure
          spacing: Style.space(8)
          Action {
            width: (parent.width - parent.spacing) / 2
            text: root.names.length ? strings.t("add") : strings.t("login")
            enabled: !root.busy
            onClicked: { verify.stop(); root.menu = ""; root.page = "regions" }
          }
          Action {
            width: (parent.width - parent.spacing) / 2
            text: strings.t("refresh")
            enabled: !root.busy
            onClicked: { root.menu = ""; root.run(["read"]) }
          }
        }
      }
      Label {
        width: parent.width
        wrapMode: Text.Wrap
        visible: root.page !== "home"
        text: root.page === "regions" ? strings.t("region") : root.page === "pick" ? strings.t("pick")
          : root.qr ? strings.t("scan") : strings.t("waiting")
      }
      Grid {
        width: parent.width
        visible: root.page === "regions"
        columns: 2
        spacing: Style.space(8)
        Repeater {
          model: ["de","us","i2","sg","cn","ru"]
          Action {
            required property string modelData
            width: (parent.width - parent.spacing) / 2
            text: strings.t(modelData)
            onClicked: {
              root.page = "login"
              root.run(["login", modelData])
            }
          }
        }
      }
      Image {
        visible: root.qr !== ""
        source: root.qr
        cache: false
        width: Math.min(parent.width, Style.space(240))
        height: width
        anchors.horizontalCenter: parent.horizontalCenter
      }
      ListView {
        visible: root.page === "pick"
        width: parent.width
        height: Math.min(contentHeight, Style.space(250))
        clip: true
        model: root.choices
        delegate: Item {
          required property string modelData
          required property int index
          width: ListView.view.width
          height: Style.space(36)
          Label {
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            text: (root.checked.includes(index) ? "☑  " : "☐  ") + modelData
          }
          MouseArea {
            anchors.fill: parent
            onClicked: root.checked = root.checked.includes(index) ? root.checked.filter(i => i !== index) : root.checked.concat([index])
          }
        }
      }
      Action {
        width: parent.width
        visible: root.page === "pick"
        enabled: root.checked.length > 0
        text: strings.t("import")
        onClicked: {
          worker.write(JSON.stringify(root.checked) + "\n")
          root.page = "login"
        }
      }
      Action {
        visible: root.page !== "home"
        width: parent.width
        text: strings.t("cancel")
        onClicked: { root.reset(); Qt.callLater(() => root.run(["read"])) }
      }
    }
  }
}
