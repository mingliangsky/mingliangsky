import QtQuick

// 鸿蒙 7 风线性图标（华为红描边），按名加载 assets/ 下的 SVG。
Image {
    id: iconRoot

    property string name: ""

    width: 20
    height: 20
    visible: name.length > 0
    source: name.length > 0 ? Qt.resolvedUrl("../assets/" + name + ".svg") : ""
    fillMode: Image.PreserveAspectFit
    smooth: true
    Accessible.ignored: true
}