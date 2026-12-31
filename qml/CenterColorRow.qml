import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.4 · 宿主原生风格颜色行：左侧纯文字标题（可带说明），右侧低干扰的「恢复默认」与填充式「更改色块」；
// 窄面板（播放页皮肤设置抽屉）自动改为上下排。交互与信号保持不变。
Item {
    id: ccr
    required property var host
    property string settingKey: ""
    objectName: settingKey.length > 0 ? "setting-" + settingKey : ""
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property color swatch: "#ffffff"
    // 1.2.5 · 对比度守门：以页面底色 base 为参照，低于 minContrast 时提示（只提示，不改用户选择）。
    property color base: "#1a1a1c"
    property real minContrast: 2.8
    signal reset()
    signal pick()
    width: parent ? parent.width : 0
    readonly property bool narrow: width > 0 && width < 380
    function channelLum(v) {
        return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    }
    function colorLum(c) {
        return 0.2126 * ccr.channelLum(c.r) + 0.7152 * ccr.channelLum(c.g) + 0.0722 * ccr.channelLum(c.b)
    }
    // 半透明色先按 alpha 叠到底色上，再算 WCAG 对比度。
    readonly property real contrastRatio: {
        const a = ccr.swatch.a === undefined ? 1 : ccr.swatch.a
        const mix = Qt.rgba(ccr.swatch.r * a + ccr.base.r * (1 - a),
                            ccr.swatch.g * a + ccr.base.g * (1 - a),
                            ccr.swatch.b * a + ccr.base.b * (1 - a), 1)
        const l1 = ccr.colorLum(mix)
        const l2 = ccr.colorLum(ccr.base)
        const hi = Math.max(l1, l2)
        const lo = Math.min(l1, l2)
        return (hi + 0.05) / (lo + 0.05)
    }
    readonly property bool lowContrast: ccr.contrastRatio < ccr.minContrast
    height: (ccr.narrow
            ? (ccr.subtitle.length > 0 ? 104 : 84)
            : (ccr.subtitle.length > 0 ? 60 : 48)) + (ccr.lowContrast ? (ccr.narrow ? 22 : 18) : 0)
    opacity: ccr.enabled ? 1 : 0.42
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        radius: 10
        color: Qt.rgba(host.accentRed.r, host.accentRed.g, host.accentRed.b, host.dark ? 0.14 : 0.09)
        border.width: 1.5
        border.color: host.accentRed
        visible: host.highlightKey.length > 0 && host.highlightKey === ccr.settingKey
        Accessible.ignored: true
    }
    Column {
        anchors.left: parent.left
        anchors.right: ccr.narrow ? parent.right : colorButtons.left
        anchors.rightMargin: ccr.narrow ? 0 : 14
        anchors.top: ccr.narrow ? parent.top : undefined
        anchors.topMargin: ccr.narrow ? 8 : 0
        anchors.verticalCenter: ccr.narrow ? undefined : parent.verticalCenter
        spacing: 2
        Label {
            width: parent.width
            text: ccr.title
            color: host.fg
            elide: Text.ElideRight
            font: host.hmFont(15, Theme.semiboldWeight)
        }
        Label {
            width: parent.width
            visible: ccr.subtitle.length > 0
            text: ccr.subtitle
            color: host.sub
            wrapMode: Text.Wrap
            maximumLineCount: ccr.narrow ? 2 : 2
            elide: Text.ElideRight
            lineHeight: 1.15
            font: host.hmFont(11, Theme.regularWeight)
        }
        Label {
            width: parent.width
            visible: ccr.lowContrast
            text: qsTr("提示：对比度 ") + ccr.contrastRatio.toFixed(1) + qsTr(":1，可能看不清")
            color: host.accentText
            elide: Text.ElideRight
            maximumLineCount: 1
            font: host.hmFont(11, Theme.mediumWeight)
        }
    }
    Row {
        id: colorButtons
        anchors.right: parent.right
        anchors.rightMargin: 0
        anchors.bottom: ccr.narrow ? parent.bottom : undefined
        anchors.bottomMargin: ccr.narrow ? 8 : 0
        anchors.verticalCenter: ccr.narrow ? undefined : parent.verticalCenter
        spacing: 8
        Rectangle {
            id: resetBtn
            width: resetLabel.implicitWidth + 20
            height: 34
            radius: 8
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: ccr.title + qsTr("恢复默认")
            Accessible.onPressAction: ccr.reset()
            color: resetHover.pressed
                   ? (host.dark ? "#28ffffff" : "#18000000")
                   : (resetHover.containsMouse ? (host.dark ? "#1cffffff" : "#10000000") : "transparent")
            border.width: resetBtn.activeFocus ? 1.5 : 0
            border.color: host.accentRed
            Behavior on color { enabled: host.motionAllowed; ColorAnimation { duration: host.uiMotion.fast } }
            Keys.onPressed: function (event) {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    event.accepted = true
                    ccr.reset()
                }
            }
            Label {
                id: resetLabel
                anchors.centerIn: parent
                text: qsTr("恢复默认")
                color: host.sub
                font: host.hmFont(12, Theme.mediumWeight)
            }
            MouseArea {
                id: resetHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: resetBtn.forceActiveFocus()
                onClicked: ccr.reset()
            }
        }
        Rectangle {
            id: pickBtn
            width: 104
            height: 38
            radius: 10
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: ccr.title + qsTr("更改")
            Accessible.onPressAction: ccr.pick()
            color: pickHover.pressed
                   ? (host.dark ? "#3a3a3e" : "#e0dfe3")
                   : (pickHover.containsMouse ? (host.dark ? "#343438" : "#e5e4e8") : (host.dark ? "#2c2c2f" : "#ececee"))
            border.width: pickBtn.activeFocus ? 1.5 : 0
            border.color: host.accentRed
            Behavior on color { enabled: host.motionAllowed; ColorAnimation { duration: host.uiMotion.fast } }
            Keys.onPressed: function (event) {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    event.accepted = true
                    ccr.pick()
                }
            }
            Row {
                id: pickBody
                anchors.centerIn: parent
                spacing: 8
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("更改")
                    color: host.fg
                    font: host.hmFont(13, Theme.mediumWeight)
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    radius: 6
                    color: ccr.swatch
                    border.width: 1
                    border.color: host.dark ? "#33ffffff" : "#33000000"
                }
            }
            MouseArea {
                id: pickHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: pickBtn.forceActiveFocus()
                onClicked: ccr.pick()
            }
        }
    }
}