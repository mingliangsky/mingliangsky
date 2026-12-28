pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 迷你播放器氛围底（宿主原生迷你窗用）：
// 由 entry.mjs 通过 ui.parts.contribute 以 background 装饰层挂到 mini.panel 卡片上，
// 同时用样式规则把卡片自身的纯色底与描边让出来，于是宿主的原生控制条、歌词/队列面板
// 照常画在最上面，底下换成华为风：三段渐变 + 封面氛围罩染 + 左上华为红余光 + 发丝描边。
// 卡片本身 clip: true 且 radius 16，所以这里不需要再裁圆角。
// 深浅两套画法：主题 mini 调色板深色是深底浅字、浅色是白底深字（#1e1b1e），
// 这里按 Theme.dark 跟着切换，避免浅色外观下深色文字压在深色渐变上看不清。
Item {
    id: amb
    // 1.2.3 · 全插件整体化：迷你播放器氛围底与播放页/底栏共用样式与动效 token。
    HmStyle { id: style }
    HmMotion { id: motion }
    required property EchoPluginContext plugin
    required property EchoUiPartRef part

    readonly property var player: amb.plugin && amb.plugin.player ? amb.plugin.player : null
    readonly property string cover: amb.player && amb.player.coverUrl ? String(amb.player.coverUrl) : ""
    readonly property bool motionOn: Theme.store ? Theme.store.motionEnabled !== false : true
    readonly property bool dark: Theme.dark !== false
    // 宿主窗口不在前台（最小化或被完全遮挡）时暂停封面模糊层，回到前台再恢复，减少后台 GPU 合成。
    readonly property bool ambientActive: (typeof Qt === "undefined" || !Qt.application) ? true : Qt.application.active !== false
    // 卡片高度 64（折叠）/ 360（展开歌词或队列面板）→ 展开度 0..1。
    // 展开后罩染收敛（折叠 0.36 → 展开 0.18；浅色 0.12 → 0.07），列表文字读起来更清静。
    readonly property real expand: Math.max(0, Math.min(1, (amb.height - 64) / 296))
    readonly property real tintLevel: amb.dark ? (0.36 - 0.18 * amb.expand) : (0.12 - 0.05 * amb.expand)

    // 双槽交叉淡入：front 指向当前显示的槽；切歌时先让另一槽加载新封面，就绪后再切换，
    // 两张图各自用 Behavior 在 280ms 内淡入/淡出，避免切歌瞬间罩染直接跳变。
    property int front: 0
    property string srcA: ""
    property string srcB: ""
    function syncCover(url) {
        if (!url) {
            amb.srcA = "";
            amb.srcB = "";
            return;
        }
        if (amb.front === 0) {
            if (amb.srcB !== url) amb.srcB = url;
        } else {
            if (amb.srcA !== url) amb.srcA = url;
        }
    }
    onCoverChanged: amb.syncCover(amb.cover)
    Component.onCompleted: amb.syncCover(amb.cover)

    // 三段渐变：深色 #262427 → #1c1b1d → #141314；浅色 白 → #f8f6f8 → #efebee
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: amb.dark ? "#262427" : "#ffffff" }
            GradientStop { position: 0.55; color: amb.dark ? "#1c1b1d" : "#f8f6f8" }
            GradientStop { position: 1; color: amb.dark ? "#141314" : "#efebee" }
        }
    }
    // 封面氛围罩染：低清图 × 轻模糊（MultiEffect，减少动效时关掉模糊直出）× 低透明度，
    // 外扩 28px 让模糊的软边落在卡片裁剪区之外，不会在圆角内侧发暗。
    Item {
        id: tint
        x: -28
        y: -28
        width: amb.width + 56
        height: amb.height + 56
        opacity: amb.tintLevel
        Behavior on opacity { enabled: amb.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
        // 1.2.4：模糊是静态质感，不随「减少动效」关闭——关闭后原图会以清晰封面直接铺在卡片里。
        // 只在卡片可见、窗口在前台且有实际高度时启用离屏层，后台/折叠隐藏时自动停掉。
        layer.enabled: amb.visible && amb.ambientActive && amb.height > 1
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 32
            // Qt 6.5 版 MultiEffect：blur 是 0..1 的相对量（× blurMax ≈ 27px 软边）
            blur: 0.85
            autoPaddingEnabled: false
        }
        Image {
            id: imgA
            anchors.fill: parent
            source: amb.srcA
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 96
            sourceSize.height: 96
            asynchronous: true
            smooth: true
            opacity: status === Image.Ready && amb.front === 0 && amb.srcA === amb.cover ? 1 : 0
            Behavior on opacity { enabled: amb.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
            onStatusChanged: if (status === Image.Ready && amb.srcA === amb.cover) amb.front = 0
        }
        Image {
            id: imgB
            anchors.fill: parent
            source: amb.srcB
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 96
            sourceSize.height: 96
            asynchronous: true
            smooth: true
            opacity: status === Image.Ready && amb.front === 1 && amb.srcB === amb.cover ? 1 : 0
            Behavior on opacity { enabled: amb.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
            onStatusChanged: if (status === Image.Ready && amb.srcB === amb.cover) amb.front = 1
        }
    }
    // 遮罩层：深色压暗保证原生白色标题/图标在封面色上依然清晰；
    // 浅色做白色雾化提亮，让深色标题/图标在封面色上同样清楚可读。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: amb.dark ? "#8c1f1e21" : "#66ffffff" }
            GradientStop { position: 0.55; color: amb.dark ? "#bf1a191b" : "#99faf8fa" }
            GradientStop { position: 1; color: amb.dark ? "#e0141314" : "#ccf1edf0" }
        }
    }
    // 左上华为红余光：深色 20%，浅色 8% 只留一点暖意
    Image {
        x: -70
        y: -110
        width: 250
        height: 250
        source: "../assets/glow-red.png"
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: amb.dark ? 0.2 : 0.08
    }
    // 发丝描边（圆角与宿主卡片一致）
    Rectangle {
        anchors.fill: parent
        radius: 16
        antialiasing: true
        color: "transparent"
        border.width: 1
        border.color: amb.dark ? style.panelBorderStrong : "#14000000"
    }
}