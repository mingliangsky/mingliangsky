pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.3 · 全插件统一关闭热区：弹层、报告、外观中心与右侧面板共用同一尺寸、悬停与无障碍标注。
Item {
    id: root
    HmStyle { id: style; dark: root.dark }
    HmMotion { id: motion }
    property bool dark: true
    property color fg: root.dark ? style.textPrimary : style.palTextOnPage
    property int size: 30
    signal clicked()
    implicitWidth: root.size
    implicitHeight: root.size
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("关闭")
    Accessible.onPressAction: root.clicked()

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: width / 2
        color: hover.containsMouse ? (style.palButtonHover) : (style.palPillHover)
        border.width: 1
        border.color: root.dark ? "#1effffff" : "#12000000"
        Behavior on color { ColorAnimation { duration: motion.fast } }
        Label {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -1
            text: "×"
            color: root.fg
            font: style.hmFont(18, Theme.mediumWeight)
        }
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}