pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

Item {
    id: root
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    property AppearanceConfiguration configuration: null
    property string kind: ""
    property url poster
    property url background

    implicitWidth: 1280
    implicitHeight: 800
    width: parent && parent.width > 0 ? parent.width : implicitWidth
    height: parent && parent.height > 0 ? parent.height : implicitHeight
    clip: true

    readonly property var values: configuration ? configuration.values : ({})
    readonly property bool dark: Theme.dark
    readonly property real glow: (typeof values.redGlow === "number" ? values.redGlow : 45) / 100
    readonly property bool ambient: values.coverAmbient !== false

    // 宿主会按当前封面主色在页面上半部叠加一层"封面氛围"渐变（顶部约 30% 不透明度、
    // 到 80% 高度归零），深色下就是"上半暖亮、下半冷暗"的阴阳分界。
    // 实测：真正起作用的是封面氛围开关（关掉后页面顶部与卡片各降 3~4 级），
    // 氛围强度在 12~100 之间对像素几乎没有影响。退出主题时都还原用户原本的设置。
    property real _prevAtmosphere: -1
    property bool _prevCoverAtmosphere: true
    Component.onCompleted: {
        if (!Theme.store || Theme.store.atmosphereStrength === undefined)
            return
        _prevAtmosphere = Theme.store.atmosphereStrength
        _prevCoverAtmosphere = Theme.store.coverAtmosphere
        Theme.store.atmosphereStrength = 12
        Theme.store.coverAtmosphere = false
    }
    Component.onDestruction: {
        if (_prevAtmosphere < 0 || !Theme.store)
            return
        Theme.store.atmosphereStrength = _prevAtmosphere
        Theme.store.coverAtmosphere = _prevCoverAtmosphere
    }

    // 整页底色由这里决定，和主题 palette 无关（宿主的面板不吃 palette）。
    // 华为首页的逻辑是"整块底色 + 内容浮在上面"，卡片只比底色亮几级、靠 1px 细线分区；
    // 原来 #232122 与卡片差 12 级，看起来是一块块拼接的，所以把底色抬到卡片附近。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: root.dark ? "#1f1e1f" : "#ffffff" }
            GradientStop { position: 0.55; color: root.dark ? "#1f1e1f" : "#fbfafb" }
            GradientStop { position: 1; color: root.dark ? "#1c1b1c" : "#f5f3f4" }
        }
    }
    // 性能：这里原来是三块整页大小的实时高斯模糊（MultiEffect blurMax 80/140/96），
    // 每次页面重绘都要重跑一遍，启动首帧和切歌时最贵。现在全部换成「低成本等价物」：
    //   1) 封面氛围：64px 缩略图直接拉伸，本身就已经很糊，不再叠模糊；
    //   2) 红色光晕：用预烘好的 glow-red.png（同一份 256px 径向渐变），只是缩放，零着色器；
    //   3) 右下角那层 1.2% 不透明度的白雾肉眼看不出，直接删掉，省一整块模糊。
    Image {
        anchors.fill: parent
        source: root.ambient && root.page && root.page.player ? String(root.page.player.coverUrl || "") : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 64
        sourceSize.height: 64
        asynchronous: true
        smooth: true
        opacity: root.dark ? 0.05 : 0.035
    }
    Item {
        x: root.width * -0.36
        y: root.height * -0.50
        width: root.width * 0.62
        height: width
        opacity: root.glow * (root.dark ? 0.05 : 0.022)
        visible: opacity > 0
        Image {
            anchors.centerIn: parent
            width: parent.width * 1.31
            height: width
            source: "../assets/glow-red.png"
            smooth: true
            fillMode: Image.PreserveAspectFit
        }
    }
}




