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
    spacing: 12
    readonly property var values: configuration && configuration.values ? configuration.values : ({})
    readonly property bool ambientOn: root.values.coverAmbient !== false

    function patch(part) {
        if (configuration && typeof configuration.patch === "function") configuration.patch(part);
    }

    Label {
        text: qsTr("背景氛围")
        color: Theme.floatingText
        font: Theme.font(12, Theme.semiboldWeight)
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: qsTr("华为红光晕")
            color: Theme.floatingText
            font: Theme.font(13, Theme.regularWeight)
        }
        EchoSlider {
            id: glowSlider
            Layout.preferredWidth: 170
            from: 0; to: 100; stepSize: 5
            value: typeof root.values.redGlow === "number" ? root.values.redGlow : 45
            onPressedChanged: if (!pressed) root.patch({ redGlow: Math.round(value) })
        }
        Label {
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            text: Math.round(glowSlider.value) + "%"
            color: Theme.floatingSecondaryText
            font: Theme.font(12, Theme.regularWeight)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: qsTr("封面环境色")
            color: Theme.floatingText
            font: Theme.font(13, Theme.regularWeight)
        }
        EchoSwitch {
            checked: root.values.coverAmbient !== false
            onToggled: root.patch({ coverAmbient: checked })
        }
    }

    RowLayout {
        Layout.fillWidth: true
        opacity: root.ambientOn ? 1 : 0.42
        Label {
            Layout.fillWidth: true
            text: qsTr("环境色强度")
            color: Theme.floatingText
            font: Theme.font(13, Theme.regularWeight)
        }
        EchoSlider {
            id: ambientSlider
            Layout.preferredWidth: 170
            enabled: root.ambientOn
            from: 0; to: 100; stepSize: 5
            value: typeof root.values.ambientStrength === "number" ? root.values.ambientStrength : 55
            onPressedChanged: if (!pressed && enabled) root.patch({ ambientStrength: Math.round(value) })
        }
        Label {
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            text: Math.round(ambientSlider.value) + "%"
            color: Theme.floatingSecondaryText
            font: Theme.font(12, Theme.regularWeight)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: qsTr("背景呼吸动效")
            color: Theme.floatingText
            font: Theme.font(13, Theme.regularWeight)
        }
        EchoSwitch {
            checked: root.values.ambientMotion !== false
            onToggled: root.patch({ ambientMotion: checked })
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: Theme.floatingSecondaryText
        opacity: 0.2
    }

    Label {
        text: qsTr("品牌与侧栏")
        color: Theme.floatingText
        font: Theme.font(12, Theme.semiboldWeight)
    }

    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            text: qsTr("侧栏品牌标识")
            color: Theme.floatingText
            font: Theme.font(13, Theme.regularWeight)
        }
        EchoSwitch {
            checked: root.values.brand !== false
            onToggled: root.patch({ brand: checked })
        }
    }

    Label {
        Layout.fillWidth: true
        text: qsTr("封面环境色与光晕只作用于背景层，红仅保留在品牌和当前操作上；窗口失焦或开启减少动效时背景呼吸自动暂停。")
        color: Theme.floatingSecondaryText
        wrapMode: Text.WordWrap
        font: Theme.font(12, Theme.regularWeight)
    }
}