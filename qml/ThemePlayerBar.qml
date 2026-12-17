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
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    property AppearanceConfiguration configuration: null

    readonly property var values: configuration && configuration.values ? configuration.values : ({})
    readonly property bool dark: Theme.dark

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

        // 顶沿高光：与播放页卡片的 GlassPanel 同一语言。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: root.cornerRadius
            anchors.rightMargin: root.cornerRadius
            height: 1
            color: root.dark ? "#38ffffff" : "#c0ffffff"
        }

        // 底部压一条细暗边，浅色下也能和页面底色分出边界。
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: root.cornerRadius
            anchors.rightMargin: root.cornerRadius
            anchors.bottomMargin: 1
            height: 1
            color: root.dark ? "#4d000000" : "#0d000000"
        }
    }

    // —— 往返桥：详情页退回时把播放页重新弹回 ——
    // 播放页关闭后，皮肤实例会被宿主销毁，所以「从播放页进了详情」这件事记在
    // entry.mjs 的黑板上（executeCommand 往返）；这里的常驻播放条负责在回到原
    // 路由时执行一次 playback 命令，把播放页按原样重新打开。
    function opDone(op, fn) {
        if (!op) return;
        // EchoPluginOperation 没有 finished 属性；0/1 为进行中，>=2 为已结束。
        const state = typeof op.state === "number" ? op.state : -1;
        if (state >= 2) { fn(); return; }
        if (op.completed && typeof op.completed.connect === "function") op.completed.connect(fn);
        else if (state < 0) fn();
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
    Timer {
        interval: 2500
        repeat: true
        running: root.plugin !== null && root.page !== null && !root.routeWatched
        onTriggered: root.readRoute()
    }
}