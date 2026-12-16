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

    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("华为红光晕"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSlider {
            id: glowSlider
            Layout.preferredWidth: 170
            from: 0; to: 100; stepSize: 5
            value: typeof root.values.redGlow === "number" ? root.values.redGlow : 45
            onPressedChanged: if (!pressed) root.patch({ redGlow: Math.round(value) })
        }
        Label { text: Math.round(glowSlider.value) + "%"; color: Theme.floatingSecondaryText; font: Theme.font(12, Theme.regularWeight) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("封面环境色"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.coverAmbient !== false; onToggled: root.patch({ coverAmbient: checked }) }
    }
    RowLayout {
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("侧栏品牌标识"); color: Theme.floatingText; font: Theme.font(13, Theme.regularWeight) }
        EchoSwitch { checked: root.values.brand !== false; onToggled: root.patch({ brand: checked }) }
    }
    Label {
        Layout.fillWidth: true
        text: qsTr("华为红只用于品牌与交互强调，背景保持克制、通透。")
        color: Theme.floatingSecondaryText
        wrapMode: Text.WordWrap
        font: Theme.font(12, Theme.regularWeight)
    }
}
