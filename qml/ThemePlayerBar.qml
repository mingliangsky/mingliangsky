pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme

// 主窗口底部播放条：宿主 Shell/PlayerBar.qml 持有并排布全部播放控件。
// 1.2.3 · 按用户确认的简洁版：主题页底栏直接使用宿主原生底栏（透明让出），
// 不再绘制额外的圆角玻璃底托、描边高光、红光晕或进度光条，避免底栏套一层「玻璃罩」。
// 这里只保留从歌曲详情返回时重新打开播放页的导航桥。
Item {
    id: root
    property EchoPluginContext plugin: null
    property EchoPluginViewContext page: null
    property AppearanceConfiguration configuration: null

    // —— 往返桥（官方 ui.navigation + ui.state）——
    // 播放页关闭后，皮肤实例会被宿主销毁；「从播放页进了详情」记录在插件共享 ui.state 中，
    // 这里通过 ui.navigation.observe 监听路由，回到来源路由时重新打开播放页。
    function opDone(op, fn) {
        if (!op) return;
        // EchoPluginOperation 没有 finished 属性；0/1 为进行中，>=2 已结束。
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
        if (!name || !root.plugin || !root.plugin.ui) return;
        const state = root.plugin.ui.state || {};
        const want = String(state["huawei.returnRoute"] || "");
        if (!want || want !== name) return;
        const at = Number(state["huawei.returnAt"]) || 0;
        const clear = function () {
            try { root.plugin.ui.setState({ "huawei.returnRoute": "", "huawei.returnAt": 0 }) } catch (error) {}
        };
        if (at > 0 && Date.now() - at > 10 * 60 * 1000) {
            clear();
            return;
        }
        clear();
        try { root.page.command("playback") } catch (error) {}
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