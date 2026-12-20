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
  readonly property bool busy: worker.running
  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function run(args) {
    if (busy) return
    failure = ""
    if (args[0] === "select" || args[0] === "read") light = {}
    worker.command = [decodeURIComponent(Qt.resolvedUrl("bin/filament").toString().slice(7)), "panel"].concat(args)
    worker.running = true
  }
  function send(key, value) {
    run(["set", selected, key, String(value)])
  }
  function reset() {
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
          root.light = {}
          root.failure = data.error
          if (!root.opened) root.bar.run('omarchy-notification-send Filament "Check light connection"')
          root.qr = ""
          root.page = "home"
        } else if (data.names) {
          root.names = data.names
          root.selected = data.selected
          root.page = "home"
        } else if (data.light) {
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
      if (code !== 0 && root.opened) {
        root.reset()
        root.failure = strings.t("failed")
      }
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    hasVisualContent: true
    fixedWidth: bar.vertical ? barSize : Style.bar.iconSlot
    fixedHeight: bar.vertical ? Style.bar.iconSlot : barSize
    Label {
      anchors.centerIn: parent
      text: root.light.power ? "󰌵" : "󰌶"
      font.pixelSize: Math.round(Style.bar.iconSize * 0.70)
      scale: button.pressScale
      color: root.light.power ? Util.mix(root.barForeground, root.glow, 0.78) : root.barForeground
      Behavior on color { ColorAnimation { duration: Style.duration(160) } }
    }
    tooltipText: strings.t("tooltip")
    onPressed: b => {
      if (b === Qt.RightButton)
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
  component Adjust: Column {
    required property string keyName
    required property string title
    required property string unit
    required property int low
    required property int high
    width: parent.width
    visible: root.light[keyName] !== undefined
    Item {
      width: parent.width
      height: Style.space(20)
      Label { text: title }
      Label {
        anchors.right: parent.right
        text: Commons.I18n.formatNumber(Math.round(slider.liveValue)) + unit
      }
    }
    Item {
      width: parent.width
      height: slider.implicitHeight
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
        enabled: !root.busy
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
        height: Style.space(44)
        Rectangle {
          id: orb
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(40)
          height: width
          radius: width / 2
          color: Qt.alpha(root.tint, 0.14)
          border.color: Qt.alpha(root.tint, 0.23)
          Label {
            anchors.centerIn: parent
            text: root.light.power ? "󰛨" : "󰌶"
            font.pixelSize: Style.space(21)
            color: root.tint
          }
        }
        Column {
          anchors.left: orb.right
          anchors.leftMargin: Style.space(10)
          anchors.right: power.left
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          Label {
            width: parent.width
            font.bold: true
            font.pixelSize: Style.font.subtitle
            text: root.page === "home" && root.selected ? root.selected : "Filament"
          }
          Label {
            width: parent.width
            opacity: 0.7
            font.pixelSize: Style.font.bodySmall
            text: root.page !== "home" ? "Xiaomi Home" : root.busy ? strings.t("updating")
              : root.light.power === undefined ? "Xiaomi Home" : root.light.power ? strings.t("on") : strings.t("off")
          }
        }
        ToggleSwitch {
          id: power
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.page === "home" && root.light.power !== undefined
          checked: !!root.light.power
          busy: root.busy
          accent: root.tint
          onToggled: root.send("toggle", "")
        }
      }
      Rectangle { width: parent.width; height: 1; color: Qt.alpha(root.ink, 0.16) }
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
        Row {
          width: parent.width
          visible: root.names.length > 1
          spacing: Style.space(6)
          Action {
            text: "‹"
            width: Style.space(34)
            enabled: !root.busy && root.names.length > 1
            onClicked: root.run(["select", root.names[(root.names.indexOf(root.selected) + root.names.length - 1) % root.names.length]])
          }
          Label {
            width: parent.width - Style.space(80)
            text: (root.names.indexOf(root.selected) + 1) + " / " + root.names.length
            font.pixelSize: Style.font.subtitle
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
          }
          Action {
            text: "›"
            width: Style.space(34)
            enabled: !root.busy && root.names.length > 1
            onClicked: root.run(["select", root.names[(root.names.indexOf(root.selected) + 1) % root.names.length]])
          }
        }
        Adjust { keyName: "bright"; title: strings.t("brightness"); low: 1; high: 100; unit: "%" }
        Adjust { keyName: "ct"; title: strings.t("white"); low: 1700; high: 6500; unit: " K" }
        Row {
          width: parent.width
          visible: root.light.rgb !== undefined
          spacing: Style.space(8)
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
                enabled: !root.busy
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
          spacing: Style.space(8)
          Action {
            width: (parent.width - parent.spacing) / 2
            text: root.names.length ? strings.t("add") : strings.t("login")
            enabled: !root.busy
            onClicked: root.page = "regions"
          }
          Action {
            width: (parent.width - parent.spacing) / 2
            text: strings.t("refresh")
            enabled: !root.busy
            onClicked: root.run(["read"])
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
