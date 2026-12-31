pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.3 · 全插件统一居中弹层骨架：
// 遮罩（#99000000）→ 顶部华为红氛围 → 圆角 24 玻璃弹窗 → 标题/副标题/统一关闭键 → 内容槽。
// 插件内需要统一居中弹层时直接套用这套骨架，不再各自画一套遮罩和关闭键。
FocusScope {
    id: root
    // 弹层打开时把焦点收进弹层作用域，保证 Esc 能关闭、Tab 不会跑到背后的页面。
    focus: visible
    onVisibleChanged: if (visible) root.forceActiveFocus()
    HmStyle { id: style; dark: root.dark }
    HmMotion { id: motion }
    property string title: ""
    property string subtitle: ""
    property bool dark: true
    property bool closeOnScrim: true
    // 页面高度不够时自动收紧，永远不会超出所在页面。
    property int dialogWidth: 780
    property int dialogHeight: 620
    property int padH: 26
    property int padV: 20
    property int headerHeight: 44
    property int headerGap: 12
    readonly property color fg: root.dark ? style.textPrimary : "#1a1a1c"
    readonly property color sub: root.dark ? style.textSecondary : "#66696c"
    readonly property alias dialog: card
    readonly property alias bodyItem: body
    default property alias contentData: body.data
    signal closeRequested()
    // 弹层内焦点位于任意子控件时，Esc 冒泡到弹层根节点统一关闭。
    Keys.onEscapePressed: function (event) {
        if (root.closeOnScrim && root.visible) {
            event.accepted = true
            root.closeRequested()
        }
    }

    Rectangle {
        anchors.fill: parent
        color: style.scrim
        MouseArea {
            anchors.fill: parent
            enabled: root.closeOnScrim
            // 点击遮罩关闭只是辅助操作，不单独暴露给读屏。
            Accessible.ignored: true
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
            Accessible.ignored: true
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
                GradientStop { position: 0; color: style.palAccentWashStrong }
                GradientStop { position: 0.65; color: "#00e84026" }
                GradientStop { position: 1; color: "#00e84026" }
            }
        }
        // 1.2.5 · 沉浸光感近似：顶部轻高光 + 顶缘细亮边，玻璃感只在弹窗表面出现，不叠在内容上。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.min(120, card.height * 0.28)
            radius: card.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(style.glassRimColor.r, style.glassRimColor.g, style.glassRimColor.b, style.glassTopSheen) }
                GradientStop { position: 1; color: "#00ffffff" }
            }
            Accessible.ignored: true
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: card.radius * 0.75
            anchors.rightMargin: card.radius * 0.75
            height: 1
            radius: 1
            color: Qt.rgba(style.glassRimColor.r, style.glassRimColor.g, style.glassRimColor.b, style.glassRimOpacity)
            Accessible.ignored: true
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