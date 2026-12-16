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

    function patch(part) {
        if (configuration && typeof configuration.patch === "function") configuration.patch(part);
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
            onPressedChanged: if (!pressed) root.patch({ lyricGap: Math.round(value) })
        }
        Label { text: Math.round(gapSlider.value) + "%"; color: Theme.floatingSecondaryText; font: Theme.font(12, Theme.regularWeight) }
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
        text: qsTr("主题与播放页共享华为红和透明玻璃语言；播放页保留原生歌词与播放能力。")
        wrapMode: Text.WordWrap
        color: Theme.floatingSecondaryText
        font: Theme.font(12, Theme.regularWeight)
    }
}
