import QtQuick
import EchoMusic.PluginSdk

// 真实音频频谱探针：只在宿主开放 spectrum、且确实在播放时订阅，暂停即退订。
//
// 性能约定（5.4.0 起）：
//  · 订阅率 60fps → 30fps。频谱只用来驱动外圈一层光晕，30fps 完全看不出差别，
//    但宿主侧的 FFT 计算和 QML 属性推送直接减半。
//  · 不再调用 copyBins() 拷贝 64 段数组 —— 界面上从没用过 bins，
//    每帧一次数组分配+赋值纯属浪费。
//  · 暂停 / 页面不可见时立即释放订阅，避免后台空转。
Item {
    id: root
    required property var plugin
    property bool playing: false
    readonly property bool available: plugin !== null && plugin !== undefined &&
        plugin.audio && plugin.audio.spectrum &&
        typeof plugin.audio.spectrum.subscribe === "function"
    property real level: 0
    property real bass: 0
    property var subscription: null
    property real lastFrameAt: 0
    width: 1
    height: 1
    visible: false

    function sync() {
        if (!root.available || !root.playing) {
            root.release();
            return;
        }
        if (root.subscription) {
            // 订阅被宿主停掉（active=false）时先释放再重新订阅，否则旧订阅会一直挂着、
            // 光晕永远收不到新帧。
            let alive = true;
            try { alive = root.subscription.active !== false; } catch (error) { alive = false; }
            if (alive) return;
            root.release();
        }
        try {
            root.subscription = root.plugin.audio.spectrum.subscribe({
                fps: 30,
                binCount: 16,
                fftSize: 2048,
                scale: "linear",
                minFrequency: 20,
                maxFrequency: 12000,
                rangesHz: [[20, 150], [150, 400], [400, 1200], [1000, 3500], [3500, 12000]]
            });
        } catch (error) {
            root.subscription = null;
            console.warn("[huawei-music] 频谱订阅暂不可用：", error && error.message ? error.message : error);
        }
    }
    function release() {
        if (root.subscription) {
            try { root.subscription.dispose() } catch (error) { }
            root.subscription = null;
        }
        if (root.level !== 0) root.level = 0;
        if (root.bass !== 0) root.bass = 0;
    }
    function read() {
        const frame = root.subscription ? root.subscription.currentFrame : null;
        if (!frame) {
            root.level *= 0.82;
            root.bass *= 0.82;
            return;
        }
        root.lastFrameAt = Date.now();
        const bands = frame.bandMeans || [];
        const b0 = Math.max(0, Math.min(1, Number(bands[0]) || 0));
        const b1 = Math.max(0, Math.min(1, Number(bands[1]) || 0));
        const b2 = Math.max(0, Math.min(1, Number(bands[2]) || 0));
        // 低频主导，贴近人耳对“音浪”的直觉；再整体抬一点灵敏度。
        const target = Math.min(1, (b0 * 0.62 + b1 * 0.26 + b2 * 0.12) * 1.55);
        root.level = root.level + (target - root.level) * (target > root.level ? 0.32 : 0.075);
        root.bass = root.bass + (b0 - root.bass) * (b0 > root.bass ? 0.42 : 0.08);
    }
    onPlayingChanged: root.sync()
    Component.onCompleted: root.sync()
    Component.onDestruction: root.release()
    Connections {
        target: root.plugin
        function onActiveChanged() { root.sync() }
    }
    Connections {
        target: root.subscription
        ignoreUnknownSignals: true
        function onFrameChanged() { root.read() }
        function onActiveChanged() { if (!root.subscription || !root.subscription.active) root.sync() }
    }
    // 断流兜底：一段时间没有新帧就让光效回落到静止。
    Timer {
        interval: 250
        repeat: true
        running: root.subscription !== null
        onTriggered: if (Date.now() - root.lastFrameAt > 700) root.read()
    }
    // 播放状态变化时的重新同步（只在播放时跑；暂停后订阅已释放，没有可同步的东西）。
    Timer {
        interval: 1000
        repeat: true
        running: root.playing || root.subscription !== null
        onTriggered: root.sync()
    }
}