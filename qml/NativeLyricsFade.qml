pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 1.2.3 · 宿主原生表面融合：挂在宿主底栏 PlayerBar 上方槽位（lyrics.aboveControls，随 bar.lyricStyle 显示）。
// 目的只是在底栏与上方歌词/内容之间补一层同色系柔和渐隐，让过渡不断层；仅华为主题生效；
// 不画红晕、不加玻璃框、不接管任何点击，也不遮挡歌词正文。
Item {
    id: root
    required property EchoPluginContext plugin
    required property string placement

    readonly property bool dark: Theme.dark !== false

    implicitHeight: 28
    implicitWidth: 100

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#00000000" }
            GradientStop { position: 1; color: root.dark ? "#66141314" : "#66ffffff" }
        }
    }
}