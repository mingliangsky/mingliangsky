pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import EchoMusic.Theme
import EchoMusic.Controls
import EchoMusic.Playback

// 1.2.3 · 播放页音量面板：内容继续直接对齐宿主原生 PlaybackVolumePanel 的控件、排版与交互；
// 外层底壳改用插件当前 HmStyle + GlassPanel 的深色磨砂半透明膜，与队列/皮肤设置浮层统一质感。
// 复用宿主 EchoTextLine / EchoIconButton / PlaybackLevelValue / PlaybackLevelSlider /
// EchoActionButton / EchoDivider / EchoDashedFrame 与插件深色浮层色彩，
// 保留插件侧乐观值 + 50ms 节流、滚轮 ±5、静音恢复与开合动画。
Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    // 浮层深色半透明底、1px 柔边与圆角统一走 HmStyle。
    HmStyle { id: style }

    required property var player
    signal closed
    // 面板玻璃层跟随「透明磨砂玻璃」开关；宿主原生面板本身没有磨砂层，保留属性兼容调用方。
    property bool glass: true

    // 播放页皮肤固定为深色底壳，音量的文字/图标/滑轨色跟随插件深色 token，
    // 不随宿主深浅色切换——避免宿主切到浅色外观时暗色文字落在深色磨砂膜上不可读。
    readonly property ThemeColors colors: ThemeColors {
        tone: style.textStrong
        text: style.textStrong
        secondaryText: style.textMuted
        elevated: style.panelFill
        card: "#1cffffff"
        border: style.panelBorder
        accent: style.accent
        accentText: style.accentDangerText
    }

    // 进场淡入 + 上浮 8px，退场反向 120ms 后再通知外部销毁。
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
    scale: 1
    transformOrigin: Item.Bottom
    ParallelAnimation {
        id: intro
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: shift; property: "y"; from: 8; to: 0; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "scale"; from: 0.96; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: motion.fast; easing.type: Easing.InCubic }
        NumberAnimation { target: shift; property: "y"; to: 6; duration: motion.fast; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "scale"; to: 0.97; duration: motion.fast; easing.type: Easing.InCubic }
        onFinished: root.closed()
    }
    transform: Translate { id: shift }

    readonly property bool playerReady: player !== null && typeof player === "object"
    readonly property bool motionAllowed: !Theme.store || Theme.store.motionEnabled !== false
    // 与宿主原生面板同一口径：本机最高 150%，超过 100% 为软件增益。
    readonly property real maximumVolume: 150
    readonly property real referenceVolume: 100
    readonly property real volumeValue: playerReady && typeof player.volume === "number" && isFinite(player.volume)
        ? Math.max(0, Math.min(root.maximumVolume, player.volume)) : 40
    // 拖动中优先用本地值，松手/点档/滚轮后也先保持本地乐观值，等宿主回报再交回。
    property real dragValue: 0
    property bool dragging: false
    property real optimisticVolume: -1
    property double lastSendAt: 0
    readonly property real shownVolume: root.dragging ? root.dragValue
        : (root.optimisticVolume >= 0 ? root.optimisticVolume : root.volumeValue)
    readonly property bool boosted: root.maximumVolume > 100 && root.shownVolume > 100
    readonly property bool muted: root.shownVolume <= 0
    // 宿主原生增益填充色：warning 与浮层文字色按 72/28 混合。
    readonly property color gainColor: Qt.rgba(
        root.colors.warning.r * .72 + root.colors.text.r * .28,
        root.colors.warning.g * .72 + root.colors.text.g * .28,
        root.colors.warning.b * .72 + root.colors.text.b * .28, 1)
    // ⓘ 展开的「音量与软件增益说明」
    property bool explanationExpanded: false
    // 静音前的可听音量：静音 = 本地记下当前值再调到 0，取消静音时还原。
    property real lastAudibleVolume: 40
    readonly property string gainDbText: root.boosted ? (20 * Math.log10(root.shownVolume / 100)).toFixed(1) : ""

    width: 320
    implicitHeight: layout.implicitHeight + 40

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
    // 拖动时每帧都改本地值，但只按 50ms 节流把音量送给宿主，避免 setVolume 太密拖慢界面。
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
    // PlaybackLevelSlider 的 moved 信号只在用户拖动/键盘调整时发出。
    function moveTo(value) {
        root.queueVolume(value, true)
    }
    // 静音 / 取消静音：与宿主面板那颗喇叭键同位置、同语义。
    function toggleMute() {
        if (root.muted) root.queueVolume(root.lastAudibleVolume > 0 ? root.lastAudibleVolume : 40, true)
        else {
            root.lastAudibleVolume = root.shownVolume
            root.queueVolume(0, true)
        }
    }
    function setReferenceVolume() {
        root.queueVolume(root.referenceVolume, true)
    }

    // 插件当前浮层质感：HmStyle 深色半透明底 + 1px 柔边 + GlassPanel 轻磨砂高光，圆角与队列/皮肤设置一致。
    Rectangle {
        anchors.fill: parent
        radius: style.radiusSheet
        color: style.panelFill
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
        onClicked: {}
    }
    // 面板任意位置滚轮 ±5，保留插件原有快捷调节。
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            event.accepted = true
            root.queueVolume(root.shownVolume + (event.angleDelta.y > 0 ? 5 : -5), true)
        }
    }

    // —— 以下内容、排版、文案与宿主 PlaybackVolumePanel.qml 一致 ——
    ColumnLayout {
        id: layout
        x: 20
        y: 20
        width: root.width - 40
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            EchoTextLine {
                text: qsTr("音量")
                font: Theme.font(13, Theme.semiboldWeight)
                color: root.colors.text
            }
            EchoIconButton {
                objectName: "playbackVolumeMute"
                colors: root.colors
                implicitWidth: 28
                implicitHeight: 28
                padding: 6
                hoverBackground: false
                glyph: root.muted ? "volume-off" : "volume-2"
                text: root.muted ? qsTr("取消静音") : qsTr("静音")
                onClicked: root.toggleMute()
            }
            Item {
                Layout.fillWidth: true
            }
            PlaybackLevelValue {
                valueName: "playbackVolumeValue"
                percent: Math.round(root.shownVolume)
                colors: root.colors
            }
        }
        PlaybackLevelSlider {
            id: slider
            objectName: "playbackVolumeSlider"
            colors: root.colors
            referenceValue: root.referenceVolume
            gainColor: root.gainColor
            from: 0
            to: root.maximumVolume
            stepSize: 1
            value: root.shownVolume
            onMoved: root.moveTo(value)
            Accessible.name: qsTr("音量")
            Accessible.description: root.boosted ? qsTr("已启用软件增益，可能影响音质") : qsTr("100% 为原始增益参考点")
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: 24
            EchoTextLine {
                x: slider.handle.width / 2
                text: "0"
                color: root.colors.secondaryText
                font: Theme.font(11, Theme.regularWeight)
            }
            EchoActionButton {
                id: referenceAction
                objectName: "playbackVolumeReference"
                visible: root.maximumVolume > 100
                x: slider.referenceX - width / 2
                width: 38
                height: 22
                padding: 0
                text: "100"
                Accessible.name: qsTr("设为 100% 音量")
                onClicked: root.setReferenceVolume()
                contentItem: EchoTextLine {
                    fillTextWidth: true
                    text: "100"
                    font: Theme.font(11, Theme.regularWeight)
                    color: referenceAction.hovered || referenceAction.visualFocus ? root.colors.accentText : root.colors.secondaryText
                    horizontalAlignment: Text.AlignHCenter
                }
                background: Item {
                    EchoDashedFrame {
                        anchors.fill: parent
                        visible: referenceAction.visualFocus
                        solid: true
                        strokeColor: root.colors.accent
                        radius: Theme.detailRadius
                    }
                }
            }
            EchoTextLine {
                anchors.right: parent.right
                anchors.rightMargin: slider.handle.width / 2
                text: root.maximumVolume.toString()
                color: root.colors.secondaryText
                font: Theme.font(11, Theme.regularWeight)
            }
        }
        EchoDivider {
            Layout.fillWidth: true
            Layout.topMargin: 4
            lineColor: root.colors.surfaceOutline
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            spacing: 6
            Rectangle {
                Layout.preferredWidth: 4
                Layout.preferredHeight: 4
                radius: 2
                color: root.boosted ? root.gainColor : root.colors.secondaryText
            }
            EchoTextLine {
                objectName: "playbackVolumeStatus"
                Layout.fillWidth: true
                fillTextWidth: true
                text: root.boosted ? qsTr("增益可能影响音质") : qsTr("标准音量")
                font: Theme.font(11, Theme.regularWeight)
                color: root.colors.secondaryText
            }
            EchoActionButton {
                id: restore
                objectName: "playbackVolumeRestore"
                visible: root.boosted
                padding: 0
                implicitWidth: contentItem.implicitWidth + 8
                implicitHeight: 28
                text: qsTr("调回 100%")
                Accessible.name: qsTr("将音量调回 100%，关闭额外增益")
                onClicked: root.setReferenceVolume()
                contentItem: EchoTextLine {
                    fillTextWidth: true
                    text: restore.text
                    color: root.colors.accentText
                    font: Theme.font(11, Theme.semiboldWeight)
                    horizontalAlignment: Text.AlignHCenter
                }
                background: Item {
                    EchoDashedFrame {
                        anchors.fill: parent
                        visible: restore.visualFocus
                        solid: true
                        strokeColor: root.colors.accent
                        radius: Theme.detailRadius
                    }
                }
            }
            EchoIconButton {
                objectName: "playbackVolumeInfo"
                colors: root.colors
                implicitWidth: 28
                implicitHeight: 28
                padding: 7
                glyph: "info-circle"
                text: root.explanationExpanded ? qsTr("收起音量说明") : qsTr("音量与软件增益说明")
                onClicked: root.explanationExpanded = !root.explanationExpanded
                Accessible.description: root.explanationExpanded ? qsTr("已展开") : qsTr("已收起")
            }
        }
        Loader {
            Layout.fillWidth: true
            active: root.explanationExpanded
            visible: active
            sourceComponent: ColumnLayout {
                spacing: 10
                EchoDivider {
                    Layout.fillWidth: true
                    lineColor: root.colors.surfaceOutline
                }
                EchoTextLine {
                    objectName: "playbackVolumeExplanation"
                    Layout.fillWidth: true
                    fillTextWidth: true
                    wrap: true
                    font: Theme.font(11, Theme.regularWeight)
                    color: root.colors.secondaryText
                    text: qsTr("100% 为原始增益。更高音量通过软件放大，可能影响音质；出现破音时请调低。")
                    lineHeight: 18
                }
                EchoTextLine {
                    objectName: "playbackVolumeGainDetails"
                    Layout.fillWidth: true
                    fillTextWidth: true
                    font: Theme.font(11, Theme.regularWeight)
                    color: root.colors.secondaryText
                    text: root.boosted ? qsTr("当前额外增益 +%1 dB").arg(root.gainDbText) : qsTr("原始增益参考 100%")
                    lineHeight: 18
                }
            }
        }
    }
}