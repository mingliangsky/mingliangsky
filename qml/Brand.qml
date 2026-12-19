pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

Item {
    id: root
    HmStyle { id: style }
    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    function hmFont(pixelSize, weight) {
        return style.hmFont(pixelSize, weight)
    }
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    property AppearanceConfiguration configuration: null
    property string kind: "sidebar"
    implicitWidth: 240
    implicitHeight: 720
    width: parent && parent.width > 0 ? parent.width : implicitWidth
    height: parent && parent.height > 0 ? parent.height : implicitHeight
    readonly property var values: configuration ? configuration.values : ({})
    visible: values.brand !== false && (width === 0 || width >= 200)

    Row {
        anchors.left: parent.left
        anchors.top: parent.top
        // 25 是把整组对到侧栏导航列上算出来的值：导航项图标中心在逻辑 38px，
        // 图标 26px 宽 → 左边距 38-13=25；词标左缘随之落到 61px，与导航文字左缘 62px 基本重合。
        // 原来 20 会让整组比导航列左移约 6px，看起来像没对齐。
        anchors.leftMargin: 25
        anchors.topMargin: 18
        // 图标与字之间必须留气口：原来 spacing 为 0，方块紧贴单词首字母，看着像图标被字压住。
        spacing: 10
        Rectangle {
            width: 26
            height: 26
            radius: 8
            color: Theme.accent
            border.width: 1
            border.color: Theme.dark ? "#33ffffff" : "#1a000000"
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.dark ? style.accentHover : style.accent }
                GradientStop { position: 1; color: Theme.dark ? "#d52e25" : "#dc3027" }
            }
            anchors.verticalCenter: parent.verticalCenter
            // 顶部一点高光，让红色方块有鹅卵石按键的立体感。
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 1
                height: 10
                radius: 7
                color: "#24ffffff"
            }
            Text {
                anchors.centerIn: parent
                text: "♪"
                color: "#ffffff"
                font: root.hmFont(15, Theme.semiboldWeight)
            }
        }
        // 词标：前半截正文色、后半截华为红，两段之间只留 1px，读起来是一个词。
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text { text: "EchoMusic"; color: Theme.colors.text; font: root.hmFont(17, Theme.semiboldWeight) }
            Text { text: "Next"; color: Theme.accent; font: root.hmFont(17, Theme.semiboldWeight) }
        }
    }
}
