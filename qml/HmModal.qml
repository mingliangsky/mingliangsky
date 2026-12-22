pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.3 · 全插件统一居中弹层骨架：
// 遮罩（#99000000）→ 顶部华为红氛围 → 圆角 24 玻璃弹窗 → 标题/副标题/统一关闭键 → 内容槽。
// 足迹当日/档案/目标弹层使用它；后续新弹层直接套用，不再各自画一套遮罩和关闭键。
Item {
    id: root
    HmStyle { id: style }
    HmMotion { id: motion }
    property string title: ""
    property string subtitle: ""
    property bool dark: true
    property bool closeOnScrim: true
    // 默认值对齐华为足迹弹层；页面高度不够时自动收紧，永远不会超出所在页面。
    property int dialogWidth: 780
    property int dialogHeight: 620
    property int padH: 26
    property int padV: 20
    property int headerHeight: 44
    property int headerGap: 12
    readonly property color fg: root.dark ? style.textPrimary : "#211d20"
    readonly property color sub: root.dark ? style.textSecondary : "#a29ca1"
    readonly property alias dialog: card
    readonly property alias bodyItem: body
    default property alias contentData: body.data
    signal closeRequested()

    Rectangle {
        anchors.fill: parent
        color: style.scrim
        MouseArea {
            anchors.fill: parent
            enabled: root.closeOnScrim
            onClicked: root.closeRequested()
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(root.dialogWidth, root.width - 32)
        height: Math.min(root.dialogHeight, root.height - 20)
        radius: 24
        color: root.dark ? style.modalFillDark : style.modalFillLight
        border.width: 1
        border.color: root.dark ? style.modalBorderDark : style.modalBorderLight
        // 挡住点击与滚轮，避免穿透到遮罩或底下的页面
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: function (wheel) { wheel.accepted = true }
        }
        // 顶部华为红氛围
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: style.modalGlowHeight
            radius: card.radius
            gradient: Gradient {
                GradientStop { position: 0; color: root.dark ? "#33f04438" : "#1ff04438" }
                GradientStop { position: 0.65; color: "#00f04438" }
                GradientStop { position: 1; color: "#00f04438" }
            }
        }

        Item {
            id: header
            x: root.padH
            y: root.padV
            width: card.width - root.padH * 2
            height: root.headerHeight
            Column {
                anchors.left: parent.left
                anchors.right: closeBtn.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Label {
                    width: parent.width
                    text: root.title
                    color: root.fg
                    elide: Text.ElideRight
                    font: style.hmFont(19, Theme.boldWeight)
                }
                Label {
                    width: parent.width
                    text: root.subtitle
                    color: root.sub
                    elide: Text.ElideRight
                    font: style.hmFont(12, Theme.regularWeight)
                }
            }
            HmCloseButton {
                id: closeBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                dark: root.dark
                fg: root.fg
                onClicked: root.closeRequested()
            }
        }

        Item {
            id: body
            x: root.padH
            y: root.padV + root.headerHeight + root.headerGap
            width: card.width - root.padH * 2
            height: card.height - root.padV * 2 - root.headerHeight - root.headerGap
        }
    }
}