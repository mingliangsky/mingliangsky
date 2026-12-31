pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.4 · 宿主原生风格滑块：宽面板单行「标题 — 细轨道 — 数值」，窄面板自动改为上行标题/数值、下行通栏轨道。
// 保持原有落盘契约：value 只读外部绑定，拖动/键盘只改 live，松手或防抖后 emit commit(live)。
Item {
    id: root
    HmStyle { id: style }
    HmMotion { id: motion }
    // 保留 icon 属性兼容既有调用，宿主原生风格不渲染行首图标。
    property string icon: ""
    property string title: ""
    property color titleColor: "#e6e6e6"
    property color valueColor: "#a29ca1"
    property bool dark: true
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string suffix: "%"
    property string valueText: ""
    property bool highlighted: false
    property real live: value
    property bool holding: false
    readonly property bool pressed: dragArea.pressed
    readonly property bool narrow: width > 0 && width < 400
    readonly property real labelWidth: root.narrow ? (width - 64) : Math.min(168, Math.max(96, width * 0.30))
    readonly property real ratio: Math.max(0, Math.min(1, (root.live - root.from) / Math.max(0.0001, root.to - root.from)))
    signal commit(real next)

    implicitWidth: 320
    implicitHeight: root.narrow ? 64 : 48
    opacity: root.enabled ? 1 : 0.42
    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Slider
    Accessible.name: root.title
    Accessible.description: root.valueText.length > 0 ? root.valueText : (String(Math.round(root.live)) + root.suffix)
    Accessible.onIncreaseAction: root.keyAdjust(root.live + Math.max(0.0001, root.step))
    Accessible.onDecreaseAction: root.keyAdjust(root.live - Math.max(0.0001, root.step))
    readonly property bool motionOn: !Theme.store || Theme.store.motionEnabled !== false
    function keyAdjust(next) {
        if (!root.enabled) return
        const q = root.quantize(next)
        if (Math.abs(q - root.live) < 0.0001) return
        root.holding = true
        root.live = q
        keyCommitTimer.restart()
    }
    function flushKeyCommit() {
        if (!keyCommitTimer.running) return
        keyCommitTimer.stop()
        root.commit(root.live)
    }
    onActiveFocusChanged: if (!root.activeFocus) root.flushKeyCommit()
    Component.onDestruction: root.flushKeyCommit()
    Keys.onPressed: function (event) {
        const s = Math.max(0.0001, root.step)
        let handled = true
        if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) root.keyAdjust(root.live + s)
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) root.keyAdjust(root.live - s)
        else if (event.key === Qt.Key_PageUp) root.keyAdjust(root.live + s * 10)
        else if (event.key === Qt.Key_PageDown) root.keyAdjust(root.live - s * 10)
        else if (event.key === Qt.Key_Home) root.keyAdjust(root.from)
        else if (event.key === Qt.Key_End) root.keyAdjust(root.to)
        else handled = false
        if (handled) {
            event.accepted = true
            if (!event.isAutoRepeat) { root.holding = true; holdTimer.restart() }
        }
    }
    Keys.onReleased: function (event) {
        if (event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Left || event.key === Qt.Key_Down
                || event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown || event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            event.accepted = true
            if (!event.isAutoRepeat) root.flushKeyCommit()
        }
    }

    function hmFont(pixelSize, weight, tabular) {
        const spec = { family: "HarmonyOS Sans SC", pixelSize: pixelSize, weight: weight }
        if (tabular === true) spec.features = ({ "tnum": 1 })
        return Qt.font(spec)
    }

    function quantize(raw) {
        const clamped = Math.max(root.from, Math.min(root.to, raw))
        return Math.round((clamped - root.from) / root.step) * root.step + root.from
    }

    onValueChanged: {
        if (dragArea.pressed)
            return
        if (root.holding) {
            if (Math.abs(root.value - root.live) < Math.max(0.01, root.step * 0.49))
                root.holding = false
            return
        }
        root.live = root.value
    }

    Timer {
        id: holdTimer
        interval: 1800
        repeat: false
        onTriggered: {
            root.holding = false
            root.live = root.value
        }
    }
    Timer {
        id: keyCommitTimer
        interval: 220
        repeat: false
        onTriggered: root.commit(root.live)
    }

    // 搜索命中高亮：位于所有行内容下方，不挡点击与滑块拖动。
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        anchors.topMargin: -2
        anchors.bottomMargin: -2
        radius: 10
        color: Qt.rgba(style.accent.r, style.accent.g, style.accent.b, root.dark ? 0.14 : 0.09)
        border.width: 1.5
        border.color: style.accent
        opacity: root.highlighted ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast } }
        Accessible.ignored: true
    }

    Label {
        id: titleLabel
        anchors.left: parent.left
        anchors.right: root.narrow ? valLabel.left : undefined
        anchors.rightMargin: 12
        anchors.top: root.narrow ? parent.top : undefined
        anchors.topMargin: root.narrow ? 2 : 0
        anchors.verticalCenter: root.narrow ? undefined : parent.verticalCenter
        width: root.narrow ? undefined : root.labelWidth
        text: root.title
        color: root.titleColor
        elide: Text.ElideRight
        font: root.hmFont(15, Theme.semiboldWeight)
    }

    Label {
        id: valLabel
        anchors.right: parent.right
        anchors.top: root.narrow ? parent.top : undefined
        anchors.topMargin: root.narrow ? 2 : 0
        anchors.verticalCenter: root.narrow ? undefined : parent.verticalCenter
        width: root.narrow ? 60 : 58
        horizontalAlignment: Text.AlignRight
        text: root.valueText.length > 0 ? root.valueText : (String(Math.round(root.live)) + root.suffix)
        color: root.valueColor
        font: root.hmFont(13, Theme.mediumWeight, true)
    }

    Item {
        id: trackWrap
        anchors.left: root.narrow ? parent.left : titleLabel.right
        anchors.leftMargin: root.narrow ? 0 : 16
        anchors.right: root.narrow ? parent.right : valLabel.left
        anchors.rightMargin: root.narrow ? 0 : 14
        anchors.top: root.narrow ? parent.top : undefined
        anchors.topMargin: root.narrow ? 31 : 0
        anchors.verticalCenter: root.narrow ? undefined : parent.verticalCenter
        height: 28
        readonly property real knobSize: 14
        readonly property real travel: Math.max(1, width - knobSize)
        readonly property real centerX: knobSize / 2 + travel * root.ratio

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: 8
            color: "transparent"
            border.width: 1.5
            border.color: style.sliderKnobRingHot
            visible: root.activeFocus && !dragArea.pressed
            Accessible.ignored: true
        }

        // 底轨 + 已填段：与宿主主题设置同款的细轨道。
        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: root.dark ? "#40ffffff" : "#33000000"
            clip: true
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(track.width, trackWrap.centerX))
                radius: 2
                gradient: Gradient {
                    GradientStop { position: 0; color: root.dark ? style.sliderFillStartDark : style.sliderFillStartLight }
                    GradientStop { position: 1; color: root.dark ? style.sliderFillEndDark : style.sliderFillEndLight }
                }
            }
        }

        // 拖动光晕 + 白色圆钮（无描边，对齐宿主原生滑块）。
        Item {
            x: trackWrap.centerX - 15
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            Rectangle {
                anchors.centerIn: parent
                width: 28
                height: 28
                radius: 14
                color: style.sliderHalo
                opacity: dragArea.pressed ? 0.22 : 0
                scale: dragArea.pressed ? 1 : 0.6
                Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.base } }
                Behavior on scale { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
            }
            Rectangle {
                anchors.centerIn: parent
                width: trackWrap.knobSize
                height: trackWrap.knobSize
                radius: width / 2
                color: style.sliderKnob
                scale: dragArea.pressed ? 1.08 : (dragArea.containsMouse ? 1.04 : 1)
                Behavior on scale { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            anchors.leftMargin: -6
            anchors.rightMargin: -6
            anchors.topMargin: -8
            anchors.bottomMargin: -8
            enabled: root.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            property real grabDx: 0
            function valueAt(mx, offset) {
                const localX = mx - 6 + (offset || 0)
                const r = Math.max(0, Math.min(1, (localX - trackWrap.knobSize / 2) / trackWrap.travel))
                return root.quantize(root.from + (root.to - root.from) * r)
            }
            onPressed: function (mouse) {
                root.holding = false
                holdTimer.stop()
                keyCommitTimer.stop()
                root.forceActiveFocus()
                const localX = mouse.x - 6
                dragArea.grabDx = Math.abs(localX - trackWrap.centerX) <= trackWrap.knobSize / 2 + 6
                    ? trackWrap.centerX - localX : 0
                root.live = valueAt(mouse.x, dragArea.grabDx)
            }
            onPositionChanged: function (mouse) {
                if (pressed)
                    root.live = valueAt(mouse.x, dragArea.grabDx)
            }
            onReleased: {
                dragArea.grabDx = 0
                root.holding = true
                holdTimer.restart()
                root.commit(root.live)
            }
            onCanceled: {
                dragArea.grabDx = 0
                root.holding = false
                root.live = root.value
            }
        }
    }
}