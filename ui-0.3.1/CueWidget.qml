import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Cue.js" as Cue

BarWidget {
    id: root
    moduleName: "io.github.nicholasnadel.shortcut-cue"
    implicitWidth: icon.implicitWidth
    implicitHeight: icon.implicitHeight
    property bool popupOpen: false
    readonly property var service: bar?.shell?.serviceFor?.(moduleName) ?? null
    readonly property var prefs: service?.prefs ?? Cue.preferences(null)
    function close() { popupOpen = false }
    function open() { popupOpen = true }
    Translations { id: tr; directory: Qt.resolvedUrl("../i18n") }
    ShellIpc {
        target: "shortcut-cue.widget"
        function toggle(): void { root.popupOpen = !root.popupOpen }
    }
    WidgetButton {
        id: icon
        anchors.fill: parent
        bar: root.bar
        text: "󰌌"
        dimmed: !!root.service?.paused || (!root.prefs.guide && !root.prefs.toasts)
        tooltipText: tr.t("title")
        onPressed: root.popupOpen = !root.popupOpen
    }
    component Label: Text {
        textFormat: Text.PlainText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
    }
    PopupCard {
        anchorItem: icon
        bar: root.bar
        owner: root
        open: root.popupOpen
        contentWidth: fittedContentWidth(Style.space(346))
        contentHeight: fittedContentHeight(body.implicitHeight)
        Flickable {
            anchors.fill: parent
            contentHeight: body.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: body
                width: parent.width
                spacing: Style.space(12)
                Label { text: tr.t("title"); font.bold: true; font.pixelSize: Style.font.subtitle }
                Label {
                    visible: !root.service || root.service.paused || root.service.saveFailed ||
                             !root.service.bridgeReady
                    text: tr.t(root.service?.paused ? "paused" : root.service?.saveFailed ? "saveError" : "setup")
                    opacity: .8
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: tr.t("guide") }
                    ToggleSwitch {
                        checked: root.prefs.guide
                        onToggled: root.service?.configure(!checked,root.prefs.toasts,root.prefs.duration)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: tr.t("toasts") }
                    ToggleSwitch {
                        checked: root.prefs.toasts
                        onToggled: root.service?.configure(root.prefs.guide,!checked,root.prefs.duration)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.prefs.toasts
                    spacing: Style.space(6)
                    Repeater {
                        model: [450,740,1400]
                        Button {
                            required property int modelData
                            required property int index
                            Layout.preferredWidth: 1
                            Layout.fillWidth: true
                            bordered: true
                            selected: modelData === root.prefs.duration
                            text: tr.t(["short","normal","long"][index])
                            onClicked: root.service?.configure(root.prefs.guide,true,modelData)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.prefs.toasts
                    Label { text: tr.t("editToast") }
                    ToggleSwitch {
                        checked: root.prefs.backWord
                        onToggled: root.service?.configure(root.prefs.guide,true,root.prefs.duration,!checked)
                    }
                }
                Button {
                    Layout.fillWidth: true
                    text: tr.t(root.service?.paused ? "resume" : "try")
                    bordered: true
                    onClicked: {
                        if (root.service?.paused) {
                            root.service.paused = false
                            root.service.refresh()
                        } else {
                            root.close()
                            Qt.callLater(() => root.service?.tryKeys())
                        }
                    }
                }
            }
        }
    }
}
