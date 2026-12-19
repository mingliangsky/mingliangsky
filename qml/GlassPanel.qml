import QtQuick

// 统一的透明玻璃：白墨渐变、细边与顶部高光，背景仍清晰可见。
// 1.2.2：支持按层级取默认圆角与高光内缩 —— panel（大浮层）/ card（内部卡片）/ pill（胶囊）。
Rectangle {
    id: root
    property real strength: 0.12
    property string kind: "panel"
    readonly property real defaultRadius: kind === "card" ? 14 : (kind === "pill" ? height / 2 : 20)
    readonly property real sheenInset: kind === "card" ? 14 : (kind === "pill" ? 10 : 22)
    radius: defaultRadius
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
        anchors.leftMargin: root.sheenInset
        anchors.rightMargin: root.sheenInset
        height: 1
        color: Qt.rgba(1, 1, 1, Math.min(0.24, root.strength * 1.9))
        visible: root.strength > 0
    }
}