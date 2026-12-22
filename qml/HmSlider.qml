pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.3 · 鸿蒙 7 风通栏滑块（华为红）：
// 上行 = 华为红线性图标 + 标题 + 右侧数值；下行 = 粗胶囊轨道（通栏）+ 华为红渐变填充 + 白色圆钮 + 拖动光晕。
// 兼容宿主设置面板（ColumnLayout 内 Layout.fillWidth）与插件页（自由布局）。
// value 只读外部绑定（可被 Binding 驱动），拖动只改 live，松手 emit commit(live)，并在落盘确认前保持 live 不回弹。
Item {
    id: root
    HmStyle { id: style }
    HmMotion { id: motion }
    property string icon: ""
    property string title: ""
    property color titleColor: "#f5f3f4"
    property color valueColor: "#a29ca1"
    property bool dark: true
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string suffix: "%"
    // 非空时覆盖右侧数值文本（如「垂直居中」）
    property string valueText: ""
    property real live: value
    property bool holding: false
    readonly property bool pressed: dragArea.pressed
    readonly property real ratio: Math.max(0, Math.min(1, (root.live - root.from) / Math.max(0.0001, root.to - root.from)))
    signal commit(real next)

    implicitWidth: 320
    implicitHeight: 78
    opacity: root.enabled ? 1 : 0.42
    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Slider
    Accessible.name: root.title
    Accessible.description: root.valueText.length > 0 ? root.valueText : (String(Math.round(root.live)) + root.suffix)
    // 1.2.3：键盘可调 —— 左右/上下方向键按步长，PageUp/PageDown 十倍步长，Home/End 到两端。
    // 连续按键时 live 即时跟手，落盘用 220ms 防抖，避免长按产生大量存储写入。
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

    // 外部配置值变化时更新 live；刚落盘确认的提交若与 live 一致就解除保持，否则在 holdTimer 期间不回弹。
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

    Image {
        id: headIcon
        x: 0
        y: 3
        width: 20
        height: 20
        visible: root.icon.length > 0
        source: root.icon.length > 0 ? Qt.resolvedUrl("../assets/" + root.icon + ".svg") : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: root.enabled ? 1 : 0.5
        Accessible.ignored: true
    }

    Label {
        id: titleLabel
        anchors.left: headIcon.visible ? headIcon.right : parent.left
        anchors.leftMargin: headIcon.visible ? 12 : 0
        anchors.right: valLabel.left
        anchors.rightMargin: 12
        anchors.top: parent.top
        anchors.topMargin: 2
        text: root.title
        color: root.titleColor
        elide: Text.ElideRight
        font: root.hmFont(14, Theme.mediumWeight)
    }

    Label {
        id: valLabel
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 2
        text: root.valueText.length > 0 ? root.valueText : (String(Math.round(root.live)) + root.suffix)
        color: root.valueColor
        font: root.hmFont(12, Theme.mediumWeight, true)
    }

    Item {
        id: trackWrap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 32
        height: 40
        readonly property real knobSize: 28
        readonly property real travel: Math.max(1, width - knobSize)
        readonly property real centerX: knobSize / 2 + travel * root.ratio

        // 键盘焦点环：只在 Tab/方向键聚焦时出现，不干扰鼠标拖动时的光晕。
        Rectangle {
            anchors.fill: parent
            anchors.margins: -5
            radius: 16
            color: "transparent"
            border.width: 1.5
            border.color: style.sliderKnobRingHot
            visible: root.activeFocus && !dragArea.pressed
            Accessible.ignored: true
        }

        // 底轨 + 已填段
        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            radius: 11
            color: root.dark ? style.sliderTrackDark : style.sliderTrackLight
            clip: true
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(track.width, trackWrap.centerX))
                radius: 11
                gradient: Gradient {
                    GradientStop { position: 0; color: root.dark ? style.sliderFillStartDark : style.sliderFillStartLight }
                    GradientStop { position: 1; color: root.dark ? style.sliderFillEndDark : style.sliderFillEndLight }
                }
            }
        }

        // 拖动光晕 + 白色圆钮
        Item {
            x: trackWrap.centerX - 27
            anchors.verticalCenter: parent.verticalCenter
            width: 54
            height: 54
            Rectangle {
                anchors.centerIn: parent
                width: 54
                height: 54
                radius: 27
                color: style.sliderHalo
                opacity: dragArea.pressed ? 0.15 : 0
                scale: dragArea.pressed ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: motion.base } }
                Behavior on scale { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 40
                height: 40
                radius: 20
                color: style.sliderHalo
                opacity: dragArea.pressed ? 0.28 : 0
                scale: dragArea.pressed ? 1 : 0.7
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
                Behavior on scale { NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
            }
            Rectangle {
                id: knob
                anchors.centerIn: parent
                width: trackWrap.knobSize
                height: trackWrap.knobSize
                radius: width / 2
                color: style.sliderKnob
                border.width: 2
                border.color: dragArea.pressed ? style.sliderKnobRingHot : style.sliderKnobRing
                scale: dragArea.pressed ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            anchors.leftMargin: -4
            anchors.rightMargin: -4
            anchors.topMargin: -4
            anchors.bottomMargin: -4
            enabled: root.enabled
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            // 抓住圆钮时记住按下点相对钮心的偏移，拖动时圆钮不会被瞬间吸到指针正下方。
            property real grabDx: 0
            // 鼠标 x 换算：外扩 4px 还原后，按圆钮中心在 [knobRadius, width-knobRadius] 的行程映射成数值。
            function valueAt(mx, offset) {
                const localX = mx - 4 + (offset || 0)
                const r = Math.max(0, Math.min(1, (localX - trackWrap.knobSize / 2) / trackWrap.travel))
                return root.quantize(root.from + (root.to - root.from) * r)
            }
            onPressed: function (mouse) {
                root.holding = false
                holdTimer.stop()
                keyCommitTimer.stop()
                root.forceActiveFocus()
                const localX = mouse.x - 4
                dragArea.grabDx = Math.abs(localX - trackWrap.centerX) <= trackWrap.knobSize / 2 + 4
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
