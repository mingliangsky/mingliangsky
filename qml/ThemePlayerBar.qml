pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 主窗口底部播放条：宿主 Shell/PlayerBar.qml 只留了 z:0 的装饰槽
// （文件里没有任何底色 Rectangle），控件本身仍由宿主持有与排布。
// 这里只画一块圆角玻璃底托，不接管、不移动、不遮挡任何宿主控件。
// 三个属性用可空默认值而非 required：宿主若只注入其中一部分，底托依然能画出来。
Item {
    id: root
    // 1.2.2：底栏光感与指针跟随的过渡统一走动效 token。
    HmMotion { id: motion }
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    property AppearanceConfiguration configuration: null

    readonly property var values: configuration && configuration.values ? configuration.values : ({})
    readonly property bool dark: Theme.dark
    // 1.2.1：借 HarmonyOS 7「沉浸光感」的设计语言做本地等效实现——底栏光随指动、
    // 缓慢流光与呼吸柔光；不调用系统能力，开启减少动效时只保留静态光感。
    readonly property bool immersiveOn: root.values.immersiveLight !== false
    readonly property real immersiveAmt: Math.max(0, Math.min(1, (typeof root.values.immersiveStrength === "number" ? root.values.immersiveStrength : 60) / 100))
    readonly property bool immersiveVisible: root.immersiveOn && root.immersiveAmt > 0.01
    readonly property bool motionSettingOn: !Theme.store || Theme.store.motionEnabled !== false
    readonly property bool windowActive: typeof Qt !== "undefined" && Qt.application ? Qt.application.active !== false : true
    readonly property bool motionAllowed: root.immersiveVisible && root.motionSettingOn && root.windowActive && root.playbackActive
    property real pointerLightX: 0
    property bool pointerActive: false
    property real breathe: 1
    // 1.2.1：读取宿主只读播放快照，让底栏光感与播放状态、播放进度联动；
    // 接口缺失或读取失败时 playerProbed 保持 false，自动退回原先的常驻氛围光。
    readonly property var playerRef: root.plugin && root.plugin.player ? root.plugin.player : null
    property bool playerProbed: false
    property bool playingNow: false
    property bool hasTrackNow: false
    property real progressValue: -1
    property real calm: root.playbackActive ? 0 : 1
    readonly property bool playbackActive: !root.playerProbed || (root.hasTrackNow && root.playingNow)

    function readPlayer() {
        const p = root.playerRef;
        if (!p) return;
        try {
            const clock = p.clock && typeof p.clock === "object" ? p.clock : ({});
            root.playingNow = p.playing === true || clock.isAdvancing === true;
            root.hasTrackNow = p.hasTrack === true || String(p.title || "").length > 0 || String(clock.trackId || "").length > 0;
            let duration = Number(p.durationMs);
            let position = Number(p.positionMs);
            if ((!isFinite(position) || position < 0) && typeof clock.positionMs === "number") position = clock.positionMs;
            root.progressValue = isFinite(duration) && duration > 0 && isFinite(position) && position >= 0
                ? Math.max(0, Math.min(1, position / duration))
                : -1;
            root.playerProbed = true;
        } catch (error) {
            root.playerProbed = false;
        }
    }
    onPluginChanged: root.readPlayer()
    Behavior on calm {
        enabled: root.motionSettingOn && root.windowActive
        NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic }
    }

    // 左右各缩进 8、底部离 6：玻璃几乎贴到两侧，读起来是一条"通栏条"，
    // 20px 圆角 + 12px 留白会把底栏削成一块浮在中间的小药丸，跟华为的整宽底栏不像。
    readonly property int sideInset: 8
    readonly property int topInset: 4
    readonly property int bottomInset: 6
    readonly property int cornerRadius: 16

    Rectangle {
        id: slab
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.sideInset
        anchors.rightMargin: root.sideInset
        anchors.topMargin: root.topInset
        anchors.bottomMargin: root.bottomInset
        radius: root.cornerRadius
        clip: true
        color: root.dark ? "#b3181718" : "#d9ffffff"
        border.width: 1
        border.color: root.dark ? "#26ffffff" : "#16000000"

        // 顶部白墨渐层：玻璃的"面"感，底部渐隐不留硬边。
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, root.cornerRadius - 1)
            gradient: Gradient {
                GradientStop { position: 0; color: root.dark ? "#1cffffff" : "#00ffffff" }
                GradientStop { position: 0.55; color: root.dark ? "#0affffff" : "#00ffffff" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }

        // 顶部一层极淡的华为红反光，和整页背景的红色光晕接上，底栏不再像孤立黑块。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 1
            height: 30
            radius: Math.max(0, root.cornerRadius - 1)
            opacity: root.dark ? 0.07 : 0.045
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.accent }
                GradientStop { position: 1; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0) }
            }
        }

        // 顶沿高光：与播放页卡片的 GlassPanel 同一语言；两端渐隐收口，避免线头硬切。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: root.cornerRadius * 0.75
            anchors.rightMargin: root.cornerRadius * 0.75
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.18; color: root.dark ? "#26ffffff" : "#8cffffff" }
                GradientStop { position: 0.5; color: root.dark ? "#48ffffff" : "#c8ffffff" }
                GradientStop { position: 0.82; color: root.dark ? "#26ffffff" : "#8cffffff" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }

        // 左右侧内描边：只在中段轻轻托出玻璃边缘，圆角处渐隐。
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 1
            anchors.topMargin: root.cornerRadius
            anchors.bottomMargin: root.cornerRadius
            width: 1
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.35; color: root.dark ? "#12ffffff" : "#70ffffff" }
                GradientStop { position: 0.7; color: root.dark ? "#12ffffff" : "#70ffffff" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }
        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.rightMargin: 1
            anchors.topMargin: root.cornerRadius
            anchors.bottomMargin: root.cornerRadius
            width: 1
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.35; color: root.dark ? "#12ffffff" : "#70ffffff" }
                GradientStop { position: 0.7; color: root.dark ? "#12ffffff" : "#70ffffff" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }

        // 底部压一条细暗边，浅色下也能和页面底色分出边界；两端渐隐并压淡。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.cornerRadius
            anchors.rightMargin: root.cornerRadius
            anchors.bottomMargin: 1
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#00000000" }
                GradientStop { position: 0.18; color: root.dark ? "#32000000" : "#0a000000" }
                GradientStop { position: 0.82; color: root.dark ? "#32000000" : "#0a000000" }
                GradientStop { position: 1; color: "#00000000" }
            }
        }

        // —— 沉浸光感层：呼吸柔光、跟随指针的暖光、缓慢扫过的顶光与底沿光线勾勒 ——
        Image {
            id: immersiveWash
            anchors.fill: parent
            anchors.margins: 1
            source: "../assets/glow-red.png"
            fillMode: Image.Stretch
            smooth: true
            opacity: root.immersiveVisible
                ? (root.dark ? 1 : 0.36) * root.immersiveAmt * (root.breathe * 0.16 * (1 - root.calm) + 0.09 * root.calm)
                : 0
        }
        Image {
            id: immersivePointerGlow
            width: Math.min(230, Math.max(150, slab.width * 0.2))
            height: 76
            anchors.verticalCenter: parent.verticalCenter
            x: {
                const center = root.pointerLightX > 0 ? root.pointerLightX : slab.width * 0.5
                return Math.max(-width * 0.2, Math.min(slab.width - width * 0.8, center - width * 0.5))
            }
            source: "../assets/glow-red.png"
            fillMode: Image.Stretch
            smooth: true
            opacity: root.immersiveVisible && root.pointerActive && root.windowActive
                ? (root.dark ? 1 : 0.30) * root.immersiveAmt * (root.playbackActive ? 0.28 : 0.20)
                : 0
            Behavior on x {
                enabled: root.motionSettingOn && root.windowActive
                NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                enabled: root.motionSettingOn
                NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic }
            }
        }
        Rectangle {
            id: immersiveBeam
            width: 320
            height: parent.height - 10
            y: 5
            radius: 12
            rotation: -10
            visible: root.motionAllowed
            opacity: root.immersiveVisible ? root.immersiveAmt * (root.dark ? 0.55 : 0.22) : 0
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.45; color: root.dark ? "#16ffffff" : "#1cffffff" }
                GradientStop { position: 0.55; color: root.dark ? "#22ffffff" : "#26ffffff" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
            SequentialAnimation on x {
                running: root.motionAllowed
                loops: Animation.Infinite
                NumberAnimation { from: -360; to: slab.width + 60; duration: 9000; easing.type: Easing.InOutSine }
                NumberAnimation { from: slab.width + 60; to: -360; duration: 9000; easing.type: Easing.InOutSine }
            }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.cornerRadius * 1.5
            anchors.rightMargin: root.cornerRadius * 1.5
            anchors.bottomMargin: 1
            height: 1
            opacity: root.immersiveVisible ? root.immersiveAmt * (root.dark ? 0.42 : 0.28) : 0
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.5; color: Theme.accent }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }

        // 1.2.1：底沿进度光——沿底沿随播放进度缓慢前进，只是氛围提示，不抢宿主进度条。
        Item {
            id: progressTrack
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.cornerRadius * 1.5
            anchors.rightMargin: root.cornerRadius * 1.5
            anchors.bottomMargin: 1
            height: 2
            clip: true
            visible: root.immersiveVisible && root.progressValue > 0.001
            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 1
                width: parent.width * Math.max(0, Math.min(1, root.progressValue))
                color: Theme.accent
                opacity: root.immersiveAmt * (root.dark
                    ? (root.playingNow ? 0.55 : 0.32)
                    : (root.playingNow ? 0.42 : 0.26))
            }
        }
        Image {
            id: progressTip
            width: 34
            height: 16
            source: "../assets/glow-red.png"
            fillMode: Image.Stretch
            smooth: true
            visible: root.immersiveVisible && root.progressValue > 0.001
            x: progressTrack.x + progressTrack.width * Math.max(0, Math.min(1, root.progressValue)) - width / 2
            y: slab.height - height + 3
            opacity: root.immersiveAmt * (root.dark ? 0.24 : 0.15)
        }

        // 底沿的指针局部提亮段：与鼠标暖光同一条滑动曲线，把“光随指动”延伸到边缘。
        Rectangle {
            id: edgePointer
            width: Math.min(150, Math.max(96, slab.width * 0.14))
            height: 1
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            x: {
                const left = root.cornerRadius * 1.5
                const right = slab.width - root.cornerRadius * 1.5
                return Math.max(left, Math.min(right - width, root.pointerLightX - width / 2))
            }
            visible: root.immersiveVisible && root.pointerActive && root.windowActive
            opacity: root.immersiveVisible && root.pointerActive && root.windowActive
                ? root.immersiveAmt * (root.dark ? 0.62 : 0.42) * (root.playbackActive ? 1 : 0.7)
                : 0
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.5; color: Theme.accent }
                GradientStop { position: 1; color: "#00ffffff" }
            }
            Behavior on x {
                enabled: root.motionSettingOn && root.windowActive
                NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic }
            }
            Behavior on opacity {
                enabled: root.motionSettingOn
                NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic }
            }
        }
        HoverHandler {
            id: barHover
            blocking: false
            onHoveredChanged: root.pointerActive = hovered
            onPointChanged: {
                const px = point.position.x
                if (px >= 0 && px <= slab.width) root.pointerLightX = px
            }
        }
    }

    SequentialAnimation on breathe {
        running: root.motionAllowed
        loops: Animation.Infinite
        NumberAnimation { from: 0.64; to: 1.0; duration: 4200; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.64; duration: 4200; easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) root.breathe = 1
    }

    // —— 往返桥：详情页退回时把播放页重新弹回 ——
    // 播放页关闭后，皮肤实例会被宿主销毁，所以「从播放页进了详情」这件事记在
    // entry.mjs 的黑板上（executeCommand 往返）；这里的常驻播放条负责在回到原
    // 路由时执行一次 playback 命令，把播放页按原样重新打开。
    function opDone(op, fn) {
        if (!op) return;
        // EchoPluginOperation 没有 finished 属性；0/1 为进行中，>=2 为已结束。
        // 宿主完成一个操作后常会先后补 changed/completed，按 state 只结算一次并断开信号。
        let done = false;
        const finish = function () {
            if (done) return;
            let state = -1;
            try { state = Number(op.state); } catch (error) { state = -1; }
            if (state === 0 || state === 1) return;
            done = true;
            try { if (op.changed) op.changed.disconnect(finish); } catch (error) {}
            try { if (op.completed) op.completed.disconnect(finish); } catch (error) {}
            fn();
        };
        try { if (op.changed) op.changed.connect(finish); } catch (error) {}
        try { if (op.completed) op.completed.connect(finish); } catch (error) {}
        finish();
    }
    function routeName(state) {
        if (!state) return "";
        if (typeof state.name === "string" && state.name.length > 0) return state.name;
        const inner = state.route;
        if (inner && typeof inner.name === "string") return inner.name;
        return "";
    }
    function consume(name) {
        if (!name || !root.plugin) return;
        let hit = null;
        try { hit = root.plugin.executeCommand("huawei.return-consume", { "route": name }) } catch (error) { return; }
        root.opDone(hit, function () {
            if (!hit || hit.result !== true) return;
            try { root.page.command("playback") } catch (error) {}
        });
    }
    function readRoute() {
        const nav = root.plugin && root.plugin.ui ? root.plugin.ui.navigation : null;
        if (!nav || typeof nav.read !== "function") return;
        let op = null;
        try { op = nav.read() } catch (error) { return; }
        root.opDone(op, function () {
            root.consume(String((op.result && op.result.name) || ""));
        });
    }
    property var routeWatch: null
    property bool routeWatched: false
    Component.onCompleted: {
        root.readPlayer();
        const nav = root.plugin && root.plugin.ui ? root.plugin.ui.navigation : null;
        if (!nav || typeof nav.observe !== "function") return;
        try {
            root.routeWatch = nav.observe("huawei-return-watch", function (state) {
                root.consume(root.routeName(state));
            });
            root.routeWatched = root.routeWatch !== null && root.routeWatch !== undefined;
        } catch (error) {
            root.routeWatched = false;
        }
    }
    Component.onDestruction: {
        if (root.routeWatch && typeof root.routeWatch.dispose === "function") root.routeWatch.dispose();
        root.routeWatch = null;
    }
    Connections {
        target: root.playerRef
        ignoreUnknownSignals: true
        function onChanged() { root.readPlayer() }
        function onPositionChanged() { root.readPlayer() }
        function onClockChanged() { root.readPlayer() }
    }
    Timer {
        interval: 2500
        repeat: true
        running: root.plugin !== null && root.page !== null && !root.routeWatched
        onTriggered: root.readRoute()
    }
}