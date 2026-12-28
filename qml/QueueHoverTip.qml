import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

Rectangle {
    id: tipBox
    required property var host
    property bool trigger: false
    property string text: ""
    property bool shown: false
    width: tipLabel.implicitWidth + 20
    height: 28
    radius: host.uiStyle.radiusTooltip
    color: host.uiStyle.tooltipFill
    border.width: 1
    border.color: host.uiStyle.bubbleBorder
    z: 100
    visible: shown
    opacity: shown ? 1 : 0
    Behavior on opacity { enabled: !Theme.store || Theme.store.motionEnabled !== false; NumberAnimation { duration: 120 } }
    onTriggerChanged: if (!trigger) shown = false
    Timer {
        interval: 420
        running: tipBox.trigger && !tipBox.shown
        onTriggered: tipBox.shown = true
    }
    x: Math.round((parent.width - width) / 2)
    y: parent ? parent.height + 6 : 0
    Label {
        id: tipLabel
        anchors.centerIn: parent
        text: tipBox.text
        color: host.uiStyle.textPrimary
        font: host.uiStyle.hmFont(12, 400)
    }
}
