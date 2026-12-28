import QtQuick
import EchoMusic.Controls
import EchoMusic.Theme

// 1.2.4 · 外观中心「恢复本页默认」：直接复用宿主原生 EchoSoftButton（中性 5% 墨色、6px 圆角、36px 高、
// 12px semibold），与宿主设置弹窗底部的「恢复默认」按钮完全同源；宿主注入面板（hostPanel）时隐藏，避免重复。
Item {
    id: buttonRoot

    property string label: qsTr("恢复本页默认")
    property bool hostPanel: false
    property bool dark: false
    property color subColor: "#746d72"
    property color accentColor: "#f04438"
    property int motionFast: 140
    property var fontFn: null
    signal reset()

    visible: !buttonRoot.hostPanel
    width: parent ? parent.width : 0
    height: visible ? 42 : 0
    EchoSoftButton {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        colors: Theme.floating
        text: buttonRoot.label
        onClicked: buttonRoot.reset()
    }
}