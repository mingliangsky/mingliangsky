pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Controls
import EchoMusic.Theme

ColumnLayout {
    id: root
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

    function patch(part) {
        if (configuration && typeof configuration.patch === "function") configuration.patch(part);
    }

    function applyHostLyrics(value) {
        if (value && typeof value === "object")
            root.hostLyrics = Object.assign({}, root.hostLyrics, value);
    }

    function readHostLyrics() {
        if (!root.plugin || !root.plugin.settings)
            return;
        try {
            const op = root.plugin.settings.read("lyrics");
            const take = function () { root.applyHostLyrics(op && op.result); };
            take();
            if (op) {
                if (op.state === 0 || op.state === 1) op.completed.connect(take);
                op.changed.connect(take);
            }
        } catch (error) {}
    }

    function updateHostLyrics(part) {
        // 先本地回显，避免拖动松手后滑块回跳；随后以宿主返回值为准。
        root.hostLyrics = Object.assign({}, root.hostLyrics, part);
        if (!root.plugin || !root.plugin.settings)
            return;
        try {
            const op = root.plugin.settings.update("lyrics", part);
            const refresh = function () { root.readHostLyrics(); };
            if (op) {
                if (op.state === 0 || op.state === 1) op.completed.connect(refresh);
                op.changed.connect(refresh);
            }
        } catch (error) {}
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
                root.plugin.settings.observe("huawei.skin.panel", "lyrics", function (value) {
                    root.applyHostLyrics(value);
                });
        } catch (error) {}
    }

    Label {
        Layout.fillWidth: true
        text: qsTr("歌词显示")
        color: Theme.floatingText
        font: Theme.font(13, Theme.semiboldWeight)
    }

    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("歌词字号"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSlider {
            id: lyricSlider
            Layout.preferredWidth: 160
            from: 80; to: 150; stepSize: 5
            value: typeof root.values.lyricScale === "number" ? root.values.lyricScale : 100
            onPressedChanged: if (!pressed) root.patch({ lyricScale: Math.round(value) })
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
            value: typeof root.values.lyricGap === "number" ? root.values.lyricGap : 100
            // 拖动过程中就实时写入，松手再落一次终值 —— 调的时候马上能看到行距变化。
            onValueChanged: if (pressed) root.patch({ lyricGap: Math.round(value) })
            onPressedChanged: if (!pressed) root.patch({ lyricGap: Math.round(value) })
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
            value: Math.round(root.hostAlignPosition * 100)
            onPressedChanged: if (!pressed) root.updateHostLyrics({ alignPosition: Math.round(value) / 100 })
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
        text: qsTr("歌词位置、隐藏已播放和字色与宿主歌词设置同步；副行颜色为本皮肤单独设置。")
        wrapMode: Text.WordWrap
        color: Theme.floatingSecondaryText
        font: Theme.font(12, Theme.regularWeight)
    }
}