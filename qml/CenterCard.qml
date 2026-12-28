import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.4 · 宿主原生风格设置分组：嵌入宿主面板时完全透明，只保留留白与统一的设置行节奏，
// 不再套圆角玻璃卡片或逐行分隔线，和宿主「主题设置」里的标准控件保持同一观感。
Rectangle {
    id: ccd
    required property var host
    default property alias content: cbody.data
    property alias spacing: cbody.spacing
    // 1.2.4 · 设置搜索定位：objectName 交给递归查找，整张组短暂描边高亮。
    property string settingKey: ""
    objectName: settingKey.length > 0 ? "setting-" + settingKey : ""
    width: parent ? parent.width : 0
    height: cbody.implicitHeight + (host.flatSurface ? 0 : 28)
    radius: host.flatSurface ? 0 : 16
    color: host.flatSurface ? "transparent" : (host.uiStyle.palCardFill)
    border.width: host.flatSurface ? 0 : 1
    border.color: host.uiStyle.palCardBorder
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        anchors.topMargin: -2
        anchors.bottomMargin: -2
        radius: 12
        color: "transparent"
        border.width: 1.5
        border.color: host.accentRed
        visible: host.highlightKey.length > 0 && host.highlightKey === ccd.settingKey
        z: 6
        Accessible.ignored: true
    }
    Column {
        id: cbody
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: host.flatSurface ? 4 : 14
        spacing: 2
    }
}