pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 1.2.3 · 宿主原生表面融合：仅挂在宿主原生歌词页底部控制区上方（lyrics.aboveControls）。
// 目的只是在原生底栏与歌词之间补一层与底栏同色系的柔和渐隐，让过渡不断层；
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