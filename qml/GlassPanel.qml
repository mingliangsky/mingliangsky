import QtQuick

// 统一的透明玻璃：白墨渐变、细边与顶部高光，背景仍清晰可见。
Rectangle {
    id: root
    property real strength: 0.12
    radius: 24
    color: "transparent"
    border.width: strength > 0 ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, Math.min(0.22, strength * 1.5))
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, root.strength) }
        GradientStop { position: 0.52; color: Qt.rgba(1, 1, 1, root.strength * 0.55) }
        GradientStop { position: 1; color: Qt.rgba(0.88, 0.90, 0.94, root.strength * 0.30) }
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        height: 1
        color: Qt.rgba(1, 1, 1, Math.min(0.24, root.strength * 1.9))
        visible: root.strength > 0
    }
}
