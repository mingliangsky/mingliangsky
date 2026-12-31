pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme
import EchoMusic.Controls
import EchoMusic.Playback

Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    HmInk { id: ink }
    // 1.2.2：字体、预览气泡与文字色统一走 HmStyle。
    HmStyle { id: style }

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    // 时间文字用等宽数字（tnum），避免秒数变化时逐位宽度跳动；字体不支持该特性时会自动退回普通数字。
    function hmFont(pixelSize, weight, tabular) {
        // 1.2.2：宿主界面缩放（>100%）下字号随界面等比回除，避免时间标签、预览气泡被放大 1.5 倍。
        const size = root.uiScale > 1.001 ? pixelSize / root.uiScale : pixelSize
        return style.hmFont(size, weight, tabular)
    }
    // 宿主界面缩放比（1 = 100%），由播放页按「窗口逻辑尺寸 ÷ 页面尺寸」反推后传入。
    property real uiScale: 1
    required property var player
    required property var page
    // 同一套控件在主窗口底栏与播放页整幅控制条里复用，只按 scaleFactor 缩放。
    property real scaleFactor: 1
    // 平板版：播放卵石相对其它按键再放大一档，让中心视觉重心更明确。
    property real playScale: 1
    // 5.9.8：播放页里由 PlayerSkin 统一按 60Hz 采样一次，控制条与歌词都读同一个值，
    // 不再各自调 player.samplePosition()。-1 表示没人提供共享值（主窗底栏场景），
    // 这时控制条退回自己采样，行为与之前完全一致。
    property real sharedPosition: -1
    signal queueRequested
    // 1.2.2：播控命令失败时通知上层弹提示（不再只写 console 静默失败）。
    signal commandFailed(string message)

    readonly property bool playerReady: player !== null && typeof player === "object"
    // 1.2.4：动效偏好统一在根节点判一次，进度条等子项不再直接解引用可能为空的 Theme.store。
    readonly property bool motionOn: !Theme.store || Theme.store.motionEnabled !== false
    // 宿主保留已离开的播放页实例时 page.active 为 false：停止兜底帧采样，共享时钟仍在走时不受影响。
    readonly property bool pageActive: !root.page || root.page.active === undefined || root.page.active === true
    readonly property var playerClock: playerReady && player.clock && typeof player.clock === "object" ? player.clock : ({})
    readonly property bool advancing: playerReady && (player.playing === true || playerClock.isAdvancing === true)
    readonly property bool hasTrack: playerReady && (player.hasTrack === true || String(player.title || "").length > 0 || String(player.coverUrl || "").length > 0)
    readonly property real durationMs: playerReady && typeof player.durationMs === "number" && player.durationMs >= 0 ? player.durationMs : 0
    readonly property var snapshot: {
        if (!root.playerReady || !root.player.snapshot || typeof root.player.snapshot !== "object") return ({})
        return root.player.snapshot
    }
    readonly property bool live: {
        if (root.playerClock && root.playerClock.live === true) return true
        if (root.snapshot.live === true) return true
        return String(root.snapshot.timelineKind || "") === "live"
    }
    readonly property bool seekable: {
        if (root.playerClock && root.playerClock.seekable === false) return false
        if (root.snapshot.seekable === false) return false
        return true
    }
    readonly property bool loading: {
        if (root.playerClock && root.playerClock.displayState === "loading") return true
        return root.snapshot.loading === true
    }
    readonly property string busyReason: {
        const clockReason = root.playerClock && typeof root.playerClock.busyReason === "string" ? root.playerClock.busyReason : ""
        if (clockReason.length > 0) return clockReason
        const snapReason = typeof root.snapshot.busyReason === "string" ? root.snapshot.busyReason : ""
        if (snapReason.length > 0) return snapReason
        const clockState = root.playerClock && typeof root.playerClock.displayState === "string" ? root.playerClock.displayState : ""
        const state = clockState.length > 0 ? clockState : String(root.snapshot.displayState || "")
        if (state === "seeking") return "seek"
        if (state === "buffering") return "buffering"
        return ""
    }
    readonly property bool busy: root.busyReason.length > 0
    // 与宿主进度条同一套可用条件：有曲目、可跳转、不在加载中，直播不显示可拖动进度条。
    readonly property bool progressInteractive: root.hasTrack && root.seekable && !root.loading && !root.live
    // 宿主当前曲目的高潮标记（0–1 归一化区间）。清单声明 playback.climax 后可直接读取。
    property int climaxTick: 0
    readonly property var climaxMarks: {
        root.climaxTick
        const out = []
        if (!root.playerReady || !root.player.climax) return out
        let count = 0
        try { count = Number(root.player.climax.count || 0) } catch (error) { count = 0 }
        for (let i = 0; i < count; ++i) {
            try {
                const row = root.player.climax.row(i)
                if (!row) continue
                const start = Number(row.start)
                const end = Number(row.end)
                if (!isFinite(start) || !isFinite(end)) continue
                out.push({ start: Math.max(0, Math.min(1, start)), end: Math.max(0, Math.min(1, end)) })
            } catch (error) {}
        }
        return out
    }
    property real shownPosition: playerReady && typeof player.positionMs === "number" ? player.positionMs : 0
    // 时间文字只精确到秒：单独给一个“整秒”属性，避免每帧都去重建一次 mm:ss 字符串
    // 并触发 Text 重新排版（这是控制条上最容易被忽略的一处逐帧开销）。
    readonly property int shownSecond: shownPosition > 0 ? Math.floor(shownPosition / 1000) : 0
    // 音量：宿主 player.volume 自带 changed 通知，直接绑定即可；
    // 本地写入（点/滚轮）用一个短时“先行值”顶一阵，等宿主回显靠拢后自动让位，
    // 这样既跟手又不需要定时器轮询（原来是 600ms 一次常驻 Timer）。
    property real volumeSnap: playerReady && typeof player.volume === "number" ? player.volume : 80
    property real volumeEcho: -1
    property real volumeEchoAt: 0
    readonly property real volumeValue: {
        const base = Math.max(0, Math.min(150, typeof root.volumeSnap === "number" && isFinite(root.volumeSnap) ? root.volumeSnap : 80))
        if (root.volumeEcho < 0) return base
        if (Date.now() - root.volumeEchoAt > 900) return base
        if (Math.abs(base - root.volumeEcho) < 1) return base
        return Math.max(0, Math.min(150, root.volumeEcho))
    }

    readonly property real playSize: 72 * scaleFactor * playScale
    // 由播放页传入的「细节点缀色」：封面副色点缀开关关着时等于华为红 accent。
    property color detailAccent: "#e84026"
    readonly property real transportBox: 54 * scaleFactor
    readonly property real smallBox: 44 * scaleFactor
    readonly property real transportGlyphW: 32 * scaleFactor
    readonly property real transportGlyphH: 32 * scaleFactor
    readonly property real smallGlyph: 21 * scaleFactor
    // 三级节奏：播放键两侧留 22，跳曲键与次级键之间 26。
    readonly property real transportGap: 22 * scaleFactor
    readonly property real unitGap: 26 * scaleFactor

    implicitHeight: Math.round(46 + Math.max(playSize, transportBox) + 10)

    function time(ms) {
        const total = Math.max(0, Math.floor(ms / 1000));
        return String(Math.floor(total / 60)).padStart(2, "0") + ":" + String(total % 60).padStart(2, "0");
    }
    function callPlayer(method, args) {
        if (!playerReady || typeof player[method] !== "function") {
            root.commandFailed(qsTr("播放器暂时不可用，请稍后再试"));
            return false;
        }
        try {
            const ok = player[method](...args);
            if (ok === false) root.commandFailed(qsTr("宿主拒绝了这次操作"));
            return ok !== false;
        } catch (error) {
            console.warn("[huawei-music] 播放器操作暂不可用：", method, error && error.message ? error.message : error);
            root.commandFailed(qsTr("操作没有完成，请重试"));
            return false;
        }
    }
    // 页面命令统一出口：通道缺失、被拒收或抛错都要让上层弹一句提示，不能只写 console。
    function pageCommand(action, args, failText) {
        if (!page || typeof page.command !== "function") {
            console.warn("[huawei-music] 页面命令通道不可用：", action);
            root.commandFailed(failText || qsTr("宿主暂时不接受这个操作，请稍后再试"));
            return false;
        }
        try {
            const ok = page.command(action, args);
            if (ok === false) {
                console.warn("[huawei-music] 页面命令被拒收：", action);
                root.commandFailed(qsTr("宿主拒绝了这次操作"));
                return false;
            }
            return true;
        } catch (error) {
            console.warn("[huawei-music] 页面命令失败：", action, error && error.message ? error.message : error);
            root.commandFailed(failText || qsTr("操作没有完成，请重试"));
            return false;
        }
    }
    function transport(action) {
        if (page && typeof page.command === "function") return root.pageCommand(action, undefined);
        return root.callPlayer(action, []);
    }
    function seekTo(ms) {
        const value = Math.round(ms);
        const revision = playerReady && player.revision !== undefined ? player.revision : "";
        if (page && typeof page.command === "function") return root.pageCommand("seek", { value: value, revision: revision });
        return root.callPlayer("seek", [value]);
    }
    function runCommand(action, args) {
        if (!page || typeof page.command !== "function") {
            root.commandFailed(qsTr("宿主暂时不接受这个操作，请稍后再试"));
            return false;
        }
        return root.pageCommand(action, args);
    }
    function setVolume(next) {
        const v = Math.max(0, Math.min(150, Number(next) || 0));
        root.volumeEcho = v;
        root.volumeEchoAt = Date.now();
        if (root.playerReady && typeof root.player.setVolume === "function") {
            try {
                const ok = root.player.setVolume(v);
                if (ok === false) root.commandFailed(qsTr("宿主拒绝了这次操作"));
            } catch (error) {
                console.warn("[huawei-music] 音量设置暂不可用：", error && error.message ? error.message : error);
                root.commandFailed(qsTr("音量调节没有生效，请重试"));
            }
        } else {
            root.commandFailed(qsTr("播放器暂时不可用，请稍后再试"));
        }
    }
    // 拖拽目标值 / 松手后的“落点保护”：宿主 seek 是异步的，刚松手时采样位置还停在旧值，
// 若直接刷新会把白点弹回去，看起来就像没跟手。这里等采样值靠拢（或 1s 超时）后再恢复跟随。
    property real dragTarget: 0
    // 取消拖动（鼠标被系统截走/窗口失焦等）时回到按下前的位置，不把半路位置当提交。
    property real dragStartPosition: 0
    property real pendingSeek: -1
    property real pendingSeekAt: 0

    // —— 歌词吸附 ——
    // 宿主 0.1.15 起开放「歌词吸附」开关与宿主落点算法：
    // settings.lyricControls 提供只读 snapToLyric，playback.lyrics.snap 提供 player.lyrics 模型。
    // 开关关闭时完全不吸附；打开时直接用宿主的 snapIndexAt / singingStartAt，
    // 插件不再自己复刻 2.5 秒前视 / 回退 10 秒规则，也不额外叠加歌词显示偏移。
    property bool snapToLyric: false
    readonly property var hostLyricSnapModel: {
        try {
            if (root.playerReady && root.player.lyrics && typeof root.player.lyrics.snapIndexAt === "function")
                return root.player.lyrics
        } catch (error) {}
        return null
    }
    // 按下时的曲目代次：拖动途中切歌就放弃这次松手跳转，避免把旧曲位置写到新曲上。
    property string dragRevision: ""
    // 缓存放在普通 JS 对象里原地更新，避免在悬停预览的绑定求值中写入 QML 属性触发绑定循环。
    property var lyricCache: ({ revision: "", starts: [], lines: [] })

    function lyricDocument() {
        if (!root.playerReady || typeof player.lyricSnapshot !== "function") return { starts: [], lines: [] }
        let snapshot = null
        try { snapshot = player.lyricSnapshot() } catch (error) { return { starts: [], lines: [] } }
        if (!snapshot || !snapshot.lines) return { starts: [], lines: [] }
        const revision = String(snapshot.revision || "")
        const cache = root.lyricCache
        if (revision.length > 0 && revision === cache.revision)
            return { starts: cache.starts, lines: cache.lines }
        const offset = typeof snapshot.offsetMs === "number" && isFinite(snapshot.offsetMs) ? snapshot.offsetMs : 0
        const lines = snapshot.lines
        const starts = []
        const entries = []
        for (let i = 0; i < lines.length; ++i) {
            const raw = lines[i] || {}
            if (raw.filtered === true) continue
            const text = String(raw.lineText || "").trim()
            if (text.length === 0) continue
            const start = Number(raw.startMs)
            if (!isFinite(start)) continue
            const at = start + offset
            if (at < 0) continue
            // 同一句可能重复给出多个时间点，顺手去重排序，二分才不会踩坑。
            if (starts.length > 0 && at <= starts[starts.length - 1]) continue
            starts.push(at)
            entries.push({ at: at, text: text })
        }
        cache.revision = revision
        cache.starts = starts
        cache.lines = entries
        return { starts: starts, lines: entries }
    }

    // 与宿主滑块提示一致：预览位置落在哪一句，就显示哪一句歌词。
    function lyricPreviewAt(ms) {
        const doc = root.lyricDocument()
        const starts = doc.starts
        if (starts.length === 0) return ""
        let lo = 0
        let hi = starts.length
        while (lo < hi) {
            const mid = (lo + hi) >> 1
            if (starts[mid] <= ms) lo = mid + 1
            else hi = mid
        }
        const index = lo - 1
        return index >= 0 && index < doc.lines.length ? doc.lines[index].text : ""
    }

    function lyricSnapTarget(ms) {
        const raw = Math.round(ms)
        if (!root.snapToLyric) return raw
        const model = root.hostLyricSnapModel
        if (!model || typeof model.singingStartAt !== "function") return raw
        let row = -1
        try { row = model.snapIndexAt(raw, Math.round(root.durationMs)) } catch (error) { row = -1 }
        if (!(row >= 0)) return raw
        let at = -1
        try { at = model.singingStartAt(row) } catch (error) { at = -1 }
        return at >= 0 ? Math.round(at) : raw
    }

    function commitSeek() {
        if (!root.progressInteractive) return
        // 松手前核对曲目代次：拖动过程中切了歌就放弃这次跳转，也不让白点落在旧曲的位置。
        const revision = root.playerReady && root.player.revision !== undefined ? String(root.player.revision) : ""
        if (root.dragRevision.length > 0 && revision.length > 0 && revision !== root.dragRevision) {
            root.dragRevision = ""
            return
        }
        root.dragRevision = ""
        const requested = root.dragTarget
        // 松手时按当前歌词文档重新查一次落点（与宿主进度条一致）。
        const target = root.lyricSnapTarget(requested)
        if (target !== requested) {
            // 吸附后的落点要立刻反映到白点和气泡上，否则松手瞬间看着像弹回去了。
            root.dragTarget = target
            root.shownPosition = target
        }
        root.pendingSeek = target
        root.pendingSeekAt = Date.now()
        root.seekTo(target)
    }
    function refresh() {
        if (seekMouse.pressed)
            return
        if (!playerReady)
            return
        // 有共享采样时不必依赖 player.samplePosition，避免宿主未暴露该函数时进度条卡死。
        let pos = root.shownPosition
        if (root.sharedPosition >= 0) pos = root.sharedPosition
        else if (typeof player.samplePosition === "function") pos = player.samplePosition()
        if (root.pendingSeek >= 0) {
            if (Math.abs(pos - root.pendingSeek) > 900 && Date.now() - root.pendingSeekAt < 1000)
                return
            root.pendingSeek = -1
        }
        root.shownPosition = pos
    }
    // 共享采样进来时按 50fps 吸收：进度条走起来更细，属性推送仍远低于逐帧。
    property real sharedAt: 0
    onSharedPositionChanged: {
        if (root.sharedPosition < 0)
            return
        const now = Date.now()
        if (now - root.sharedAt < 20)
            return
        root.sharedAt = now
        root.refresh()
    }
    // 0.1.16 起移除 player.changed，改听具体进度/快照信号；0.1.15 同样具备这些属性信号。
    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onClockChanged() { root.refresh(); }
        function onPositionChanged() { root.refresh(); }
        function onSnapshotChanged() { root.refresh(); }
    }
    Connections {
        target: root.playerReady && root.player.climax ? root.player.climax : null
        function onChanged() { root.climaxTick += 1 }
    }
    FrameAnimation {
        // 约 50fps 足够让进度条看起来连续顺滑；有共享采样时这条自己采样就停掉，避免和 PlayerSkin 重复调 samplePosition。
        // 1.2.4：进度采样与「减少动效」无关，关闭动效后仍需持续推进；窗口不在前台时暂停采样。
        running: root.visible && root.pageActive && root.advancing && root.sharedPosition < 0
            && (typeof Qt === "undefined" || !Qt.application || Qt.application.active !== false)
        onTriggered: {
            const now = Date.now()
            if (now - root.lastTick < 20)
                return
            root.lastTick = now
            root.refresh()
        }
    }
    property real lastTick: 0

    // 进度条滚轮微调：一格约 5 秒。和封面切歌一样做累积阈值，
    // 高精度滚轮一次小 delta 不会推着进度条乱跑。
    property real seekWheel: 0
    property real seekWheelAt: 0
    function wheelSeek(delta) {
        if (!root.progressInteractive || delta === 0) return
        const now = Date.now()
        if (now - root.seekWheelAt > 400) root.seekWheel = 0
        root.seekWheelAt = now
        root.seekWheel += delta
        if (Math.abs(root.seekWheel) < 90) return
        const forward = root.seekWheel < 0
        root.seekWheel = 0
        const target = Math.max(0, Math.min(root.durationMs, root.shownPosition + (forward ? 5000 : -5000)))
        root.shownPosition = target
        root.dragTarget = target
        // 和拖动一样走落点保护：宿主回显还没靠拢时不弹回旧位置。
        root.pendingSeek = target
        root.pendingSeekAt = now
        root.seekTo(target)
    }

    // 进度条：静止 4px、悬停 6px、按住拖拽 7px，白点常显（9/12/13），全程不做位置动画。
    // 对齐宿主播放页进度条：当前曲目高潮标记、悬停时间与歌词预览、拖动时实时吸附歌词句首、
    // 加载/缓冲/直播的可用状态统一按宿主快照字段判断；外观仍保留华为白条样式。
    Item {
        id: seek
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 40
        opacity: root.live || root.progressInteractive ? 1 : 0.55
        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
        readonly property real duration: Math.max(1, root.durationMs)
        readonly property real ratio: Math.max(0, Math.min(1, root.shownPosition / duration))
        readonly property real thumbX: rail.width * ratio
        readonly property bool interactive: root.progressInteractive
        readonly property bool hot: interactive && (seekMouse.containsMouse || seekMouse.pressed)
        readonly property real pointerX: Math.max(0, Math.min(width, seekMouse.mouseX))
        readonly property real pointerRatio: width > 0 ? Math.max(0, Math.min(1, pointerX / width)) : 0
        readonly property real previewMs: seekMouse.pressed ? root.shownPosition : root.lyricSnapTarget(seek.duration * seek.pointerRatio)
        readonly property string previewLyric: root.lyricPreviewAt(seek.previewMs)
        readonly property bool previewVisible: interactive && root.hasTrack && root.durationMs > 0 && (seekMouse.containsMouse || seekMouse.pressed)
        readonly property real previewAnchorX: seekMouse.pressed ? seek.thumbX : seek.pointerX
        Accessible.name: root.busyReason === "" ? qsTr("播放进度") : root.busyReason === "seek" ? qsTr("播放进度，定位中") : qsTr("播放进度，缓冲中")
        // 1.2.2：屏幕阅读器要能识别成滑条并直接调节，而不是只念一句名字。
        Accessible.role: Accessible.Slider
        Accessible.description: qsTr("左右方向键每次 5 秒")
        Accessible.onIncreaseAction: if (seek.interactive) root.seekTo(root.shownPosition + 5000)
        Accessible.onDecreaseAction: if (seek.interactive) root.seekTo(Math.max(0, root.shownPosition - 5000))
        activeFocusOnTab: seek.interactive
        Keys.onPressed: function (event) {
            if (!seek.interactive) return
            if (event.key === Qt.Key_Left) { event.accepted = true; root.seekTo(Math.max(0, root.shownPosition - 5000)) }
            else if (event.key === Qt.Key_Right) { event.accepted = true; root.seekTo(root.shownPosition + 5000) }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: 10
            color: "transparent"
            border.width: 1.5
            border.color: style.accent
            visible: seek.activeFocus
            z: 4
            Accessible.ignored: true
        }

        Rectangle {
            id: rail
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 3
            height: seek.hot ? 7 : 4
            radius: height / 2
            visible: !root.live
            color: seek.hot ? "#4dffffff" : "#30ffffff"
            Behavior on height { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            Behavior on color { enabled: root.motionOn; ColorAnimation { duration: motion.fast } }
        }
        // 当前曲目的高潮区间标记（start/end 为 0–1 比例），与宿主一样贴在已播段下层、上下各探出 2px。
        Item {
            id: climaxLayer
            anchors.left: rail.left
            anchors.right: rail.right
            y: rail.y
            height: rail.height
            visible: !root.live && root.climaxMarks.length > 0
            Repeater {
                model: root.climaxMarks
                delegate: Item {
                    id: climaxMark
                    required property var modelData
                    readonly property real startAt: Math.max(0, Math.min(1, Number(climaxMark.modelData.start)))
                    readonly property real endAt: Math.max(0, Math.min(1, Number(climaxMark.modelData.end)))
                    width: climaxLayer.width
                    height: climaxLayer.height
                    // 已播过的高潮刻度淡下去，只留前方待到的刻度作提示，避免被误认成第二个进度指针。
                    Rectangle {
                        x: Math.max(0, Math.min(climaxMark.width - width, climaxMark.startAt * climaxMark.width - width / 2))
                        y: -1
                        width: 1.5
                        height: climaxMark.height + 2
                        radius: 0.75
                        color: "#ffffff"
                        opacity: climaxMark.startAt <= seek.ratio + 0.002 ? 0.22 : 0.62
                        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast } }
                    }
                    Rectangle {
                        visible: climaxMark.endAt > climaxMark.startAt
                        x: Math.max(0, Math.min(climaxMark.width - width, climaxMark.endAt * climaxMark.width - width / 2))
                        y: -1
                        width: 1.5
                        height: climaxMark.height + 2
                        radius: 0.75
                        color: "#ffffff"
                        opacity: climaxMark.endAt <= seek.ratio + 0.002 ? 0.22 : 0.62
                        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast } }
                    }
                }
            }
        }
        Rectangle {
            id: playedFill
            anchors.left: rail.left
            anchors.verticalCenter: rail.verticalCenter
            // 100% 时圆点中心已钳制在轨道末端，按钳制后的位置算，已播段不会溢出轨道半个圆点。
            width: Math.max(0, Math.min(rail.width, thumb.x + thumb.width))
            height: rail.height
            radius: height / 2
            visible: !root.live && width > 0
            // 已播段加极淡的柔光渐变：起点略沉、靠近白点处提亮，悬停时整体再提一档。
            // 1.2.5 · S1 补齐（E2 沉红进度条并入正式版）：已播段用沉一档的华为红（不再往浅红/亮红提），悬停只微提，避免抢过封面
            gradient: Gradient {
                GradientStop { position: 0.0; color: seek.hot ? "#96271f" : "#8a241d" }
                GradientStop { position: 0.72; color: seek.hot ? "#c33a30" : "#b5322a" }
                GradientStop { position: 1.0; color: seek.hot ? "#d4493c" : "#c44437" }
            }
            // 定位/缓冲时轻微呼吸，提示宿主正在处理这次跳转。
            opacity: root.busy ? 0.62 : 1
            Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast } }
        }
        Rectangle {
            id: thumb
            visible: !root.live
            x: Math.max(-width / 2, Math.min(rail.width - width / 2, rail.width * seek.ratio - width / 2))
            anchors.verticalCenter: rail.verticalCenter
            width: seekMouse.pressed ? 13 : (seekMouse.containsMouse ? 11 : 8)
            height: width
            radius: width / 2
            color: "#ffffff"
            Behavior on width { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width + (seekMouse.pressed ? 14 : 12)
                height: width
                radius: width / 2
                // 1.2.5 · S1 补齐（E9 副色滑块光晕）：滑块光晕跟「细节点缀色」走（默认仍是华为红 20%）。
                color: Qt.rgba(root.detailAccent.r, root.detailAccent.g, root.detailAccent.b, 0.20)
                // 悬停时给一圈很淡的光晕，按住时加重，代替原先只有按下才出现的突然一亮；
                // 1.2.2：光晕强弱跟随全页统一的沉浸光感强度。
                opacity: seekMouse.pressed ? 1 : (seekMouse.containsMouse ? 0.5 : 0)
                Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            }
        }
        Label {
            id: liveLabel
            visible: root.live
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            text: qsTr("● 直播中")
            color: style.accentText
            font: root.hmFont(12, Theme.mediumWeight)
        }
        Label {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.topMargin: 17
            text: root.time(root.shownSecond * 1000)
            // 5.8.4：拖动时左侧时间就是"你要落到哪儿"，直接提成纯白加粗，
            // 和拇指上的气泡一起充当落点反馈；松手后自动退回常态。
            color: seekMouse.pressed ? "#ffffff" : (seek.hot ? style.textSecondary : style.timeLabel)
            font: root.hmFont(12, seekMouse.pressed ? Theme.semiboldWeight : Theme.regularWeight, true)
            // 5.9.3：拖动时这两枚时间标签整体让位给落点气泡（原来气泡压在它们身上，
            // 一拖就是时间和气泡叠字）。只做淡出，不参与布局，松手立刻回来。
            opacity: seekMouse.pressed ? 0 : 1
            Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            Behavior on color { enabled: root.motionOn; ColorAnimation { duration: motion.fast } }
        }
        Label {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 17
            text: root.live ? qsTr("直播") : root.time(seek.duration)
            color: style.timeLabel
            font: root.hmFont(12, Theme.regularWeight, true)
            opacity: seekMouse.pressed ? 0 : 1
            Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
        }
        // 预览气泡：悬停时显示「当前预览时间 / 总时长 + 所在歌词句」，拖动时贴在拇指上方并显示吸附后的落点。
        Rectangle {
            id: previewBubble
            readonly property real maxTextWidth: 240
            readonly property real lyricWidth: previewLyricLabel.visible ? Math.min(previewLyricLabel.implicitWidth, maxTextWidth) : 0
            width: Math.min(seek.width - 4, Math.max(previewTime.implicitWidth, lyricWidth) + 20)
            height: previewLyricLabel.visible ? 42 : 24
            radius: style.radiusBubble
            // 磨砂质感：顶部略亮、底部略沉，配一圈更清晰的细描边（与音量/队列面板同一套浮层 token）。
            gradient: Gradient {
                GradientStop { position: 0.0; color: style.bubbleFrom }
                GradientStop { position: 0.55; color: style.bubbleMid }
                GradientStop { position: 1.0; color: style.bubbleTo }
            }
            border.width: 1
            border.color: style.bubbleBorder
            y: -height - 2
            x: Math.max(2, Math.min(seek.width - width - 2, seek.previewAnchorX - width / 2))
            opacity: seek.previewVisible ? 1 : 0
            visible: opacity > 0.001
            Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 2
                anchors.bottomMargin: -2
                radius: parent.radius
                color: style.shadow
                z: -1
            }
            Column {
                anchors.centerIn: parent
                spacing: 1
                Label {
                    id: previewTime
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.time(seek.previewMs) + " / " + root.time(seek.duration)
                    color: style.textStrong
                    font: root.hmFont(11, Theme.semiboldWeight)
                }
                Label {
                    id: previewLyricLabel
                    visible: seek.previewLyric.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, 240)
                    text: seek.previewLyric
                    color: style.textSecondary
                    font: root.hmFont(11, Theme.regularWeight)
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
        MouseArea {
            id: seekMouse
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 32
            enabled: seek.interactive
            hoverEnabled: true
            preventStealing: true
            cursorShape: seek.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
            function positionAt(mouseX) {
                const raw = Math.max(0, Math.min(1, mouseX / Math.max(1, width))) * seek.duration
                // 视觉先跟手：按歌词句首吸附后立刻把白点和已播段推到位，不做动画、不等宿主；
                // 松手时白点已经落在吸附位置，不会再跳一下。
                const snapped = root.lyricSnapTarget(raw)
                root.shownPosition = snapped
                root.dragTarget = snapped
            }
            onPressed: mouse => {
                root.dragStartPosition = root.shownPosition
                root.dragRevision = root.playerReady && root.player.revision !== undefined ? String(root.player.revision) : ""
                positionAt(mouse.x)
            }
            onPositionChanged: mouse => { if (pressed) positionAt(mouse.x) }
            onReleased: root.commitSeek()
            onCanceled: {
                root.pendingSeek = -1
                root.dragRevision = ""
                root.shownPosition = root.dragStartPosition
                root.dragTarget = root.dragStartPosition
                root.refresh()
            }
        }
        // 滚轮微调：悬停在进度条上滚动即可 ±5 秒，不必按住拖动。
        // 拖动过程中不接管滚轮，避免和指针位置打架。
        WheelHandler {
            enabled: seek.interactive && !seekMouse.pressed
            onWheel: event => {
                root.wheelSeek(event.angleDelta.y);
                event.accepted = true;
            }
        }
    }

    Item {
        id: controlRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: seek.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom

        Item {
            id: transportRow
            anchors.fill: parent
            readonly property real centerX: width / 2
            readonly property real playX: centerX - root.playSize / 2
            Item {
                id: modeButton
                x: previousButton.x - root.unitGap - width
                y: (transportRow.height - height) / 2
                width: root.smallBox
                height: width
                readonly property int mode: root.playerReady && root.player.snapshot ? Number(root.player.snapshot.playMode || 0) : 0
                readonly property string modeLabel: mode === 1 ? qsTr("单曲循环") : mode === 2 ? qsTr("随机播放") : mode === 3 ? qsTr("顺序播放") : qsTr("列表循环")
                activeFocusOnTab: true
                Accessible.name: modeButton.modeLabel
                Accessible.role: Accessible.Button
                Accessible.onPressAction: root.runCommand("mode", { value: (modeButton.mode + 1) % 4 })
                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        root.runCommand("mode", { value: (modeButton.mode + 1) % 4 })
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: modeHover.pressed ? ink.firm : ((modeHover.containsMouse || modeButton.activeFocus) ? ink.soft : "transparent")
                    Behavior on color { enabled: root.motionOn; ColorAnimation { duration: motion.fast } }
                }
                // 直接复用宿主播放模式图标（与宿主播放选项列表同一套名字），不再自绘：
                // 列表循环 = repeat（循环双箭头），顺序播放 = repeat-off（带斜杠的不循环图标），
                // 单曲循环 = repeat-once，随机播放 = arrows-shuffle。
                EchoIcon {
                    anchors.centerIn: parent
                    width: root.smallGlyph
                    height: root.smallGlyph
                    color: style.textPrimary
                    name: modeButton.mode === 1 ? "repeat-once" : modeButton.mode === 2 ? "arrows-shuffle" : modeButton.mode === 3 ? "repeat-off" : "repeat"
                    visualScale: modeHover.pressed ? 0.95 : (modeHover.containsMouse ? 1.04 : 1)
                    Behavior on visualScale { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    id: modeHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: modeButton.forceActiveFocus()
                    onClicked: root.runCommand("mode", { value: (modeButton.mode + 1) % 4 })
                }
                EchoToolTip {
                    parent: modeButton
                    requestedVisible: modeHover.containsMouse
                    text: modeButton.modeLabel
                }
            }

            Item {
                id: previousButton
                x: transportRow.playX - root.transportGap - width
                y: (transportRow.height - height) / 2
                width: root.transportBox
                height: width
                enabled: root.hasTrack
                activeFocusOnTab: enabled
                Accessible.name: qsTr("上一首")
                Accessible.role: Accessible.Button
                Accessible.onPressAction: if (previousButton.enabled) root.transport("previous")
                Keys.onPressed: function (event) {
                    if (!previousButton.enabled) return
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        root.transport("previous")
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: previousHover.pressed ? ink.firm : ((previousHover.containsMouse || previousButton.activeFocus) ? ink.soft : "transparent")
                    Behavior on color { enabled: root.motionOn; ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: root.transportGlyphW
                    height: root.transportGlyphH
                    opacity: previousButton.enabled ? 1 : 0.35
                    visualScale: previousHover.pressed ? 0.95 : (previousHover.containsMouse ? 1.04 : 1)
                    Behavior on visualScale { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                    source: Qt.resolvedUrl("../assets/icon-previous.svg")
                }
                MouseArea {
                    id: previousHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: previousButton.forceActiveFocus()
                    onClicked: if (previousButton.enabled) root.transport("previous")
                }
                EchoToolTip {
                    parent: previousButton
                    requestedVisible: previousHover.containsMouse && previousButton.enabled
                    text: qsTr("上一首")
                }
            }

            Item {
                id: playButton
                x: transportRow.playX
                y: (transportRow.height - height) / 2
                width: root.playSize
                height: width
                enabled: root.hasTrack
                readonly property bool playing: root.advancing
                readonly property bool motionOn: !Theme.store || Theme.store.motionEnabled !== false
                activeFocusOnTab: enabled
                Accessible.name: playButton.playing ? qsTr("暂停") : qsTr("播放")
                Accessible.role: Accessible.Button
                Accessible.onPressAction: if (playButton.enabled) root.transport("toggle")
                Keys.onPressed: function (event) {
                    if (!playButton.enabled) return
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        root.transport("toggle")
                    }
                }
                // 卵石本身就是实心白、三角/双杠在 SVG 里已画成深墨色，外圈不再加任何垫底或光晕：
                // 卵石不是正圆，任何圆形底都会从边缘漏出一圈，反而显脏。
                // 播放/暂停两枚图标做短促交叉淡化 + 轻微缩放，不再硬切 source。
                Item {
                    id: playGlyphStack
                    anchors.fill: parent
                    // 实验版 E9 · M9 卵石按压回弹：移动高光在实心 SVG 卵石上会从边缘漏出一圈，改做手感——
                    // 按下压到 0.93，松手用 OutBack 弹回；hover 只到 1.03，比原来那只 1.04 收一点。
                    scale: playHover.pressed ? 0.93 : ((playHover.containsMouse || playButton.activeFocus) ? 1.03 : 1)
                    Behavior on scale { enabled: playButton.motionOn; NumberAnimation { duration: playHover.pressed ? motion.fast : motion.base; easing.type: playHover.pressed ? Easing.OutCubic : Easing.OutBack; easing.overshoot: 1.6 } }
                    IconGlyph {
                        anchors.fill: parent
                        source: Qt.resolvedUrl("../assets/stone-play.svg")
                        opacity: playButton.enabled ? (playButton.playing ? 0 : 1) : 0.35
                        scale: playButton.playing ? 0.88 : 1
                        visible: opacity > 0.001
                        Behavior on opacity { enabled: playButton.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
                        Behavior on scale { enabled: playButton.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
                    }
                    IconGlyph {
                        anchors.fill: parent
                        source: Qt.resolvedUrl("../assets/stone-pause.svg")
                        opacity: playButton.enabled ? (playButton.playing ? 1 : 0) : 0
                        scale: playButton.playing ? 1 : 0.88
                        visible: opacity > 0.001
                        Behavior on opacity { enabled: playButton.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
                        Behavior on scale { enabled: playButton.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
                    }
                }
                MouseArea {
                    id: playHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: playButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPressed: playButton.forceActiveFocus()
                    onClicked: if (playButton.enabled) root.transport("toggle")
                }
                EchoToolTip {
                    parent: playButton
                    requestedVisible: playHover.containsMouse && playButton.enabled
                    text: playButton.playing ? qsTr("暂停") : qsTr("播放")
                }
            }

            Item {
                id: nextButton
                x: transportRow.playX + root.playSize + root.transportGap
                y: (transportRow.height - height) / 2
                width: root.transportBox
                height: width
                enabled: root.hasTrack
                activeFocusOnTab: enabled
                Accessible.name: qsTr("下一首")
                Accessible.role: Accessible.Button
                Accessible.onPressAction: if (nextButton.enabled) root.transport("next")
                Keys.onPressed: function (event) {
                    if (!nextButton.enabled) return
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        root.transport("next")
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: nextHover.pressed ? ink.firm : ((nextHover.containsMouse || nextButton.activeFocus) ? ink.soft : "transparent")
                    Behavior on color { enabled: root.motionOn; ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: root.transportGlyphW
                    height: root.transportGlyphH
                    opacity: nextButton.enabled ? 1 : 0.35
                    visualScale: nextHover.pressed ? 0.95 : (nextHover.containsMouse ? 1.04 : 1)
                    Behavior on visualScale { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                    source: Qt.resolvedUrl("../assets/icon-next.svg")
                }
                MouseArea {
                    id: nextHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: nextButton.forceActiveFocus()
                    onClicked: if (nextButton.enabled) root.transport("next")
                }
                EchoToolTip {
                    parent: nextButton
                    requestedVisible: nextHover.containsMouse && nextButton.enabled
                    text: qsTr("下一首")
                }
            }

            Item {
                id: queueButton
                x: nextButton.x + nextButton.width + root.unitGap
                y: (transportRow.height - height) / 2
                width: root.smallBox
                height: width
                activeFocusOnTab: true
                Accessible.name: qsTr("播放队列")
                Accessible.role: Accessible.Button
                Accessible.onPressAction: root.queueRequested()
                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        root.queueRequested()
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: queueHover.pressed ? ink.firm : ((queueHover.containsMouse || queueButton.activeFocus) ? ink.soft : "transparent")
                    Behavior on color { enabled: root.motionOn; ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: root.smallGlyph
                    height: root.smallGlyph
                    visualScale: queueHover.pressed ? 0.95 : (queueHover.containsMouse ? 1.04 : 1)
                    Behavior on visualScale { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                    source: Qt.resolvedUrl("../assets/icon-queue.svg")
                }
                MouseArea {
                    id: queueHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: queueButton.forceActiveFocus()
                    onClicked: root.queueRequested()
                }
                EchoToolTip {
                    parent: queueButton
                    requestedVisible: queueHover.containsMouse
                    text: qsTr("播放队列")
                }
            }
        }
    }
}

