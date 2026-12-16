pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.Controls

// 图标按设备像素栅格化：源图 1:1 落在物理像素上，避免 2× 位图再被缩小取样导致线条发虚。
Item {
    id: root
    property url source
    property real visualScale: 1
    implicitWidth: 20
    implicitHeight: 20

    readonly property int rasterSize: Math.max(1, metrics.deviceSize.width, metrics.deviceSize.height)

    EchoImageMetrics {
        id: metrics
        item: root
        active: root.visible && String(root.source).length > 0
        source: root.source
    }

    Item {
        id: surface
        anchors.fill: parent
        scale: root.visualScale
        Image {
            id: image
            anchors.fill: parent
            source: root.source
            sourceSize: Qt.size(root.rasterSize, root.rasterSize)
            fillMode: Image.PreserveAspectFit
            smooth: true
            asynchronous: false
        }
    }
}