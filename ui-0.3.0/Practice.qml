import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Only the deliberately opened, focused window gets these key events.
// No event text, scan codes or keyboard history are collected.
FloatingWindow {
    id: practice
    required property var catalog
    visible: false
    title: catalog.t("try")
    color: Commons.Color.popups.background
    implicitWidth: Style.space(540)
    implicitHeight: Style.space(310)
    property string chord: ""
    property string meaning: "prompt"
    readonly property bool listening: visible && input.activeFocus
    function open() {
        chord = ""
        meaning = "prompt"
        visible = true
        input.forceActiveFocus()
    }
    onVisibleChanged: if (!visible) { chord = ""; meaning = "prompt" }
    readonly property var keys: ({
        [Qt.Key_Backspace]: ["Backspace","back","backWord"],
        [Qt.Key_Delete]: ["Delete","del","delWord"],
        [Qt.Key_Home]: ["Home","home","docStart"],
        [Qt.Key_End]: ["End","end","docEnd"],
        [Qt.Key_PageUp]: ["Page Up","pageUp"],
        [Qt.Key_PageDown]: ["Page Down","pageDown"],
        [Qt.Key_Left]: ["←","left","wordLeft"],
        [Qt.Key_Right]: ["→","right","wordRight"],
        [Qt.Key_Up]: ["↑","up","paraUp"],
        [Qt.Key_Down]: ["↓","down","paraDown"]
    })
    FocusScope {
        id: input
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { practice.visible = false; event.accepted = true; return }
            const spec = practice.keys[event.key]
            if (!spec) return
            event.accepted = true
            const ctrl = !!(event.modifiers & Qt.ControlModifier)
            const shift = !!(event.modifiers & Qt.ShiftModifier)
            const alt = !!(event.modifiers & Qt.AltModifier)
            const meta = !!(event.modifiers & Qt.MetaModifier)
            practice.chord = (meta ? "Super + " : "") + (ctrl ? "Ctrl + " : "") +
                (shift ? "Shift + " : "") + (alt ? "Alt + " : "") + spec[0]
            practice.meaning = alt || meta || shift ? "depends" : (ctrl ? spec[2] : spec[1]) || "depends"
        }
        Column {
            width: Math.min(parent.width - Style.space(36), Style.space(490))
            anchors.centerIn: parent
            spacing: Style.space(16)
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: practice.chord || practice.title
                font.family: Style.font.family
                font.bold: true
                font.pixelSize: Style.font.subtitle + Style.space(6)
                color: Commons.Color.popups.text
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: practice.catalog.t(practice.meaning)
                font.family: Style.font.family
                font.pixelSize: Style.font.body + 1
                color: Commons.Color.popups.text
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: practice.catalog.t("note")
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                color: Commons.Color.popups.text
                opacity: .8
                wrapMode: Text.WordWrap
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: practice.catalog.t("done")
                bordered: true
                onClicked: practice.visible = false
            }
        }
    }
}
