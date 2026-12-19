pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Controls
import EchoMusic.Theme

ColumnLayout {
    id: root
    // 1.2.2：插件自绘的预览卡、性能胶囊、色块描边统一走 HmStyle / HmInk / HmMotion。
    // 三者在 layout 里 visible=false，ColumnLayout 不计入排布，不会多出空隙。
    HmStyle { id: style }
    HmInk { id: ink }
    HmMotion { id: motion }
    required property AppearanceConfiguration configuration
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    spacing: 16
    readonly property var values: configuration && configuration.values ? configuration.values : ({})

    // —— 宿主歌词设置（lyrics 域）——
    // 歌词位置 / 隐藏已播放 / 已播字色 / 未播字色 与宿主「皮肤设置 → 歌词显示」写的是同一份全局值：
    // 这里读出宿主当前值回显，改动通过 settings.update("lyrics", ...) 写回，宿主那边也会同步变化。
    // 副行颜色不在宿主的 lyrics 域里，作为本皮肤的私有项存在 configuration 里，播放页优先采用。
    property var hostLyrics: ({})
    property var lyricsLease: null

    function patch(part) {
        if (configuration && typeof configuration.patch === "function") configuration.patch(part);
    }

    function applyHostLyrics(value) {
        if (value && typeof value === "object")
            root.hostLyrics = Object.assign({}, root.hostLyrics, value);
    }

    // 按操作 state 只结算一次并断开信号：宿主完成一个设置操作时常会先后补 changed/completed，
    // 两个都接又不清理，就会反复触发读设置、甚至级联出下一次读。
    function settleOperation(op, fn) {
        if (!op) { fn(); return }
        let done = false
        const finish = function () {
            if (done) return
            let st = -1
            try { st = Number(op.state) } catch (error) {}
            if (st === 0 || st === 1) return
            done = true
            try { if (op.changed) op.changed.disconnect(finish) } catch (error) {}
            try { if (op.completed) op.completed.disconnect(finish) } catch (error) {}
            fn()
        }
        try { if (op.changed) op.changed.connect(finish) } catch (error) {}
        try { if (op.completed) op.completed.connect(finish) } catch (error) {}
        finish()
    }

    function readHostLyrics() {
        if (!root.plugin || !root.plugin.settings)
            return;
        try {
            const op = root.plugin.settings.read("lyrics");
            if (!op) return;
            root.settleOperation(op, function () { root.applyHostLyrics(op.result) });
        } catch (error) {}
    }

    function updateHostLyrics(part) {
        // 先本地回显，避免拖动松手后滑块回跳；随后以宿主返回值为准。
        root.hostLyrics = Object.assign({}, root.hostLyrics, part);
        if (!root.plugin || !root.plugin.settings)
            return;
        try {
            const op = root.plugin.settings.update("lyrics", part);
            if (!op) return;
            root.settleOperation(op, function () { root.readHostLyrics() });
        } catch (error) {}
    }

    // 宿主原生播放页的歌词字号取 lyrics 域的 fontScale（0.7–1.4，宿主设置里没有入口），
    // 本皮肤调字号时一起写过去，避免宿主原生页与插件页字号不一致。
    function syncHostLyricFont(percent) {
        const want = Math.max(0.7, Math.min(1.4, (typeof percent === "number" ? percent : 120) / 100));
        const current = root.hostLyrics && typeof root.hostLyrics.fontScale === "number" ? root.hostLyrics.fontScale : null;
        if (current !== null && Math.abs(current - want) < 0.011) return;
        root.updateHostLyrics({ fontScale: want });
    }

    readonly property real hostAlignPosition: (root.hostLyrics && typeof root.hostLyrics.alignPosition === "number")
        ? Math.max(0, Math.min(1, root.hostLyrics.alignPosition)) : 0.30
    readonly property bool hostHidePassed: root.hostLyrics && root.hostLyrics.hidePassedLines === true

    readonly property color coverColor: {
        try {
            const player = root.plugin ? root.plugin.player : null;
            const snap = player && player.snapshot ? player.snapshot : null;
            return Theme.store.lyricAccent(snap && snap.coverColor ? snap.coverColor : "transparent");
        } catch (error) {
            return Theme.accent;
        }
    }

    function resolveLook(textKey, coverKey, key, followKey, fallback) {
        const h = root.hostLyrics || ({});
        const text = h[textKey];
        if (typeof text === "string" && text.length > 0) return text;
        if (h[coverKey] === true || h[followKey] === true) return root.coverColor;
        const value = h[key];
        return typeof value === "string" && value.length > 0 ? value : fallback;
    }

    readonly property color playedResolved: root.resolveLook("textColor", "useCoverColor", "playedColor", "followCoverColor", "#ffffff")
    readonly property color unplayedResolved: root.resolveLook("unplayedTextColor", "unplayedUseCoverColor", "unplayedColor", "unplayedFollowCoverColor", "#e6d8d0d5")
    readonly property real previewScale: Math.max(0.8, Math.min(1.5, (typeof root.values.lyricScale === "number" ? root.values.lyricScale : 120) / 100))
    readonly property real previewGap: Math.max(0.4, Math.min(2.0, (typeof root.values.lyricGap === "number" ? root.values.lyricGap : 130) / 100))
    readonly property string performanceMode: {
        const v = String(root.values.performanceMode || "auto")
        return (v === "smooth" || v === "saver") ? v : "auto"
    }
    readonly property color secondaryResolved: {
        if (root.values.lyricSecondaryUseCover === true) return root.coverColor;
        const own = root.values.lyricSecondaryColor;
        if (typeof own === "string" && own.length > 0) return own;
        try {
            const info = root.plugin && root.plugin.player ? root.plugin.player.lyricsInfo : null;
            if (info && info.secondaryFollowCoverColor) return root.coverColor;
            if (info && typeof info.secondaryColor === "string" && info.secondaryColor.length > 0) return info.secondaryColor;
        } catch (error) {}
        return Qt.rgba(1, 1, 1, 0.35);
    }

    function opaqueHex(c) {
        try {
            return Qt.rgba(c.r, c.g, c.b, 1).toString();
        } catch (error) {
            return "#ffffff";
        }
    }

    Component.onCompleted: {
        root.readHostLyrics();
        try {
            if (root.plugin && root.plugin.settings)
                root.lyricsLease = root.plugin.settings.observe("huawei.skin.panel", "lyrics", function (value) {
                    root.applyHostLyrics(value);
                });
        } catch (error) { root.lyricsLease = null }
    }
    Component.onDestruction: {
        if (root.lyricsLease && typeof root.lyricsLease.dispose === "function") {
            try { root.lyricsLease.dispose() } catch (error) {}
        }
        root.lyricsLease = null
    }

    Label {
        Layout.fillWidth: true
        text: qsTr("歌词显示")
        color: Theme.floatingText
        font: Theme.font(13, Theme.semiboldWeight)
    }

    // 1.1.0：歌词设置即时预览卡。改字号/行距时这里同帧反馈，不用来回关面板看播放页效果。
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 148
        radius: style.radiusCard
        color: ink.soft
        border.width: 1
        border.color: style.panelBorder
        clip: true
        Label {
            x: 12
            y: 8
            text: qsTr("预览")
            color: Theme.floatingSecondaryText
            font: Theme.font(10, Theme.mediumWeight)
            opacity: 0.75
        }
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 6
            width: parent.width - 28
            spacing: Math.round(7 * root.previewGap)
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("穿过云层 我试着努力向你奔跑")
                color: root.unplayedResolved
                opacity: 0.55
                elide: Text.ElideRight
                font: Theme.font(Math.round(13 * root.previewScale), Theme.regularWeight)
            }
            Column {
                width: parent.width
                spacing: Math.max(2, Math.round(3 * root.previewGap))
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("但那个人已经不是我")
                    color: root.playedResolved
                    elide: Text.ElideRight
                    font: Theme.font(Math.round(19 * root.previewScale), Theme.semiboldWeight)
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Somewhere I can still feel you")
                    color: root.secondaryResolved
                    elide: Text.ElideRight
                    font: Theme.font(Math.round(11 * root.previewScale), Theme.regularWeight)
                }
            }
            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("风停了 云也慢慢散了")
                color: root.unplayedResolved
                opacity: 0.55
                elide: Text.ElideRight
                font: Theme.font(Math.round(13 * root.previewScale), Theme.regularWeight)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("歌词字号"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSlider {
            id: lyricSlider
            Layout.preferredWidth: 160
            from: 80; to: 150; stepSize: 5
            onValueChanged: if (pressed) root.patch({ lyricScale: Math.round(value) })
            // 松手时除了写皮肤配置，也把宿主 lyrics 域的 fontScale 一起对齐（宿主原生播放页读它）。
            onPressedChanged: if (!pressed) {
                root.patch({ lyricScale: Math.round(value) })
                root.syncHostLyricFont(Math.round(value))
            }
        }
        // 用 Binding 而不是直接写 value:，这样用户拖过滑块后绑定不会永久断开，
        // 外部恢复默认设置时仍能立即回弹到新值；按住拖动期间不抢指针。
        Binding {
            target: lyricSlider
            property: "value"
            value: typeof root.values.lyricScale === "number" ? root.values.lyricScale : 120
            when: !lyricSlider.pressed
        }
        Label { text: Math.round(lyricSlider.value) + "%"; color: Theme.floatingSecondaryText; font: Theme.font(12, Theme.regularWeight) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("歌词行距"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSlider {
            id: gapSlider
            Layout.preferredWidth: 160
            from: 40; to: 200; stepSize: 5
            // 拖动过程中就实时写入，松手再落一次终值 —— 调的时候马上能看到行距变化。
            onValueChanged: if (pressed) root.patch({ lyricGap: Math.round(value) })
            onPressedChanged: if (!pressed) root.patch({ lyricGap: Math.round(value) })
        }
        Binding {
            target: gapSlider
            property: "value"
            value: typeof root.values.lyricGap === "number" ? root.values.lyricGap : 130
            when: !gapSlider.pressed
        }
        Label { text: Math.round(gapSlider.value) + "%"; color: Theme.floatingSecondaryText; font: Theme.font(12, Theme.regularWeight) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("歌词位置"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSlider {
            id: alignSlider
            Layout.preferredWidth: 160
            from: 0; to: 100; stepSize: 5
            onPressedChanged: if (!pressed) root.updateHostLyrics({ alignPosition: Math.round(value) / 100 })
        }
        Binding {
            target: alignSlider
            property: "value"
            value: Math.round(root.hostAlignPosition * 100)
            when: !alignSlider.pressed
        }
        Label {
            Layout.preferredWidth: 52
            horizontalAlignment: Text.AlignRight
            text: Math.round(alignSlider.value) === 50 ? qsTr("垂直居中") : Math.round(alignSlider.value) + "%"
            color: Theme.floatingSecondaryText
            font: Theme.font(12, Theme.regularWeight)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("隐藏已播放"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch {
            checked: root.hostHidePassed
            onToggled: root.updateHostLyrics({ hidePassedLines: checked })
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("副行颜色"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        RowLayout {
            spacing: 8
            EchoSoftButton {
                text: qsTr("恢复默认")
                colors: Theme.floating
                onClicked: root.patch({ lyricSecondaryColor: "", lyricSecondaryUseCover: false })
            }
            EchoSoftButton {
                text: qsTr("更改")
                Accessible.name: qsTr("更改副行颜色")
                colors: Theme.floating
                rightPadding: 36
                onClicked: secondaryPicker.open()
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: Theme.controlRadius
                    color: root.secondaryResolved
                    EchoDashedFrame {
                        anchors.fill: parent
                        solid: true
                        strokeColor: Theme.floating.strongBorder
                        radius: Theme.controlRadius
                    }
                }
            }
        }
        EchoPopupLoader {
            id: secondaryPicker
            hostItem: root
            sourceComponent: EchoColorPickerDialog {
                objectName: "lyricSecondaryColorPicker"
                title: qsTr("选择副行颜色")
                value: root.opaqueHex(root.secondaryResolved)
                presets: ["#31cfa1", "#b9b9b9", "#ffffff", "#ffd166", "#ef476f", "#118ab2", "#8b5cf6", "#f97316", "#22c55e", "#60a5fa", "#f43f5e", "#0f172a"]
                dynamicLabel: qsTr("跟随封面取色")
                dynamicColor: root.coverColor
                dynamicSelected: root.values.lyricSecondaryUseCover === true
                onConfirmed: value => root.patch({ lyricSecondaryUseCover: false, lyricSecondaryColor: value })
                onDynamicConfirmed: root.patch({ lyricSecondaryColor: "", lyricSecondaryUseCover: true })
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("已播字色"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        RowLayout {
            spacing: 8
            EchoSoftButton {
                text: qsTr("恢复默认")
                colors: Theme.floating
                onClicked: root.updateHostLyrics({ useCoverColor: false, textColor: "#ffffff" })
            }
            EchoSoftButton {
                text: qsTr("更改")
                Accessible.name: qsTr("更改已播字色")
                colors: Theme.floating
                rightPadding: 36
                onClicked: playedPicker.open()
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: Theme.controlRadius
                    color: root.playedResolved
                    EchoDashedFrame {
                        anchors.fill: parent
                        solid: true
                        strokeColor: Theme.floating.strongBorder
                        radius: Theme.controlRadius
                    }
                }
            }
        }
        EchoPopupLoader {
            id: playedPicker
            hostItem: root
            sourceComponent: EchoColorPickerDialog {
                objectName: "lyricPlayedColorPicker"
                title: qsTr("选择已播字色")
                value: root.opaqueHex(root.playedResolved)
                presets: ["#ffffff", "#31cfa1", "#0071e3", "#ffcc00", "#ff6b6b", "#ec4899", "#8b5cf6", "#3b82f6", "#14b8a6", "#f97316", "#a3e635", "#94a3b8"]
                dynamicLabel: qsTr("封面主题色")
                dynamicColor: root.coverColor
                dynamicSelected: root.hostLyrics && root.hostLyrics.useCoverColor === true
                onConfirmed: value => root.updateHostLyrics({ textColor: value, useCoverColor: false })
                onDynamicConfirmed: root.updateHostLyrics({ textColor: "", useCoverColor: true })
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("未播字色"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        RowLayout {
            spacing: 8
            EchoSoftButton {
                text: qsTr("恢复默认")
                colors: Theme.floating
                onClicked: root.updateHostLyrics({ unplayedUseCoverColor: false, unplayedTextColor: Qt.rgba(1, 1, 1, 0.2).toString() })
            }
            EchoSoftButton {
                text: qsTr("更改")
                Accessible.name: qsTr("更改未播字色")
                colors: Theme.floating
                rightPadding: 36
                onClicked: unplayedPicker.open()
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: Theme.controlRadius
                    color: root.unplayedResolved
                    EchoDashedFrame {
                        anchors.fill: parent
                        solid: true
                        strokeColor: Theme.floating.strongBorder
                        radius: Theme.controlRadius
                    }
                }
            }
        }
        EchoPopupLoader {
            id: unplayedPicker
            hostItem: root
            sourceComponent: EchoColorPickerDialog {
                objectName: "lyricUnplayedColorPicker"
                title: qsTr("选择未播字色")
                value: root.opaqueHex(root.unplayedResolved)
                presets: ["#ffffff", "#b9b9b9", "#31cfa1", "#0071e3", "#ffcc00", "#ff6b6b", "#ec4899", "#8b5cf6", "#3b82f6", "#14b8a6", "#f97316", "#94a3b8"]
                dynamicLabel: qsTr("封面主题色")
                dynamicColor: root.coverColor
                dynamicSelected: root.hostLyrics && root.hostLyrics.unplayedUseCoverColor === true
                onConfirmed: value => root.updateHostLyrics({ unplayedTextColor: value, unplayedUseCoverColor: false })
                onDynamicConfirmed: root.updateHostLyrics({ unplayedTextColor: "", unplayedUseCoverColor: true })
            }
        }
    }

    Label {
        Layout.fillWidth: true
        text: qsTr("性能与动效")
        color: Theme.floatingText
        font: Theme.font(13, Theme.semiboldWeight)
    }
    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: qsTr("性能档位")
            color: Theme.floatingText
            font: Theme.font(13, Theme.regularWeight)
        }
        Row {
            spacing: 6
            Repeater {
                model: [
                    { value: "auto", label: qsTr("自动") },
                    { value: "smooth", label: qsTr("流畅") },
                    { value: "saver", label: qsTr("省电") }
                ]
                delegate: Rectangle {
                    id: perfChip
                    required property var modelData
                    readonly property bool selected: root.performanceMode === modelData.value
                    width: 54
                    height: 28
                    radius: style.radiusTooltip
                    // 未选中胶囊：静息用 surfaceChip 保底、悬停用 wellHot，和分享面板的模板胶囊同一档。
                    color: perfHover.pressed ? ink.firm
                         : (selected ? style.accentSelection : (perfHover.containsMouse ? ink.wellHot : style.surfaceChip))
                    border.width: selected ? 1 : 0
                    border.color: style.accentBorder
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                    Label {
                        anchors.centerIn: parent
                        text: perfChip.modelData.label
                        color: perfChip.selected ? style.textStrong : style.textSecondary
                        font: Theme.font(12, perfChip.selected ? Theme.semiboldWeight : Theme.regularWeight)
                    }
                    MouseArea {
                        id: perfHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.patch({ performanceMode: perfChip.modelData.value })
                    }
                }
            }
        }
    }
    Label {
        Layout.fillWidth: true
        text: {
            if (root.performanceMode === "smooth")
                return qsTr("流畅优先：保留实时频谱，停掉背景漂移、封面漂浮与呼吸循环。")
            if (root.performanceMode === "saver")
                return qsTr("省电：关闭实时频谱订阅与非必要动画，降低时钟采样，歌词与进度仍保持连续。")
            return qsTr("自动（推荐）：窗口失焦或最小化时自动暂停动效与采样，回到窗口后无缝续上。")
        }
        wrapMode: Text.WordWrap
        color: Theme.floatingSecondaryText
        font: Theme.font(11, Theme.regularWeight)
    }

    Label {
        Layout.fillWidth: true
        text: qsTr("播放页")
        color: Theme.floatingText
        font: Theme.font(13, Theme.semiboldWeight)
    }
    // 5.9.5：原来这里有一个「封面样式 / 圆角方形」的假选中块 —— 它没有点击行为、
    // 也没有第二个选项（圆盘版早已统一成方形），纯属遗留的装饰控件，已删除。
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("透明磨砂玻璃"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.glass !== false; onToggled: root.patch({ glass: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("封面沉浸背景"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.ambient !== false; onToggled: root.patch({ ambient: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("封面倾斜与按压"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.coverTilt !== false; onToggled: root.patch({ coverTilt: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("光感专辑墙背景"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.albumWall !== false; onToggled: root.patch({ albumWall: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("液态玻璃背景"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.liquidGlass !== false; onToggled: root.patch({ liquidGlass: checked }) }
    }
    Label {
        Layout.fillWidth: true
        text: qsTr("开启后专辑墙与封面氛围以更通透的层次透出；宿主提供背景纹理时叠加真实液态玻璃折射，首次使用会一并请求「背景读取」授权。未授权或省电档自动回退深色背景。")
        wrapMode: Text.WordWrap
        color: Theme.floatingSecondaryText
        font: Theme.font(11, Theme.regularWeight)
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("播放呼吸光晕"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.pulse !== false; onToggled: root.patch({ pulse: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("滚轮切歌 / 微调进度"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.wheel !== false; onToggled: root.patch({ wheel: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("键盘快捷键（空格/方向键/Esc）"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.keyboard !== false; onToggled: root.patch({ keyboard: checked }) }
    }
    Label {
        Layout.fillWidth: true
        text: qsTr("歌词位置、隐藏已播放和字色与宿主歌词设置同步；副行颜色为本皮肤单独设置。点击播放页封面可进入封面聚焦。")
        wrapMode: Text.WordWrap
        color: Theme.floatingSecondaryText
        font: Theme.font(12, Theme.regularWeight)
    }
}