import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "../Model.js" as M

// Power page, laid out like Omarchy's own power panel (panels/power): a hero,
// then blocks under section headers, with the same components (qs.Ui Button /
// PanelSectionHeader / PanelSeparator) so it reads as part of Omarchy. Only
// what this machine has is shown:
//   hero         battery % (laptop) or CPU temperature (desktop)
//   battery      charge bar and facts, with a system battery
//   profile      Omarchy's saved choice for AC, and for battery when there is one
//   charge limit Omarchy's own (omarchy-battery-limit), where UPower offers it
//   graphics     each GPU that can be read or set; modes need the root helper
//   readings     temperatures and fans; fan presets (lm_sensors fancontrol)
//                for a Super I/O channel with a fan on it
Item {
  id: page

  property var state: null
  property var host: null

  readonly property var st: state
  readonly property color fg: Color.foreground
  readonly property string family: Style.font.family
  readonly property bool ready: !!st && st.present
  readonly property var info: st ? st.info : ({})
  readonly property var pw: st ? st.power : null
  readonly property bool laptop: !!st && st.present

  implicitHeight: column.implicitHeight

  // The page reads everything every 3 s while open; the tile, less.
  onStChanged: if (st) st.pageOpen = true
  Component.onDestruction: if (st) st.pageOpen = false

  component Caption: Text {
    width: parent ? parent.width : 0
    textFormat: Text.PlainText
    color: page.fg
    opacity: 0.55
    font.family: page.family
    font.pixelSize: Style.font.caption
    wrapMode: Text.Wrap
  }

  // A labelled row of equal-width choices: "On AC  [Saver][Balanced][Performance]".
  component Choice: Item {
    id: choice
    property string label: ""
    property string hint: ""
    property var options: []          // [{value, label, icon}]
    property string value: ""
    property bool busy: false
    signal picked(string value)
    width: parent ? parent.width : 0
    implicitHeight: Math.max(labelCol.implicitHeight, buttons.implicitHeight)

    Column {
      id: labelCol
      width: choice.label !== "" ? Style.space(78) : 0
      visible: choice.label !== ""
      anchors.verticalCenter: parent.verticalCenter
      spacing: 0
      Text {
        text: choice.label
        textFormat: Text.PlainText
        color: page.fg
        font.family: page.family
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
        width: parent.width
      }
      Text {
        visible: choice.hint !== ""
        text: choice.hint
        textFormat: Text.PlainText
        color: Color.accent
        font.family: page.family
        font.pixelSize: Style.font.caption
      }
    }

    Row {
      id: buttons
      anchors.left: choice.label !== "" ? labelCol.right : parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)
      Repeater {
        // By count: options are recomputed on every read, and a new array
        // would rebuild the buttons under the pointer.
        model: choice.options.length
        delegate: Button {
          required property int index
          readonly property var modelData: choice.options[index] || ({})
          width: (buttons.width - buttons.spacing * (choice.options.length - 1)) / Math.max(1, choice.options.length)
          iconText: modelData.icon || ""
          iconSize: Style.font.body
          text: modelData.label
          fontSize: Style.font.caption
          foreground: page.fg
          fontFamily: page.family
          horizontalPadding: Style.space(4)
          verticalPadding: Style.spacing.controlPaddingY + Style.space(1)
          bordered: true
          selected: modelData.value === choice.value
          opacity: choice.busy ? 0.5 : 1
          onClicked: if (!choice.busy && modelData.value !== choice.value) choice.picked(modelData.value)
        }
      }
    }
  }

  readonly property var fanChannels: M.fanChannels(page.pw)
  readonly property var fanOptions: M.FAN_PRESETS.map(function(v) { return { value: v, label: M.fanPresetLabel(v) } })

  function profileOptions() {
    return M.profiles(page.pw).map(function(n) { return { value: n, label: M.profileShort(n) } })
  }

  component InfoPair: Row {
    property string label: ""
    property string value: ""
    width: parent.width
    spacing: Style.space(8)
    InfoLabel { text: label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    InfoValue { text: value }
  }
  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: page.fg
    opacity: 0.6
    font.family: page.family
    font.pixelSize: Style.font.bodySmall
  }
  component InfoValue: Text {
    textFormat: Text.PlainText
    color: page.fg
    font.family: page.family
    font.pixelSize: Style.font.bodySmall
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(14)

    // ---------- Hero ----------
    Item {
      width: parent.width
      implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroPercent.implicitHeight)

      Text {
        id: heroIcon
        textFormat: Text.PlainText
        text: page.st ? page.st.icon : "󰚥"
        color: page.fg
        font.family: page.family
        font.pixelSize: Style.font.display
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        id: heroLabels
        anchors.left: heroIcon.right
        anchors.leftMargin: Style.space(14)
        anchors.right: heroPercent.left
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Text {
          text: M.profileLabel(page.st ? page.st.profile : "")
          textFormat: Text.PlainText
          color: page.fg
          font.family: page.family
          font.pixelSize: Style.font.title
          font.bold: true
          elide: Text.ElideRight
          width: parent.width
        }

        Text {
          textFormat: Text.PlainText
          text: (page.ready
                  ? (page.st.toppingUp ? "Charging to 100% once" : M.stateText(page.info))
                  : "On AC · CPU").toUpperCase()
          color: Qt.darker(page.fg, 1.4)
          font.family: page.family
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 1.2
          elide: Text.ElideRight
          width: parent.width
        }
      }

      Text {
        id: heroPercent
        textFormat: Text.PlainText
        text: page.laptop ? (page.st.capacity >= 0 ? page.st.capacity + "%" : "—")
          : (page.pw && page.pw.cpu && page.pw.cpu.tempC !== null && page.pw.cpu.tempC !== undefined ? Math.round(page.pw.cpu.tempC) + "°" : "—")
        color: page.fg
        font.family: page.family
        font.pixelSize: Style.font.displayLarge
        font.bold: true
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    // ---------- Charge bar, with a tick at the limit ----------
    Item {
      visible: page.laptop
      width: parent.width
      implicitHeight: Style.space(8)

      Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(page.fg.r, page.fg.g, page.fg.b, 0.12)
      }

      Rectangle {
        anchors.left: track.left
        anchors.verticalCenter: track.verticalCenter
        height: track.height
        radius: track.radius
        color: page.fg
        width: Math.max(track.height, track.width * Math.max(0, Math.min(1, (page.st ? page.st.capacity : 0) / 100)))
        Behavior on width { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
      }

      // Where charging stops.
      Rectangle {
        visible: page.ready && page.st.limitOn && M.cap(page.info) > 0
        x: Math.round(track.width * M.cap(page.info) / 100) - width / 2
        anchors.verticalCenter: track.verticalCenter
        width: Math.max(2, Style.space(2))
        height: track.height + Style.space(6)
        radius: width / 2
        color: Color.accent
      }
    }

    // ---------- Facts ----------
    Row {
      visible: page.ready
      width: parent.width
      spacing: Style.space(20)

      Column {
        width: (parent.width - parent.spacing) / 2
        spacing: Style.spacing.labelGap
        InfoPair { label: "Battery size"; value: page.info.size || "—" }
        InfoPair { label: "Charge cycles"; value: page.info.cycles || "—" }
        InfoPair { label: "Health"; value: page.info.health || "—" }
      }

      Column {
        width: (parent.width - parent.spacing) / 2
        spacing: Style.spacing.labelGap
        InfoPair { label: "Charge limit"; value: M.limitText(page.info) }
        InfoPair { label: "Battery state"; value: page.ready ? M.stateText(page.info) : "—" }
        InfoPair { label: page.info.state === "charging" ? "Time to full" : "Time left"; value: page.info.time || "—" }
      }
    }

    PanelSeparator { visible: page.laptop; foreground: page.fg }

    // ---------- Power profile (Omarchy's, per source) ----------
    Column {
      width: parent.width
      spacing: Style.space(8)
      visible: !!page.pw && page.profileOptions().length > 0

      PanelSectionHeader {
        text: "Power profile"
        foreground: page.fg
        fontFamily: page.family
      }

      Choice {
        label: page.st && page.st.hasBattery ? "On AC" : ""
        hint: page.st && page.st.hasBattery && page.st.source === "ac" ? "now" : ""
        options: page.profileOptions()
        value: M.chosen(page.pw, "ac")
        busy: !!page.st && page.st.powerBusy
        onPicked: function(v) { page.st.setProfile("ac", v) }
      }

      Choice {
        visible: !!page.st && page.st.hasBattery
        label: "On battery"
        hint: page.st && page.st.source === "battery" ? "now" : ""
        options: page.profileOptions()
        value: M.chosen(page.pw, "battery")
        busy: !!page.st && page.st.powerBusy
        onPicked: function(v) { page.st.setProfile("battery", v) }
      }

      // Only when something needs a look.
      Caption {
        visible: text !== ""
        text: !page.pw ? "" : M.drifted(page.pw) ? "Now " + M.profileLabel(page.pw.active) + ", changed outside Omarchy"
          : (!M.saved(page.pw, "ac") || (page.st.hasBattery && !M.saved(page.pw, "battery"))) ? "Not chosen yet" : ""
      }
    }

    // ---------- Charge limit (Omarchy's) ----------
    Column {
      width: parent.width
      spacing: Style.space(10)
      visible: page.ready && page.st.supported

      PanelSectionHeader {
        text: "Charge limit"
        foreground: page.fg
        fontFamily: page.family
      }

      Row {
        id: actionRow
        width: parent.width
        spacing: Style.space(6)
        readonly property int count: page.st && (page.st.limitOn || page.st.toppingUp) ? 2 : 1
        readonly property real cellWidth: (width - spacing * (count - 1)) / count

        Button {
          width: actionRow.cellWidth
          iconText: page.st && page.st.limitOn ? "󰚥" : "󰂄"
          iconSize: Style.font.title
          text: page.st && page.st.limitOn ? "Limit off" : "Limit on"
          fontSize: Style.font.bodySmall
          foreground: page.fg
          fontFamily: page.family
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          bordered: true
          active: !!page.st && page.st.limitOn
          opacity: page.st && page.st.busy ? 0.5 : 1
          onClicked: if (page.st && !page.st.busy) page.st.toggleLimit()
        }

        Button {
          width: actionRow.cellWidth
          visible: !!page.st && (page.st.limitOn || page.st.toppingUp)
          iconText: "󰂅"
          iconSize: Style.font.title
          text: page.st && page.st.toppingUp ? "Cancel 100%" : "100% once"
          fontSize: Style.font.bodySmall
          foreground: page.fg
          fontFamily: page.family
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          bordered: true
          active: !!page.st && page.st.toppingUp
          opacity: page.st && page.st.busy ? 0.5 : 1
          onClicked: if (page.st && !page.st.busy) page.st.chargeFullOnce()
        }
      }

      Text {
        width: parent.width
        text: !page.st ? "" : page.st.toppingUp
          ? "Charging to 100% this once. Omarchy turns the limit back on when the battery is full or unplugged."
          : (M.cap(page.info) > 0
            ? "Omarchy's limit stops charging at " + M.cap(page.info) + "%."
            : "Omarchy's limit is set by the firmware.")
        textFormat: Text.PlainText
        color: page.fg
        opacity: 0.55
        font.family: page.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }

      Text {
        width: parent.width
        visible: !!page.st && page.st.error !== ""
        text: page.st ? page.st.error : ""
        textFormat: Text.PlainText
        color: Color.urgent
        font.family: page.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.Wrap
      }
    }

    // ---------- Graphics ----------
    Column {
      width: parent.width
      spacing: Style.space(10)
      visible: !!page.st && page.st.gpus.length > 0

      PanelSectionHeader {
        text: "Graphics"
        foreground: page.fg
        fontFamily: page.family
      }

      Repeater {
        // A count, not the array: each read gives a new array, and a new array
        // rebuilds the delegates (and drops a click in progress).
        model: page.st ? page.st.gpus.length : 0
        delegate: Column {
          required property int index
          readonly property var modelData: page.st && page.st.gpus[index] ? page.st.gpus[index] : ({})
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: gpuName.implicitHeight
            Text {
              id: gpuName
              anchors.left: parent.left
              anchors.right: gpuRead.left
              anchors.rightMargin: Style.space(8)
              text: M.gpuTitle(modelData)
              textFormat: Text.PlainText
              color: page.fg
              font.family: page.family
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideRight
            }
            Text {
              id: gpuRead
              anchors.right: parent.right
              text: M.gpuReadings(modelData)
              textFormat: Text.PlainText
              color: page.fg
              opacity: 0.6
              font.family: page.family
              font.pixelSize: Style.font.caption
            }
          }

          Choice {
            visible: !!page.st && page.st.helper && M.gpuModes(modelData).length > 0
            options: M.gpuModes(modelData).map(function(m) { return { value: m, label: M.modeLabel(m) } })
            value: modelData.mode || "balanced"
            busy: !!page.st && page.st.gpuBusy !== ""
            onPicked: function(v) { page.st.setGpu(modelData.addr, v) }
          }

          Caption {
            visible: text !== "" && !!page.st && page.st.helper && M.gpuModes(modelData).length > 0
            text: M.gpuNote(modelData)
          }
        }
      }

      // No helper yet: one button installs it (Omarchy asks for the password).
      Column {
        width: parent.width
        spacing: Style.space(6)
        visible: !!page.st && !page.st.helper && page.st.gpus.some(function(g) { return M.gpuModes(g).length > 0 })

        Button {
          width: parent.width
          iconText: "󰒃"
          iconSize: Style.font.title
          text: page.st && page.st.installing ? "Installing…" : "Enable GPU modes"
          fontSize: Style.font.bodySmall
          foreground: page.fg
          fontFamily: page.family
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          bordered: true
          opacity: page.st && page.st.installing ? 0.5 : 1
          onClicked: if (page.st && !page.st.installing) page.st.installHelper()
        }
      }
    }

    // ---------- Temperatures and fans ----------
    Column {
      width: parent.width
      spacing: Style.space(10)
      visible: !!page.pw

      PanelSectionHeader {
        text: "Temperatures and fans"
        foreground: page.fg
        fontFamily: page.family
      }

      Grid {
        id: readGrid
        width: parent.width
        columns: 2
        columnSpacing: Style.space(20)
        rowSpacing: Style.spacing.labelGap
        readonly property var rows: M.tempRows(page.pw).concat(M.fanRows(page.pw))
        Repeater {
          model: readGrid.rows
          delegate: InfoPair {
            required property var modelData
            width: (readGrid.width - readGrid.columnSpacing) / 2
            label: modelData.label
            value: modelData.value
          }
        }
      }

      Caption {
        visible: text !== ""
        text: M.fanNote(page.pw)
      }

      // Fans OmaCentral can set a preset for (lm_sensors fancontrol does the work).
      Repeater {
        model: page.fanChannels.length
        delegate: Column {
          required property int index
          readonly property var modelData: page.fanChannels[index] || ({})
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            implicitHeight: fanName.implicitHeight
            Text {
              id: fanName
              anchors.left: parent.left
              text: modelData.label
              textFormat: Text.PlainText
              color: page.fg
              font.family: page.family
              font.pixelSize: Style.font.bodySmall
            }
            Text {
              anchors.right: parent.right
              text: modelData.rpm + " rpm"
              textFormat: Text.PlainText
              color: page.fg
              opacity: 0.6
              font.family: page.family
              font.pixelSize: Style.font.caption
            }
          }

          Choice {
            visible: !!page.pw && page.pw.fanControl && page.pw.fanControl.helper
            options: page.fanOptions
            value: M.fanPreset(page.pw, modelData.channel)
            busy: !!page.st && page.st.fanBusy !== ""
            onPicked: function(v) { page.st.setFan(modelData.channel, v) }
          }

          Caption {
            visible: text !== "" && !!page.pw && page.pw.fanControl && page.pw.fanControl.helper
            text: M.fanPresetNote(page.pw, modelData.channel)
          }
        }
      }

      Button {
        width: parent.width
        visible: M.fanControlAvailable(page.pw) && !!page.pw && !(page.pw.fanControl && page.pw.fanControl.helper)
        iconText: "󰒃"
        iconSize: Style.font.title
        text: page.st && page.st.installing ? "Installing…" : "Enable fan control"
        fontSize: Style.font.bodySmall
        foreground: page.fg
        fontFamily: page.family
        horizontalPadding: Style.spacing.controlPaddingX
        verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
        bordered: true
        opacity: page.st && page.st.installing ? 0.5 : 1
        onClicked: if (page.st && !page.st.installing) page.st.installHelper()
      }
    }

    // The installed helpers are older than this section's (an update changed
    // them): put the new ones in place, with the same password prompt.
    Button {
      width: parent.width
      visible: !!page.pw && page.pw.helpersStale === true
      iconText: "󰚰"
      iconSize: Style.font.title
      text: page.st && page.st.installing ? "Installing…" : "Update system helpers"
      fontSize: Style.font.bodySmall
      foreground: page.fg
      fontFamily: page.family
      horizontalPadding: Style.spacing.controlPaddingX
      verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
      bordered: true
      opacity: page.st && page.st.installing ? 0.5 : 1
      onClicked: if (page.st && !page.st.installing) page.st.installHelper()
    }

    Text {
      width: parent.width
      visible: !!page.st && page.st.powerError !== ""
      text: page.st ? page.st.powerError : ""
      textFormat: Text.PlainText
      color: Color.urgent
      font.family: page.family
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }

    // History, sleep drain and Omarchy's own profile picker live in its power
    // panel (shown only with a battery).
    Button {
      width: parent.width
      visible: !!page.host && page.laptop
      iconText: "󰄨"
      iconSize: Style.font.title
      text: "Battery history in Omarchy"
      fontSize: Style.font.bodySmall
      foreground: page.fg
      fontFamily: page.family
      horizontalPadding: Style.spacing.controlPaddingX
      verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
      bordered: true
      onClicked: if (page.host) page.host.openStock("omarchy.power")
    }

    Text {
      width: parent.width
      visible: page.laptop && !page.st.supported
      text: "This laptop exposes no charge limit to UPower, so Omarchy cannot cap charging."
      textFormat: Text.PlainText
      color: page.fg
      opacity: 0.6
      font.family: page.family
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.Wrap
    }
  }
}
