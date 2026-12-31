pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme
import EchoMusic.Controls
import EchoMusic.Playback
import EchoMusic.PluginSdk

// 华为风格歌词：居中对齐、更宽松行距；仍读取宿主歌词模型与当前行状态。
Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    HmStyle { id: style }

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    function hmFont(pixelSize, weight) {
        const spec = {
            family: root.baseFont && root.baseFont.family ? root.baseFont.family : "HarmonyOS Sans SC",
            pixelSize: pixelSize,
            weight: weight
        }
        const spacing = root.baseFont && typeof root.baseFont.letterSpacing === "number" ? root.baseFont.letterSpacing : 0
        if (Math.abs(spacing) > 0.001) spec.letterSpacing = spacing
        return Qt.font(spec)
    }
    required property EchoPluginViewContext page
    property font baseFont: Theme.store && Theme.store.lyricBaseFont
        ? Theme.store.lyricBaseFont
        : Qt.font({ family: style.sansFamily, pixelSize: 24, weight: 500 })
    property color playedColor: Theme.text
    property color unplayedColor: Theme.secondaryText
    property color secondaryColor: {
        if (root.secondaryOverrideFollowCover) {
            try {
                const coverSnap = root.player && root.player.snapshot ? root.player.snapshot : ({})
                return Theme.store.lyricAccent(coverSnap.coverColor || "transparent")
            } catch (error) {
                return root.unplayedColor
            }
        }
        if (root.secondaryOverride && root.secondaryOverride.length > 0)
            return root.secondaryOverride
        const info = root.playerReady && root.player.lyricsInfo ? root.player.lyricsInfo : ({})
        if (info.secondaryFollowCoverColor) {
            try {
                const snap = root.player && root.player.snapshot ? root.player.snapshot : ({})
                return Theme.store.lyricAccent(snap.coverColor || "transparent")
            } catch (error) {
                return root.unplayedColor
            }
        }
        return info.secondaryColor || root.unplayedColor
    }
    property bool alignLeft: false
    // 歌词位置（当前行停靠在视口高度的比例，0~1）与「隐藏已播放」：跟宿主歌词设置同源。
    property real alignPosition: 0.30
    property bool hidePassedLines: false
    // 副行颜色皮肤覆盖（插件自己的换肤设置）：优先于宿主取色；空串表示沿用宿主。
    property string secondaryOverride: ""
    property bool secondaryOverrideFollowCover: false
    // 行距百分比：100 为基准（字号 × 0.35 的间隙），设置面板里可调 40%~200%。
    // 基准间隙从 0.7 字压到 0.35 字 —— 原来一行到下一行空得太开，整块歌词是散的。
    property real lineGap: 100
    // 1.2.5 歌词行层级方案参数：主歌词列由 PlayerLyricsColumn 经 PlayerSkin 注入，窄带沿用紧凑默认值。
    property real currentScale: 1.12
    property int unplayedWeightDelta: 0
    property real unplayedOpacity: -1
    property real lineGapTighten: 1.0
    property bool uniformRowSlot: false
    // 1.2.5 · S3 跟随宿主「弹簧动画」（lyrics 域 enableSpring）：true 走 620ms OutCubic 长尾缓收束（弹簧手感），false 走 240ms OutQuart。
    // 注意：不能用 SpringAnimation/Behavior 直接驱动 Flickable.contentY（Qt 6 会数值发散把列表甩出屏幕），只能用定时曲线。
    property bool springFollow: true
    // 视口上下边缘渐隐长度（px）：默认 64/88 供主歌词列使用；极窄紧凑歌词带高度小，可传入较小值避免当前行被渐隐压暗。
    property real edgeFadeTop: 64
    property real edgeFadeBottom: 88
    // 5.9.8：播放页里由 PlayerSkin 统一按 60Hz 采样一次，歌词与控制条共用同一个时间原点；
    // -1 表示没人提供共享值，这时本组件自己采样（和之前一致）。
    property real sharedPosition: -1
    // 视口上下边缘渐隐走 smoothstep，滚动时不再线性硬切。
    function smoothFade(t) {
        const x = Math.max(0, Math.min(1, t))
        return x * x * (3 - 2 * x)
    }

    // —— 对唱标签 ——
    // 原始歌词是块状结构：「男:海平面远方开始阴霾」下面几句缩进续写，直到「女:…」开新块。
    // 宿主把「男:」「女:」拆成了单独一行，所以这里做两件事：
    //   1) 纯标签行收成 0 高，标签作为普通文字「男：」贴在块首那行的行首；
    //   2) 同块后续的句子整体缩进同一段，正文左边缘和块首对齐 —— 和原始歌词排版一致。
    // 不再画胶囊徽章：用户要求标签就跟歌词文字一样显示，不要图形化。
    // —— 对唱标签（5.9.9 起回到原样）——
    // 「男：」「女：」「合：」不再塌行、不再挂行首、不再缩进块：
    // 它们就是歌词里的一行普通文字，按原词的位置跟歌词一起滚。
    // 之前那套「纯标签行塌成 0 高 + 块首行写标签 + 整列让出标签位」的做法，
    // 遇到标签与正文交替、或中间夹制作名单的歌，块归属容易断，看着就一行齐一行不齐。

    readonly property var player: page && page.player ? page.player : null
    readonly property bool playerReady: player !== null && typeof player === "object"
    readonly property var lyricsInfo: playerReady && player.lyricsInfo ? player.lyricsInfo : ({})
    // 1.2.5 实机复查：对齐宿主官方参考 EchoPluginLyricsView 与 PlaybackPage.hostWindowPresented，
    // live 只排除隐藏/最小化/离开页面，不再要求窗口前台焦点——点桌面失焦时歌词照常走时、逐字高亮和自动滚行。
    readonly property var hostWindow: Window.window
    readonly property bool live: visible && root.page !== null && root.page.active === true
        && root.hostWindow !== null && root.hostWindow.visible === true
        && root.hostWindow.visibility !== Window.Minimized
    property bool followCurrent: true
    property real renderTime: playerReady ? player.positionMs : 0
    // 1.2.1：减少动效时歌词滚动与行间明暗切换都直接落位，不再播补间动画。
    readonly property bool liveMotion: !Theme.store || Theme.store.motionEnabled !== false

    // —— 间奏三点指示（沿用宿主 LyricInterlude + InterludeDots，间奏区间由插件可读的歌词行自行计算）——
    // 宿主 LyricTimeline.model 只接受原生 LyricModel，插件侧拿不到；这里按同样的口径
    // 遍历可见行（跳过 filtered），取上一句结束到下一句开始的长间隔交给宿主 LyricInterlude 驱动三点。
    readonly property bool lyricsLive: root.live && root.playerReady
    property var lyricRowsModel: root.playerReady && root.player ? root.player.lyrics : null
    property var interludeGaps: []
    property bool interludeWaiting: false
    property real gapStartMs: -1
    property real gapEndMs: -1
    property bool interludeIntro: false
    property int interludeRowIndex: -1
    property real interludeRowHeight: Math.max(root.baseFont.pixelSize * .5, Math.min(root.height * .01, root.baseFont.pixelSize * 3)) + root.baseFont.pixelSize * 1.6
    LyricInterlude {
        id: interludeAnimation
        timeMs: root.interludeWaiting && root.lyricsLive ? root.renderTime : 0
    }
    readonly property bool interludeActive: root.interludeWaiting && interludeAnimation.available
    function syncInterlude(restart) {
        interludeAnimation.configure(root.interludeWaiting ? root.gapStartMs : -1,
                                     root.interludeWaiting ? root.gapEndMs : -1,
                                     root.renderTime, root.interludeIntro, restart)
    }
    property bool interludeResetPending: false
    Timer {
        id: interludeDefer
        interval: 0
        onTriggered: {
            const restart = root.interludeResetPending
            root.interludeResetPending = false
            root.syncInterlude(restart)
        }
    }
    function scheduleInterlude(restart) {
        if (restart)
            root.interludeResetPending = true
        interludeDefer.restart()
    }
    function refreshInterludeGaps() {
        const gaps = []
        const m = root.playerReady && root.player ? root.player.lyrics : null
        if (m && typeof m.row === "function" && m.count > 0) {
            const rows = []
            for (let i = 0; i < m.count; ++i) {
                const r = m.row(i)
                if (!r || r.filtered)
                    continue
                const text = r.lineText !== undefined && r.lineText !== null ? String(r.lineText) : ""
                if (text.length === 0)
                    continue
                const start = Number(r.startMs)
                if (!isFinite(start) || start < 0)
                    continue
                let dur = Number(r.durationMs)
                if (!isFinite(dur) || dur < 0)
                    dur = 0
                rows.push({ index: i, start: start, end: start + dur })
            }
            for (let k = 0; k < rows.length; ++k) {
                const cur = rows[k]
                const nxt = k + 1 < rows.length ? rows[k + 1] : null
                if (k === 0 && cur.start > 0)
                    gaps.push({ anchor: -1, next: cur.index, start: 0, end: cur.start })
                if (nxt && nxt.start > cur.end)
                    gaps.push({ anchor: cur.index, next: nxt.index, start: cur.end, end: nxt.start })
            }
        }
        root.interludeGaps = gaps
        root.updateInterlude(root.renderTime)
    }
    function updateInterlude(now) {
        const gaps = root.interludeGaps
        let g = null
        for (let i = 0; i < gaps.length; ++i) {
            if (now >= gaps[i].start && now < gaps[i].end) {
                g = gaps[i]
                break
            }
        }
        if (!g) {
            if (root.interludeWaiting)
                root.interludeWaiting = false
            return
        }
        // 同一段间奏里不重复改属性，避免每帧触发 configure。
        if (!root.interludeWaiting || root.gapStartMs !== g.start || root.gapEndMs !== g.end || root.interludeRowIndex !== g.next) {
            root.gapStartMs = g.start
            root.gapEndMs = g.end
            root.interludeIntro = g.anchor < 0
            root.interludeRowIndex = g.next
            root.interludeWaiting = true
        }
    }
    onGapStartMsChanged: root.scheduleInterlude(false)
    onGapEndMsChanged: root.scheduleInterlude(false)
    onInterludeWaitingChanged: root.scheduleInterlude(false)
    onLyricsLiveChanged: if (root.lyricsLive) { root.refreshInterludeGaps(); if (root.followCurrent && root.playerReady) Qt.callLater(root.scrollToCurrent) }
    onLyricRowsModelChanged: root.refreshInterludeGaps()
    onRenderTimeChanged: if (root.lyricsLive) root.updateInterlude(root.renderTime)
    Component.onCompleted: {
        root.refreshInterludeGaps()
        root.scheduleInterlude(true)
    }
    Connections {
        target: root.lyricRowsModel
        function onChanged() { root.refreshInterludeGaps() }
        function onRowsInserted() { root.refreshInterludeGaps() }
        function onRowsRemoved() { root.refreshInterludeGaps() }
        function onModelReset() { root.refreshInterludeGaps() }
        function onDataChanged() { root.refreshInterludeGaps() }
    }

    Connections {
        target: root.player
        function onClockChanged() {
            if (root.live && root.playerReady)
                root.renderTime = root.player.samplePosition();
        }
        function onLyricChanged() {
            root.refreshInterludeGaps();
            root.scheduleInterlude(true);
            if (root.live && root.followCurrent && !lines.dragging && !lines.flicking)
                root.scrollToCurrent();
        }
    }

    // 原版行为：当前行固定在视口约 30% 高度处，前半段还没到锚点时列表不动，
    // 第一句歌词因此与封面顶部齐平，不会一开播就整块弹到顶上。
    // 5.9.3：目标行还没被建出来时，原来用 positionViewAtIndex(Center) 先跳一下，
    // 再靠 callLater 落回锚点 —— 那一下“整块闪到顶上/中间”就是用户看到的那次跳动。
    // 现在改成按平均行高估位置、仍然走同一个锚点公式，下一帧再精确抓 item
    //（最多重试 4 帧），全程只有一次连续滚动，没有二次位移。
    property int scrollRetry: 0
    function scrollToCurrent() {
        if (!playerReady || root.resizing)
            return
        const minY = lines.originY
        const maxY = Math.max(minY, lines.originY + lines.contentHeight - lines.height)
        const index = root.player.lyricsInfo.currentIndex
        if (index === undefined || index < 0) {
            root.scrollRetry = 0
            lines.contentY = minY
            return
        }
        const anchor = lines.height * Math.max(0, Math.min(1, root.alignPosition))
        const item = lines.itemAtIndex(index)
        let target
        if (item) {
            root.scrollRetry = 0
            target = item.y - anchor
        } else {
            if (root.scrollRetry < 4) {
                root.scrollRetry += 1
                Qt.callLater(root.scrollToCurrent)
            }
            // 平均行高只用来“先靠过去”，真正的落位仍等 item 就位后重算。
            const count = Math.max(1, lines.count)
            target = minY + index * (lines.contentHeight / count) - anchor
        }
        lines.contentY = Math.max(minY, Math.min(target, maxY))
    }
    // 间奏三点出现/消失会改变行高并触发 ListView 重排（originY 与 item.y 同步偏移），
    // 可能打断 240ms contentY 动画，让列表停在偏离锚点的位置（首行被推出视口、末句偏上）。
    // 排版稳定 90ms 后核对一次，仅当跟随中且真实偏差 >1px 才校正；无偏差即不动，不会自循环。
    Timer {
        id: placementSettle
        interval: 90
        repeat: false
        onTriggered: root.ensureCurrentPlacement()
    }
    property int placementCheckCount: 0
    function schedulePlacementCheck() {
        if (root.live && root.followCurrent && root.playerReady && !lines.dragging && !lines.flicking) {
            placementCheckCount = 0
            placementSettle.restart()
        }
    }
    function ensureCurrentPlacement() {
        if (!root.live || !root.followCurrent || !root.playerReady || root.resizing || lines.dragging || lines.flicking) {
            placementCheckCount = 0
            return
        }
        const index = root.player.lyricsInfo.currentIndex
        if (index === undefined || index < 0) {
            placementCheckCount = 0
            return
        }
        const item = lines.itemAtIndex(index)
        const minY = lines.originY
        const maxY = Math.max(minY, lines.originY + lines.contentHeight - lines.height)
        const anchor = lines.height * Math.max(0, Math.min(1, root.alignPosition))
        let settled = false
        if (item) {
            const target = Math.max(minY, Math.min(item.y - anchor, maxY))
            if (Math.abs(lines.contentY - target) <= 1.0)
                settled = true
            else
                root.scrollToCurrent()
        } else {
            // 目标行 delegate 尚未建出：先让 scrollToCurrent 朝估算位置滚动（其内部也会重试），稍后继续核对。
            root.scrollToCurrent()
        }
        if (settled) {
            placementCheckCount = 0
            return
        }
        if (placementCheckCount < 12) {
            placementCheckCount += 1
            placementSettle.restart()
        } else {
            placementCheckCount = 0
        }
    }
    // 1.2.4 · 滚动/焦点优化：用户滚回当前句附近时自动恢复跟随，避免轻微拖动后一直停在「返回当前行」；
    // 真正滚远阅读前文/后文时仍保持手动阅读，不抢滚动。
    function currentAnchorDistance() {
        if (!root.playerReady || !root.live)
            return -1
        const index = root.player.lyricsInfo.currentIndex
        if (index === undefined || index < 0)
            return -1
        const item = lines.itemAtIndex(index)
        if (!item)
            return -1
        const anchor = lines.height * Math.max(0, Math.min(1, root.alignPosition))
        const minY = lines.originY
        const maxY = Math.max(minY, lines.originY + lines.contentHeight - lines.height)
        const target = Math.max(minY, Math.min(item.y - anchor, maxY))
        return Math.abs(lines.contentY - target)
    }
    function resumeFollowIfNearCurrent() {
        if (root.followCurrent || !root.live || !root.playerReady || lines.dragging || lines.flicking)
            return
        const distance = root.currentAnchorDistance()
        if (distance >= 0 && distance <= Math.max(28, Math.round(root.baseFont.pixelSize)))
            root.followCurrent = true
    }

    // 窗口尺寸变了（含全屏切换、双栏/单栏切换、拖窗），视口宽高在拖动期间会连续变化：
    // 1.2.3：拖动/缩放期间不逐帧重算歌词锚点，宽高稳定 150ms 后再一次性 scrollToCurrent。
    property bool resizing: false
    Timer {
        id: resizeSettle
        interval: 150
        repeat: false
        onTriggered: {
            root.resizing = false
            if (root.live && root.playerReady && root.followCurrent && !lines.dragging && !lines.flicking)
                root.scrollToCurrent()
        }
    }
    function deferResize() {
        if (!live && !playerReady)
            return
        root.resizing = true
        resizeSettle.restart()
    }
    onWidthChanged: root.deferResize()
    onHeightChanged: root.deferResize()
    onAlignPositionChanged: if (playerReady) { root.scrollRetry = 0; root.resizing = false; resizeSettle.stop(); Qt.callLater(root.scrollToCurrent) }
    onHidePassedLinesChanged: if (playerReady) { root.scrollRetry = 0; Qt.callLater(root.scrollToCurrent) }

    onLiveChanged: {
        if (live && playerReady) {
            renderTime = player.samplePosition()
            root.followCurrent = true
            Qt.callLater(root.scrollToCurrent)
        }
        if (!live) {
            root.lastTick = 0
        }
    }

    FrameAnimation {
        // 逐字高亮只需要“看得见的平滑”，30fps 与 60fps 肉眼几乎无差，
        // 但宿主侧取位置、QML 属性推送和整行重绘的次数直接减半。
        // 5.8.1：逐字高亮是对时间轴最敏感的一处，30fps 会让字块一格一格地跳，
        // 这里单独放宽到约 55fps；其余按行换色的动画仍由 Behavior 的 token 控制，不受影响。
        // 有共享采样时这条自己采样就停掉，避免和 PlayerSkin 重复调 samplePosition。
        running: root.live && root.playerReady && root.player.clock && root.player.clock.isAdvancing === true
            && root.liveMotion && root.sharedPosition < 0
        onTriggered: {
            const now = Date.now()
            if (now - root.lastTick < 18)
                return
            root.lastTick = now
            if (root.playerReady)
                root.renderTime = root.player.samplePosition()
        }
    }
    // 共享采样进来时仍走同一道 18ms 闸门：逐字高亮一秒最多刷 55 次，和自采样时一致。
    onSharedPositionChanged: {
        if (root.sharedPosition < 0 || !root.live || !root.playerReady)
            return
        const now = Date.now()
        if (now - root.lastTick < 18)
            return
        root.lastTick = now
        root.renderTime = root.sharedPosition
    }
    property real lastTick: 0

    ListView {
        id: lines
        anchors.fill: parent
        clip: true
        reuseItems: true
        cacheBuffer: Math.max(0, height)
        EchoViewPoolGuard {
            targetView: lines
        }
        // 失焦（点桌面/切窗口）只停采样与动画，不能把 model 置 null：否则列表销毁、count 归零误显示「暂无歌词」并丢失 contentY。
        model: root.playerReady ? root.player.lyrics : null
        // 尾部占位（与宿主原生 PlaybackLyricViewport 的 bottomMargin 同理）：
        // 没有它时 contentY 被钳在 contentHeight - height，唱到最后几句下方剩余歌词
        // 填不满锚点以下的空间，当前高亮行就被迫一路掉到视口最底部。
        // 留出「视口高 × (1 - alignPosition)」的空白后，末句也能停在锚点位置；
        // contentY 下限取 Flickable 的 originY（列表重排后 originY 可能非 0，写 0 会把首行推出视口）。
        footer: Item {
            width: 1
            height: Math.max(0, Math.round(lines.height * (1 - Math.max(0, Math.min(1, root.alignPosition)))))
        }
        // 行距跟着字号走：字号调大时行距同比放宽，调小也不会挤成一坨；
        // 再乘上设置里的行距百分比，用户自己决定"疏"还是"紧"。行高本身已经等于文字高度（没有多余留白），
        // 所以这里量的就是真实的“行与行之间的距离”，下限给 1px，压到底也不会粘在一起。
        // 行距以 100% 为基准（0.35 字），往上更陡：200% 约 1.45 字、40% 几乎贴在一起，
    // 让滑块从紧到松的变化肉眼明显；同时按字号缩放，字号调大行距一起变大。
    spacing: Math.round(Math.max(0.02, (0.35 + (root.lineGap - 100) * 0.011) * root.lineGapTighten) * root.baseFont.pixelSize)
        onOriginYChanged: root.schedulePlacementCheck()
        onContentHeightChanged: root.schedulePlacementCheck()
        onContentYChanged: root.schedulePlacementCheck()
        onMovementStarted: if (root.live) root.followCurrent = false
        onMovementEnded: root.resumeFollowIfNearCurrent()
        onFlickingChanged: {
            if (flicking)
                return
            if (root.followCurrent && root.playerReady)
                root.scrollToCurrent()
            else
                root.resumeFollowIfNearCurrent()
        }
        Accessible.name: qsTr("歌词")
        Behavior on contentY {
            enabled: root.liveMotion && !lines.dragging && !lines.flicking
            // 1.2.5 · S3 跟随宿主「弹簧动画」：开启时为弹簧手感的长尾缓收束（620ms OutCubic，无过冲）；
            // 关闭时为 240ms OutQuart 快出缓收。
            // 这里必须用时间曲线而不是 SpringAnimation：Behavior + SpringAnimation 直接驱动 Flickable.contentY
            // 会因 Qt 6 对 contentY 的边界钳制产生数值发散（实测 contentY 指数级增大，歌词整列被甩出视口而空白）。
            NumberAnimation {
                duration: root.springFollow ? 620 : 240
                easing.type: root.springFollow ? Easing.OutCubic : Easing.OutQuart
            }
        }

        delegate: Item {
            id: line
            required property int index
            required property string lineText
            required property real startMs
            required property real durationMs
            required property var words
            required property string translation
            required property string romanization
            // 宿主已经标好哪些行不是歌词（词：/曲：/制作名单），直接沿用它的判断，
            // 不再靠"前 13 行 + 冒号正则"猜。
            required property bool filtered

            width: ListView.view.width - (root.alignLeft ? 0 : 48)
            x: root.alignLeft ? 0 : 24
            readonly property string secondaryText: [root.player.lyricsInfo.romanization ? line.romanization : "", root.player.lyricsInfo.translation ? line.translation : ""].filter(s => s.length > 0).join("\n")
            // 主行字体：常规行用非当前行字重，当前行放大到 currentScale 倍并加粗（只取整像素，
            // 不做非整数缩放 —— 缩放会把笔画边缘重新采样成灰边）。
            readonly property int basePx: Math.round(root.baseFont.pixelSize)
            readonly property int currentPx: Math.round(basePx * root.currentScale)
            readonly property int nonCurrentWeight: Math.max(400, Math.min(700, baseWeight + root.unplayedWeightDelta))
            readonly property font nonCurrentFont: root.hmFont(basePx, nonCurrentWeight)
            // 固定行槽：严格按 LyricLine 的「折行数 × 当前行字号 × 1.2」预留（可用宽同样扣 2 倍当前字号 paintPadding），
            // 当前行与非当前行高度完全一致，切行不再把下面几行顶跳，长句折两行也不会压字。
            readonly property int rowSlotMainH: Math.round(Math.max(1, slotMeasure.lineCount) * currentPx * 1.2)
            // 曲目信息行（歌名 - 歌手 / 作词 / 作曲 / 编曲 / 制作人）不再单独缩小、单独调淡：
            // 它们跟歌词用同一套字号、字重、颜色和行距，整块看过去才是齐的。
            readonly property font lineFont: isCurrent ? currentFont : line.nonCurrentFont
            // 行高一律按「当前行字号」预留：每一行都不随当前状态变高变矮，
            // 换行时下面的歌词不会被顶得往上跳一下（那是之前最容易被看成“页面抖了一下”的地方）。
            // 行高只算“字真正占的高度”：LyricLine 的 implicitHeight 里含了一圈 paintPadding
            // （留给逐字高亮的光晕），按它排行距，行与行之间会凭空多出七八十像素的空白 —— 这就是
            // 之前行距怎么调都觉得空的原因。文字本身用 textHeight 量，再把控件往上挪 paintPadding，
            // 让字落在行顶，行距就变成了真实可调的间距。
            readonly property real textH: {
                const th = nativeLine.textHeight
                if (th && th > 0)
                    return th
                return Math.max(0, nativeLine.implicitHeight - 2 * nativeLine.paintPadding)
            }
            readonly property real mainHeight: textH
            readonly property bool passedHidden: root.hidePassedLines && root.playerReady && root.player.lyricsInfo.currentIndex > line.index
            // 间奏里，三点指示挂在「下一句歌词」这行的顶部，作为它的 header。
            readonly property bool showInterlude: root.interludeActive && !line.filtered && !line.passedHidden && line.index === root.interludeRowIndex
            readonly property real interludeHeight: showInterlude ? root.interludeRowHeight : 0
            visible: !line.filtered && !line.passedHidden
            // 宿目标成非歌词的行（词：/曲：/制作名单）仍然塌掉；「男：」「女：」「合：」这类
            // 对唱标签不再是隐藏行，按普通歌词行占一行、跟歌词一起滚。
            height: (line.filtered || line.passedHidden)
                ? 0
                : ((lineText.length === 0 && secondaryText.length === 0)
                    ? line.interludeHeight
                    : line.interludeHeight + (root.uniformRowSlot ? line.rowSlotMainH : Math.round(mainHeight)) + 4 + (secondary.visible ? Math.round(secondary.implicitHeight) + 5 : 0))
            // 性能：视口渐隐（edgeFade）在滚动时是逐帧变化的，所以它只做纯乘法、不带动画；
            // 真正需要过渡的“当前行/非当前行”明暗放到内层 lineBody 上，只在换行时触发一次。
            opacity: line.edgeFade
            // 5.8.1：当前行原来靠 scale 1.04 放大来强调，非整数缩放会让整行文字发虚（放大 4%
            // 再采样回去，笔画边缘永远对不齐像素栅格）。现在强调只靠字重（semibold）与颜色，
            // 文字始终落在整像素上，缩放那一档留给封面这种位图元素用。
            readonly property bool isCurrent: root.playerReady && root.player.lyricsInfo.currentIndex === line.index
            // 视口上下边缘渐隐：越靠近边界越淡，纯透明度计算，无贴图、无遮罩。
            readonly property real viewportY: line.y - lines.contentY
            readonly property bool canScrollUp: lines.contentY > lines.originY + 0.5
            readonly property bool canScrollDown: lines.contentY < lines.originY + lines.contentHeight - lines.height - 0.5
            readonly property real edgeFade:
                (canScrollUp ? root.smoothFade(viewportY / Math.max(1, root.edgeFadeTop)) : 1) *
                (canScrollDown ? root.smoothFade((lines.height - viewportY - line.height) / Math.max(1, root.edgeFadeBottom)) : 1)
            readonly property int baseWeight: {
                const w = Number(root.baseFont ? root.baseFont.weight : 500)
                return isFinite(w) && w > 0 ? w : 500
            }
            readonly property font currentFont: root.hmFont(currentPx, Math.min(700, baseWeight + 100))


            // 间奏三点：直接复用宿主播放页的 InterludeDots，点的大小、间距、明暗节奏与宿主完全一致。
            InterludeDots {
                id: interludeDots
                visible: line.showInterlude
                x: root.alignLeft ? 0 : Math.round((parent.width - interludeDots.width) / 2)
                y: root.baseFont.pixelSize * 0.4
                width: implicitWidth
                height: implicitHeight
                fontSize: root.baseFont.pixelSize
                pageHeight: root.height
                animation: interludeAnimation
                color: root.playedColor
                motionEnabled: root.liveMotion
            }

            Item {
                id: lineBody
                y: line.interludeHeight
                width: parent.width
                height: parent.height - line.interludeHeight
                opacity: line.isCurrent ? 1.0 : (root.unplayedOpacity >= 0 ? root.unplayedOpacity : Math.max(0.68, 1.0 - Math.abs(line.index - (root.lyricsInfo.currentIndex || 0)) * 0.07))
                Behavior on opacity { enabled: root.liveMotion; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }

            LyricLine {
                id: nativeLine
                width: parent.width
                x: 0
                // 控件自带一圈 paintPadding 的光晕留白，往上挪掉，字才真正落在行顶。
                y: -Math.round(nativeLine.paintPadding)
                height: implicitHeight
                alignment: root.alignLeft ? Qt.AlignLeft : Qt.AlignHCenter
                text: line.lineText
                words: line.words
                startMs: line.startMs
                durationMs: line.durationMs
                timeMs: root.renderTime
                current: line.isCurrent
                font: line.lineFont
                playedColor: root.playedColor
                unplayedColor: root.unplayedColor
                animateWords: root.liveMotion
                wrap: true
            }
            // 5.9.9：行首不再挂「男：」标签，标签按原词自己成行。
            Label {
                id: secondary
                // LyricLine 自己会按 paintPadding 内缩绘制，小字要跟主行同一条左基线，
                // 否则短拼音会比中文更靠左探出去一截。
                x: nativeLine.x + nativeLine.paintPadding
                y: (root.uniformRowSlot ? Math.round(line.rowSlotMainH) : Math.round(line.mainHeight)) + 3
                width: Math.max(0, parent.width - 2 * nativeLine.paintPadding)
                horizontalAlignment: root.alignLeft ? Text.AlignLeft : Text.AlignHCenter
                text: line.secondaryText
                visible: text.length > 0
                font: root.hmFont(Math.max(12, root.baseFont.pixelSize * .6), Theme.regularWeight)
                color: root.secondaryColor
                wrapMode: Text.Wrap
            }
            }
            Text {
                id: slotMeasure
                visible: false
                width: Math.max(1, nativeLine.width - 2 * line.currentPx)
                text: line.lineText
                font: line.currentFont
                wrapMode: Text.Wrap
            }
            TapHandler {
                cursorShape: Qt.PointingHandCursor
                // 5.8.3：原来要求 lyricsInfo.scrollable 为真才允许跳转，暂停时这个值是 false，
                // 于是“点一句歌词想跳过去”在暂停状态下毫无反应。seek 本身在暂停时也有效，直接放开。
                onTapped: {
                    if (!root.playerReady)
                        return
                    root.followCurrent = true
                    root.page.command("seek", { value: line.startMs, revision: root.player.revision })
                    Qt.callLater(root.scrollToCurrent)
                }
            }
        }
    }

    EchoSoftButton {
        visible: !root.followCurrent
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        text: qsTr("返回当前行")
        Accessible.name: qsTr("返回当前播放的歌词行")
        onClicked: {
            root.followCurrent = true
            root.scrollToCurrent()
        }
    }

    Label {
        anchors.centerIn: parent
        visible: !root.playerReady || lines.count === 0
        text: qsTr("暂无歌词")
        color: root.unplayedColor
        font: root.hmFont(15, Theme.regularWeight)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
}


