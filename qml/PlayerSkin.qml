pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Theme
import EchoMusic.Controls
import EchoMusic.Playback
import "HmOp.js" as HmOp

Item {
    id: root

    // 动效时长统一走 token，见 HmMotion.qml。
    HmMotion { id: motion }
    // 悬停/按下墨色，见 HmInk.qml。
    HmInk { id: ink }
    // 1.2.2：浮层、圆角与文字层级统一走 HmStyle。
    HmStyle { id: style }

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    // spacing 可选（像素字距），不传就保持默认字距。
    function hmFont(pixelSize, weight, spacing) {
        // 1.2.2：宿主界面缩放（>100%）把整页压缩后再放大显示，字号也按缩放比回除，
        // 否则固定字号会被整体放大 1.5 倍，与已经等比缩回的版面（封面、间距）不匹配。
        const size = root.hostScale > 1.001 ? pixelSize / root.hostScale : pixelSize
        const face = Qt.font({ family: root.resolvedFontFamily, pixelSize: size, weight: weight })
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
    // 宿主「界面缩放」大于 100% 时，会先把整页按比例缩放再塞进窗口：组件拿到的 width/height
    // 已经被除以缩放比（150% 下 1500×975 的窗口里我们只看到 800×520），按像素阈值判断会把
    // 大窗口误判成窄窗，于是歌词整列被隐藏、播控撑出封面列。这里用「窗口逻辑尺寸 / 页面尺寸」
    // 反推缩放比，把阈值换算回真实视觉尺寸再判断，布局与缩放比例无关。
    readonly property real hostScale: {
        var win = Window.window
        if (!win || !win.width || width <= 1) return 1
        var ratio = win.width / width
        return ratio > 1.02 ? Math.min(2.2, ratio) : 1
    }
    // 播放页固定为深色底：内部组件统一使用固定深色底，不再依赖未定义的 root.dark。
    readonly property bool dark: true
    readonly property bool wide: width * hostScale >= 860 && height * hostScale >= 560
    readonly property real lyricScale: (typeof values.lyricScale === "number" ? values.lyricScale : 120) / 100
    readonly property int lyricWeight: Math.max(300, Math.min(700, Math.round(Number(typeof values.lyricWeight === "number" ? values.lyricWeight : 500) / 100) * 100))
    readonly property real lyricLetterSpacing: Math.max(-1, Math.min(3, typeof values.lyricLetterSpacing === "number" ? values.lyricLetterSpacing : 0))
    // 1.2.3 · appearance.fonts：播放页与歌词字族可由外观中心选择，空值沿用 HarmonyOS Sans SC，
    // "__system__" 跟随宿主默认；只改字族，不改宿主字体目录与其它页面的字体偏好。
    readonly property string uiFontFamily: typeof values.uiFontFamily === "string" ? values.uiFontFamily : ""
    readonly property string resolvedFontFamily: {
        const fam = root.uiFontFamily
        if (fam === "__system__") {
            const appFont = Qt.application && Qt.application.font ? Qt.application.font : null
            return appFont && appFont.family ? appFont.family : "HarmonyOS Sans SC"
        }
        return fam.length > 0 ? fam : "HarmonyOS Sans SC"
    }

    // 滚轮手势：华为平板上「滚封面切歌、滚进度条微调」是肌肉记忆；默认开，可在「播放页与歌词」页单独关闭。
    // 键盘播放控制统一交给宿主「设置 → 快捷键」，插件不再自建第二套快捷键或拦截按键。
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
    readonly property bool coverReady: coverA.status === Image.Ready || coverB.status === Image.Ready || dynamicCover.ready
    property bool coverOnB: false
    property string pendingCover: ""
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
        // 1.2.4：共享时钟是进度条与歌词的数据源，不受「减少动效」影响，关闭动效也照常走时；
        // 省电档把采样降到约 30Hz；后台、最小化或离开播放页时停止。
        running: root.sceneActive && root.advancing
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
    // 同一张封面换歌（或只更新歌名/歌手）也要触发一次标题入场动画，不再只靠封面变更触发。
    readonly property string trackKey: root.title + "|" + root.artist + "|" + root.album
    readonly property var snapshot: playerReady && player.snapshot && typeof player.snapshot === "object" ? player.snapshot : ({})

    readonly property string quality: root.snapshot.effectiveQuality || root.snapshot.quality || ""
    readonly property var qualityTags: ({
        "standard": "SD", "higher": "HQ", "flac": "SQ", "hi_res": "HR",
        "viper_tape": "VPT", "viper_clear": "VPC", "viper_atmos": "VPA", "cloud": "CLD"
    })
    readonly property real playerVolume: playerReady && typeof player.volume === "number" ? Math.max(0, Math.min(150, player.volume)) : 80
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
    // 音质浮层与音量面板同源：直接取宿主浮层色板，随浅色/深色外观自动切换。
    readonly property ThemeColors qualityColors: Theme.floating
    // —— 播放中的呼吸/漂浮动效（统一受「播放呼吸光晕」开关、性能档位与减少动态偏好控制）——
    readonly property bool motionOn: !Theme.store || Theme.store.motionEnabled !== false
    readonly property string performanceMode: {
        const v = String(root.values.performanceMode || "auto")
        return (v === "smooth" || v === "saver") ? v : "auto"
    }
    // 窗口最小化或被其他应用盖住时暂停采样与非必要动画，回来后再无缝续上。
    readonly property bool windowActive: typeof Qt !== "undefined" && Qt.application ? Qt.application.active !== false : true
    // 宿主保留已离开的页面实例时，page.active 为 false：此时隐藏的离屏层与动态封面也应停掉。
    readonly property bool pageActive: root.page !== null && root.page !== undefined && root.page.active === true
    readonly property bool renderActive: root.visible && root.pageActive
    readonly property bool sceneActive: root.renderActive && root.windowActive
    readonly property bool saverMode: root.performanceMode === "saver"
    // smooth（流畅优先）关闭封面 3D 倾斜/按压与指针视差，保留动态封面与基本过渡；saver 关闭动态封面与重动效。
    readonly property bool smoothMode: root.performanceMode === "smooth"
    // 1.2.2 特别版：封面物理交互（倾斜 / 按压 / 指针扫光）。
    // 1.2.3：专辑墙与液态玻璃背景已整体移除，播放页底色由「专辑哑光变色」或纯深色底承担。
    readonly property bool coverTiltOn: root.values.coverTilt !== false
    readonly property bool matteTintOn: root.values.matteTint !== false
    // 1.2.4 · 封面副色点缀（实验版 E9 验证后择优并入正式版，默认关闭）：
    // 从封面上离平均色最远的那格取一个副色，只点缀「进度条滑块光晕」与「收藏心」，
    // 页签选中态、已播进度条仍是华为红；开关关着时与上一版观感完全一致。
    readonly property bool coverAccentOn: root.values.coverAccentOn === true
    property color coverAccentRaw: "#f04438"
    readonly property color coverAccent: {
        const c = root.coverAccentRaw
        const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
        if (root.dark) {
            const sat = 0.85
            const k = lum > 0.02 ? Math.min(2.6, 0.50 / lum) : 1
            const r2 = (lum + (c.r - lum) * sat) * k
            const g2 = (lum + (c.g - lum) * sat) * k
            const b2 = (lum + (c.b - lum) * sat) * k
            return Qt.rgba(Math.min(1, Math.max(0, r2)), Math.min(1, Math.max(0, g2)), Math.min(1, Math.max(0, b2)), 1)
        }
        const k2 = lum > 0.02 ? Math.min(1.8, 0.42 / lum) : 1
        return Qt.rgba(Math.min(1, c.r * k2), Math.min(1, c.g * k2), Math.min(1, c.b * k2), 1)
    }
    // 1.2.4 视觉修订 · 哑光色雾背景（播放页）：
    // 封面 4×4 网格取色 → 主色 60% / 次色 30% / 底色 10% 叠渐变 → 深色压黑蒙层、浅色高明度低饱和
    // → 上下各 22% 收黑（浅色收白）。全程只用 Canvas 取色 + Gradient，无 ShaderEffect、无 layer 实时模糊。
    // 参数（1.2.4 定稿口径，对华为原生「有色相、无细节、不发光」的雾）：
    //   深色：饱和度 0.80、亮度上限 0.48、与 #141013 混入 22%、黑蒙层 40%、上下收黑 55% / 70%
    //   浅色：饱和度 0.40、向白混合 72%、白蒙层 55%、上下收白 40% / 55%
    // 取色未回来前用中性底、不用品牌红：网络封面慢时不会先闪一片亮红。
    property color fogMainA: root.dark ? "#17151a" : "#efece9"
    property color fogSubA: root.dark ? "#211d21" : "#e2dcd6"
    property color fogBaseA: root.dark ? "#141013" : "#f7f5f3"
    property color fogMainB: root.dark ? "#17151a" : "#efece9"
    property color fogSubB: root.dark ? "#211d21" : "#e2dcd6"
    property color fogBaseB: root.dark ? "#141013" : "#f7f5f3"
    readonly property real fogSatDark: 0.80
    readonly property real fogLumCapDark: 0.48
    readonly property real fogDarkMix: 0.22
    readonly property real fogVeilDark: 0.40
    readonly property real fogSatLight: 0.40
    readonly property real fogWhiteMixLight: 0.72
    readonly property real fogVeilLight: 0.55
    function fogClamp(v) { return Math.max(0, Math.min(255, v)) }
    function fogTone(r, g, b, dark) {
        const lum = 0.299 * r + 0.587 * g + 0.114 * b
        if (dark) {
            const sat = root.fogSatDark
            let rr = lum + (r - lum) * sat
            let gg = lum + (g - lum) * sat
            let bb = lum + (b - lum) * sat
            const cap = root.fogLumCapDark * 255
            if (lum > cap) {
                const k = cap / Math.max(1, lum)
                rr *= k; gg *= k; bb *= k
            }
            // 再按 fogDarkMix 混入深底 #141013，把亮斑压成哑光色
            const mixD = root.fogDarkMix
            rr = rr * (1 - mixD) + 20 * mixD
            gg = gg * (1 - mixD) + 19 * mixD
            bb = bb * (1 - mixD) + 20 * mixD
            return Qt.rgba(root.fogClamp(rr) / 255, root.fogClamp(gg) / 255, root.fogClamp(bb) / 255, 1)
        }
        const sat = root.fogSatLight
        let rr = lum + (r - lum) * sat
        let gg = lum + (g - lum) * sat
        let bb = lum + (b - lum) * sat
        const mix = root.fogWhiteMixLight
        rr = rr * (1 - mix) + 250 * mix
        gg = gg * (1 - mix) + 248 * mix
        bb = bb * (1 - mix) + 249 * mix
        return Qt.rgba(root.fogClamp(rr) / 255, root.fogClamp(gg) / 255, root.fogClamp(bb) / 255, 1)
    }
    // 1.2.4 性能收口：省电 / 减少动效时色雾不做 520ms 交叉淡化，取色结果直接落位；
    // 页面失活或关闭专辑哑光变色时不再请求 Canvas 重新取色，回到前台后再补采一次。
    function commitFogColors() {
        root.fogMainA = root.fogMainB
        root.fogSubA = root.fogSubB
        root.fogBaseA = root.fogBaseB
    }
    function requestFogSample() {
        if (root.cover && root.matteTintOn && root.sceneActive)
            coverSampler.requestPaint()
    }
    // 4×4 网格 16 格取色：平均色作主色，离平均色最远的一格作次色（对比最强的那块），底色取主色压暗一档。
    function applyFogSample(data) {
        let n = 0
        let sr = 0, sg = 0, sb = 0
        const cells = []
        for (let i = 0; i + 3 < data.length; i += 4) {
            if (data[i + 3] < 160) continue
            const c = { r: data[i], g: data[i + 1], b: data[i + 2] }
            cells.push(c)
            sr += c.r; sg += c.g; sb += c.b; n += 1
        }
        if (n === 0) return
        const ar = sr / n, ag = sg / n, ab = sb / n
        let far = cells[0]
        let farD = -1
        for (let j = 0; j < cells.length; j++) {
            const c = cells[j]
            const d = (c.r - ar) * (c.r - ar) + (c.g - ag) * (c.g - ag) + (c.b - ab) * (c.b - ab)
            if (d > farD) { farD = d; far = c }
        }
        root.fogMainB = root.fogTone(ar, ag, ab, root.dark)
        root.fogSubB = root.fogTone(far.r, far.g, far.b, root.dark)
        // 同一格裸色留给「封面副色点缀」当点缀色源（不走雾的哑光曲线，否则提不亮）。
        root.coverAccentRaw = Qt.rgba(far.r / 255, far.g / 255, far.b / 255, 1)
        if (root.dark)
            // 1.2.4 修订：底色与主色同值（原来取封面 30%，深色下接近纯黑，是播放页底部发黑的主因）。
            root.fogBaseB = root.fogTone(ar, ag, ab, true)
        else
            root.fogBaseB = root.fogTone(ar * 0.9 + 20, ag * 0.9 + 20, ab * 0.9 + 20, false)
        if (!root.motionOn || root.saverMode) {
            if (fogSwap.running)
                fogSwap.stop()
            root.commitFogColors()
            fogLayerB.opacity = 0
        } else if (!fogSwap.running) {
            fogSwap.restart()
        }
    }
    // 1.2.2：封面聚焦态（全屏放大封面，适合只盯着封面听歌）。
    property bool coverFocus: false
    function setCoverFocus(on) {
        const next = on === true
        if (next) {
            root.volumePanelOpen = false
            root.queuePanelOpen = false
            root.qualityOpen = false
        }
        root.coverFocus = next
        if (!next) root.focusKeyboard()
    }
    // 播放页指针视差（歌词）跟随系统动效与性能档位，不再受已移除的「沉浸光感」开关牵制。
    readonly property bool lightSceneOn: root.motionOn && !root.saverMode && !root.smoothMode
        && root.hasTrack && root.sceneActive
    // 1.2.3 · GPU 光场：从宿主 PlaybackSnapshot.coverColor 取封面主色，和华为红混成流光双主色。
    // 兼容 #RRGGBB / #AARRGGBB 两种 Qt 颜色字符串；解析失败就退回华为红，不阻塞背景。
    function hmParseColor(value, fallback) {
        const s = String(value || "")
        if (s.length === 9 && s.charAt(0) === "#") {
            return { r: parseInt(s.substr(3, 2), 16) / 255, g: parseInt(s.substr(5, 2), 16) / 255, b: parseInt(s.substr(7, 2), 16) / 255 }
        }
        if (s.length === 7 && s.charAt(0) === "#") {
            return { r: parseInt(s.substr(1, 2), 16) / 255, g: parseInt(s.substr(3, 2), 16) / 255, b: parseInt(s.substr(5, 2), 16) / 255 }
        }
        return fallback
    }
    readonly property color flowCoverColor: {
        void root.cover
        const raw = root.snapshot ? root.snapshot.coverColor : ""
        const parsed = root.hmParseColor(raw, null)
        // 封面近黑/近白时取色没有意义，退回华为红，流光才不会变成灰带或惨白。
        if (!parsed) return "#f04438"
        const lum = 0.299 * parsed.r + 0.587 * parsed.g + 0.114 * parsed.b
        if (lum < 0.06 || lum > 0.94) return "#f04438"
        return Qt.rgba(parsed.r, parsed.g, parsed.b, 1)
    }
    // 1.2.3 · 华为音乐式封面氛围色：播放页底色/流光/顶部柔光由当前封面主色驱动，
    // 封面缺失、近黑/近白时回退华为红；普通界面与播控仍保持华为红主题。
    function hmSceneShade(accentMix, alpha) {
        const c = root.flowCoverColor
        const t = Math.max(0, Math.min(1, accentMix))
        const dr = 0.070, dg = 0.064, db = 0.084
        return Qt.rgba(dr + (c.r - dr) * t, dg + (c.g - dg) * t, db + (c.b - db) * t, alpha)
    }
    // 1.2.3：专辑墙已移除，底色直接使用当前专辑主色生成的哑光三段渐变。
    readonly property color sceneBaseTop: root.hmSceneShade(0.50, 1)
    readonly property color sceneBaseMid: root.hmSceneShade(0.34, 1)
    readonly property color sceneBaseBottom: root.hmSceneShade(0.18, 1)
    // 全局指针：全页只维护一份归一化坐标，供当前歌词玻璃高光与进度点光晕使用。
    property real pointerNX: 0
    property real pointerNY: 0
    Behavior on pointerNX { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
    Behavior on pointerNY { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
    function updateScenePointer(px, py) {
        if (!root.lightSceneOn || root.width <= 0 || root.height <= 0) return
        root.pointerNX = Math.max(-1, Math.min(1, (px / root.width) * 2 - 1))
        root.pointerNY = Math.max(-1, Math.min(1, (py / root.height) * 2 - 1))
    }
    function resetScenePointer() {
        root.pointerNX = 0
        root.pointerNY = 0
    }
    onLightSceneOnChanged: if (!root.lightSceneOn) root.resetScenePointer()
    onWindowActiveChanged: {
        if (!root.windowActive) root.resetScenePointer()
    }
    readonly property bool coverPhysicsOn: root.coverTiltOn && root.motionOn && !root.saverMode && !root.smoothMode && root.hasTrack
        && root.sceneActive
    property bool coverHovered: false
    property bool coverPressed: false
    property real coverPointerX: 0
    property real coverPointerY: 0
    property real coverTiltStrength: 0
    property real coverHoverAmount: 0
    property real coverPressAmount: 0
    // 封面跟手用更绵的 180ms 缓出：指针快速掠过时不会一格一格地抖，停住后倾斜缓缓收稳。
    Behavior on coverPointerX { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
    Behavior on coverPointerY { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
    Behavior on coverTiltStrength { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
    Behavior on coverHoverAmount { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
    Behavior on coverPressAmount { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
    readonly property real coverTiltTarget: root.coverPhysicsOn && root.coverHovered ? (root.coverPressed ? 13.0 : 8.0) : 0
    readonly property real coverHoverTarget: root.coverPhysicsOn && root.coverHovered ? 1 : 0
    readonly property real coverPressTarget: root.coverPhysicsOn && root.coverHovered && root.coverPressed ? 1 : 0
    onCoverTiltTargetChanged: root.coverTiltStrength = root.coverTiltTarget
    onCoverHoverTargetChanged: root.coverHoverAmount = root.coverHoverTarget
    onCoverPressTargetChanged: root.coverPressAmount = root.coverPressTarget
    onCoverPhysicsOnChanged: {
        if (!root.coverPhysicsOn) {
            root.coverHovered = false
            root.coverPressed = false
            root.coverPointerX = 0
            root.coverPointerY = 0
            root.coverTiltStrength = 0
            root.coverHoverAmount = 0
            root.coverPressAmount = 0
        }
    }
    function updateCoverPointer(px, py, down) {
        if (!root.coverPhysicsOn || !coverFrame || coverFrame.width <= 0 || coverFrame.height <= 0) return
        const nx = Math.max(-1, Math.min(1, (px / coverFrame.width) * 2 - 1))
        const ny = Math.max(-1, Math.min(1, (py / coverFrame.height) * 2 - 1))
        root.coverHovered = true
        root.coverPointerX = nx
        root.coverPointerY = ny
        root.coverPressed = down === true
    }
    function resetCoverPointer() {
        root.coverHovered = false
        root.coverPressed = false
        root.coverPointerX = 0
        root.coverPointerY = 0
        root.coverTiltStrength = 0
        root.coverHoverAmount = 0
        root.coverPressAmount = 0
    }
    property bool volumePanelOpen: false
    property bool queuePanelOpen: false

    function openVolumePanel() {
        root.queuePanelOpen = false
        root.qualityOpen = false
        root.coverFocus = false
        root.volumePanelOpen = true
        root.focusKeyboard()
    }
    // 1.2.4 · 浮层状态互斥：音质、音量、队列与封面聚焦同一时刻只保留一个，
    // 避免音质气泡叠在下层，或 Esc 退出顺序错乱。
    function setQualityOpen(on) {
        const next = on === true
        if (next) {
            root.volumePanelOpen = false
            root.queuePanelOpen = false
            root.coverFocus = false
        }
        root.qualityOpen = next
        if (!next) root.focusKeyboard()
    }
    // 队列走宿主原生 PlaybackQueueDrawer（队列切换、定位当前、添加、清空等更完整）；
    // 点击后隔一拍再派发 queue 命令，避免本次鼠标事件在原生抽屉刚弹出时把它立刻收掉；
    // 仅当宿主不支持 queue 命令时回退插件自绘队列。
    Timer {
        id: queueCommandTimer
        interval: 140
        repeat: false
        onTriggered: root.dispatchQueueCommand()
    }
    function dispatchQueueCommand() {
        if (root.page && typeof root.page.command === "function") {
            try {
                const op = root.page.command("queue", {})
                // EchoPluginOperation: Pending=0/Running=1/Succeeded=2 表示宿主已受理并打开原生队列；
                // Failed=3/Canceled=4 或没有返回状态时才回退插件自绘队列。
                const state = op && typeof op.state === "number" ? Number(op.state) : -1
                if (state >= 0 && state < 3) {
                    root.queuePanelOpen = false
                    return
                }
            } catch (error) {}
        }
        root.queuePanelOpen = true
    }
    function openQueuePanel() {
        root.volumePanelOpen = false
        root.qualityOpen = false
        root.coverFocus = false
        root.queuePanelOpen = false
        queueCommandTimer.restart()
    }
    // 面板/搜索框用完后把键盘焦点还给播放页，避免焦点留在已收起的控件里；Esc 只负责关闭插件自己的浮层。
    function focusKeyboard() {
        if (keyCatcher)
            keyCatcher.forceActiveFocus()
    }
    function openMoreVolumeSettings(section) {
        root.volumePanelOpen = false
        root.queuePanelOpen = false
        root.focusKeyboard()
        const nav = root.plugin && root.plugin.ui ? root.plugin.ui.navigation : null
        if (!nav || typeof nav.navigate !== "function") return false
        // 宿主设置路由的页面参数支持随版本变化：先带上目标分区；若宿主拒绝该参数，自动退回普通设置入口，至少保证能打开偏好设置。
        const go = function (request, canFallback) {
            try {
                const op = nav.navigate(request)
                if (!op) return canFallback ? go({ name: "settings" }, false) : false
                let settled = false
                const finish = function () {
                    if (settled) return
                    settled = true
                    if (Number(op.state) === EchoPluginOperation.Succeeded) {
                        root.armReturn()
                        root.closePlayback()
                    } else if (canFallback) {
                        go({ name: "settings" }, false)
                    }
                }
                if (typeof op.state === "number" && op.state >= 2) {
                    finish()
                    return Number(op.state) === EchoPluginOperation.Succeeded || canFallback
                }
                if (op.completed && typeof op.completed.connect === "function")
                    op.completed.connect(finish)
                else if (!op.completed)
                    finish()
                return true
            } catch (error) {
                return canFallback ? go({ name: "settings" }, false) : false
            }
        }
        const request = section && String(section).length
            ? { name: "settings", query: { section: String(section) } }
            : { name: "settings" }
        return go(request, !!(section && String(section).length))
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
    // 操作结算统一走 HmOp.settle（0/1 为进行中，>=2 已结束；只结算一次并断开信号）。
    function settleOperation(op, fn) {
        HmOp.settle(op, function () { fn() })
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
        root.syncHostLyricFont()
    }
    Component.onDestruction: {
        if (root.lyricLookLease && typeof root.lyricLookLease.dispose === "function") {
            try { root.lyricLookLease.dispose() } catch (error) {}
        }
        root.lyricLookLease = null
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
    // 1.2.4 歌词字色：默认跟随宿主（回到视觉定稿口径，歌词不再固定主题红）。
    //   取值优先级：开了「跟随封面取色」→ 跟随封面；否则用宿主里显式改过的字色；
    //   宿主仍是默认值时已播用白、未唱降到 68%（深色 #adffffff / 浅色 #8c211d20）。
    //   方案 A 的「红只做状态」仍成立：红留在图标激活、页签选中、设置状态处，歌词不参与。
    readonly property bool lyricFollowCoverColor: root.lyricLook !== null && root.lyricLook !== undefined
        && (root.lyricLook.useCoverColor === true || root.lyricLook.followCoverColor === true)
    readonly property bool lyricUnplayedFollowCover: root.lyricLook !== null && root.lyricLook !== undefined
        && (root.lyricLook.unplayedUseCoverColor === true || root.lyricLook.unplayedFollowCoverColor === true)
    // 宿主里「显式改过」的歌词字色要用宿主的，否则外观中心那两个字色设置会空转；
    // 仍是宿主默认值（已播=白 #ffffff / 未播=20% 白 #33ffffff）时走本皮肤的兜底色。
    function lyricCustomColor(keys, defaultHex) {
        const look = root.lyricLook || {}
        for (let i = 0; i < keys.length; ++i) {
            const v = look[keys[i]]
            if (typeof v !== "string" || v.length === 0) continue
            let same = false
            try { same = Qt.colorEqual(v, defaultHex) } catch (error) { same = String(v).toLowerCase() === defaultHex }
            if (!same) return v
        }
        return ""
    }
    readonly property string lyricPlayedCustom: root.lyricCustomColor(["textColor", "playedColor"], "#ffffff")
    readonly property string lyricUnplayedCustom: root.lyricCustomColor(["unplayedTextColor", "unplayedColor"], "#33ffffff")
    readonly property color lyricPlayedColor: root.lyricFollowCoverColor
        ? root.lyricAccent
        : (root.lyricPlayedCustom.length > 0 ? root.lyricPlayedCustom : (root.dark ? "#ffffff" : "#211d1e"))
    readonly property color lyricUnplayedColor: root.lyricUnplayedFollowCover
        ? root.lyricAccent
        : (root.lyricUnplayedCustom.length > 0 ? root.lyricUnplayedCustom : (root.dark ? "#adffffff" : "#8c211d20"))
    // 歌词位置（当前行在视口高度上的停靠比例，0~1）与「隐藏已播放」直接读宿主歌词设置，
    // 和宿主皮肤设置的「歌词位置 / 隐藏已播放」是同一份值（lyrics 域）。
    readonly property real lyricAlign: (root.lyricLook && typeof root.lyricLook.alignPosition === "number") ? Math.max(0, Math.min(1, root.lyricLook.alignPosition)) : 0.30
    readonly property bool lyricHidePassed: root.lyricLook && root.lyricLook.hidePassedLines === true
    // 宿主「歌词吸附」开关（0.1.15 设置的 lyrics 域只读字段）。首次读到之前按关闭处理，保持原始进度。
    readonly property bool lyricSnap: root.lyricLook && root.lyricLook.snapToLyric === true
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
            // 歌词墨色与「歌词吸附」开关共用这一份 lyrics 域；吸附开关不写缓存，首次读到前保持原始进度。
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

    // —— 宿主歌词字号锚定（1.2.2）——
    // 宿主原生播放页的歌词字号取自 lyrics 域的 fontScale（0.7–1.4），而宿主设置界面里没有这个入口；
    // 本皮肤的字号是私有的 lyricScale（默认 120）。两处不同源时，切回宿主原生播放页字号会跳，
    // 所以进播放页时把宿主那份对齐一次。行距宿主没有对应字段，只存在本皮肤里。
    function syncHostLyricFont(percent) {
        const raw = typeof percent === "number" ? percent : root.values.lyricScale
        const want = Math.max(0.7, Math.min(1.4, (typeof raw === "number" ? raw : 120) / 100))
        try {
            const op = root.plugin.settings.read("lyrics")
            if (!op) return
            root.settleOperation(op, function () {
                const result = op.result && typeof op.result === "object" ? op.result : null
                const current = result && typeof result.fontScale === "number" ? result.fontScale : null
                if (current !== null && Math.abs(current - want) < 0.011) return
                try { root.plugin.settings.update("lyrics", { "fontScale": want }) } catch (error) {}
            })
        } catch (error) {}
    }

    function armReturn() {
        // 1.2.3 · 返回导航收口：用官方 ui.state 记录来源路由，常驻播放条通过 ui.navigation.observe 检测回到该路由后重新打开播放页。
        try {
            if (!root.plugin || !root.plugin.ui || typeof root.plugin.ui.setState !== "function") return;
            root.plugin.ui.setState({
                "huawei.returnRoute": root.baseRoute || "home",
                "huawei.returnAt": Date.now()
            });
        } catch (error) {}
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

    // 插件提示统一出口：宿主 toast 缺失时静默降级，不让提示本身再抛错。
    function notifyUser(text, kind) {
        const toast = root.plugin && root.plugin.toast ? root.plugin.toast : null
        if (!toast) return;
        const fn = kind === "warn" ? toast.warning : (kind === "success" ? toast.success : toast.info)
        if (typeof fn !== "function") return;
        try { fn(String(text)) } catch (error) {}
    }
    // 用户点下去的动作不能静默失败：命令通道缺失、被宿主拒收或抛错时都给一句提示，
    // 否则「收藏」「音质切换」这类没有强视觉反馈的动作会像没点一样。
    function runCommand(action, args) {
        if (!root.page || typeof root.page.command !== "function") {
            console.warn("[huawei-music] 页面命令通道不可用：", action);
            root.notifyUser(qsTr("宿主暂时不接受这个操作，请稍后再试"), "warn");
            return false;
        }
        try {
            const ok = root.page.command(action, args || {});
            if (ok === false) {
                console.warn("[huawei-music] 页面命令被拒收：", action);
                root.notifyUser(qsTr("宿主拒绝了这次操作"), "warn");
                return false;
            }
            return true;
        } catch (error) {
            console.warn("[huawei-music] 页面命令失败：", action, error && error.message ? error.message : error);
            root.notifyUser(qsTr("操作没有完成，请重试"), "warn");
            return false;
        }
    }
    function toggleFavorite() {
        if (!root.hasTrack) return;
        const previous = root.favoriteLocal;
        if (!root.favoriteFromHost) root.favoriteLocal = !root.favoriteLocal;
        // 本地兜底状态在命令失败时回滚，避免收藏图标亮着但宿主其实没记住。
        if (!root.runCommand("favorite", { revision: root.playerReady ? root.player.revision : "" }) && !root.favoriteFromHost)
            root.favoriteLocal = previous;
    }
    function popFavorite() {
        favoriteWrap.scale = 1.16;
        Qt.callLater(function () { favoriteWrap.scale = 1; });
    }
    onFavoriteOnChanged: if (root.visible) root.popFavorite()

    // 换曲入场：歌名上浮 8、歌手 6，和封面淡入同一条 240ms 时长、同一个缓动，
    // 三件事一起起步，看起来是"整张卡换了一张"，而不是各动各的。
    function playTrackIntro() {
        if (!root.motionOn) {
            titleLabel.opacity = 1
            artistLabel.opacity = 1
            titleShift.y = 0
            artistShift.y = 0
            return
        }
        trackIntro.restart()
    }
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
    }
    onTrackKeyChanged: if (root.visible && root.hasTrack) root.playTrackIntro()
    function cycleSpeed() {
        if (!root.playerReady || typeof root.player.setSpeed !== "function") return;
        let index = 0;
        for (let i = 0; i < root.speedOptions.length; ++i) {
            if (Math.abs(root.speedOptions[i] - root.speedValue) < 0.03) { index = i; break; }
        }
        const next = root.speedOptions[(index + 1) % root.speedOptions.length];
        try { root.player.setSpeed(next) } catch (error) {
            console.warn("[huawei-music] 倍速暂不可用：", error && error.message ? error.message : error);
            root.notifyUser(qsTr("倍速切换失败，请重试"), "warn");
        }
    }
    function applyQuality(value) {
        root.runCommand("quality", { value: value });
        root.qualityOpen = false;
    }
    clip: false

    // 全局指针：全页只维护一份归一化坐标，供当前歌词玻璃高光与进度点光晕使用。
    HoverHandler {
        id: sceneHover
        enabled: root.lightSceneOn
        acceptedDevices: PointerDevice.Mouse
        onHoveredChanged: {
            if (hovered) root.updateScenePointer(point.position.x, point.position.y)
            else root.resetScenePointer()
        }
        onPointChanged: if (hovered) root.updateScenePointer(point.position.x, point.position.y)
    }

    // 切歌交叉淡入 520ms：新色在 B 层淡入，落定后写回 A 层，B 层复位
    SequentialAnimation {
        id: fogSwap
        NumberAnimation { target: fogLayerB; property: "opacity"; to: 1; duration: 520; easing.type: Easing.InOutQuad }
        ScriptAction {
            script: {
                root.commitFogColors()
                fogLayerB.opacity = 0
            }
        }
    }
    // 背景：当前封面主色驱动深色渐层 + 低分辨率封面柔焦氛围，切歌时颜色平滑过渡。
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.sceneBaseTop
                Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.page; easing.type: Easing.OutCubic } }
            }
            GradientStop {
                position: 0.45
                color: root.sceneBaseMid
                Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.page; easing.type: Easing.OutCubic } }
            }
            GradientStop {
                position: 1
                color: root.sceneBaseBottom
                Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.page; easing.type: Easing.OutCubic } }
            }
        }
    }
    // 1.2.3 纯净播放页 · 专辑哑光变色：只保留「跟随封面颜色的低饱和哑光底」，
    // 不铺可辨认的全图、不叠流光/氛围灯。极低分辨率封面直接放大成柔和色块，
    // 不跑实时模糊，得到一整片跟随封面的哑光色，和华为音乐播放页的背景逻辑一致；没有封面或关闭开关时回退为哑光深灰底。
    Item {
        id: fogBackdrop
        anchors.fill: parent
        clip: true
        visible: root.cover && root.matteTintOn
        opacity: root.cover && root.matteTintOn ? 1 : 0
        Behavior on opacity { enabled: root.motionOn && !root.saverMode; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }

        // 色雾 A：当前底色（主 60 / 次 30 / 底 10）
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.fogMainA }
                GradientStop { position: 0.30; color: root.fogMainA }
                GradientStop { position: 0.62; color: root.fogSubA }
                GradientStop { position: 1.0; color: root.fogBaseA }
            }
        }
        // 色雾 B：切歌时新色从上层 520ms 淡入，落定后写回 A 再复位
        Rectangle {
            id: fogLayerB
            anchors.fill: parent
            opacity: 0
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.fogMainB }
                GradientStop { position: 0.30; color: root.fogMainB }
                GradientStop { position: 0.62; color: root.fogSubB }
                GradientStop { position: 1.0; color: root.fogBaseB }
            }
        }
        // 蒙层：深色 fogVeilDark（40% 黑）/ 浅色 fogVeilLight（55% 白），把整片压成哑光
        Rectangle {
            anchors.fill: parent
            color: root.dark ? Qt.rgba(0, 0, 0, root.fogVeilDark) : Qt.rgba(1, 1, 1, root.fogVeilLight)
        }
        // 1.2.4 修订：只保留顶部收黑接状态栏，底部压深归零（原来 70% 黑，下沿是一片黑）；
        // 深色雾自身铺到窗口下沿，不再叠人为压暗。
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.dark ? "#8c000000" : "#66ffffff" }
                GradientStop { position: 0.26; color: "#00000000" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }
        // 4×4 网格取色：不占布局，只负责给上面的三层配色
        Canvas {
            id: coverSampler
            width: 4
            height: 4
            visible: false
            onPaint: {
                if (!root.cover || !root.matteTintOn) return
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.drawImage(root.cover, 0, 0, width, height)
                var data = null
                try { data = ctx.getImageData(0, 0, width, height).data } catch (error) { data = null }
                if (data) root.applyFogSample(data)
            }
            onImageLoaded: root.requestFogSample()
        }
        Connections {
            target: root
            function onCoverChanged() { root.requestFogSample() }
            // 深/浅色切换后取色结果要重算：切色前采样写的 A 层已断开 dark 绑定，不重采会留着上一套雾色。
            function onDarkChanged() { root.requestFogSample() }
            function onMatteTintOnChanged() { root.requestFogSample() }
            function onSceneActiveChanged() {
                if (!root.sceneActive) {
                    if (fogSwap.running) {
                        fogSwap.stop()
                        root.commitFogColors()
                        fogLayerB.opacity = 0
                    }
                    return
                }
                root.requestFogSample()
            }
        }
    }
    // 0.1.17 · 背景遮罩：宿主只在主界面（ThemeBackground）自己铺 themeBackgroundShade，
    // 播放页由插件自绘背景，不吃那一层，这里按同一套算法补一层。
    // 播放页固定深色底（root.dark 恒为 true），所以遮罩恒为黑色叠加，
    // 透明度 = 主题标准项 backgroundShade / 100，垫在内容层之下、背景层之上。
    Rectangle {
        objectName: "playerBackgroundShade"
        anchors.fill: parent
        color: "#000000"
        opacity: Math.max(0, Math.min(85, Number(Theme.store && Theme.store.backgroundShade !== undefined ? Theme.store.backgroundShade : 0))) / 100
        Behavior on opacity { enabled: root.motionOn && !root.saverMode; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
    }
    // 左列：封面 → 歌名/收藏 → 歌手 → 进度 + 五键播控，全部按同一竖轴排布。
    Item {
        id: leftCol
        // 播控五键在 1.15 倍下的自然宽度约 414px（含左右外探 26px）；窄窗里封面列只有 250 出头，
        // 直接按 1.15 排会顶出屏幕（150% 缩放实测左右两侧各被裁掉一个键），这里按列宽回归缩放。
        readonly property real controlsScale: Math.max(0.62, Math.min(1.15, (colWidth + 26) / 360))
        readonly property real controlsPlayScale: 0.95
        readonly property real side: root.wide
            ? Math.min(root.width * 0.315, root.height * 0.455, 520)
            : Math.min(root.width * 0.68, root.height * 0.42, 420)
        readonly property real colWidth: Math.round(side * 1.09)
        readonly property real controlsBox: Math.round(46 + Math.max(72 * controlsScale * controlsPlayScale, 54 * controlsScale) + 10)
        // 1.2.4 版式节奏：竖轴间距按封面边长取比例，换窗口尺寸时节奏不散（原先是按 1.15 倍推死的 24 / 2 / 18）。
        readonly property real spacerTop: Math.round(Math.min(40, Math.max(20, side * 0.087)))
        readonly property real spacerArtist: Math.round(Math.min(6, Math.max(2, side * 0.007)))
        readonly property real spacerControls: Math.round(Math.min(30, Math.max(14, side * 0.067)))
        readonly property real contentHeight: Math.round(side + spacerTop + 42 + spacerArtist + 22 + spacerControls + controlsBox)

        // 窄窗（真小窗，如 100% 缩放下的 800×520）右半边没有歌词，列若继续贴左会显得整页偏废，
        // 这里改为按页宽居中；宽窗仍按 10.5% 的左内距对齐歌词列。
        x: root.wide ? Math.round(root.width * 0.105)
            : Math.max(Math.round(root.width * 0.06), Math.round((root.width - colWidth) / 2))
        width: colWidth
        height: contentHeight
        y: Math.max(24, Math.round((root.height - contentHeight) / 2 - 6))
        opacity: root.coverFocus ? 0 : 1
        enabled: !root.coverFocus
        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }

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
            // 1.2.2：封面物理交互的命中区保持平面，只让封面画面倾斜/受压，避免指针反馈抖动。
            HoverHandler {
                id: coverHover
                enabled: root.coverPhysicsOn
                acceptedDevices: PointerDevice.Mouse
                onHoveredChanged: {
                    if (hovered && root.coverPhysicsOn)
                        root.updateCoverPointer(point.position.x, point.position.y, (point.pressedButtons & Qt.LeftButton) !== 0)
                    else
                        root.resetCoverPointer()
                }
                onPointChanged: {
                    if (root.coverPhysicsOn && hovered)
                        root.updateCoverPointer(point.position.x, point.position.y, (point.pressedButtons & Qt.LeftButton) !== 0)
                }
            }
            PointHandler {
                id: coverPress
                enabled: root.coverPhysicsOn
                acceptedDevices: PointerDevice.Mouse
                acceptedButtons: Qt.LeftButton
                onActiveChanged: {
                    if (active)
                        root.updateCoverPointer(point.position.x, point.position.y, true)
                    else if (coverHover.hovered && root.coverPhysicsOn)
                        root.updateCoverPointer(coverHover.point.position.x, coverHover.point.position.y, false)
                    else
                        root.resetCoverPointer()
                }
                onPointChanged: if (active) root.updateCoverPointer(point.position.x, point.position.y, true)
                onCanceled: root.resetCoverPointer()
            }
            EchoToolTip {
                parent: coverStage
                requestedVisible: coverHover.hovered && root.hasTrack && !root.coverFocus && !coverPress.active
                delay: 900
                text: qsTr("点击聚焦封面")
            }

            // 封面投影与倾斜交由预烘焙柔影承担，不再保留不启用的红色呼吸光环层。
            // 封面投影用预烘焙柔影贴图（一次缩放，无实时模糊）：悬停时扩散、按下时收紧，
            // 随指针轻微偏移，让倾斜的封面更有浮起感。
            Image {
                id: coverShadow
                anchors.centerIn: coverFrame
                anchors.horizontalCenterOffset: root.coverPhysicsOn ? -root.coverPointerX * 10 * root.coverHoverAmount : 0
                anchors.verticalCenterOffset: 26 + 10 * root.coverHoverAmount - 8 * root.coverPressAmount
                width: coverFrame.width * 1.34
                height: width
                source: "../assets/cover-shadow.png"
                smooth: true
                sourceSize.width: 256
                sourceSize.height: 256
                opacity: root.hasTrack ? 0.48 + 0.16 * root.coverHoverAmount + 0.14 * root.coverPressAmount : 0
            }
            Item {
                id: coverFrame
                readonly property matrix4x4 tiltMatrix: {
                    const result = Qt.matrix4x4()
                    const angle = root.coverPhysicsOn ? root.coverTiltStrength : 0
                    if (angle <= 0.001 || width <= 0 || height <= 0) return result
                    result.translate(Qt.vector3d(width / 2, height / 2, 0))
                    const perspective = Qt.matrix4x4()
                    perspective.m43 = -1 / Math.max(460, Math.max(width, height) * 1.6)
                    const projected = result.times(perspective)
                    projected.translate(Qt.vector3d(0, 0, -(4 + 12 * root.coverPressAmount)))
                    projected.rotate(-root.coverPointerY * angle, Qt.vector3d(1, 0, 0))
                    projected.rotate(root.coverPointerX * angle, Qt.vector3d(0, 1, 0))
                    projected.translate(Qt.vector3d(-width / 2, -height / 2, 0))
                    projected.m31 = 0
                    projected.m32 = 0
                    projected.m33 = 1
                    projected.m34 = 0
                    return projected
                }
                width: coverStage.width
                height: width
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 8 - 2 * root.coverHoverAmount + 2.5 * root.coverPressAmount
                scale: 1 + 0.010 * root.coverHoverAmount - 0.040 * root.coverPressAmount
                transform: Matrix4x4 { matrix: coverFrame.tiltMatrix }
                // 5.9.4：换歌封面改双缓冲交叉淡入。原来单张 Image 直接换 source，
                // 异步解码期间 Qt 会先把内容清空（status 变 Loading），于是切歌能看到
                // 封面“闪一下底色 / 闪一下 ♪”再淡入。现在新图先解码到隐藏那一层，
                // Ready 之后才交叉淡化，旧封面全程在位，中间不留空帧。
                Item {
                    id: coverStack
                    anchors.fill: parent
                    // 离页后停掉遮罩离屏层，回到播放页再恢复。
                    layer.enabled: root.coverReady && root.renderActive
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
                        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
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
                        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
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
                // 1.2.1：宿主 0.1.15 动态专辑封面。只在动态视频首帧就绪后淡入、盖在静态高清封面上方；
                // 暂停、无视频、未开启动效或加载失败时 ready 为 false，仍由下方双缓冲高清封面兜底。
                EchoPluginDynamicCover {
                    id: dynamicCover
                    anchors.fill: parent
                    view: root.page
                    radius: style.radiusCover
                    // 省电档/后台/离页时不订阅动态视频；隐藏组件后宿主会释放对应的视频流资源。
                    visible: !root.saverMode && root.sceneActive
                    opacity: visible && ready ? 1 : 0
                    Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                }
                Item {
                    id: coverMask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: root.renderActive
                    layer.smooth: true
                    Rectangle {
                        anchors.fill: parent
                        radius: style.radiusCover
                        antialiasing: true
                        color: "white"
                    }
                }
                // 1.2.3 纯净播放页：去掉封面顶部玻璃高光层；1.2.4 一并清掉已停用的指针扫光残留。
                Rectangle {
                    anchors.fill: parent
                    radius: style.radiusCover
                    color: "transparent"
                    border.width: 1
                    border.color: root.coverPhysicsOn && root.coverHoverAmount > 0.001
                        ? Qt.rgba(1, 1, 1, 0.15 + 0.16 * root.coverHoverAmount)
                        : "#26ffffff"
                }
                // 1.2.2：单击封面进入封面聚焦态（Esc / 再次点击任意位置退出）；放在徽章行之前，不拦截音质徽章点击。
                MouseArea {
                    id: coverClickArea
                    anchors.fill: parent
                    enabled: root.hasTrack && !root.coverFocus
                    cursorShape: Qt.PointingHandCursor
                    Accessible.name: qsTr("封面，进入沉浸封面")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: if (coverClickArea.enabled) root.setCoverFocus(true)
                    onClicked: mouse => {
                        // 封面 3D 倾斜时右下角音质徽章的命中区会轻微偏移，落在徽章附近时不抢它的点击。
                        const hasBadges = root.qualityTag.length > 0 || root.snapshot.quality === "viper_atmos"
                        if (hasBadges) {
                            const p = badgeRow.mapFromItem(coverClickArea, mouse.x, mouse.y)
                            if (p.x >= -6 && p.y >= -8 && p.x <= badgeRow.width + 6 && p.y <= badgeRow.height + 8) return
                        }
                        root.setCoverFocus(true)
                    }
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
                        radius: style.radiusTag
                        color: Qt.tint(qualityHover.pressed && !root.qualityOpen ? "#ef1b1c23" : (qualityHover.containsMouse && !root.qualityOpen ? "#e624252d" : "#dc16171d"), Qt.rgba(root.qualityAccent.r, root.qualityAccent.g, root.qualityAccent.b, qualityHover.containsMouse && !root.qualityOpen ? 0.36 : 0.28))
                        border.width: qualityBadge.activeFocus || root.qualityOpen ? 2 : 1
                        border.color: Qt.rgba(root.qualityAccent.r, root.qualityAccent.g, root.qualityAccent.b, (qualityHover.containsMouse || qualityBadge.activeFocus) && !root.qualityOpen ? 0.9 : 0.62)
                        Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
                        Behavior on border.color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
                        property string text: root.qualityTag
                        activeFocusOnTab: true
                        Accessible.name: qsTr("音质") + (root.qualityLabel.length > 0 ? "，" + root.qualityLabel : "")
                        Accessible.role: Accessible.Button
                        Accessible.onPressAction: root.setQualityOpen(!root.qualityOpen)
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                event.accepted = true
                                root.setQualityOpen(!root.qualityOpen)
                            }
                        }
                        Label { id: qualityText; anchors.centerIn: parent; text: parent.text; color: Qt.lighter(root.qualityAccent, 1.14); font: root.hmFont(13, Theme.boldWeight, 0.6); Behavior on color { ColorAnimation { duration: motion.fast } } }
                        MouseArea {
                            id: qualityHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: qualityBadge.forceActiveFocus()
                            onClicked: root.setQualityOpen(!root.qualityOpen)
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
                        radius: style.radiusTag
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
            anchors.topMargin: leftCol.spacerTop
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
                    const op = nav.navigate({ name: name, resourceId: resourceId });
                    if (!op) return false;
                    const finish = function () {
                        if (Number(op.state) !== EchoPluginOperation.Succeeded) return;
                        root.armReturn();
                        root.closePlayback();
                    };
                    if (typeof op.state === "number" && op.state >= 2) {
                        if (Number(op.state) === EchoPluginOperation.Succeeded) {
                            finish();
                            return true;
                        }
                        return false;
                    }
                    if (op.completed && typeof op.completed.connect === "function")
                        op.completed.connect(finish);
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
                activeFocusOnTab: root.hasTrack
                Accessible.name: qsTr("歌曲：") + root.title
                Accessible.role: Accessible.Button
                Accessible.onPressAction: if (root.hasTrack) titleRow.openSong()
                Keys.onPressed: function (event) {
                    if (!root.hasTrack) return
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        titleRow.openSong()
                    }
                }
                color: root.hasTrack && (titleHover.containsMouse || titleLabel.activeFocus) ? "#ffffff" : style.textStrong
                // 1.2.2：字号先按「视觉等效」算（width/height 是压缩后的，乘回缩放比），
                // hmFont 内部再除回缩放比，让 125%/150% 下的字大小与 100% 一致。
                font: root.hmFont(root.wide
                    ? Math.round(30 + root.width * root.hostScale * 0.002)
                    : 24, Theme.semiboldWeight)
                elide: Text.ElideRight
                MouseArea {
                    id: titleHover
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.hasTrack
                    cursorShape: Qt.PointingHandCursor
                    onPressed: titleLabel.forceActiveFocus()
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
                    activeFocusOnTab: true
                    Accessible.name: qsTr("音量")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.volumePanelOpen ? root.closePanels() : root.openVolumePanel()
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            if (root.volumePanelOpen) root.closePanels()
                            else root.openVolumePanel()
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        // 三级反馈：常态 6% 白 → 悬停 12% → 按下 17%，三档都用墨色 token 表达，不缩放图标。
                        color: pageVolumeHover.pressed ? ink.firm : ((pageVolumeHover.containsMouse || pageVolume.activeFocus) ? ink.soft : ink.well)
                        Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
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
                        onPressed: pageVolume.forceActiveFocus()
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
                    activeFocusOnTab: true
                    Accessible.name: qsTr("换肤")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.runCommand("skins")
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            root.runCommand("skins")
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: pageSkinHover.pressed ? ink.firm : ((pageSkinHover.containsMouse || pageSkin.activeFocus) ? ink.soft : ink.well)
                        Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
                    }
                    EchoIcon {
                        anchors.centerIn: parent
                        width: 19
                        height: 19
                        name: "shirt"
                        color: style.textPrimary
                        opacity: pageSkinHover.containsMouse ? 1 : 0.8
                    }
                    MouseArea {
                        id: pageSkinHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: pageSkin.forceActiveFocus()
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
                    activeFocusOnTab: root.hasTrack
                    Accessible.name: root.favoriteOn ? qsTr("取消收藏") : qsTr("收藏")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: if (root.hasTrack) root.toggleFavorite()
                    Keys.onPressed: function (event) {
                        if (!root.hasTrack) return
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            root.toggleFavorite()
                        }
                    }
                    Behavior on scale { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: favoriteHover.pressed ? ink.firm : ((favoriteHover.containsMouse || favoriteWrap.activeFocus) ? ink.soft : ink.well)
                        Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
                    }
                    EchoIcon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        name: root.favoriteOn ? "heart-filled" : "heart"
                        color: root.favoriteOn ? (root.coverAccentOn ? root.coverAccent : style.accent) : style.textPrimary
                        opacity: !root.hasTrack ? 0.3 : root.favoriteOn ? 1 : (favoriteHover.containsMouse ? 1 : 0.8)
                    }
                    MouseArea {
                        id: favoriteHover
                        objectName: "huaweiFavorite"
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.hasTrack
                        cursorShape: Qt.PointingHandCursor
                        onPressed: favoriteWrap.forceActiveFocus()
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
                    radius: style.radiusPill
                    color: speedHover.pressed ? ink.firm : ((speedHover.containsMouse || speedChip.activeFocus) ? ink.wellHot : ink.soft)
                    activeFocusOnTab: true
                    Accessible.name: qsTr("倍速 %1 倍").arg(root.speedValue.toFixed(1))
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.cycleSpeed()
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            root.cycleSpeed()
                        }
                    }
                    Label {
                        id: speedText
                        anchors.centerIn: parent
                        text: root.speedValue.toFixed(1) + "x"
                        color: style.textSecondary
                        font: root.hmFont(12, Theme.mediumWeight)
                    }
                    MouseArea {
                        id: speedHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: speedChip.forceActiveFocus()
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
            anchors.topMargin: leftCol.spacerArtist
            width: Math.min(implicitWidth, parent.width)
            text: root.artist
            transform: Translate { id: artistShift }
            activeFocusOnTab: titleRow.artistId.length > 0
            Accessible.name: qsTr("歌手：") + root.artist
            Accessible.role: Accessible.Button
            Accessible.onPressAction: if (titleRow.artistId.length > 0) titleRow.openArtist()
            Keys.onPressed: function (event) {
                if (titleRow.artistId.length === 0) return
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    event.accepted = true
                    titleRow.openArtist()
                }
            }
            // 悬停提亮走 token：原来写死 #f4edf0，比 textSecondary 亮、又比 textPrimary 暗，属于一次性色。
            color: titleRow.artistId.length > 0 && (artistHover.containsMouse || artistLabel.activeFocus) ? style.textPrimary : style.textSecondary
            font: root.hmFont(16, Theme.regularWeight)
            elide: Text.ElideRight
            MouseArea {
                id: artistHover
                anchors.fill: parent
                hoverEnabled: true
                enabled: titleRow.artistId.length > 0
                cursorShape: Qt.PointingHandCursor
                onPressed: artistLabel.forceActiveFocus()
                onClicked: titleRow.openArtist()
            }
        }

        HuaweiControls {
            id: controls
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: artistLabel.bottom
            anchors.topMargin: leftCol.spacerControls
            height: leftCol.controlsBox
            scaleFactor: leftCol.controlsScale
            playScale: leftCol.controlsPlayScale
            uiScale: root.hostScale
            thumbAccent: root.coverAccentOn ? root.coverAccent : "#ffffff"
            player: root.player
            page: root.page
            snapToLyric: root.lyricSnap
            sharedPosition: root.clockSampleValid ? root.clockSample : -1
            onQueueRequested: root.openQueuePanel()
            onCommandFailed: message => root.notifyUser(message, "warn")
        }

    }

    // 右列：纯歌词，无小标题、无分割线；常规模式左对齐。
    Item {
        id: lyricsCol
        visible: root.wide
        enabled: !root.coverFocus
        opacity: root.coverFocus ? 0 : 1
        readonly property real normalX: leftCol.x + leftCol.width + Math.round(root.width * 0.085)
        readonly property real normalWidth: Math.max(0, root.width - normalX - Math.round(root.width * 0.12))
        x: normalX
        width: normalWidth
        y: leftCol.y
        height: Math.max(120, root.height - leftCol.y - 56)
        // 5.9.3：歌词列顶与封面上沿对齐取 0 —— 之前留了 8px，第一句总是比封面低一口，
        // 而歌词行的字就落在行顶（LyricLine 已经用 -paintPadding 抵掉了光晕留白），
        // 所以 0 才是真正的“首句与封面齐平”。
        HuaweiLyrics {
            id: lyricsView
            anchors.fill: parent
            page: root.page
            alignLeft: true
            baseFont: root.hmFont(Math.round(Math.max(22,
                root.height * root.hostScale * 0.030 * root.lyricScale)), root.lyricWeight, root.lyricLetterSpacing)
            lineGap: typeof root.values.lyricGap === "number" ? root.values.lyricGap : 130
            playedColor: root.lyricPlayedColor
            unplayedColor: root.lyricUnplayedColor
            alignPosition: root.lyricAlign
            hidePassedLines: root.lyricHidePassed
            secondaryOverride: root.lyricSecondaryOverride
            secondaryOverrideFollowCover: root.lyricSecondaryFollowCover
            sharedPosition: root.clockSampleValid ? root.clockSample : -1
        }
    }
    // 1.2.2：封面聚焦态 —— 点击封面后放大居中，背景与其余内容退场，适合只盯着封面听歌。
    Item {
        id: coverFocusLayer
        anchors.fill: parent
        z: 22
        visible: opacity > 0.001
        enabled: root.coverFocus
        opacity: root.coverFocus ? 1 : 0
        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            color: "#b80a090e"
        }
        Image {
            anchors.centerIn: parent
            width: Math.min(root.width, root.height) * 1.32
            height: width
            source: "../assets/glow-red.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: false
            opacity: 0
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.ArrowCursor
            onClicked: root.setCoverFocus(false)
        }
        Item {
            id: coverFocusStage
            readonly property real cardSize: Math.min(root.width * 0.50, root.height * 0.66, 560)
            readonly property real cardRadius: style.radiusDialog
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -36
            width: cardSize
            height: cardSize
            // 预烘焙柔影 + 很近的红色余晖，让聚焦封面浮在暗场之上。
            Image {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 24
                width: parent.width * 1.32
                height: width
                source: "../assets/cover-shadow.png"
                smooth: true
                sourceSize.width: 256
                sourceSize.height: 256
                opacity: 0.72
            }
            Item {
                id: focusCard
                width: parent.width
                height: parent.height
                scale: root.coverFocus ? 1 : 0.94
                x: root.lightSceneOn ? root.pointerNX * 8 : 0
                y: root.lightSceneOn ? root.pointerNY * 5 : 0
                Behavior on scale { enabled: root.motionOn; NumberAnimation { duration: motion.page; easing.type: Easing.OutQuint } }
                Behavior on x { enabled: root.motionOn; NumberAnimation { duration: motion.page; easing.type: Easing.OutQuint } }
                Behavior on y { enabled: root.motionOn; NumberAnimation { duration: motion.page; easing.type: Easing.OutQuint } }
                Item {
                    id: focusCoverClip
                    anchors.fill: parent
                    layer.enabled: root.coverFocus && root.renderActive
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                        autoPaddingEnabled: false
                        maskSource: focusMask
                    }
                    Image {
                        anchors.fill: parent
                        source: root.cover ? root.hmHdCover(root.cover, 1500) : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        cache: true
                        sourceSize.width: 1400
                        sourceSize.height: 1400
                    }
                    Loader {
                        id: focusDynamicLoader
                        anchors.fill: parent
                        active: root.coverFocus && !root.saverMode && root.sceneActive
                        opacity: active && item && item.ready ? 1 : 0
                        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                        sourceComponent: EchoPluginDynamicCover {
                            anchors.fill: parent
                            view: root.page
                            radius: style.radiusDialog
                        }
                    }
                }
                Item {
                    id: focusMask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: root.coverFocus && root.renderActive
                    layer.smooth: true
                    Rectangle {
                        anchors.fill: parent
                        radius: coverFocusStage.cardRadius
                        color: "white"
                    }
                }
                // 1.2.3 纯净播放页：聚焦态去掉玻璃高光、扫光与描边，只保留封面与文字。
                Rectangle {
                    anchors.fill: parent
                    radius: coverFocusStage.cardRadius
                    visible: false
                    opacity: 0
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#30ffffff" }
                        GradientStop { position: 0.2; color: "#0effffff" }
                        GradientStop { position: 0.5; color: "#00ffffff" }
                    }
                }
                Rectangle {
                    id: focusGlint
                    anchors.fill: parent
                    radius: coverFocusStage.cardRadius
                    visible: false
                    opacity: 0
                    readonly property real gp: 0.5 + root.pointerNX * 0.30
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#00ffffff" }
                        GradientStop { position: Math.max(0, focusGlint.gp - 0.16); color: "#00ffffff" }
                        GradientStop { position: focusGlint.gp; color: "#38ffffff" }
                        GradientStop { position: Math.min(1, focusGlint.gp + 0.16); color: "#00ffffff" }
                        GradientStop { position: 1; color: "#00ffffff" }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: coverFocusStage.cardRadius
                    visible: false
                    color: "transparent"
                    border.width: 0
                    border.color: "transparent"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setCoverFocus(false)
                }
            }
            Column {
                anchors.top: focusCard.bottom
                anchors.topMargin: 26
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width + 120, root.width - 96)
                spacing: 6
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.title
                    color: style.textStrong
                    font: root.hmFont(Math.round(Math.max(22, root.height * root.hostScale * 0.030)), Theme.semiboldWeight)
                    elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.artist
                    color: style.textSecondary
                    font: root.hmFont(15, Theme.regularWeight)
                    elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("点击任意位置或按 Esc 退出聚焦")
                    color: style.textFaint
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }
        }
    }

    // 键盘：播放控制全部交给宿主「设置 → 快捷键」统一处理（本地/全局、改键、冲突检测、屏蔽默认按键）。
    // 插件只保留 Esc 关闭自己的浮层与退出封面聚焦，不拦截 Space / 方向键 / F1 等其它按键。
    Item {
        id: keyCatcher
        anchors.fill: parent
        enabled: root.visible
        focus: enabled
        Keys.onPressed: event => {
            if (event.modifiers !== Qt.NoModifier || event.key !== Qt.Key_Escape) return
            if (root.coverFocus) {
                root.setCoverFocus(false)
            } else {
                const panelOpen = root.volumePanelOpen || root.queuePanelOpen || root.qualityOpen
                if (panelOpen) {
                    const activePanel = root.volumePanelOpen ? volumeLoader.item : (root.queuePanelOpen ? queueLoader.item : null)
                    if (activePanel && typeof activePanel.dismissOverlay === "function" && activePanel.dismissOverlay()) {
                        event.accepted = true
                        return
                    }
                    root.closePanels()
                    root.qualityOpen = false
                } else {
                    root.closePlayback()
                }
            }
            event.accepted = true
        }
    }

    // 换肤已并入歌名行动作组，与音量同一套玻璃圆钮

    // 右侧歌词工具列的「复制歌词」自 0.1.16 起由宿主原生提供弹窗与交互，
    // 插件不再自绘提示气泡或轮询宿主按钮悬停态，避免和宿主两套 UI 叠加。
    MouseArea {
        visible: root.qualityOpen
        z: 30
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        onClicked: root.setQualityOpen(false)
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
        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
        Behavior on scale { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }
        // 与播放页音量面板同款浮层：宿主 EchoFloatingSurface + Theme.floating 实色膜，
        // 浅色 #fbfafb / 深色 #1e1d1f，描边与外侧投影都跟随宿主外观。
        EchoFloatingSurface {
            objectName: "huaweiQualitySurface"
            anchors.fill: parent
            radius: Theme.popoverRadius
            color: Theme.floating.elevated
            frostedEnabled: false
        }
        Rectangle {
            objectName: "huaweiQualitySurfaceFill"
            anchors.fill: parent
            radius: Theme.popoverRadius
            color: Theme.floating.elevated
            border.width: 1
            border.color: Theme.floating.surfaceOutline
            antialiasing: true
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
                    color: root.qualityColors.text
                    font: root.hmFont(13, Theme.boldWeight)
                }
                Label {
                    Layout.fillWidth: true
                    text: root.snapshot.loading ? qsTr("正在切换音质…") : (root.snapshot.sourceNotice || qsTr("播放音质"))
                    color: root.qualityColors.secondaryText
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
                    activeFocusOnTab: true
                    Accessible.name: (modelData.label || modelData.tag || "") + (selected ? qsTr("，当前音质") : "")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.applyQuality(qualityRow.modelData.value)
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            root.applyQuality(qualityRow.modelData.value)
                        } else if (event.key === Qt.Key_Escape) {
                            event.accepted = true
                            root.setQualityOpen(false)
                        }
                    }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: style.radiusControl
                    border.width: qualityRow.activeFocus ? 1.5 : 0
                    border.color: root.qualityColors.accent
                    color: rowHover.pressed ? root.qualityColors.neutralPressed
                           : (rowHover.containsMouse ? root.qualityColors.hover
                              : (selected ? root.qualityColors.selected : "transparent"))
                    scale: rowHover.pressed ? 0.985 : 1
                    Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
                    Behavior on scale { enabled: root.motionOn; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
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
                                color: qualityRow.selected ? root.qualityColors.accentText : root.qualityColors.text
                                elide: Text.ElideRight
                                font: root.hmFont(14, qualityRow.selected ? Theme.semiboldWeight : Theme.regularWeight)
                                Behavior on color { enabled: root.motionOn && !root.saverMode; ColorAnimation { duration: motion.fast } }
                            }
                            Label {
                                Layout.fillWidth: true
                                text: qualityRow.modelData.detail || " "
                                color: root.qualityColors.secondaryText
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                        Rectangle {
                            id: qualityTagPill
                            // 音质品牌色在深色底上直接使用；浅色底与宿主正文色混合压深，保证小字号可读。
                            readonly property color rawAccent: qualityRow.modelData.color || root.qualityColors.accent
                            readonly property color accent: {
                                if (Theme.dark) return qualityTagPill.rawAccent
                                const t = root.qualityColors.text
                                return Qt.rgba(qualityTagPill.rawAccent.r * 0.5 + t.r * 0.5,
                                               qualityTagPill.rawAccent.g * 0.5 + t.g * 0.5,
                                               qualityTagPill.rawAccent.b * 0.5 + t.b * 0.5, 1)
                            }
                            Layout.fillWidth: false
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: qualityTagText.implicitWidth + 14
                            implicitHeight: 20
                            radius: style.radiusTag
                            color: Qt.rgba(accent.r, accent.g, accent.b, Theme.dark ? 0.14 : 0.10)
                            border.width: 1
                            border.color: Qt.rgba(accent.r, accent.g, accent.b, Theme.dark ? 0.55 : 0.40)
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
                            Behavior on opacity { enabled: root.motionOn && !root.saverMode; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                            EchoIcon {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                name: "check"
                                color: root.qualityColors.accentText
                            }
                        }
                    }
                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: qualityRow.forceActiveFocus()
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
        Behavior on opacity { enabled: root.motionOn; NumberAnimation { duration: motion.base; easing.type: Easing.OutCubic } }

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
            width: 320
            // 面板高度由内容决定（ⓘ 说明展开/收起会变高变矮），Loader 跟着走，底边始终贴在音量圆钮上方。
            height: volumeLoader.item ? Math.max(150, volumeLoader.item.implicitHeight) : 179
            // 直接浮在音量圆钮正上方（与左列右缘对齐），不压进度条、不压播控排；窄窗/高缩放下夹回视口内。
            x: Math.max(12, Math.min(root.width - width - 12, Math.round(leftCol.x + leftCol.width - width)))
            y: Math.max(12, Math.min(root.height - height - 12, Math.round(leftCol.y + titleRow.y - 10 - height)))
            sourceComponent: Component {
                VolumePanel {
                    width: volumeLoader.width
                    // 高度不在这里显式绑死：VolumePanel 的 height 跟随自己的 implicitHeight（含展开说明的高度动画），
                    // Loader.height 再读 implicitHeight 把底边锚在音量圆钮上方，单一路径不会出现「底没长、字溢出」。
                    player: root.player
                    // 外膜直接复用宿主浮层统一的 EchoFloatingSurface（与主题页底栏音量弹层同款）。
                    glass: true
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
            // 窗口偏矮时不再固定顶到 96：在剩余高度里夹住，底部始终留出安全边距。
            anchors.topMargin: Math.min(96, Math.max(12, Math.round((root.height - height) / 2)))
            width: Math.min(440, Math.max(300, root.width * 0.42))
            height: Math.min(560, Math.max(240, root.height - 128))
            sourceComponent: Component {
                QueuePanel {
                    player: root.player
                    playlist: root.plugin && root.plugin.playlist ? root.plugin.playlist : null
                    plugin: root.plugin
                    width: queueLoader.width
                    height: queueLoader.height
                    glass: false
                    onClosed: {
                        root.queuePanelOpen = false
                        root.focusKeyboard()
                    }
                    onSearchFocusReleased: root.focusKeyboard()
                }
            }
        }
    }

    }
