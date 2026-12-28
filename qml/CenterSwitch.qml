import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.4 · 宿主原生风格开关行：左侧纯文字标题（可带一行说明）、右侧胶囊开关，不显示图标；
// 行高与字号对齐宿主主题设置里的标准开关项。
Item {
    id: csw
    required property var host
    property string settingKey: ""
    objectName: settingKey.length > 0 ? "setting-" + settingKey : ""
    // 保留 icon 属性兼容既有调用，宿主原生风格不渲染行首图标。
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool checked: false
    signal toggle(bool next)
    width: parent ? parent.width : 0
    height: csw.subtitle.length > 0 ? 60 : 48
    opacity: csw.enabled ? 1 : 0.42
    activeFocusOnTab: csw.enabled
    Accessible.role: Accessible.CheckBox
    Accessible.name: csw.title
    Accessible.description: csw.subtitle
    Accessible.checked: csw.checked
    Accessible.onPressAction: if (csw.enabled) csw.toggle(!csw.checked)
    Keys.onPressed: function (event) {
        if (!csw.enabled) return
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true
            csw.toggle(!csw.checked)
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        radius: 10
        color: Qt.rgba(host.accentRed.r, host.accentRed.g, host.accentRed.b, host.dark ? 0.14 : 0.09)
        border.width: 1.5
        border.color: host.accentRed
        visible: host.highlightKey.length > 0 && host.highlightKey === csw.settingKey
        Accessible.ignored: true
    }
    Label {
        anchors.left: parent.left
        anchors.right: swBox.left
        anchors.rightMargin: 16
        anchors.top: parent.top
        anchors.topMargin: csw.subtitle.length > 0 ? 10 : 0
        anchors.bottom: csw.subtitle.length > 0 ? undefined : parent.bottom
        verticalAlignment: Text.AlignVCenter
        text: csw.title
        color: host.fg
        elide: Text.ElideRight
        font: host.hmFont(15, Theme.semiboldWeight)
    }
    Label {
        id: swSub
        visible: csw.subtitle.length > 0
        anchors.left: parent.left
        anchors.right: swBox.left
        anchors.rightMargin: 16
        anchors.top: parent.top
        anchors.topMargin: 34
        text: csw.subtitle
        color: host.sub
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        lineHeight: 1.15
        font: host.hmFont(11, Theme.regularWeight)
    }
    Rectangle {
        id: swBox
        anchors.right: parent.right
        anchors.rightMargin: 2
        anchors.verticalCenter: parent.verticalCenter
        width: 46
        height: 26
        radius: 13
        color: csw.checked ? host.accentRed : (host.dark ? "#3cffffff" : "#32000000")
        Behavior on color { enabled: host.motionAllowed; ColorAnimation { duration: host.uiMotion.fast } }
        Rectangle {
            width: 20
            height: 20
            radius: 10
            y: 3
            x: csw.checked ? 23 : 3
            color: "#ffffff"
            Behavior on x { enabled: host.motionAllowed; NumberAnimation { duration: host.uiMotion.fast; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            id: switcherRing
            anchors.fill: parent
            anchors.margins: -4
            radius: 17
            color: "transparent"
            border.width: 1.5
            border.color: host.accentRed
            visible: csw.activeFocus
            Accessible.ignored: true
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: csw.enabled
        cursorShape: Qt.PointingHandCursor
        onPressed: csw.forceActiveFocus()
        onClicked: csw.toggle(!csw.checked)
    }
}