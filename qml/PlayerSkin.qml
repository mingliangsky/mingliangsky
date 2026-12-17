pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Theme
import EchoMusic.Controls
import EchoMusic.Playback

Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    // 悬停/按下墨色，见 HmInk.qml。
    HmInk { id: ink }

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    // spacing 可选（像素字距），不传就保持默认字距。
    function hmFont(pixelSize, weight, spacing) {
        const face = Qt.font({ family: "HarmonyOS Sans SC", pixelSize: pixelSize, weight: weight })
        if (typeof spacing === "number") face.letterSpacing = spacing
        return face
    }
    // 宿主给的 player.coverUrl 是酷狗 240px 缩略图（形如 .../stdmusic/240/xxx.jpg），
    // 在播放页被放大到 400+ 逻辑像素（1.25 倍屏约 550 物理像素）就会明显发糊。
    // 酷狗图床同一路径支持按尺寸档位取图（240/400/480/720/1000/1500 实测都可用），
    // 把路径里的档位换成 1000 就能拿到同一张封面的高清版；加载失败时回退原始地址。
    function hmHdCover(url, tier) {
        const s = String(url || "")
        if (!s) return ""
        const size = tier || 1000
        let out = s.replace(/\/(stdmusic|uploadpic|softhead)\/\d+\//, function (m, kind) {
            return "/" + kind + "/" + size + "/"
        })
        if (out === s && s.indexOf("{size}") >= 0) out = s.replace("{size}", String(size))
        return out
    }
    required property EchoPluginContext plugin
    required property EchoPluginViewContext page
    required property AppearanceConfiguration configuration

    readonly property var player: page && page.player ? page.player : null
    readonly property var values: configuration && configuration.values ? configuration.values : ({})
    readonly property bool wide: width >= 960 && height >= 620
    readonly property bool ambient: values.ambient !== false
    readonly property bool pulse: values.pulse !== false
    readonly property real lyricScale: (typeof values.lyricScale === "number" ? values.lyricScale : 100) / 100
    readonly property var spectrumData: spectrum ? spectrum : null
    readonly property bool spectrumAvailable: spectrumData !== null && spectrumData.available === true
    readonly property real spectrumLevel: spectrumData && typeof spectrumData.level === "number" ? spectrumData.level : 0

    // 滚轮 / 键盘：华为平板上「滚封面切歌、滚进度条微调、空格与方向键」是肌肉记忆。
    // 两项默认开，但都能在换肤面板里单独关掉；关掉后页面回到纯鼠标点击。
    readonly property bool wheelGestures: values.wheel !== false
    // 高精度滚轮一格可能只报 1~15 的 delta，也可能是 120；累积过阈值才算一次动作，
    // 否则在触控板上轻轻一划就连跳三首，比不能用还糟。
    property real wheelBurst: 0
    property real wheelBurstAt: 0
    function wheelStep(delta) {
        if (!root.hasTrack || delta === 0) return;
        const now = Date.now();
        if (now - root.wheelBurstAt > 400) root.wheelBurst = 0;
        root.wheelBurstAt = now;
        root.wheelBurst += delta;
        if (Math.abs(root.wheelBurst) < 90) return;
        const forward = root.wheelBurst < 0;
        root.wheelBurst = 0;
        if (controls) controls.transport(forward ? "next" : "previous");
    }
    function nudgePosition(deltaMs) {
        if (!controls || !root.hasTrack) return;
        const target = Math.max(0, Math.min(controls.durationMs, controls.shownPosition + deltaMs));
        controls.shownPosition = target;
        controls.seekTo(target);
    }
    function nudgeVolume(delta) {
        if (!controls) return;
        controls.setVolume(Math.max(0, Math.min(100, controls.volumeValue + delta)));
    }

    readonly property bool playerReady: player !== null && typeof player === "object"
    readonly property var playerClock: playerReady && player.clock && typeof player.clock === "object" ? player.clock : ({})
    readonly property bool advancing: playerReady && (player.playing === true || playerClock.isAdvancing === true)
    readonly property bool hasTrack: playerReady && (player.hasTrack === true || String(player.title || "").length > 0 || String(player.coverUrl || "").length > 0)
    readonly property string cover: playerReady ? String(player.coverUrl || "") : ""
    // 封面按实际显示像素解码（逻辑尺寸 × 设备像素比 × 1.1 留一点余量），避免小图放大发糊。
    readonly property int coverDecodeSize: Math.min(1500, Math.max(480, Math.ceil((coverFrame.width > 0 ? coverFrame.width : 420) * (typeof Screen !== "undefined" && Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1) * 1.1 / 32) * 32))

    // —— 封面双缓冲（5.9.4）——
    // coverA / coverB 两层叠着，同一时刻只有一层可见；换歌时新图先在隐藏层解码，
    // Ready 之后交叉淡化，旧封面一直挂着，中间不会出现空帧。
    readonly property bool coverReady: coverA.status === Image.Ready || coverB.status === Image.Ready
    property bool coverOnB: false
    property string pendingCover: ""
    function shownCover() { return root.coverOnB ? coverB : coverA }
    function syncCover(url, fallback) {
        if (!url) {
            root.pendingCover = ""
            coverA.opacity = 0
            coverB.opacity = 0
            return
        }
        // 不拿 url 字符串做比对：Image.source 会被 QUrl 规范化（中文/空格转义），
        // 比字符串很容易永远不相等，交叉淡化就永远提交不了（5.9.4 首版就栽在这）。
        // 改成"目标层解码完成就切"，判断只看层级与状态。
        const incoming = root.coverOnB ? coverA : coverB
        root.pendingCover = url
        incoming.coverFallback = fallback || ""
        incoming.source = url
        // 命中缓存时 status 同步就是 Ready，直接切；没命中就等 onStatusChanged
        if (incoming.status === Image.Ready)
            root.commitCover()
    }
    function commitCover() {
        if (!root.pendingCover)
            return
        const incoming = root.coverOnB ? coverA : coverB
        if (incoming.status !== Image.Ready)
            return
        const outgoing = root.coverOnB ? coverB : coverA
        root.pendingCover = ""
        incoming.opacity = 1
        outgoing.opacity = 0
        root.coverOnB = (incoming === coverB)
    }

    // —— 播放位置共享采样（5.9.8）——
    // 之前歌词逐字高亮（55fps）和进度条（30fps）各自调一次 player.samplePosition()，
    // 一秒八十多次跨语言调用 + 各自一套属性推送。现在合成一处：谁要用就读 root.clockSample，
    // 采样本身最多 60Hz，两边共享同一个时间原点，逐字高亮和进度条不会互相抢节奏。
    property real clockSample: 0
    property real clockSampleAt: 0
    property real clockSampleTick: 0
    // 还没采到过真值时对外暴露 -1，下游据此继续自己采样 / 用宿主回显值，
    // 免得刚进页面时把进度条瞬间按到 0。
    property bool clockSampleValid: false
    function readClock() {
        if (!root.playerReady || typeof root.player.samplePosition !== "function")
            return root.clockSample
        const pos = root.player.samplePosition()
        if (pos !== root.clockSample) {
            root.clockSample = pos
            root.clockSampleTick += 1
        }
        root.clockSampleValid = true
        return pos
    }
    FrameAnimation {
        running: root.visible && root.windowActive && root.advancing && Theme.store.motionEnabled
        onTriggered: {
            const now = Date.now()
            // 省电档把共享时钟采样从约 60Hz 降到约 30Hz，进度条与歌词依然连续。
            if (now - root.clockSampleAt < (root.saverMode ? 33 : 16))
                return
            root.clockSampleAt = now
            root.readClock()
        }
    }
    readonly property string title: hasTrack ? String(player.title || qsTr("暂无播放")) : qsTr("暂无播放")
    readonly property string artist: hasTrack ? String(player.artist || qsTr("选择一首歌曲开始聆听")) : qsTr("选择一首歌曲开始聆听")
    readonly property string album: playerReady ? String(player.album || "") : ""
    readonly property var snapshot: playerReady && player.snapshot && typeof player.snapshot === "object" ? player.snapshot : ({})

    readonly property string quality: root.snapshot.effectiveQuality || root.snapshot.quality || ""
    readonly property var qualityTags: ({
        "standard": "SD", "higher": "HQ", "flac": "SQ", "hi_res": "HR",
        "viper_tape": "VPT", "viper_clear": "VPC", "viper_atmos": "VPA", "cloud": "CLD"
    })
    readonly property real playerVolume: playerReady && typeof player.volume === "number" ? Math.max(0, Math.min(100, player.volume)) : 80
    readonly property string qualityLabel: root.snapshot.sourceKind === "cloud" ? qsTr("云盘音频") : ({
        "standard": qsTr("标准音质"), "higher": qsTr("高品质音频"), "flac": qsTr("无损音频"),
        "hi_res": qsTr("超高清音频"), "viper_tape": qsTr("蝰蛇母带"),
        "viper_clear": qsTr("蝰蛇超清"), "viper_atmos": qsTr("蝰蛇全景声")
    }[root.quality] ?? "")
    readonly property string qualityTag: root.snapshot.sourceKind === "cloud" ? "CLD" : (root.qualityTags[root.quality] ?? "")
    // 封面音质徽章跟随宿主音质标签的配色（与音质面板里的彩色标签同一套色）。
    readonly property color qualityAccent: {
        const list = root.qualityOptions
        const key = root.qualityTag
        for (let i = 0; i < list.length; ++i) {
            if (list[i].tag === key) return list[i].color
        }
        return "#c3c8d0"
    }
    readonly property var qualityOptions: {
        return [
            { value: "cloud", label: qsTr("云盘文件"), detail: qsTr("云盘音频"), tag: "CLD", color: "#9aa3b2" },
            { value: "standard", label: qsTr("标准"), detail: qsTr("标准音质"), tag: "SD", color: "#c3c8d0" },
            { value: "higher", label: qsTr("高品质"), detail: qsTr("高品质音频"), tag: "HQ", color: "#9d86ff" },
            { value: "flac", label: qsTr("无损"), detail: qsTr("无损音频"), tag: "SQ", color: "#4ea8ff" },
            { value: "hi_res", label: qsTr("Hi-Res"), detail: qsTr("超高清音频"), tag: "HR", color: "#e8b34a" },
            { value: "viper_tape", label: qsTr("蝰蛇母带"), detail: qsTr("需超级VIP"), tag: "VPT", color: "#f06a6a" },
            { value: "viper_clear", label: qsTr("蝰蛇超清"), detail: qsTr("需超级VIP"), tag: "VPC", color: "#3fc8e8" },
            { value: "viper_atmos", label: qsTr("蝰蛇全景声"), detail: qsTr("需超级VIP"), tag: "VPA", color: "#a78bfa" }
        ]
    }
    property bool qualityOpen: false
    // —— 播放中的呼吸/漂浮动效（统一受「播放呼吸光晕」开关、性能档位与减少动态偏好控制）——
    readonly property bool motionOn: !Theme.store || Theme.store.motionEnabled !== false
    readonly property string performanceMode: {
        const v = String(root.values.performanceMode || "auto")
        return (v === "smooth" || v === "saver") ? v : "auto"
    }
    // 窗口最小化或被其他应用盖住时暂停采样与非必要动画，回来后再无缝续上。
    readonly property bool windowActive: typeof Qt !== "undefined" && Qt.application ? Qt.application.active !== false : true
    readonly property bool saverMode: root.performanceMode === "saver"
    readonly property bool smoothMode: root.performanceMode === "smooth"
    // smooth（流畅优先）保留实时频谱，但停掉背景漂移/封面漂浮/呼吸循环；saver 连频谱订阅也停掉。
    readonly property bool liveMotion: root.motionOn && root.windowActive && !root.saverMode && !root.smoothMode
        && root.advancing && root.visible && root.page !== null && root.page.active === true
    readonly property bool spectrumEnabled: root.windowActive && !root.saverMode && root.advancing
        && root.visible && root.page !== null && root.page.active === true
    property real breathPhase: 0
    property real driftPhase: 0
    property real floatAmount: 0
    // 分享只有一个入口：宿主右侧工具列那颗（点开走 ctx.sharing 处理器 → 插件的分享卡）。
    property bool volumePanelOpen: false
    property bool queuePanelOpen: false

    function openVolumePanel() {
        root.queuePanelOpen = false;
        root.qualityOpen = false;
        root.volumePanelOpen = true;
    }
    function openQueuePanel() {
        root.volumePanelOpen = false;
        root.qualityOpen = false;
        root.queuePanelOpen = true;
    }
    // 面板/搜索框用完后把键盘焦点还给播放页全局快捷键层，避免焦点留在已收起的输入框里吃掉空格/方向键。
    function focusKeyboard() {
        if (keyCatcher)
            keyCatcher.forceActiveFocus()
    }
    // 点遮罩关闭：让面板自己走完 120ms 退场（它退完才发 closed），不要直接把 Loader 拔掉。
    function closePanels() {
        const active = root.volumePanelOpen ? volumeLoader.item : queueLoader.item
        if (active && typeof active.dismiss === "function") {
            active.dismiss()
            return
        }
        root.volumePanelOpen = false
        root.queuePanelOpen = false
        root.focusKeyboard()
    }

    property bool favoriteLocal: false
    readonly property var favorites: playerReady && player.favorites ? player.favorites : null
    readonly property bool favoriteFromHost: typeof root.snapshot.favorite === "boolean" || (root.favorites && typeof root.favorites.active === "boolean")
    readonly property bool favoriteOn: root.favoriteFromHost ? (root.snapshot.favorite === true || root.favorites.active === true) : root.favoriteLocal
    readonly property string favoriteKey: playerReady ? (root.title + "|" + root.artist + "|" + root.album) : ""
    onFavoriteKeyChanged: root.favoriteLocal = false

    readonly property real speedValue: typeof root.player.speed === "number" && isFinite(root.player.speed) ? root.player.speed : 1
    readonly property var speedOptions: [0.8, 1.0, 1.2, 1.5]

    // 播放页浮在某条主路由之上：进来时异步读一次，记下这条「底下的路由」。
    // 从详情页退回时，常驻播放条要凭这条路由名判断「已经回来了」，再把播放页弹回。
    property string baseRoute: ""
    // EchoPluginOperation 没有 finished 属性（SDK 只有 state/changed/completed），
    // 统一按 state 判断：0=等待 1=执行中，>=2 为已结束；已结束的同步落定，未完的等 completed。
    function settleOperation(op, fn) {
        if (!op) { fn(); return }
        let done = false
        const finish = function () {
            if (done) return
            let st = -1
            try { st = Number(op.state) } catch (error) {}
            if (st === 0 || st === 1) return
            done = true
            try { if (op.changed) op.changed.disconnect(finish) } catch (error) {}
            try { if (op.completed) op.completed.disconnect(finish) } catch (error) {}
            fn()
        }
        try { if (op.changed) op.changed.connect(finish) } catch (error) {}
        try { if (op.completed) op.completed.connect(finish) } catch (error) {}
        finish()
    }
    function captureRoute() {
        try {
            const nav = root.plugin && root.plugin.ui ? root.plugin.ui.navigation : null;
            if (!nav || typeof nav.read !== "function") return;
            const op = nav.read();
            if (!op) return;
            root.settleOperation(op, function () {
                const name = String((op.result && op.result.name) || "");
                if (name) root.baseRoute = name;
            });
        } catch (error) {}
    }
    Component.onCompleted: {
        root.captureRoute()
        // 这里必须直接用 root.cover 现算高清地址：不能再读派生属性（coverHd），
        // QML 派生绑定的求值时机和 onCoverChanged 不固定，切歌时会拿到上一首的地址，
        // 结果封面永远慢一首（1.0.616 首版的毛病）。
        const hd = root.hmHdCover(root.cover, 1000)
        root.syncCover(hd, hd !== root.cover ? root.cover : "")
        root.loadLyricLookCache()
        root.watchLyricLook()
        root.showShareNotice()
    }
    Component.onDestruction: {
        if (root.lyricLookLease && typeof root.lyricLookLease.dispose === "function") {
            try { root.lyricLookLease.dispose() } catch (error) {}
        }
        root.lyricLookLease = null
    }

    // —— 分享弹窗提示接力 ——
    // 分享弹窗（ShareSheet）自己的 toast 画在弹窗底部，弹窗一关卡就跟着消失；
    // 所以弹窗把提示写进插件共享的 ui.state（shareNotice），这里接住在主窗口弹正式提示。
    property double shareNoticeSeq: 0
    function showShareNotice() {
        try {
            const ui = root.plugin ? root.plugin.ui : null
            const n = ui && ui.state ? ui.state["shareNotice"] : null
            if (!n || typeof n !== "object" || !n.seq) return
            if (Number(n.seq) === root.shareNoticeSeq) return
            root.shareNoticeSeq = Number(n.seq)
            // 消费后立即清空共享状态：播放页关掉再重开时不会把上次的旧提示再弹一遍。
            try {
                if (ui && typeof ui.setState === "function") ui.setState({ "shareNotice": null })
            } catch (error) {}
            const text = String(n.text || "")
            if (text.length === 0 || !root.plugin || !root.plugin.toast) return
            if (n.kind === "warn") root.plugin.toast.warning(text)
            else root.plugin.toast.success(text)
        } catch (error) {}
    }
    Connections {
        target: root.plugin && root.plugin.ui ? root.plugin.ui : null
        function onStateChanged() { root.showShareNotice() }
    }

    // —— 宿主「设置 → 播放页 → 全局歌词颜色」——
    // 插件侧能拿到的是 settings 的 lyrics 域（需要 manifest 声明 hostSettings 能力），
    // 字段与宿主 LyricAppearance 完全同名；单独指定的颜色优先，跟随封面时取封面强调色，
    // 三项都没设置才落回华为皮肤自己的默认墨色。
    property var lyricLook: ({})
    // 宿主那份是真值；在它到手之前先用上一次缓存垫着，省掉进页面的白色跳变。
    property bool lyricLookLive: false
    function lyricCacheFields(look) {
        const keys = ["textColor", "useCoverColor", "playedColor", "followCoverColor",
                      "unplayedTextColor", "unplayedUseCoverColor", "unplayedColor", "unplayedFollowCoverColor",
                      "alignPosition", "hidePassedLines"];
        const out = {};
        for (let i = 0; i < keys.length; ++i) out[keys[i]] = look[keys[i]];
        return out;
    }
    function loadLyricLookCache() {
        try {
            const op = root.plugin.io.readValue("cache.lyricLook")
            const take = function () {
                let value = op && op.result
                if (typeof value === "string" && value.length > 0) {
                    try { value = JSON.parse(value) } catch (error) { value = null }
                }
                if (root.lyricLookLive || !value || typeof value !== "object")
                    return
                if (typeof value.playedColor !== "string" && typeof value.unplayedColor !== "string")
                    return
                root.lyricLook = value
            }
            if (op) root.settleOperation(op, take)
        } catch (error) {}
    }
    readonly property color lyricAccent: {
        try { return Theme.store.lyricAccent(root.snapshot.coverColor || "transparent") } catch (error) { return "#ffffff" }
    }
    function lookColor(textKey, coverKey, key, followKey, fallback) {
        const look = root.lyricLook || {};
        const text = look[textKey];
        if (typeof text === "string" && text.length > 0) return text;
        if (look[coverKey] === true || look[followKey] === true) return root.lyricAccent;
        const value = look[key];
        return typeof value === "string" && value.length > 0 ? value : fallback;
    }
    readonly property color lyricPlayedColor: root.lookColor("textColor", "useCoverColor", "playedColor", "followCoverColor", "#ffffff")
    readonly property color lyricUnplayedColor: root.lookColor("unplayedTextColor", "unplayedUseCoverColor", "unplayedColor", "unplayedFollowCoverColor", "#e6d8d0d5")
    // 歌词位置（当前行在视口高度上的停靠比例，0~1）与「隐藏已播放」直接读宿主歌词设置，
    // 和宿主皮肤设置的「歌词位置 / 隐藏已播放」是同一份值（lyrics 域）。
    readonly property real lyricAlign: (root.lyricLook && typeof root.lyricLook.alignPosition === "number") ? Math.max(0, Math.min(1, root.lyricLook.alignPosition)) : 0.30
    readonly property bool lyricHidePassed: root.lyricLook && root.lyricLook.hidePassedLines === true
    // 副行颜色是皮肤私有项（宿主 lyrics 域没有副行字段），存在插件自己的换肤设置里；
    // 留空表示沿用宿主默认（翻译/罗马音跟宿主取色）。
    readonly property string lyricSecondaryOverride: typeof root.values.lyricSecondaryColor === "string" ? root.values.lyricSecondaryColor : ""
    readonly property bool lyricSecondaryFollowCover: root.values.lyricSecondaryUseCover === true
    property var lyricLookLease: null
    function watchLyricLook() {
        const apply = function (value) {
            if (!value || typeof value !== "object")
                return
            root.lyricLookLive = true
            root.lyricLook = value
            // 宿主 lyrics 域只取歌词墨色用；进度条吸附在 HuaweiControls 里固定照抄宿主规则。
            try { root.plugin.io.writeValue("cache.lyricLook", root.lyricCacheFields(value)) } catch (error) {}
        }
        try {
            // read 是异步操作：state 0/1 时结果要等 completed，之后 result 才有效。
            const op = root.plugin.settings.read("lyrics")
            if (op) root.settleOperation(op, function () { apply(op.result) })
        } catch (error) {}
        // 用户在宿主设置里改全局歌词颜色时同步刷新。租约必须留着，播放页销毁时释放，
        // 否则关掉播放页后旧观察者还挂在宿主的 lyrics 域上。
        try {
            if (root.lyricLookLease && typeof root.lyricLookLease.dispose === "function")
                root.lyricLookLease.dispose()
            root.lyricLookLease = root.plugin.settings.observe("huawei.lyric.look", "lyrics", apply)
        } catch (error) { root.lyricLookLease = null }
    }

    function armReturn() {
        try { root.plugin.executeCommand("huawei.return-arm", { "route": root.baseRoute || "home" }) } catch (error) {}
    }

    // 收起播放页：优先走 playback.page 部件的 close 动作（与右上角收起按钮同一条退出过渡），失败再退回页面命令。
    function closePlayback() {
        try {
            const part = root.plugin && root.plugin.ui && root.plugin.ui.parts
                ? root.plugin.ui.parts.queryUnique({ "role": "playback.page", "key": "player", "surface": "playback" })
                : null;
            if (part && part.valid && part.actions && part.actions.includes("close")) {
                const op = part.invoke("close");
                // 操作已失败才退回页面命令；等待中或已成功都交给它自己收尾。
                if (op && Number(op.state) !== EchoPluginOperation.Failed) return;
            }
        } catch (error) {
        }
        try { if (root.page && typeof root.page.command === "function") root.page.command("closePlayback") } catch (error) {}
    }

    function runCommand(action, args) {
        if (!root.page || typeof root.page.command !== "function") return;
        try { root.page.command(action, args || {}) } catch (error) { console.warn("[huawei-music] 页面命令暂不可用：", action); }
    }
    function toggleFavorite() {
        if (!root.hasTrack) return;
        if (!root.favoriteFromHost) root.favoriteLocal = !root.favoriteLocal;
        root.runCommand("favorite", { revision: root.playerReady ? root.player.revision : "" });
    }
    function popFavorite() {
        favoriteWrap.scale = 1.16;
        Qt.callLater(function () { favoriteWrap.scale = 1; });
    }
    onFavoriteOnChanged: if (root.visible) root.popFavorite()

    // 换曲入场：歌名上浮 8、歌手 6，和封面淡入同一条 240ms 时长、同一个缓动，
    // 三件事一起起步，看起来是"整张卡换了一张"，而不是各动各的。
    function playTrackIntro() { trackIntro.restart() }
    ParallelAnimation {
        id: trackIntro
        NumberAnimation { target: titleLabel; property: "opacity"; from: 0; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: artistLabel; property: "opacity"; from: 0; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: titleShift; property: "y"; from: 8; to: 0; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: artistShift; property: "y"; from: 6; to: 0; duration: motion.slow; easing.type: Easing.OutCubic }
    }
    onCoverChanged: {
        // 这里必须直接用 root.cover 现算高清地址：不能再读派生属性（coverHd），
        // QML 派生绑定的求值时机和 onCoverChanged 不固定，切歌时会拿到上一首的地址，
        // 结果封面永远慢一首（1.0.616 首版的毛病）。
        const hd = root.hmHdCover(root.cover, 1000)
        root.syncCover(hd, hd !== root.cover ? root.cover : "")
        if (root.visible && root.hasTrack) root.playTrackIntro()
    }
    function cycleSpeed() {
        if (!root.playerReady || typeof root.player.setSpeed !== "function") return;
        let index = 0;
        for (let i = 0; i < root.speedOptions.length; ++i) {
            if (Math.abs(root.speedOptions[i] - root.speedValue) < 0.03) { index = i; break; }
        }
        const next = root.speedOptions[(index + 1) % root.speedOptions.length];
        try { root.player.setSpeed(next) } catch (error) { console.warn("[huawei-music] 倍速暂不可用：", error && error.message ? error.message : error); }
    }
    function applyQuality(value) {
        root.runCommand("quality", { value: value });
        root.qualityOpen = false;
    }
    clip: false

    SpectrumProbe {
        id: spectrum
        plugin: root.plugin
        playing: root.spectrumEnabled
    }

    // 呼吸（光晕/光晕圈）、背景慢漂移、封面轻漂浮：各跑各的周期，互不同相，画面才不呆板。
    SequentialAnimation {
        id: breathLoop
        loops: Animation.Infinite
        running: root.liveMotion && root.pulse
        NumberAnimation { target: root; property: "breathPhase"; from: 0; to: 1; duration: 2800; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "breathPhase"; from: 1; to: 0; duration: 2800; easing.type: Easing.InOutSine }
    }
    SequentialAnimation {
        id: driftLoop
        loops: Animation.Infinite
        running: root.liveMotion && root.ambient && root.pulse
        NumberAnimation { target: root; property: "driftPhase"; from: 0; to: 1; duration: 9000; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "driftPhase"; from: 1; to: 0; duration: 9000; easing.type: Easing.InOutSine }
    }
    SequentialAnimation {
        id: floatLoop
        loops: Animation.Infinite
        running: root.liveMotion && root.pulse
        NumberAnimation { target: root; property: "floatAmount"; from: 0; to: 1; duration: 3000; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "floatAmount"; from: 1; to: 0; duration: 3000; easing.type: Easing.InOutSine }
    }

    // 背景：模糊封面 + 深色渐层，平板版几乎不铺任何面板，靠这层氛围托住整页。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#3a2c33" }
            GradientStop { position: 0.45; color: "#232026" }
            GradientStop { position: 1; color: "#15141a" }
        }
    }
    Image {
        anchors.fill: parent
        source: root.ambient ? root.cover : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 48
        sourceSize.height: 48
        // 播放时背景氛围缓慢推近 + 轻移（Ken Burns），呼吸感来自画面本身而不是只有声音。
        scale: 1.055 + 0.05 * root.driftPhase
        transform: Translate {
            x: (root.driftPhase - 0.5) * root.width * 0.035
            y: (0.5 - root.driftPhase) * root.height * 0.02
        }
        opacity: root.ambient ? (root.liveMotion && root.pulse ? 0.23 + 0.05 * root.breathPhase : 0.24) : 0
        Behavior on opacity { enabled: !root.liveMotion; NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic } }
        // 缩略图是 48px，放大到整页后本身就是柔和的色块；
        // 之前那层全屏 MultiEffect 模糊（blurMax 180）几乎看不出差别，
        // 却要在每次切歌/改窗口尺寸时重跑一遍 1500×975 的高斯模糊，已移除。
        // 去掉模糊后氛围图会偏“实”，这里用更低的透明度和更厚的暗场把它压回背景。
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#6e2b2a30" }
            GradientStop { position: 0.5; color: "#9e201c22" }
            GradientStop { position: 1; color: "#e0121016" }
        }
    }
    // 性能：这块红色氛围光原来是「大圆 + MultiEffect 实时模糊」，而且透明度/缩放
    // 直接跟频谱 60fps 绑定 —— 等于每帧重跑一次 1000px 级的高斯模糊，是最主要的卡顿来源。
    // 现在换成预烘焙的 glow-red.png（只是贴图缩放，零着色器），观感一致、代价几乎为零。
    Item {
        id: ambientGlow
        x: root.width * -0.18
        y: root.height * -0.34
        width: root.width * 0.72
        height: width
        opacity: !root.pulse ? 0.04 : (root.spectrumAvailable ? 0.06 + 0.09 * root.spectrumLevel : (root.liveMotion ? 0.09 + 0.07 * root.breathPhase : (root.advancing ? 0.11 : 0.07)))
        scale: 1 + (root.spectrumAvailable ? 0.05 * root.spectrumLevel : (root.liveMotion ? 0.09 * root.breathPhase : (root.pulse && root.advancing ? 0.05 : 0)))
        Image {
            anchors.centerIn: parent
            width: parent.width * 1.31
            height: width
            source: "../assets/glow-red.png"
            smooth: true
            fillMode: Image.PreserveAspectFit
        }
        Behavior on opacity { enabled: !root.spectrumAvailable && !root.liveMotion; NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic } }
        Behavior on scale { enabled: !root.spectrumAvailable && !root.liveMotion; NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic } }
    }

    // 左列：封面 → 歌名/收藏 → 歌手 → 进度 + 五键播控，全部按同一竖轴排布。
    Item {
        id: leftCol
        readonly property real controlsScale: 1.15
        readonly property real controlsPlayScale: 0.95
        readonly property real side: root.wide
            ? Math.min(root.width * 0.315, root.height * 0.455, 520)
            : Math.min(root.width * 0.68, root.height * 0.42, 420)
        readonly property real colWidth: Math.round(side * 1.09)
        readonly property real controlsBox: Math.round(46 + Math.max(72 * controlsScale * controlsPlayScale, 54 * controlsScale) + 10)
        readonly property real contentHeight: Math.round(side + 26 + 42 + 2 + 22 + 20 + controlsBox)

        x: Math.round(root.width * (root.wide ? 0.105 : 0.08))
        width: colWidth
        height: contentHeight
        y: Math.max(24, Math.round((root.height - contentHeight) / 2 - 6))

        Item {
            id: coverStage
            width: leftCol.side
            height: leftCol.side
            // 原版里封面比“歌名+进度条”那一栏略窄并居中，进度条两侧各外探约 20px。
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top

            // 滚轮切歌：用 WheelHandler 而不是 MouseArea，鼠标滚轮归它、点击照旧穿透给宿主，
            // 不会把封面原本的点击行为吃掉。
            WheelHandler {
                enabled: root.wheelGestures && root.hasTrack
                onWheel: event => {
                    root.wheelStep(event.angleDelta.y);
                    event.accepted = true;
                }
            }

            // 封面投影原来是一块「圆角黑块 + MultiEffect 模糊」：为了一条很淡的阴影
            // 单开一层离屏纹理。这里交给下方红色呼吸光去托，直接去掉。
            // 同上：封面外圈这层红色呼吸光也改贴图，避免频谱每帧触发模糊。
            Item {
                id: pulseHalo
                anchors.centerIn: coverStage
                anchors.verticalCenterOffset: 8
                width: coverFrame.width * 1.12
                height: width
                opacity: !root.pulse ? 0.02 : (root.spectrumAvailable
                    ? 0.05 + 0.14 * root.spectrumLevel
                    : (root.liveMotion ? 0.09 + 0.10 * root.breathPhase : (root.advancing ? 0.13 : 0.04)))
                scale: 1 + (root.spectrumAvailable
                    ? 0.06 * root.spectrumLevel
                    : (root.liveMotion ? 0.03 + 0.07 * root.breathPhase : (root.pulse && root.advancing ? 0.03 : 0)))
                Image {
                    anchors.centerIn: parent
                    width: parent.width * 1.31
                    height: width
                    source: "../assets/glow-red.png"
                    smooth: true
                    fillMode: Image.PreserveAspectFit
                }
                Behavior on opacity { enabled: !root.spectrumAvailable && !root.liveMotion; NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic } }
                Behavior on scale { enabled: !root.spectrumAvailable && !root.liveMotion; NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic } }
            }
            Item {
                id: coverFrame
                readonly property bool floatOn: root.liveMotion && root.pulse
                property real floatAmt: floatOn ? root.floatAmount : 0
                width: coverStage.width
                height: width
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 8 - 4 * floatAmt
                scale: 1 + 0.014 * floatAmt
                Behavior on floatAmt { enabled: !coverFrame.floatOn; NumberAnimation { duration: motion.pulse; easing.type: Easing.OutCubic } }
                // 5.9.4：换歌封面改双缓冲交叉淡入。原来单张 Image 直接换 source，
                // 异步解码期间 Qt 会先把内容清空（status 变 Loading），于是切歌能看到
                // 封面“闪一下底色 / 闪一下 ♪”再淡入。现在新图先解码到隐藏那一层，
                // Ready 之后才交叉淡化，旧封面全程在位，中间不留空帧。
                Item {
                    id: coverStack
                    anchors.fill: parent
                    layer.enabled: root.coverReady
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                        autoPaddingEnabled: false
                        maskSource: coverMask
                    }
                    Image {
                        id: coverA
                        property string coverFallback: ""
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        sourceSize.width: root.coverDecodeSize
                        sourceSize.height: root.coverDecodeSize
                        opacity: 0
                        Behavior on opacity { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                        onStatusChanged: {
                            if (status === Image.Ready) root.commitCover()
                            else if (status === Image.Error && coverFallback.length > 0) {
                                const fb = coverFallback
                                coverFallback = ""
                                source = fb
                            }
                        }
                    }
                    Image {
                        id: coverB
                        property string coverFallback: ""
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        sourceSize.width: root.coverDecodeSize
                        sourceSize.height: root.coverDecodeSize
                        opacity: 0
                        Behavior on opacity { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                        onStatusChanged: {
                            if (status === Image.Ready) root.commitCover()
                            else if (status === Image.Error && coverFallback.length > 0) {
                                const fb = coverFallback
                                coverFallback = ""
                                source = fb
                            }
                        }
                    }
                }
                Item {
                    id: coverMask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    layer.smooth: true
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        antialiasing: true
                        color: "white"
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: "transparent"
                    border.width: 1
                    border.color: "#26ffffff"
                }
                Label {
                    anchors.centerIn: parent
                    visible: !root.coverReady
                    text: "♪"
                    color: "#80ffffff"
                    font: root.hmFont(64, Theme.regularWeight)
                }
                Row {
                    id: badgeRow
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14
                    anchors.bottomMargin: 14
                    spacing: 8
                    Rectangle {
                        id: qualityBadge
                        visible: root.qualityTag.length > 0
                        width: qualityText.implicitWidth + 22
                        height: 28
                        radius: 5
                        color: Qt.tint(qualityHover.pressed && !root.qualityOpen ? "#ef1b1c23" : (qualityHover.containsMouse && !root.qualityOpen ? "#e624252d" : "#dc16171d"), Qt.rgba(root.qualityAccent.r, root.qualityAccent.g, root.qualityAccent.b, qualityHover.containsMouse && !root.qualityOpen ? 0.36 : 0.28))
                        border.width: 1
                        border.color: Qt.rgba(root.qualityAccent.r, root.qualityAccent.g, root.qualityAccent.b, qualityHover.containsMouse && !root.qualityOpen ? 0.9 : 0.62)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Behavior on border.color { ColorAnimation { duration: motion.fast } }
                        property string text: root.qualityTag
                        Accessible.name: qsTr("音质")
                        Label { id: qualityText; anchors.centerIn: parent; text: parent.text; color: Qt.lighter(root.qualityAccent, 1.14); font: root.hmFont(13, Theme.boldWeight, 0.6); Behavior on color { ColorAnimation { duration: motion.fast } } }
                        MouseArea {
                            id: qualityHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.qualityOpen = !root.qualityOpen
                        }
                        EchoToolTip {
                            parent: qualityBadge
                            requestedVisible: qualityHover.containsMouse && !root.qualityOpen
                            text: root.qualityLabel.length > 0 ? root.qualityLabel : qsTr("音质")
                        }
                    }
                    Rectangle {
                        visible: root.snapshot.quality === "viper_atmos"
                        width: atmosText.implicitWidth + 22
                        height: 28
                        radius: 5
                        color: Qt.tint("#dc16171d", Qt.rgba(root.qualityAccent.r, root.qualityAccent.g, root.qualityAccent.b, 0.28))
                        border.width: 1
                        border.color: Qt.rgba(root.qualityAccent.r, root.qualityAccent.g, root.qualityAccent.b, 0.62)
                        Label { id: atmosText; anchors.centerIn: parent; text: qsTr("空间音频"); color: Qt.lighter(root.qualityAccent, 1.14); font: root.hmFont(12, Theme.mediumWeight) }
                    }
                }
            }
        }

        Item {
            id: titleRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: coverStage.bottom
            anchors.topMargin: 24
            height: 42

            readonly property var trackInfo: {
                try {
                    const snap = root.snapshot;
                    return snap && snap.track ? snap.track : ({});
                } catch (error) {
                    return ({});
                }
            }
            readonly property string artistId: {
                try {
                    const links = (titleRow.trackInfo && titleRow.trackInfo.artistLinks) || [];
                    return links.length ? String(links[0].id || "") : "";
                } catch (error) {
                    return "";
                }
            }
            readonly property string trackId: {
                try {
                    if (!titleRow.trackInfo) return "";
                    return String(titleRow.trackInfo.songId || titleRow.trackInfo.id || "");
                } catch (error) {
                    return "";
                }
            }

            // 先跳详情页，成功后再收起播放页；并把「从播放页进的详情」记到 entry.mjs，
            // 等用户退回原路由时由常驻播放条把播放页重新弹回来。
            function navigateTo(name, resourceId) {
                const nav = root.plugin && root.plugin.ui ? root.plugin.ui.navigation : null;
                if (!nav || typeof nav.navigate !== "function" || !resourceId) return false;
                try {
                    root.armReturn();
                    const op = nav.navigate({ name: name, resourceId: resourceId });
                    if (!op) return false;
                    const closeOnSuccess = function () {
                        if (op.state === EchoPluginOperation.Succeeded) root.closePlayback();
                    };
                    if (typeof op.state === "number" && op.state >= 2) {
                        closeOnSuccess();
                        return true;
                    }
                    if (op.completed && typeof op.completed.connect === "function")
                        op.completed.connect(closeOnSuccess);
                    return true;
                } catch (error) {
                    return false;
                }
            }
            function openArtist() { return titleRow.navigateTo("artist-detail", titleRow.artistId); }
            function openSong() { return titleRow.navigateTo("song-detail", titleRow.trackId); }

            Label {
                id: titleLabel
                anchors.left: parent.left
                anchors.right: actionsRow.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: root.title
                transform: Translate { id: titleShift }
                color: root.hasTrack && titleHover.containsMouse ? "#ffffff" : "#fbf9f8"
                font: root.hmFont(root.wide ? Math.round(30 + root.width * 0.002) : 24, Theme.semiboldWeight)
                elide: Text.ElideRight
                MouseArea {
                    id: titleHover
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.hasTrack
                    cursorShape: Qt.PointingHandCursor
                    onClicked: titleRow.openSong()
                }
            }
            Row {
                id: actionsRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Item {
                    id: pageVolume
                    width: 36
                    height: 36
                    y: 5
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        // 三级反馈：常态 6% 白 → 悬停 12% → 按下 17%，三档都用墨色 token 表达，不缩放图标。
                        color: pageVolumeHover.pressed ? ink.firm : (pageVolumeHover.containsMouse ? ink.soft : ink.well)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    IconGlyph {
                        anchors.centerIn: parent
                        width: 21
                        height: 21
                        opacity: root.hasTrack ? (pageVolumeHover.containsMouse ? 1 : 0.78) : 0.3
                        source: Qt.resolvedUrl(root.playerVolume <= 1 ? "../assets/icon-volume-mute.svg" : root.playerVolume < 50 ? "../assets/icon-volume.svg" : "../assets/icon-volume-high.svg")
                    }
                    MouseArea {
                        id: pageVolumeHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.volumePanelOpen ? root.closePanels() : root.openVolumePanel()
                    }
                    EchoToolTip {
                        parent: pageVolume
                        // 面板就浮在这个圆钮上方，提示气泡会穿到面板上，开着面板时先收起来。
                        requestedVisible: pageVolumeHover.containsMouse && !root.volumePanelOpen
                        text: qsTr("音量")
                    }
                }
                Item {
                    id: pageSkin
                    width: 36
                    height: 36
                    y: 5
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: pageSkinHover.pressed ? ink.firm : (pageSkinHover.containsMouse ? ink.soft : ink.well)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    EchoIcon {
                        anchors.centerIn: parent
                        width: 19
                        height: 19
                        name: "shirt"
                        color: "#f4efef"
                        opacity: pageSkinHover.containsMouse ? 1 : 0.8
                    }
                    MouseArea {
                        id: pageSkinHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runCommand("skins")
                    }
                    EchoToolTip {
                        parent: pageSkin
                        requestedVisible: pageSkinHover.containsMouse
                        text: qsTr("换肤")
                    }
                }
                Item {
                    id: favoriteWrap
                    width: 36
                    height: 36
                    y: 5
                    scale: 1
                    Behavior on scale { NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: favoriteHover.pressed ? ink.firm : (favoriteHover.containsMouse ? ink.soft : ink.well)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    EchoIcon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        name: root.favoriteOn ? "heart-filled" : "heart"
                        color: root.favoriteOn ? "#f04438" : "#f4efef"
                        opacity: !root.hasTrack ? 0.3 : root.favoriteOn ? 1 : (favoriteHover.containsMouse ? 1 : 0.8)
                    }
                    MouseArea {
                        id: favoriteHover
                        objectName: "huaweiFavorite"
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.hasTrack
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleFavorite()
                    }
                    EchoToolTip {
                        parent: favoriteWrap
                        requestedVisible: favoriteHover.containsMouse
                        text: root.favoriteOn ? qsTr("取消收藏") : qsTr("收藏")
                    }
                }
                Rectangle {
                    id: speedChip
                    visible: Math.abs(root.speedValue - 1) > 0.03
                    width: speedText.implicitWidth + 18
                    height: 26
                    y: (46 - height) / 2
                    radius: 13
                    color: speedHover.pressed ? ink.firm : (speedHover.containsMouse ? ink.wellHot : ink.soft)
                    Accessible.name: qsTr("倍速")
                    Label {
                        id: speedText
                        anchors.centerIn: parent
                        text: root.speedValue.toFixed(1) + "x"
                        color: "#e8dfe2"
                        font: root.hmFont(12, Theme.mediumWeight)
                    }
                    MouseArea {
                        id: speedHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cycleSpeed()
                    }
                    EchoToolTip {
                        parent: speedChip
                        requestedVisible: speedHover.containsMouse
                        text: qsTr("倍速")
                    }
                }
            }
        }

        Label {
            id: artistLabel
            anchors.left: parent.left
            anchors.top: titleRow.bottom
            anchors.topMargin: 2
            width: Math.min(implicitWidth, parent.width)
            text: root.artist
            transform: Translate { id: artistShift }
            color: titleRow.artistId.length > 0 && artistHover.containsMouse ? "#f4edf0" : "#cfc5cb"
            font: root.hmFont(16, Theme.regularWeight)
            elide: Text.ElideRight
            MouseArea {
                id: artistHover
                anchors.fill: parent
                hoverEnabled: true
                enabled: titleRow.artistId.length > 0
                cursorShape: Qt.PointingHandCursor
                onClicked: titleRow.openArtist()
            }
        }

        HuaweiControls {
            id: controls
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: artistLabel.bottom
            anchors.topMargin: 18
            height: leftCol.controlsBox
            scaleFactor: leftCol.controlsScale
            playScale: leftCol.controlsPlayScale
            player: root.player
            page: root.page
            sharedPosition: root.clockSampleValid ? root.clockSample : -1
            onQueueRequested: root.openQueuePanel()
        }

    }

    // 右列：纯歌词，无小标题、无分割线，垂直铺满并左对齐。
    Item {
        id: lyricsCol
        visible: root.wide
        anchors.left: leftCol.right
        anchors.leftMargin: Math.round(root.width * 0.085)
        anchors.right: parent.right
        anchors.rightMargin: Math.round(root.width * 0.12)
        anchors.top: leftCol.top
        // 5.9.3：歌词列顶与封面上沿对齐取 0 —— 之前留了 8px，第一句总是比封面低一口，
        // 而歌词行的字就落在行顶（LyricLine 已经用 -paintPadding 抵掉了光晕留白），
        // 所以 0 才是真正的“首句与封面齐平”。
        anchors.topMargin: 0
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56

        HuaweiLyrics {
            anchors.fill: parent
            page: root.page
            alignLeft: true
            baseFont: root.hmFont(Math.round(Math.max(22, root.height * 0.030 * root.lyricScale)), 500)
            lineGap: typeof root.values.lyricGap === "number" ? root.values.lyricGap : 100
            playedColor: root.lyricPlayedColor
            unplayedColor: root.lyricUnplayedColor
            alignPosition: root.lyricAlign
            hidePassedLines: root.lyricHidePassed
            secondaryOverride: root.lyricSecondaryOverride
            secondaryOverrideFollowCover: root.lyricSecondaryFollowCover
            sharedPosition: root.clockSampleValid ? root.clockSample : -1
        }
    }

    // 键盘：页面里没有任何输入框，拿走焦点不影响输入；带修饰键的组合一律放给宿主，
    // 免得把宿主自己的 Ctrl+ 快捷键吃掉。
    // Esc 是两级：有面板先收面板，没有面板就直接退出播放页回到主界面（与宿主习惯一致）。
    Item {
        id: keyCatcher
        anchors.fill: parent
        enabled: root.visible
        focus: enabled
        Keys.onPressed: event => {
            if (event.modifiers !== Qt.NoModifier) return;
            if (event.key === Qt.Key_Escape) {
                const panelOpen = root.volumePanelOpen || root.queuePanelOpen || root.qualityOpen;
                if (panelOpen) {
                    const activePanel = root.volumePanelOpen ? volumeLoader.item : (root.queuePanelOpen ? queueLoader.item : null)
                    if (activePanel && typeof activePanel.dismissOverlay === "function" && activePanel.dismissOverlay()) {
                        event.accepted = true;
                        return;
                    }
                    root.closePanels();
                    root.qualityOpen = false;
                } else {
                    root.closePlayback();
                }
                event.accepted = true;
                return;
            }
            if (!root.keyShortcuts) return;
            switch (event.key) {
            case Qt.Key_Space:
                if (root.hasTrack) controls.transport("toggle");
                event.accepted = true;
                break;
            case Qt.Key_Left:
                root.nudgePosition(-5000);
                event.accepted = true;
                break;
            case Qt.Key_Right:
                root.nudgePosition(5000);
                event.accepted = true;
                break;
            case Qt.Key_Up:
                root.nudgeVolume(5);
                event.accepted = true;
                break;
            case Qt.Key_Down:
                root.nudgeVolume(-5);
                event.accepted = true;
                break;
            }
        }
    }

    // 换肤已并入歌名行动作组，与音量同一套玻璃圆钮

    // ── 右侧歌词工具列的提示词补全 ──
    // 宿主那一列按钮里，「复制歌词」没有自己的提示词（选择歌词、偏移、翻译音译都有），
    // 其余按钮的提示又是宿主自己画的，样式跟插件两套。
    // 这里读公开 part 的 hovered 状态，用插件同款 EchoToolTip 补一个：只读不写，
    // 不铺鼠标区、不吃点击，按钮本身的悬停与点击行为一点不受影响。
    readonly property string railTipKey: "lyricTextAction-copy"
    property var railTipRef: null
    property string railTipText: ""
    property rect railTipRect: Qt.rect(0, 0, 0, 0)

    function refreshRailTip() {
        try {
            const parts = root.plugin && root.plugin.ui ? root.plugin.ui.parts : null
            if (!parts || typeof parts.query !== "function") return;
            let ref = root.railTipRef
            if (!ref || ref.valid !== true)
                ref = parts.query({ surface: "playback", key: root.railTipKey })
            root.railTipRef = ref
            const hovered = ref && ref.valid === true && ref.state && ref.state.hovered === true
            if (!hovered) {
                if (root.railTipText !== "") root.railTipText = ""
                return
            }
            const g = ref.geometry
            root.railTipRect = Qt.rect(g.x, g.y, g.width, g.height)
            if (root.railTipText !== "复制歌词") root.railTipText = "复制歌词"
        } catch (error) {
        }
    }

    Timer {
        interval: 120
        repeat: true
        running: root.visible
        onTriggered: root.refreshRailTip()
    }

    // 提示气泡用宿主同款 EchoToolTip（它自己走浮层，不会被右侧工具列盖住），
    // 位置按按钮实时坐标算；它默认钉在锚点上方，这里把锚点下压，让气泡在按钮上垂直居中。
    Item {
        id: railTipAnchor
        visible: root.railTipText !== ""
        z: 40
        width: root.railTipRect.width
        height: root.railTipRect.height
        readonly property point scenePoint: root.mapFromItem(null, root.railTipRect.x, root.railTipRect.y)
        x: scenePoint.x
        y: scenePoint.y + 22
        EchoToolTip {
            parent: railTipAnchor
            requestedVisible: root.railTipText !== ""
            text: root.railTipText
        }
    }

    MouseArea {
        visible: root.qualityOpen
        z: 30
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        onClicked: root.qualityOpen = false
    }

    Item {
        id: qualityPopup
        visible: root.qualityOpen || qualityPopup.opacity > 0.01
        enabled: root.qualityOpen
        z: 31
        width: 228
        height: qualityColumn.implicitHeight + 16
        // mapToItem 本身不会触发绑定重算，这里显式声明几何依赖，弹层才能跟着封面浮动实时对齐。
        readonly property var badgeAnchor: {
            void qualityBadge.width; void qualityBadge.height
            void badgeRow.x; void badgeRow.y
            void coverFrame.x; void coverFrame.y; void coverFrame.floatAmt
            void coverStage.x; void coverStage.y; void coverStage.width; void coverStage.height
            return qualityBadge.mapToItem(root, qualityBadge.width / 2, 0)
        }
        readonly property bool openedAbove: badgeAnchor.y >= root.height - (badgeAnchor.y + qualityBadge.height)
        x: Math.max(8, Math.min(root.width - width - 8, badgeAnchor.x - width / 2))
        y: openedAbove ? Math.max(8, Math.min(root.height - height - 8, badgeAnchor.y - height - 10))
                       : Math.max(8, Math.min(root.height - height - 8, badgeAnchor.y + qualityBadge.height + 10))
        opacity: root.qualityOpen ? 1 : 0
        scale: root.qualityOpen ? 1 : 0.94
        transformOrigin: openedAbove ? Item.Bottom : Item.Top
        Behavior on opacity { NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
        // 软阴影单独一层，面板本体用实底，避免把内容"透"出来
        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: 19
            color: "#99000000"
            layer.enabled: true
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 26 }
        }
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: "#f31d1b21"
            border.width: 1
            border.color: "#2bffffff"
        }
        ColumnLayout {
            id: qualityColumn
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 1
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.bottomMargin: 2
                spacing: 1
                Label {
                    text: qsTr("音质选择")
                    color: "#f5f1f2"
                    font: root.hmFont(13, Theme.boldWeight)
                }
                Label {
                    Layout.fillWidth: true
                    text: root.snapshot.loading ? qsTr("正在切换音质…") : (root.snapshot.sourceNotice || qsTr("播放音质"))
                    color: "#a6a0a6"
                    elide: Text.ElideRight
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
            Repeater {
                model: root.qualityOptions
                delegate: Rectangle {
                    id: qualityRow
                    required property var modelData
                    readonly property bool selected: root.quality === modelData.value || (root.snapshot.sourceKind === "cloud" && modelData.value === "cloud")
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 10
                    color: rowHover.pressed ? "#26ffffff" : (rowHover.containsMouse ? "#14ffffff" : (selected ? "#1dffffff" : "transparent"))
                    scale: rowHover.pressed ? 0.985 : 1
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                    Behavior on scale { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: qualityRow.modelData.label
                                color: qualityRow.selected ? "#ff6259" : "#f2ecf0"
                                elide: Text.ElideRight
                                font: root.hmFont(14, qualityRow.selected ? Theme.semiboldWeight : Theme.regularWeight)
                                Behavior on color { ColorAnimation { duration: motion.fast } }
                            }
                            Label {
                                Layout.fillWidth: true
                                text: qualityRow.modelData.detail || " "
                                color: "#9d979e"
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                        Rectangle {
                            id: qualityTagPill
                            property color accent: qualityRow.modelData.color || "#ff6259"
                            Layout.fillWidth: false
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: qualityTagText.implicitWidth + 14
                            implicitHeight: 20
                            radius: 5
                            color: Qt.rgba(accent.r, accent.g, accent.b, 0.14)
                            border.width: 1
                            border.color: Qt.rgba(accent.r, accent.g, accent.b, 0.55)
                            Label {
                                id: qualityTagText
                                anchors.centerIn: parent
                                text: qualityRow.modelData.tag || ""
                                color: qualityTagPill.accent
                                font: root.hmFont(10, Theme.boldWeight, 0.4)
                            }
                        }
                        Item {
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                            Layout.alignment: Qt.AlignVCenter
                            opacity: qualityRow.selected ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                            EchoIcon {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                name: "check"
                                color: "#ff6259"
                            }
                        }
                    }
                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.applyQuality(qualityRow.modelData.value)
                    }
                }
            }
        }
    }
    Item {
        id: panelLayer
        anchors.fill: parent
        z: 80
        // 5.8.5：遮罩跟着面板一起淡，不再"面板淡出、黑幕先没了"。
        // 面板自己关完（120ms）后，这层再用 180ms 淡出，最后一帧才真正隐藏。
        opacity: (root.volumePanelOpen || root.queuePanelOpen) ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.34
            MouseArea {
                anchors.fill: parent
                onClicked: root.closePanels()
            }
        }
        // 性能：两个面板原来和播放页一起创建（哪怕从没打开过），
        // 现在改成 Loader 按需实例化 —— 播放页打开时少建两棵子树，首帧明显更轻。
        Loader {
            id: volumeLoader
            active: root.volumePanelOpen
            width: 300
            height: 132
            // 直接浮在音量圆钮正上方（与左列右缘对齐），不压进度条、不压播控排。
            x: Math.round(leftCol.x + leftCol.width - width)
            y: Math.round(leftCol.y + titleRow.y - 10 - height)
            sourceComponent: Component {
                VolumePanel {
                    width: volumeLoader.width
                    height: volumeLoader.height
                    player: root.player
                    glass: root.values.glass !== false
                    onClosed: {
                        root.volumePanelOpen = false
                        root.focusKeyboard()
                    }
                }
            }
        }
        Loader {
            id: queueLoader
            active: root.queuePanelOpen
            anchors.right: parent.right
            // 给宿主右侧工具列留出空间，面板不压在工具列图标下面。
            anchors.rightMargin: 64
            anchors.top: parent.top
            anchors.topMargin: 96
            width: Math.min(440, root.width * 0.42)
            height: Math.max(320, Math.min(560, root.height - 200))
            sourceComponent: Component {
                QueuePanel {
                    player: root.player
                    playlist: root.plugin && root.plugin.playlist ? root.plugin.playlist : null
                    plugin: root.plugin
                    width: queueLoader.width
                    height: queueLoader.height
                    glass: root.values.glass !== false
                    onClosed: {
                        root.queuePanelOpen = false
                        root.focusKeyboard()
                    }
                    onSearchFocusReleased: root.focusKeyboard()
                }
            }
        }
    }

    // 分享卡不在这里：点宿主右侧工具列的分享图标会走 ctx.sharing 处理器，
    // 由 entry.mjs 弹出 qml/ShareSheet.qml（同一张华为风卡面），全页只有一个分享入口。
}
