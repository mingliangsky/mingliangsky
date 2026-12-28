pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

Item {
    id: root
    // 1.2.2：环境色与光晕过渡统一走动效 token。
    HmMotion { id: motion }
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
    readonly property bool motionAllowed: Theme.store ? Theme.store.motionEnabled !== false : true
    readonly property color baseTop: root.dark ? "#201f21" : "#f9f6f8"
    readonly property color baseMid: root.dark ? "#1e1d1f" : "#f4f0f2"
    readonly property color baseBottom: root.dark ? "#191819" : "#ebe6ea"

    // 宿主会按当前封面主色在页面上半部叠加一层"封面氛围"渐变（顶部约 30% 不透明度、
    // 到 80% 高度归零），深色下就是"上半暖亮、下半冷暗"的阴阳分界。
    // 实测：真正起作用的是封面氛围开关（关掉后页面顶部与卡片各降 3~4 级），
    // 氛围强度在 12~100 之间对像素几乎没有影响。退出主题时都还原用户原本的设置。
    property real _prevAtmosphere: -1
    property bool _prevCoverAtmosphere: true
    // 只在真的由本实例改写时才接管还原，避免多实例或用户中途改设置时被旧快照盖回去。
    property bool _appliedAtmosphere: false
    property bool _appliedCoverAtmosphere: false
    Component.onCompleted: {
        if (!Theme.store || Theme.store.atmosphereStrength === undefined)
            return
        _prevAtmosphere = Theme.store.atmosphereStrength
        _prevCoverAtmosphere = Theme.store.coverAtmosphere
        if (Theme.store.atmosphereStrength !== 12) {
            Theme.store.atmosphereStrength = 12
            _appliedAtmosphere = true
        }
        if (Theme.store.coverAtmosphere !== false) {
            Theme.store.coverAtmosphere = false
            _appliedCoverAtmosphere = true
        }
    }
    Component.onDestruction: {
        if (!Theme.store)
            return
        // 还原前再确认当前值仍是主题写入的那一档，别覆盖用户在别处刚调好的设置。
        if (_appliedAtmosphere && Theme.store.atmosphereStrength === 12)
            Theme.store.atmosphereStrength = _prevAtmosphere
        if (_appliedCoverAtmosphere && Theme.store.coverAtmosphere === false)
            Theme.store.coverAtmosphere = _prevCoverAtmosphere
    }

    // 整页底色：三段轻微渐变，顶部略亮、底部收深，给内容留出层次但不过分明暗割裂。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: root.baseTop }
            GradientStop { position: 0.52; color: root.baseMid }
            GradientStop { position: 1; color: root.baseBottom }
        }
    }

    // 顶部柔光：一层很淡的白色/暖色天光，让首页和卡片区域更通透。
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Math.min(260, root.height * 0.34)
        gradient: Gradient {
            GradientStop { position: 0; color: root.dark ? "#12ffffff" : "#8cffffff" }
            GradientStop { position: 0.55; color: root.dark ? "#06ffffff" : "#33ffffff" }
            GradientStop { position: 1; color: "#00ffffff" }
        }
    }

    // 0.1.17 · 背景遮罩（宿主标准项 backgroundShade）：主题皮肤激活后宿主不再绘制 ThemeBackground 里的
    // themeBackgroundShade，由主题背景组件按宿主同一算法补齐（深色压黑 / 浅色压白，0–85 → 0–0.85），并随宿主实时值联动。
    // 1.2.4 修订 · 压底不压光：遮罩摆在底色与天光之上、华为红余光之下，拉高遮罩只压底，余光层次不会被一并压灰。
    Rectangle {
        objectName: "themeBackgroundShade"
        anchors.fill: parent
        visible: opacity > 0
        color: root.dark ? "#000000" : "#ffffff"
        opacity: Math.max(0, Math.min(85, Number(Theme.store && Theme.store.backgroundShade !== undefined ? Theme.store.backgroundShade : 0))) / 100
        Behavior on opacity { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
    }
    // 华为红光晕：使用预烘好的 256px 径向渐变，只做缩放；保持静态，不再跑几乎看不出的呼吸透明度动画。
    Item {
        id: glowTop
        x: root.width * -0.34
        y: root.height * -0.48
        width: Math.max(root.width, root.height) * 0.68
        height: width
        opacity: root.glow * (root.dark ? 0.075 : 0.05)
        visible: opacity > 0.001
        Behavior on opacity { enabled: root.motionAllowed; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
        Image {
            anchors.centerIn: parent
            width: parent.width * 1.34
            height: width
            source: "../assets/glow-red.png"
            smooth: true
            fillMode: Image.PreserveAspectFit
            opacity: 0.88
        }
    }

    // 右下角再压一层极淡的红色余晖，和左上光晕对角呼应，页面下半部不会死黑。
    Item {
        id: glowBottom
        x: root.width * 0.72
        y: root.height * 0.66
        width: Math.max(root.width, root.height) * 0.62
        height: width
        opacity: root.glow * (root.dark ? 0.032 : 0.022)
        visible: opacity > 0.001
        Image {
            anchors.centerIn: parent
            width: parent.width
            height: width
            source: "../assets/glow-red.png"
            smooth: true
            fillMode: Image.PreserveAspectFit
            opacity: 0.8
        }
    }
}