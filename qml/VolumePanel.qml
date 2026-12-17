pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 音量面板：滑块与播放页进度条用同一套视觉与手感 ——
// 轨道 4px（悬停 6）、已播段纯白、白点 9/12/13、拖拽外圈柔光、位置不做动画。
// 关键区别：拖动时用本地值先行跟手，宿主回报慢也不会拖住白点。
Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    // 悬停/按下墨色，见 HmInk.qml。
    HmInk { id: ink }

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    function hmFont(pixelSize, weight) {
        return Qt.font({ family: "HarmonyOS Sans SC", pixelSize: pixelSize, weight: weight })
    }
    required property var player
    signal closed
    // 5.9.5：「透明磨砂玻璃」之前只在设置里写、没有任何地方读，是个假开关。
    // 现在真正接到玻璃层 —— 关掉后两块面板只剩实色底，玻璃高光与描边一起收掉。
    property bool glass: true

    // 5.8.5：面板不再是"啪"地出现/消失 —— 进场淡入 + 上浮 8px，退场反向 120ms 后再通知外部销毁。
    property bool closing: false
    function dismiss() {
        if (root.closing)
            return
        root.closing = true
        // 宿主关闭了动效偏好时直接收掉，不再硬播 120ms 退场。
        if (Theme.store && Theme.store.motionEnabled === false) {
            root.closed()
            return
        }
        outro.restart()
    }
    Component.onCompleted: if (Theme.store.motionEnabled) intro.restart()
    // 5.9.4：面板的物理锚点是下面那颗音量圆钮，所以进场改成"从下往上长"——
    // 淡入 + 8px 上浮之外再叠一点以底边为原点的 0.94→1，开合像是从按钮里抽出来，不再是凭空浮起。
    scale: 1
    transformOrigin: Item.Bottom
    ParallelAnimation {
        id: intro
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: shift; property: "y"; from: 8; to: 0; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "scale"; from: 0.94; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: motion.fast; easing.type: Easing.InCubic }
        NumberAnimation { target: shift; property: "y"; to: 6; duration: motion.fast; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "scale"; to: 0.96; duration: motion.fast; easing.type: Easing.InCubic }
        onFinished: root.closed()
    }
    transform: Translate { id: shift }

    readonly property bool playerReady: player !== null && typeof player === "object"
    readonly property real volumeValue: playerReady && typeof player.volume === "number" && isFinite(player.volume)
        ? Math.max(0, Math.min(100, player.volume)) : 40
    // 拖动中优先用本地值，松手/点档/滚轮后也先保持本地乐观值，等宿主回报再交回，
    // 避免宿主回声慢时白点被拽回去又跳出来。
    property real dragValue: 0
    property bool dragging: false
    property real optimisticVolume: -1
    property double lastSendAt: 0
    readonly property real shownVolume: root.dragging ? root.dragValue
        : (root.optimisticVolume >= 0 ? root.optimisticVolume : root.volumeValue)
    readonly property real ratio: Math.max(0, Math.min(1, root.shownVolume / 100))

    width: 300
    height: 132

    // 宿主回声追上本地乐观值后立即交还控制权；超时没追上则回落到宿主真实值，避免假装成功。
    onVolumeValueChanged: {
        if (!root.dragging && root.optimisticVolume >= 0
                && Math.abs(root.volumeValue - root.optimisticVolume) <= 1) {
            optimisticTimer.stop()
            root.optimisticVolume = -1
        }
    }
    Timer {
        id: optimisticTimer
        interval: 700
        repeat: false
        onTriggered: if (!root.dragging) root.optimisticVolume = -1
    }
    // 拖动时每帧都改本地白点位置，但只按 50ms 节流把音量送给宿主，避免 setVolume 太密拖慢界面。
    Timer {
        id: sendTimer
        interval: 50
        repeat: false
        onTriggered: if (root.dragging) root.applyVolume(root.dragValue)
    }

    function applyVolume(value) {
        const v = Math.round(Math.max(0, Math.min(100, value)))
        root.lastSendAt = Date.now()
        if (!root.playerReady || typeof root.player.setVolume !== "function") return;
        try { root.player.setVolume(v); }
        catch (error) { console.warn("[huawei-music] 音量调节暂不可用：", error && error.message ? error.message : error); }
    }
    function queueVolume(value, force) {
        const v = Math.max(0, Math.min(100, value))
        root.optimisticVolume = v
        if (!root.dragging) optimisticTimer.restart()
        const now = Date.now()
        if (force || now - root.lastSendAt >= 50) {
            sendTimer.stop()
            root.applyVolume(v)
        } else if (!sendTimer.running) {
            sendTimer.restart()
        }
    }
    function begin(v) {
        root.dragging = true
        root.dragValue = v
        optimisticTimer.stop()
        sendTimer.stop()
        root.queueVolume(v, true)
    }
    function move(v) {
        root.dragValue = v
        root.queueVolume(v, false)
    }
    function end() {
        if (!root.dragging) return
        const v = root.dragValue
        sendTimer.stop()
        root.dragging = false
        root.optimisticVolume = v
        optimisticTimer.restart()
        root.applyVolume(v)
    }

    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Qt.rgba(0.05, 0.04, 0.06, 0.86)
        // 与队列面板同一条 1px 描边：两块面板现在成对出现，边不能一个有、一个没有。
        border.width: 1
        border.color: "#1affffff"
    }
    GlassPanel {
        anchors.fill: parent
        strength: root.glass ? 0.18 : 0
        radius: 20
    }
    // 面板空白区自己吃掉点击，避免点到标题/留白时穿透到后面的「点遮罩关闭」层。
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
    }

    Label {
        id: title
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 18
        anchors.topMargin: 14
        text: qsTr("音量")
        color: "#f5f3f4"
        font: root.hmFont(14, Theme.semiboldWeight)
    }

    // 关闭键与队列面板同款：26×26 圆角热区，悬停出墨。
    Item {
        id: closeButton
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        width: 26
        height: 26
        Accessible.name: qsTr("关闭")
        Rectangle {
            anchors.fill: parent
            radius: 9
            color: closeHover.pressed ? ink.firm : (closeHover.containsMouse ? ink.soft : "transparent")
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        Label {
            anchors.centerIn: parent
            text: "×"
            color: closeHover.containsMouse ? "#ffffff" : "#e2dcdf"
            font: root.hmFont(17, Theme.regularWeight)
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        MouseArea {
            id: closeHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.dismiss()
        }
    }

    Label {
        id: valueLabel
        anchors.left: title.right
        anchors.leftMargin: 10
        anchors.baseline: title.baseline
        text: Math.round(root.shownVolume) + "%"
        color: "#ded7da"
        font: root.hmFont(12, Theme.semiboldWeight)
    }

    // 喇叭图标跟着音量换形状（静音 / 中 / 高），跟播放页那个圆钮里的图标同一套资源。
    Image {
        id: volumeGlyph
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.verticalCenter: track.verticalCenter
        width: 18
        height: 18
        source: Qt.resolvedUrl(root.shownVolume <= 1 ? "../assets/icon-volume-mute.svg" : root.shownVolume < 50 ? "../assets/icon-volume.svg" : "../assets/icon-volume-high.svg")
        sourceSize: Qt.size(18, 18)
        fillMode: Image.PreserveAspectFit
        opacity: 0.82
    }

    Item {
        id: track
        anchors.left: volumeGlyph.right
        anchors.right: parent.right
        anchors.top: title.bottom
        anchors.topMargin: 20
        anchors.leftMargin: 12
        anchors.rightMargin: 20
        height: 22
        readonly property bool hot: knobArea.containsMouse || knobArea.pressed
        readonly property real knobX: width * root.ratio

        Rectangle {
            id: volRail
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: track.hot ? 6 : 4
            radius: height / 2
            color: track.hot ? "#4dffffff" : "#30ffffff"
            Behavior on height { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        Rectangle {
            anchors.left: volRail.left
            anchors.verticalCenter: parent.verticalCenter
            // 用已钳制后的圆点位置算已播段，100% 时不会溢出轨道半个圆点。
            width: Math.max(0, Math.min(track.width, knob.x + knob.width))
            height: volRail.height
            radius: height / 2
            color: track.hot ? "#ffffff" : "#f2eeee"
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        Rectangle {
            id: knob
            x: Math.max(-width / 2, Math.min(track.width - width / 2, track.knobX - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: knobArea.pressed ? 13 : (knobArea.containsMouse ? 12 : 9)
            height: width
            radius: width / 2
            color: "#ffffff"
            Behavior on width { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width + 14
                height: width
                radius: width / 2
                color: "#2effffff"
                opacity: knobArea.pressed ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
            }
        }
        MouseArea {
            id: knobArea
            anchors.fill: parent
            anchors.topMargin: -8
            anchors.bottomMargin: -8
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function valueAt(mouseX) {
                return Math.max(0, Math.min(1, mouseX / Math.max(1, width))) * 100
            }
            onPressed: mouse => root.begin(valueAt(mouse.x))
            onPositionChanged: mouse => { if (pressed) root.move(valueAt(mouse.x)) }
            onReleased: root.end()
            onCanceled: root.end()
            onWheel: wheel => root.queueVolume(root.shownVolume + (wheel.angleDelta.y > 0 ? 5 : -5), true)
        }
    }

    Row {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18
        anchors.bottomMargin: 14
        spacing: 8
        Repeater {
            model: [40, 70, 100]
            delegate: Rectangle {
                required property int modelData
                readonly property bool active: Math.abs(root.shownVolume - modelData) < 1
                width: 46
                height: 26
                radius: 13
                // 三档预设：静息薄底，悬停提一档，按下再深一点 —— 和播放页其它胶囊同一套墨色。
                color: active ? "#f2f0f1" : (chipHover.pressed ? ink.firm : (chipHover.containsMouse ? ink.wellHot : ink.soft))
                border.width: 1
                border.color: active ? "#00ffffff" : "#1affffff"
                Behavior on color { ColorAnimation { duration: motion.fast } }
                Label {
                    anchors.centerIn: parent
                    text: modelData + "%"
                    color: parent.active ? "#241f22" : "#ded7da"
                    font: root.hmFont(11, parent.active ? Theme.semiboldWeight : Theme.mediumWeight)
                }
                MouseArea {
                    id: chipHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.queueVolume(modelData, true)
                }
            }
        }
    }
}
