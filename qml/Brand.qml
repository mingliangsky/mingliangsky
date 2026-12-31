pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

Item {
    id: root
    HmStyle { id: style; dark: root.plugin && root.plugin.dark === true }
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
        Image {
            width: 26
            height: 26
            anchors.verticalCenter: parent.verticalCenter
            source: Qt.resolvedUrl("../assets/app-icon.png")
            sourceSize.width: 52
            sourceSize.height: 52
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
        // 词标：前半截正文色、后半截华为红，两段之间只留 1px，读起来是一个词。
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text { text: "EchoMusic"; color: Theme.colors.text; font: root.hmFont(17, Theme.semiboldWeight) }
            Text { text: "Next"; color: style.accentText; font: root.hmFont(17, Theme.semiboldWeight) }
        }
    }
}
