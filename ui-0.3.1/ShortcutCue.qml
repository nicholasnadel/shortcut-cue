import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Cue.js" as Cue

Item {
    id: root
    property var shell: null
    property var catalog: ({})
    property var current: null
    property var prefs: Cue.preferences(null)
    readonly property bool guideEnabled: prefs.guide
    property bool saveFailed: false
    property bool bridgeReady: false

    FileView {
        id: settings
        path: Quickshell.env("HOME") + "/.config/omarchy/shortcut-cue.json"
        printErrors: false
        atomicWrites: true
        blockLoading: true
        blockWrites: true
        onSaveFailed: root.saveFailed = true
    }
    function configure(guide, toasts, duration, backWord = prefs.backWord) {
        const refreshNeeded = guide !== guideEnabled || (toasts && backWord) !== (prefs.toasts && prefs.backWord)
        prefs = Cue.preferences({guide, toasts, duration, backWord})
        saveFailed = false
        settings.setText(JSON.stringify(prefs) + "\n")
        if (refreshNeeded) refresh()
        else if (!toasts) { hold.stop(); fade.stop(); current = null }
    }
    function tryKeys() {
        if (!blocked) {
            clear()
            practice.open()
        }
    }
    Practice {
        id: practice
        catalog: strings
        onVisibleChanged: if (visible) root.clear()
    }
    property string guidePrefix: ""
    property string editToken: ""
    property int guideMask: 0
    readonly property var groups: Cue.indexByModifiers(catalog)
    readonly property var match: Cue.guide(groups,guideMask)
    Translations { id: strings; directory: Qt.resolvedUrl("../i18n") }

    function showGuide(mask) {
        demo.stop()
        if (mask === 0) { guideMask = 0; expiry.stop(); return }
        if (blocked || practice.listening || !guideEnabled || !(mask & 1) || mask > 15) return
        hold.stop()
        fade.stop()
        current = null
        monitor = Hyprland.focusedMonitor?.name ?? ""
        guideMask = mask
        expiry.restart()
    }
    Timer { id: expiry; interval: 30000; onTriggered: root.guideMask = 0 }
    property bool paused: false
    property bool protectedLayer: true
    readonly property bool blocked: paused || shell?.sessionLocked !== false || protectedLayer
    property string monitor: ""
    property bool refreshPending: false
    property bool layerPending: false

    function clear() {
        guideMask = 0
        expiry.stop()
        hold.stop()
        fade.stop()
        current = null
    }
    onBlockedChanged: if (blocked) { clear(); if (practice) practice.visible = false }

    function refresh() {
        catalog = {}
        guidePrefix = ""
        editToken = ""
        clear()
        if (reader.running) { refreshPending = true; return }
        refreshPending = false
        const watch = !paused && prefs.toasts && prefs.backWord
        const setup = "local c=shortcut_cue if not c then return '' end " +
            "c.enabled=" + (!paused) + " c.guide=" + guideEnabled +
            " if c.setBackWord then c.setBackWord(" + watch + ") end "
        reader.command = ["hyprctl", "repl", setup + (paused ? "return ''" : "return c.catalog or ''")]
        reader.running = true
    }
    Process {
        id: reader
        stdout: StdioCollector { id: records; waitForEnd: true }
        onExited: code => {
            if (root.refreshPending) { root.refresh(); return }
            const generation = records.text.match(/^([a-f0-9]+)\n/)
            root.guidePrefix = generation && code === 0 ? "shortcut-cue:" + generation[1] + ":guide:" : ""
            root.editToken = generation && code === 0 && root.prefs.backWord && root.prefs.toasts
                ? "shortcut-cue:" + generation[1] + ":backWord" : ""
            root.catalog = code === 0 && !root.paused ? Cue.parse(records.text) : {}
            root.bridgeReady = Object.keys(root.catalog).length > 0
        }
    }
    function checkLayers() {
        protectedLayer = true
        if (layers.running) { layerPending = true; return }
        layerPending = false
        layers.running = true
    }
    Process {
        id: layers
        command: ["hyprctl","-j","layers"]
        stdout: StdioCollector { id: inventory; waitForEnd: true }
        onExited: code => {
            if (root.layerPending) { root.checkLayers(); return }
            if (code !== 0) return
            try {
                const data = JSON.parse(inventory.text)
                const monitors = Object.values(data)
                root.protectedLayer = !monitors.length || monitors.some(m =>
                    Object.values(m.levels).some(level => level.some(l => l.namespace === "omarchy-polkit")))
            } catch (_) { root.protectedLayer = true }
        }
    }
    Component.onCompleted: {
        const raw = settings.text()
        if (raw) {
            try { prefs = Cue.preferences(JSON.parse(raw.slice(0,2048))) }
            catch (_) { saveFailed = true }
        }
        checkLayers()
        refresh()
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom") {
                const token = event.data
                if (root.editToken && token === root.editToken) {
                    root.present({keys:["Ctrl","Backspace"], label:strings.t("backWord"), side:"bottom"})
                } else if (root.guidePrefix && token.startsWith(root.guidePrefix)) {
                    const mask = token.slice(root.guidePrefix.length)
                    if (/^(0|1|3|5|7|9|11|13|15)$/.test(mask)) root.showGuide(Number(mask))
                } else if (token.startsWith("shortcut-cue:")) root.present(root.catalog[token])
            } else if (event.name === "configreloaded") {
                root.refresh()
            } else if ((event.name === "openlayer" || event.name === "closelayer") &&
                       event.data === "omarchy-polkit") {
                root.checkLayers()
            }
        }
    }

    function present(item) {
        if (blocked || practice.listening || !item) return
        guideMask = 0
        if (!prefs.toasts) return
        fade.stop()
        monitor = Hyprland.focusedMonitor?.name ?? ""
        current = item
        chip.opacity = 1
        hold.restart()
    }
    Timer {
        id: hold
        interval: root.prefs.duration
        onTriggered: fade.start()
    }
    NumberAnimation {
        id: fade
        target: chip
        property: "opacity"
        to: 0
        duration: Style.duration(130)
        easing.type: Easing.OutCubic
        onFinished: root.current = null
    }

    ShellIpc {
        target: "shortcut-cue"
        function status(): string {
            return JSON.stringify({bindings:Object.keys(root.catalog).length, paused:root.paused,
                blocked:root.blocked, visible:panel.visible, guideEnabled:root.guideEnabled,
                guideVisible:guide.visible, toasts:root.prefs.toasts, duration:root.prefs.duration,
                backWord:root.prefs.backWord, practice:practice.visible, saveFailed:root.saveFailed})
        }
        function pause(): void { root.paused = true; root.refresh() }
        function resume(): void { root.paused = false; root.refresh() }
        function labels(): void { root.configure(false,true,root.prefs.duration) }
        function both(): void { root.configure(true,true,root.prefs.duration) }
        function guideOnly(): void { root.configure(true,false,root.prefs.duration) }
        function backWord(enabled: bool): void {
            root.configure(root.prefs.guide,root.prefs.toasts,root.prefs.duration,enabled)
        }
        function tryKeys(): void { root.tryKeys() }
        function previewGuide(): void { root.showGuide(1); expiry.restart(); demo.restart() }
        function preview(): void {
            const sample = Object.values(root.catalog).find(entry => entry.keys.join("+") === "Super+F")
            if (sample) root.present(sample)
        }
    }

    Timer { id: demo; interval: 3000; onTriggered: root.guideMask = 0 }

    PanelWindow {
        id: panel
        visible: !!root.current && !root.blocked
        screen: Quickshell.screens.find(s => s.name === root.monitor) || Quickshell.screens[0] || null
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "shortcut-cue"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
        readonly property int sw: screen?.width ?? 1
        readonly property int sh: screen?.height ?? 1
        readonly property string side: root.current?.side ?? "bottom"
        readonly property int pad: Style.space(14)
        readonly property int gap: Style.space(11)
        implicitWidth: Math.min(Math.max(1,sw-32),Math.ceil(keys.implicitWidth + caption.implicitWidth + 2*pad + 2*gap + 1))
        implicitHeight: Math.max(Style.space(43), caption.implicitHeight + Style.space(20))
        anchors { top: true; left: true }
        margins {
            left: panel.side === "left" ? 16 : panel.side === "right" ? panel.sw-panel.implicitWidth-16 :
                  Math.round((panel.sw-panel.implicitWidth)/2)
            top: panel.side === "top" ? Style.space(62) : panel.side === "bottom" ?
                 panel.sh-panel.implicitHeight-Style.space(68) : Math.round((panel.sh-panel.implicitHeight)/2)
        }
        Rectangle {
            id: chip
            anchors.fill: parent
            color: Qt.alpha(Commons.Color.popups.background,0.97)
            border.width: 1
            border.color: Commons.Color.accent
            radius: Style.space(9)
            clip: true
            Row {
                id: keys
                anchors { left: parent.left; leftMargin: panel.pad; verticalCenter: parent.verticalCenter }
                spacing: Style.space(4)
                Repeater {
                    model: root.current?.keys ?? []
                    Rectangle {
                        required property string modelData
                        height: Math.max(Style.space(24),symbol.implicitHeight+Style.space(5))
                        width: Math.max(height,symbol.implicitWidth+Style.space(12))
                        radius: Style.space(5)
                        color: Qt.alpha(Commons.Color.accent,0.14)
                        Text {
                            id: symbol
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: parent.modelData
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
                            font.bold: true
                            color: Qt.tint(Commons.Color.popups.text, Qt.alpha(Commons.Color.accent,0.30))
                        }
                    }
                }
            }
            Rectangle {
                id: divider
                anchors { left: keys.right; leftMargin: panel.gap; verticalCenter: parent.verticalCenter }
                width: 1
                height: Style.space(17)
                color: Qt.alpha(Commons.Color.popups.text,0.26)
            }
            Text {
                id: caption
                anchors { left: divider.right; leftMargin: panel.gap; verticalCenter: parent.verticalCenter }
                width: Math.max(0,chip.width-x-panel.pad)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.current?.label ?? ""
                font.family: Style.font.family
                font.pixelSize: Style.font.body + 1
                font.bold: true
                color: Commons.Color.popups.text
            }
        }
    }

    component Label: Text {
        textFormat: Text.PlainText
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        color: Commons.Color.popups.text
        elide: Text.ElideRight
    }

    PanelWindow {
        id: guide
        visible: root.guideMask !== 0 && !root.blocked
        screen: panel.screen
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "shortcut-cue-guide"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}
        anchors.bottom: true
        margins.bottom: Style.space(68)
        readonly property int pad: Style.space(18)
        readonly property int available: Math.max(1,(screen?.width ?? 1024) - 2*pad)
        readonly property int count: root.match.rows.length
        readonly property int columns: Math.min(count > 24 ? 3 : count > 11 ? 2 : 1,
            Math.max(1,Math.floor(available/Style.space(305))))
        readonly property int lines: Math.max(1, Math.ceil(count/columns))
        readonly property int header: Style.space(53)
        readonly property int rowHeight: Math.min(Style.space(31),Math.floor(
            Math.max(1,(screen?.height ?? 720) - Style.space(130) - header - pad*2)/lines))
        readonly property int columnWidth: Math.floor((implicitWidth-pad*2)/columns)
        implicitWidth: Math.min(available,Math.max(Style.space(535),Style.space(362)*columns + 2*pad))
        implicitHeight: header + lines*rowHeight + Style.space(24)
        Rectangle {
            anchors.fill: parent
            radius: Style.space(13)
            color: Qt.alpha(Commons.Color.popups.background,0.985)
            border.width: 1
            border.color: Commons.Color.accent
            clip: true
            Row {
                id: title
                x: guide.pad
                y: Math.round((guide.header-height)/2)
                spacing: Style.space(12)
                Label {
                    font.bold: true
                    font.pixelSize: Style.font.body + 2
                    text: root.match.held.join(" + ")
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: .72
                    text: strings.tn("count",root.match.count).arg(Commons.I18n.formatNumber(root.match.count))
                }
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: guide.pad
                y: Math.round((guide.header-height)/2)
                spacing: Style.space(14)
                visible: x > title.x + title.width + guide.pad
                Repeater {
                    model: root.match.more
                    Row {
                        required property var modelData
                        spacing: Style.space(6)
                        Label { text: "+ " + parent.modelData.key; font.bold: true }
                        Label { text: Commons.I18n.formatNumber(parent.modelData.count); opacity: .65 }
                    }
                }
            }
            Rectangle {
                x: guide.pad; y: guide.header-1
                width: parent.width - 2*guide.pad; height: 1
                color: Qt.alpha(Commons.Color.popups.text,0.18)
            }
            Label {
                x: guide.pad; y: guide.header+Style.space(16)
                visible: guide.count === 0
                text: strings.t("empty")
            }
            Repeater {
                model: root.match.rows
                Item {
                    id: line
                    required property var modelData
                    required property int index
                    x: guide.pad + Math.floor(index/guide.lines)*guide.columnWidth
                    y: guide.header + Style.space(10) + (index%guide.lines)*guide.rowHeight
                    width: guide.columnWidth - Style.space(7)
                    height: guide.rowHeight
                    Rectangle {
                        id: keycap
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(Style.space(30),keyText.implicitWidth+Style.space(12))
                        height: Math.min(parent.height-3, Style.space(23))
                        radius: Style.space(5)
                        color: Qt.alpha(Commons.Color.accent,.18)
                        Label {
                            id: keyText
                            anchors.centerIn: parent
                            text: line.modelData.key
                            font.bold: true
                            color: Qt.tint(Commons.Color.popups.text,Qt.alpha(Commons.Color.accent,.25))
                        }
                    }
                    Label {
                        anchors.left: keycap.right
                        anchors.leftMargin: Style.space(10)
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: line.modelData.label
                        font.pixelSize: Math.min(Style.font.body, Math.max(10,guide.rowHeight-7))
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: Math.max(9,Style.font.body-3)
                    }
                }
            }
        }
    }
}
