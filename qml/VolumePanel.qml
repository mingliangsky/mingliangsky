pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 音量面板：内容与信息结构向宿主原生音量面板（PlaybackVolumePanel）对齐 ——
// 顶部「音量」+ 静音键 + 右侧大号百分比；滑轨 0–150%（100% 为参考点、可点，超过 100% 是软件增益区）；
// 轨道下方 0 / 100 / 150 刻度；分割线后是「标准音量 / 增益可能影响音质」状态行 +「调回 100%」+ ⓘ 说明；
// ⓘ 展开后是增益说明与当前额外增益 dB。
// 视觉仍是我们自己的华为风：玻璃面板、白点柔光渐变轨道、白点悬停/拖拽光晕（跟随沉浸光感强度）、
// 磨砂百分比气泡、墨色悬停，字体统一 HarmonyOS Sans；只有超出 100% 的增益段用华为红区分。
// 关键区别：拖动时用本地值先行跟手，宿主回报慢也不会拖住白点。
Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    // 悬停/按下墨色，见 HmInk.qml。
    HmInk { id: ink }
    // 1.2.2：强调色、浮层材质、圆角与字体统一走 HmStyle。
    HmStyle { id: style }

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    function hmFont(pixelSize, weight, tabular) {
        return style.hmFont(pixelSize, weight, tabular)
    }
    required property var player
    signal closed
    // 5.9.5：「透明磨砂玻璃」之前只在设置里写、没有任何地方读，是个假开关。
    // 现在真正接到玻璃层 —— 关掉后两块面板只剩实色底，玻璃高光与描边一起收掉。
    property bool glass: true
    // 1.2.2：白点光晕强弱跟随全页统一的沉浸光感强度（与进度条同一个旋钮），未传入时保持默认 60%。
    property real lightIntensity: 0.6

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
    Component.onCompleted: if (Theme.store && Theme.store.motionEnabled) intro.restart()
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
    readonly property bool motionAllowed: !Theme.store || Theme.store.motionEnabled !== false
    // 与宿主原生面板同一口径：远端投屏时最高 100%，本机最高 150%（超过 100% 为软件增益）。
    // 插件接口拿不到投屏状态，统一按 150% 上限；宿主若只接受 100%，乐观值超时后会回落到真实值。
    readonly property real maximumVolume: 150
    readonly property real referenceVolume: 100
    readonly property real volumeValue: playerReady && typeof player.volume === "number" && isFinite(player.volume)
        ? Math.max(0, Math.min(root.maximumVolume, player.volume)) : 40
    // 拖动中优先用本地值，松手/点档/滚轮后也先保持本地乐观值，等宿主回报再交回，
    // 避免宿主回声慢时白点被拽回去又跳出来。
    property real dragValue: 0
    property bool dragging: false
    property real optimisticVolume: -1
    property double lastSendAt: 0
    readonly property real shownVolume: root.dragging ? root.dragValue
        : (root.optimisticVolume >= 0 ? root.optimisticVolume : root.volumeValue)
    readonly property real ratio: Math.max(0, Math.min(1, root.shownVolume / root.maximumVolume))
    readonly property bool boosted: root.maximumVolume > 100 && root.shownVolume > 100
    readonly property bool muted: root.shownVolume <= 1
    // ⓘ 展开的「音量与软件增益说明」
    property bool explanationExpanded: false
    // 静音前的可听音量：静音 = 本地记下当前值再调到 0，取消静音时还原（插件接口没有独立静音开关）。
    property real lastAudibleVolume: 40

    // 面板宽度固定，高度随 ⓘ 说明展开/收起伸缩（由 explain 的 height 动画驱动，root 的 height 跟随 implicitHeight，
    // 不再在 implicitHeight 上叠 Behavior —— 两层动画互相追会导致玻璃底暂时停在旧高度、说明文字溢出面板外）。
    width: 300
    implicitHeight: body.y + body.height + 14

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
        const v = Math.round(Math.max(0, Math.min(root.maximumVolume, value)))
        root.lastSendAt = Date.now()
        if (!root.playerReady || typeof root.player.setVolume !== "function") return;
        try { root.player.setVolume(v); }
        catch (error) { console.warn("[huawei-music] 音量调节暂不可用：", error && error.message ? error.message : error); }
    }
    function queueVolume(value, force) {
        const v = Math.max(0, Math.min(root.maximumVolume, value))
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
    // 静音 / 取消静音：与宿主面板那颗喇叭键同位置、同语义（没有独立静音接口就用 0 与记忆值互切）。
    function toggleMute() {
        if (root.muted) root.queueVolume(root.lastAudibleVolume > 1 ? root.lastAudibleVolume : 40, true)
        else {
            root.lastAudibleVolume = root.shownVolume
            root.queueVolume(0, true)
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: style.radiusSheet
        color: style.panelFill
        // 与队列面板共用同一条玻璃底与描边（HmStyle.panelFill / panelBorder）。
        border.width: 1
        border.color: style.panelBorder
    }
    GlassPanel {
        anchors.fill: parent
        kind: "panel"
        strength: root.glass ? style.glassStrength : 0
        radius: style.radiusSheet
    }
    // 面板空白区自己吃掉点击，避免点到标题/留白时穿透到后面的「点遮罩关闭」层。
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        // 整个面板任意位置都能滚轮微调（轨道区域由上面的 knobArea 先接手），每次 ±5%。
        onWheel: wheel => {
            wheel.accepted = true
            root.queueVolume(root.shownVolume + (wheel.angleDelta.y > 0 ? 5 : -5), true)
        }
    }

    Column {
        id: body
        x: 18
        y: 14
        width: root.width - 36
        spacing: 0

        // —— 头部：音量 + 静音键 + 右侧大号数值 ——
        Item {
            width: body.width
            height: 34
            Label {
                id: title
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("音量")
                color: "#f5f3f4"
                font: root.hmFont(14, Theme.semiboldWeight)
            }
            // 静音键：与宿主原生面板同位置（紧跟标题），图标跟音量换形状。
            Item {
                id: muteButton
                anchors.left: title.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                Accessible.name: root.muted ? qsTr("取消静音") : qsTr("静音")
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: muteHover.pressed ? ink.firm : (muteHover.containsMouse ? ink.soft : "transparent")
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: Qt.resolvedUrl(root.muted ? "../assets/icon-volume-mute.svg" : root.shownVolume < 50 ? "../assets/icon-volume.svg" : "../assets/icon-volume-high.svg")
                    sourceSize: Qt.size(18, 18)
                    fillMode: Image.PreserveAspectFit
                    opacity: muteHover.containsMouse ? 0.98 : 0.86
                }
                MouseArea {
                    id: muteHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleMute()
                }
            }
            // 大号百分比：26 号数字 + 11 号 %（宿主原生结构），数字用等宽数字特性防跳动。
            Item {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: valueNumber.implicitWidth + 3 + valueUnit.implicitWidth
                height: 36
                Label {
                    id: valueNumber
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    text: Math.round(root.shownVolume).toString()
                    color: "#f5f3f4"
                    font: root.hmFont(28, Theme.regularWeight, true)
                }
                Label {
                    id: valueUnit
                    anchors.left: valueNumber.right
                    anchors.leftMargin: 3
                    anchors.bottom: valueNumber.bottom
                    anchors.bottomMargin: 5
                    text: "%"
                    color: "#a29ca1"
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }
        }

        // 悬停/拖动气泡的站位（气泡高 22 + 间距 6，贴在轨道上方）。
        Item { width: 1; height: 30 }

        // —— 滑轨：0–150%，100 处参考刻度 + 100→150 的华为红增益段 ——
        Item {
            id: track
            width: body.width
            height: 22
            readonly property bool hot: knobArea.containsMouse || knobArea.pressed
            readonly property real knobX: width * root.ratio
            readonly property real refRatio: Math.min(1, root.referenceVolume / root.maximumVolume)
            readonly property real normalRatio: Math.min(root.ratio, track.refRatio)

            // 轨道底：4px，悬停加到 7px。
            Rectangle {
                id: volRail
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: track.hot ? 7 : 4
                radius: height / 2
                color: track.hot ? "#4dffffff" : "#30ffffff"
                Behavior on height { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: motion.fast } }
            }
            // 增益区（100→150）底纹：极淡华为红薄膜，向右渐隐，提示这一段是软件增益而不是已调音量。
            Rectangle {
                visible: root.maximumVolume > 100
                x: track.refRatio * track.width
                width: Math.max(0, track.width - x)
                anchors.verticalCenter: parent.verticalCenter
                height: volRail.height
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#26f04438" }
                    GradientStop { position: 1.0; color: "#0af04438" }
                }
                Behavior on height { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            }
            // 100% 参考刻度：一小截竖线，和下方可点的「100」对齐。
            Rectangle {
                visible: root.maximumVolume > 100
                x: Math.round(track.refRatio * track.width) - 0.5
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 9
                color: "#ccc9c2c6"
            }
            // 已调音量段（0→100 以内）：与播放页进度条同一套极淡柔光渐变，悬停整体提一档。
            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: track.normalRatio * track.width
                height: volRail.height
                radius: height / 2
                visible: width > 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: track.hot ? "#e0d9d9" : "#c9c1c1" }
                    GradientStop { position: 0.72; color: track.hot ? "#ffffff" : "#f0eaea" }
                    GradientStop { position: 1.0; color: "#ffffff" }
                }
            }
            // 增益段（100→当前值）：华为红渐变，一眼能看出已经进了软件增益。
            Rectangle {
                objectName: "volumeGainFill"
                visible: root.boosted
                x: track.refRatio * track.width
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, (root.ratio - track.refRatio) * track.width)
                height: volRail.height
                radius: height / 2
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#e63a30" }
                    GradientStop { position: 1.0; color: style.accentHover }
                }
            }
            // 白点 + 两层光晕：悬停/按住时白点变大、光晕加重，亮度跟随全页沉浸光感强度。
            Rectangle {
                id: knob
                x: Math.max(-width / 2, Math.min(track.width - width / 2, track.knobX - width / 2))
                anchors.verticalCenter: parent.verticalCenter
                width: knobArea.pressed ? 13 : (knobArea.containsMouse ? 11 : 8)
                height: width
                radius: width / 2
                color: "#ffffff"
                Behavior on width { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width + (knobArea.pressed ? 14 : 12)
                    height: width
                    radius: width / 2
                    // 普通音量白晕；进入软件增益后转华为红晕，和红色增益段呼应。
                    color: root.boosted ? "#4df04438" : "#2effffff"
                    opacity: Math.min(1, (knobArea.pressed ? 1 : (knobArea.containsMouse ? 0.5 : 0)) * (0.45 + 0.75 * root.lightIntensity))
                    Behavior on opacity { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                }
            }
            // 拖动/悬停时贴在白点上方的百分比气泡：与进度条预览气泡同款顶部略亮的磨砂渐变与细描边。
            Rectangle {
                id: volumeBubble
                readonly property real centerAt: knob.x + knob.width / 2
                width: bubbleLabel.implicitWidth + 18
                height: 22
                radius: 11
                y: -height - 6
                x: Math.max(0, Math.min(track.width - width, centerAt - width / 2))
                opacity: track.hot ? 1 : 0
                visible: opacity > 0.001
                gradient: Gradient {
                    GradientStop { position: 0.0; color: style.bubbleFrom }
                    GradientStop { position: 0.55; color: style.bubbleMid }
                    GradientStop { position: 1.0; color: style.bubbleTo }
                }
                border.width: 1
                border.color: style.bubbleBorder
                Behavior on opacity { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 2
                    anchors.bottomMargin: -2
                    radius: parent.radius
                    color: style.shadow
                    z: -1
                }
                Label {
                    id: bubbleLabel
                    anchors.centerIn: parent
                    text: Math.round(root.shownVolume) + "%"
                    color: knobArea.pressed ? "#ffffff" : (root.boosted ? "#ffd7d2" : "#f2eef0")
                    font: root.hmFont(11, knobArea.pressed ? Theme.semiboldWeight : Theme.mediumWeight, true)
                }
            }
            MouseArea {
                id: knobArea
                anchors.fill: parent
                anchors.topMargin: -10
                anchors.bottomMargin: -10
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function valueAt(mouseX) {
                    return Math.max(0, Math.min(1, mouseX / Math.max(1, width))) * root.maximumVolume
                }
                onPressed: mouse => root.begin(valueAt(mouse.x))
                onPositionChanged: mouse => { if (pressed) root.move(valueAt(mouse.x)) }
                onReleased: root.end()
                onCanceled: root.end()
                onWheel: wheel => { wheel.accepted = true; root.queueVolume(root.shownVolume + (wheel.angleDelta.y > 0 ? 5 : -5), true) }
            }
        }

        // —— 刻度行：0 / 100（可点，一键回到原始增益）/ 150 ——
        Item {
            width: body.width
            height: 26
            Label {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.topMargin: 2
                text: "0"
                color: "#a29ca1"
                font: root.hmFont(11, Theme.regularWeight)
            }
            // 「100」：与滑轨 100% 参考刻度对齐，点一下直接设回 100%。
            Item {
                id: referenceButton
                visible: root.maximumVolume > 100
                x: (root.referenceVolume / root.maximumVolume) * body.width - width / 2
                y: 0
                width: 44
                height: 22
                Accessible.name: qsTr("设为 100% 音量")
                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: referenceHover.pressed ? ink.firm : (referenceHover.containsMouse ? ink.soft : "transparent")
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    anchors.centerIn: parent
                    text: "100"
                    color: referenceHover.containsMouse || referenceHover.pressed ? "#ffffff" : "#c9c2c6"
                    font: root.hmFont(11, Theme.mediumWeight, true)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                MouseArea {
                    id: referenceHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.queueVolume(root.referenceVolume, true)
                }
            }
            Label {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 2
                text: root.maximumVolume.toString()
                color: "#a29ca1"
                font: root.hmFont(11, Theme.regularWeight)
            }
        }

        Item { width: 1; height: 10 }
        Rectangle { width: body.width; height: 1; color: style.hairline }

        // —— 状态行：圆点 + 标准音量/增益提示 +「调回 100%」+ ⓘ 说明开关 ——
        Item {
            width: body.width
            height: 40
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: 4
                radius: 2
                color: root.boosted ? style.accent : "#a29ca1"
            }
            Label {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: restoreButton.visible ? restoreButton.left : infoButton.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: root.boosted ? qsTr("增益可能影响音质") : (root.muted ? qsTr("已静音") : qsTr("标准音量"))
                color: "#a29ca1"
                font: root.hmFont(11, Theme.regularWeight)
                elide: Text.ElideRight
            }
            // 「调回 100%」：只在进入增益区时出现（宿主同款动作）。
            Item {
                id: restoreButton
                visible: root.boosted
                anchors.right: infoButton.left
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                width: restoreLabel.implicitWidth + 14
                height: 24
                Accessible.name: qsTr("将音量调回 100%，关闭额外增益")
                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: restoreHover.pressed ? ink.firm : (restoreHover.containsMouse ? ink.soft : "transparent")
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    id: restoreLabel
                    anchors.centerIn: parent
                    text: qsTr("调回 100%")
                    color: restoreHover.containsMouse || restoreHover.pressed ? "#ffffff" : style.accentDangerText
                    font: root.hmFont(11, Theme.semiboldWeight)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                MouseArea {
                    id: restoreHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.queueVolume(root.referenceVolume, true)
                }
            }
            // ⓘ：展开/收起下方说明。
            Item {
                id: infoButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                Accessible.name: root.explanationExpanded ? qsTr("收起音量说明") : qsTr("音量与软件增益说明")
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: infoHover.pressed ? ink.firm : (infoHover.containsMouse || root.explanationExpanded ? ink.soft : "transparent")
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: Qt.resolvedUrl("../assets/icon-info.svg")
                    opacity: root.explanationExpanded ? 1 : (infoHover.containsMouse ? 0.95 : 0.7)
                    Behavior on opacity { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast } }
                }
                MouseArea {
                    id: infoHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.explanationExpanded = !root.explanationExpanded
                }
            }
        }

        // —— 可展开的说明：增益含义 + 当前额外增益 dB（宿主原生面板的信息内容） ——
        Item {
            id: explain
            width: body.width
            height: root.explanationExpanded ? explainCol.height + 8 : 0
            clip: true
            Behavior on height { enabled: root.motionAllowed; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
            Column {
                id: explainCol
                width: parent.width
                spacing: 8
                Rectangle { width: explainCol.width; height: 1; color: style.hairline }
                Label {
                    width: explainCol.width
                    wrapMode: Text.WordWrap
                    lineHeight: 1.5
                    text: qsTr("100% 为原始增益。更高音量通过软件放大，可能影响音质；出现破音时请调低。")
                    color: "#a29ca1"
                    font: root.hmFont(11, Theme.regularWeight)
                }
                Label {
                    width: explainCol.width
                    wrapMode: Text.WordWrap
                    lineHeight: 1.5
                    text: root.boosted
                        ? qsTr("当前额外增益 +%1 dB").arg((20 * Math.log10(root.shownVolume / 100)).toFixed(1))
                        : qsTr("原始增益参考 100%")
                    color: root.boosted ? style.accentDangerText : "#a29ca1"
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
        }
    }
}