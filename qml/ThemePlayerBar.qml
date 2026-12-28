pragma ComponentBehavior: Bound
import QtQuick
import EchoMusic.PluginSdk
import EchoMusic.Theme
import "HmOp.js" as HmOp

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
        // 结算逻辑统一收进 HmOp.settle：只结算一次、结算后断开信号，state >= 2 算完成。
        HmOp.settle(op, function () { fn(); })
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
        if (root.routeWatch && typeof root.routeWatch.dispose === "function") {
            try { root.routeWatch.dispose() } catch (error) {}
        }
        root.routeWatch = null;
    }
    Timer {
        interval: 2500
        repeat: true
        // 仅在应用前台时轮询路由，最小化/后台不空转。
        running: root.plugin !== null && root.page !== null && !root.routeWatched
            && (typeof Qt === "undefined" || !Qt.application || Qt.application.active !== false)
        onTriggered: root.readRoute()
    }
}