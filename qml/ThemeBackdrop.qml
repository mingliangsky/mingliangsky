pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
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
    readonly property real ambientStrength: (typeof values.ambientStrength === "number" ? values.ambientStrength : 55) / 100
    readonly property bool ambient: values.coverAmbient !== false
    readonly property bool ambientMotion: values.ambientMotion !== false
    readonly property bool windowActive: Window.window ? Window.window.active : true
    readonly property bool motionAllowed: Theme.store ? Theme.store.motionEnabled !== false : true
    readonly property bool motionOn: root.ambientMotion && root.windowActive && root.motionAllowed
    readonly property color baseTop: root.dark ? "#201f21" : "#ffffff"
    readonly property color baseMid: root.dark ? "#1e1d1f" : "#fbfafb"
    readonly property color baseBottom: root.dark ? "#191819" : "#f3f0f2"
    readonly property string coverSource: root.ambient && root.page && root.page.player
        ? String(root.page.player.coverUrl || "") : ""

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
            GradientStop { position: 0; color: root.dark ? "#12ffffff" : "#b8ffffff" }
            GradientStop { position: 0.55; color: root.dark ? "#06ffffff" : "#48ffffff" }
            GradientStop { position: 1; color: "#00ffffff" }
        }
    }

    // 封面环境色：64px 缩略图本身就是模糊的，直接拉伸即可，不叠高价实时高斯模糊。
    // 强度由设置控制，底部用同底色渐变压回主背景，避免整页被封面颜色淹没。
    Item {
        id: coverWash
        anchors.fill: parent
        visible: opacity > 0.001
        opacity: root.ambient
            ? (root.dark ? 0.03 + root.ambientStrength * 0.12 : 0.012 + root.ambientStrength * 0.058)
            : 0
        Behavior on opacity { enabled: root.motionAllowed; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
        Image {
            anchors.fill: parent
            source: root.coverSource
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 64
            sourceSize.height: 64
            asynchronous: true
            smooth: true
            cache: true
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#00" + (root.dark ? "201f21" : "ffffff") }
                GradientStop { position: 0.34; color: root.dark ? "#66201f21" : "#66fbfafb" }
                GradientStop { position: 0.82; color: root.dark ? "#f21a191a" : "#f2f3f0f2" }
                GradientStop { position: 1; color: root.dark ? "#ff191819" : "#fff3f0f2" }
            }
        }
    }

    // 华为红光晕：使用预烘好的 256px 径向渐变，只做缩放；呼吸动效只改透明度。
    Item {
        id: glowTop
        x: root.width * -0.34
        y: root.height * -0.48
        width: Math.max(root.width, root.height) * 0.68
        height: width
        opacity: root.glow * (root.dark ? 0.075 : 0.032)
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
            SequentialAnimation on opacity {
                running: root.motionOn && root.glow > 0.001
                loops: Animation.Infinite
                NumberAnimation { from: 0.82; to: 1.0; duration: 5200; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.0; to: 0.82; duration: 5200; easing.type: Easing.InOutSine }
            }
        }
    }

    // 右下角再压一层极淡的红色余晖，和左上光晕对角呼应，页面下半部不会死黑。
    Item {
        id: glowBottom
        x: root.width * 0.72
        y: root.height * 0.66
        width: Math.max(root.width, root.height) * 0.62
        height: width
        opacity: root.glow * (root.dark ? 0.032 : 0.014)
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