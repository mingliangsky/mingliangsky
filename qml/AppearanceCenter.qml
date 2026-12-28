pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Controls
import EchoMusic.Theme
import EchoMusic.PluginSdk
import "HmOp.js" as HmOp

// 1.2.3 · 华为外观中心：把主题页设置、播放页设置、歌词与性能收进同一张插件页。
// 读写通过 entry.mjs 的 huawei.config-read / huawei.config-patch 桥（themeLease / skinLease 各自的 configuration）。
Item {
    id: root
    HmStyle { id: style; dark: root.dark }
    HmMotion { id: motion }
    required property EchoPluginContext plugin
    // 宿主同时按「plugin/context」契约注入页面上下文；显式声明避免注入时告警。
    property var context: null
    // 1.2.3 · 嵌入模式：作为插件管理页「设置」弹窗的内容时，隐藏大标题与内层滚动，由宿主弹窗
    // 自己的 Flickable 统一滚动，并直接透出宿主弹窗的白色表面（不再画内层画布与红色光晕）。1.2.3 入口收口后这是外观设置的唯一使用方式（由 AppearanceCenterSettings 嵌入）。
    property bool embedded: false
    // 1.2.3 · 宿主面板无缝模式：主题设置 / 换肤设置由宿主自带面板底色与内边距，
    // 不再绘制第二层内嵌画布、红光晕与额外边距，内容直接融进宿主面板，避免「面板套面板」的生硬感。
    property bool hostPanel: false
    // 0.1.17 · 宿主主题设置入口（hostPanel 且只开放「主题氛围」一页）时，深浅色模式与背景遮罩已由宿主标准设置项渲染，
    // 这里隐藏同名卡片，避免同一弹窗里出现两套重复控件；插件管理页的完整设置入口不受影响。
    readonly property bool hostStandardTheme: root.hostPanel && root.allowedTabs.length === 1 && Number(root.allowedTabs[0]) === 0
    // 1.2.3 · 整体化：同一个外观中心组件同时服务插件设置弹窗、宿主主题设置与换肤设置。
    // 1.2.3 · 统一外观中心：插件设置弹窗、宿主主题设置与换肤设置共用全部四页；
    // allowedTabs 默认四页全开（歌词页已并入播放页与歌词）；initialTab 指定入口默认页；
    // embeddedMinHeight 为嵌入时的最小内容高度（插件设置弹窗用 600 固定基线，宿主设置面板天然高度传 0）。
    property var allowedTabs: [0, 1, 2, 3]
    property int initialTab: 0
    property real embeddedMinHeight: 600
    readonly property int sidePad: root.hostPanel ? 0 : (root.embedded ? 20 : 36)
    readonly property int topPad: root.hostPanel ? 4 : (root.embedded ? 18 : 28)
    readonly property int bottomPad: root.hostPanel ? 8 : (root.embedded ? 18 : 12)
    // 嵌入画布固定基线（与 AppearanceCenterSettings.baseHeight 保持一致），单位逻辑像素。
    readonly property real embeddedBaseHeight: 600
    readonly property real maxTabHeight: {
        const cols = [col0, col1, col3, col5]
        let m = 0
        for (let i = 0; i < root.allowedTabs.length; i++) {
            const idx = Number(root.allowedTabs[i])
            if (cols[idx]) m = Math.max(m, cols[idx].implicitHeight)
        }
        return m
    }
    readonly property real tabHeight: root.tab === 0 ? col0.implicitHeight
        : root.tab === 1 ? col1.implicitHeight
        : root.tab === 2 ? col3.implicitHeight
        : col5.implicitHeight
    implicitHeight: root.embedded ? mainCol.implicitHeight + root.topPad + root.bottomPad : 0

    readonly property bool dark: root.plugin && root.plugin.dark === true
    // 嵌入宿主弹窗/面板时走平面模式：不再给设置分组套圆角玻璃卡片，只留细分隔线，直接铺在宿主白底上。
    readonly property bool flatSurface: root.embedded || root.hostPanel
    readonly property color fg: root.dark ? style.textPrimary : "#211d20"
    readonly property color sub: root.dark ? style.textSecondary : "#746d72"
    readonly property color accentRed: style.accent
    // 1.2.4 架构拆分：样式与动效对象供同目录 Center* 组件通过 host 属性读取。
    readonly property var uiStyle: style
    readonly property var uiMotion: motion
    // 1.2.4 性能收口：宿主关闭全局动效时，外观中心的悬停/切换过渡直接落位。
    readonly property bool motionAllowed: !Theme.store || Theme.store.motionEnabled !== false

    property var theme: ({})
    property var skin: ({})
    property int tab: 0
    property bool loaded: false
    // 未落盘的乐观补丁：宿主的 configuration.patch 是异步持久化，values 要等落盘后才更新。
    property var pending: null
    property int patchSeq: 0
    property int pendingTries: 0
    // 1.2.4：整套主题预设 / 歌词排版预设，联动补丁串行写盘，避免并发 patch 互相覆盖。
    property bool applyingPreset: false
    // 1.2.4：自定义「我的预设」（插件私有 KV 持久化）与设置项搜索。
    property var customPresets: []
    property bool presetsLoaded: false
    property bool presetBusy: false
    property bool presetListOpen: false
    property string presetMessage: ""
    property string presetName: ""
    property string presetDeleteId: ""
    property string presetOverwriteId: ""
    property string presetRenameId: ""
    property string highlightKey: ""
    property string searchQuery: ""
    property int searchIndex: 0
    property var undoSnapshot: null
    property string undoLabel: ""
    property string actionNotice: ""
    readonly property var searchResults: root.filterSettings(root.searchQuery)
    readonly property string activeCustomPreset: root.detectCustomPreset()
    readonly property string designPreset: root.detectDesignPreset()
    readonly property string lyricPreset: root.detectLyricPreset()
    readonly property var designPresets: ({
        // 1.2.4 修订 · 整套预设与宿主 0.1.17 标准项成对：背景遮罩 / 窗口透明度 / 窗口毛玻璃 / 弹出层毛玻璃一起写入，
        // 套用后宿主「主题设置」里的值与预设一致；深浅色模式不归预设管，保留用户当前选择。
        huawei: {
            theme: { redGlow: 45, brand: true, backgroundShade: 0, transparency: 0, windowFrosted: false, floatingFrosted: false },
            skin: { matteTint: true, coverTilt: true, performanceMode: "auto" }
        },
        minimal: {
            theme: { redGlow: 20, brand: false, backgroundShade: 0, transparency: 20, windowFrosted: true, floatingFrosted: true },
            skin: { matteTint: true, coverTilt: false, performanceMode: "auto" }
        },
        saver: {
            theme: { redGlow: 12, brand: false, backgroundShade: 30, transparency: 0, windowFrosted: false, floatingFrosted: false },
            skin: { matteTint: true, coverTilt: false, performanceMode: "saver" }
        }
    })
    readonly property var lyricPresets: ({
        standard: { lyricScale: 120, lyricGap: 130, lyricWeight: 500, lyricLetterSpacing: 0 },
        soft: { lyricScale: 114, lyricGap: 145, lyricWeight: 400, lyricLetterSpacing: 0.5 },
        compact: { lyricScale: 108, lyricGap: 110, lyricWeight: 500, lyricLetterSpacing: -0.3 }
    })

    // 1.2.3 · 生态融合：宿主联动页数据（插件侧联动偏好 + 宿主设置实时读写/观察）。
    property var linkPrefs: ({ coverFallback: true, appIcon: false, hostGlassLink: false })
    property var linkState: ({ support: {}, granted: {}, active: {}, message: "" })
    property bool linkBusy: false
    property var hostPrefs: ({ playback: {}, shell: {}, appearance: {}, lyrics: {}, mini: {}, desktop: {} })
    property bool hostPrefsReady: false
    property var hostLeases: []
    property bool hostWatching: false
    property string hostMessage: ""
    readonly property var hostDomains: ["playback", "shell", "appearance", "lyrics", "mini", "desktop"]

    readonly property var tabNames: [qsTr("主题氛围"), qsTr("播放页与歌词"), qsTr("性能"), qsTr("宿主联动")]
    // 1.2.3 · appearance.fonts：从宿主完整字体目录里挑出可用的中文字族做 4 个轻量选项。
    readonly property var availableFonts: root.plugin && root.plugin.fonts && root.plugin.fonts.families
        ? root.plugin.fonts.families : []
    readonly property var uiFontChoices: {
        const fams = root.availableFonts
        if (!fams || fams.length === 0)
            return [{ value: "", label: qsTr("鸿蒙") }, { value: "__system__", label: qsTr("系统") }]
        const has = function (names) {
            for (let i = 0; i < names.length; i++) {
                if (fams.indexOf(names[i]) >= 0) return names[i]
            }
            return ""
        }
        const out = [{ value: "", label: qsTr("鸿蒙") }]
        const yahei = has(["Microsoft YaHei UI", "Microsoft YaHei"])
        if (yahei.length > 0) out.push({ value: yahei, label: qsTr("雅黑") })
        const noto = has(["Noto Sans SC", "Noto Sans CJK SC", "Source Han Sans SC"])
        if (noto.length > 0) out.push({ value: noto, label: qsTr("思源") })
        if (out.length < 3) {
            const segoe = has(["Segoe UI Variable", "Segoe UI"])
            if (segoe.length > 0) out.push({ value: segoe, label: "Segoe" })
        }
        out.push({ value: "__system__", label: qsTr("系统") })
        return out.slice(0, 4)
    }
    readonly property var tabModel: {
        const out = []
        for (let i = 0; i < root.allowedTabs.length; i++) {
            const idx = Number(root.allowedTabs[i])
            if (idx >= 0 && idx < root.tabNames.length)
                out.push({ label: root.tabNames[idx], tab: idx })
        }
        return out
    }

    function hmFont(pixelSize, weight, tabular) {
        return style.hmFont(pixelSize, weight, tabular)
    }

    function tv(key, fallback) {
        const v = root.theme ? root.theme[key] : undefined
        return v === undefined || v === null ? fallback : v
    }
    function sv(key, fallback) {
        const v = root.skin ? root.skin[key] : undefined
        return v === undefined || v === null ? fallback : v
    }

    // 1.2.3 · 歌词显示（与宿主「播放页 → 歌词显示」同一套 lyrics 设置）：
    // 歌词位置 / 隐藏已播放 / 已播字色 / 未播字色读写宿主 lyrics 域，副行颜色是插件私有项（默认沿用宿主全局）。
    readonly property color coverAccent: {
        try {
            const player = root.plugin && root.plugin.player ? root.plugin.player : null
            const snap = player && player.snapshot ? player.snapshot : null
            return Theme.store.lyricAccent(snap && snap.coverColor ? snap.coverColor : "transparent")
        } catch (error) {
            return root.accentRed
        }
    }
    readonly property real hostLyricAlign: {
        const v = root.hostVal("lyrics", "alignPosition", 0.30)
        return typeof v === "number" ? Math.max(0, Math.min(1, v)) : 0.30
    }
    function hostLyricColor(textKey, coverKey, key, followKey, fallback) {
        const look = root.hostPrefs && root.hostPrefs.lyrics ? root.hostPrefs.lyrics : ({})
        const text = look[textKey]
        if (typeof text === "string" && text.length > 0)
            return text
        if (look[coverKey] === true || look[followKey] === true)
            return root.coverAccent
        const value = look[key]
        return typeof value === "string" && value.length > 0 ? value : fallback
    }
    // 色块要显示「真正生效」的颜色：显式自定义 > 跟随封面 > 宿主默认白（与播放页同一套判定）。
    function hostLyricCustom(keys, defaultHex) {
        const look = root.hostPrefs && root.hostPrefs.lyrics ? root.hostPrefs.lyrics : ({})
        for (let i = 0; i < keys.length; ++i) {
            const v = look[keys[i]]
            if (typeof v !== "string" || v.length === 0) continue
            let same = false
            try { same = Qt.colorEqual(v, defaultHex) } catch (error) { same = String(v).toLowerCase() === defaultHex }
            if (!same) return v
        }
        return ""
    }
    readonly property color lyricPlayedSwatch: {
        const look = root.hostPrefs && root.hostPrefs.lyrics ? root.hostPrefs.lyrics : ({})
        if (look.useCoverColor === true || look.followCoverColor === true)
            return root.coverAccent
        const own = root.hostLyricCustom(["textColor", "playedColor"], "#ffffff")
        return own.length > 0 ? own : (root.dark ? "#ffffff" : "#211d1e")
    }
    readonly property color lyricUnplayedSwatch: {
        const look = root.hostPrefs && root.hostPrefs.lyrics ? root.hostPrefs.lyrics : ({})
        if (look.unplayedUseCoverColor === true || look.unplayedFollowCoverColor === true)
            return root.coverAccent
        const own = root.hostLyricCustom(["unplayedTextColor", "unplayedColor"], "#33ffffff")
        return own.length > 0 ? own : (root.dark ? "#adffffff" : "#8c211d20")
    }
    readonly property color lyricSecondarySwatch: {
        if (root.sv("lyricSecondaryUseCover", false) === true)
            return root.coverAccent
        const own = root.sv("lyricSecondaryColor", "")
        if (typeof own === "string" && own.length > 0)
            return own
        try {
            const info = root.plugin && root.plugin.player ? root.plugin.player.lyricsInfo : null
            if (info && info.secondaryFollowCoverColor)
                return root.coverAccent
            if (info && typeof info.secondaryColor === "string" && info.secondaryColor.length > 0)
                return info.secondaryColor
        } catch (error) {}
        return Qt.rgba(1, 1, 1, 0.35)
    }
    function opaqueHex(c) {
        try {
            return Qt.rgba(c.r, c.g, c.b, 1).toString()
        } catch (error) {
            return "#ffffff"
        }
    }

    function applySnapshot(res) {
        if (!res)
            return
        if (res.theme && typeof res.theme === "object")
            root.theme = res.theme
        if (res.skin && typeof res.skin === "object")
            root.skin = res.skin
    }

    // 命令桥：宿主操作生命周期交给 HmOp.settle，页面只管拿结果（失败与取消统一回 null）。
    function runCommand(name, args, cb) {
        const done = typeof cb === "function" ? cb : function () {}
        if (!root.plugin || typeof root.plugin.executeCommand !== "function") {
            done(null)
            return
        }
        try {
            const op = root.plugin.executeCommand(name, args)
            if (!op) {
                done(null)
                return
            }
            HmOp.settle(op, function (ok, result) { done(ok ? result : null) }, "succeeded")
        } catch (error) {
            done(null)
        }
    }

    function loadConfig() {
        root.runCommand("huawei.config-read", {}, function (res) {
            if (!root || !res)
                return
            if (!root.pending)
                root.applySnapshot(res)
            root.loaded = true
        })
    }

    // 1.2.3 · 生态融合：宿主设置操作与实时观察。
    function settleOperation(op, cb) {
        HmOp.settle(op, function (ok) { cb(ok) }, "succeeded")
    }

    function applyHostValues(domain, values) {
        if (!values || typeof values !== "object")
            return
        const next = Object.assign({}, root.hostPrefs)
        next[domain] = values
        root.hostPrefs = next
        root.hostPrefsReady = true
    }

    function readHostDomain(domain) {
        if (!root.plugin || !root.plugin.settings || typeof root.plugin.settings.read !== "function")
            return
        try {
            const op = root.plugin.settings.read(domain)
            root.settleOperation(op, function (ok) {
                // 宿主设置读取是异步的：页面切换/销毁后回调仍可能到达，此时上下文里的 root 已为 null。
                if (!root || !ok || !op.result)
                    return
                root.applyHostValues(domain, op.result)
            })
        } catch (error) {}
    }

    function observeHostDomain(domain) {
        if (!root.plugin || !root.plugin.settings || typeof root.plugin.settings.observe !== "function")
            return
        try {
            const lease = root.plugin.settings.observe("huawei.link." + domain, domain, function (values) {
                if (!root)
                    return
                root.applyHostValues(domain, values)
            })
            if (lease && typeof lease.dispose === "function")
                root.hostLeases.push(lease)
        } catch (error) {}
    }

    function stopHostWatch() {
        for (let i = 0; i < root.hostLeases.length; i++) {
            const lease = root.hostLeases[i]
            if (lease && typeof lease.dispose === "function") {
                try { lease.dispose() } catch (error) {}
            }
        }
        root.hostLeases = []
        root.hostWatching = false
    }

    // 1.2.3 · 「播放页与歌词」页要读宿主 lyrics 域来做歌词显示控件回显；
    // 「宿主联动」页读全套域。两个页面只要有一个可见就建立对应订阅，离开时全部释放。
    function tabWatchesHost(tab) {
        return tab === 1 || tab === 3
    }
    function startLinkWatch() {
        if (!root.plugin || !root.visible || !root.tabWatchesHost(root.tab))
            return
        if (!root.hostWatching) {
            root.hostWatching = true
            const all = root.tab === 3
            const domains = all ? root.hostDomains : ["lyrics"]
            for (let i = 0; i < domains.length; i++) {
                const domain = domains[i]
                root.readHostDomain(domain)
                root.observeHostDomain(domain)
            }
        }
        if (root.tab === 3)
            root.loadLinkStatus()
    }

    function loadLinkStatus() {
        root.runCommand("huawei.link-read", {}, function (res) {
            if (!root || !res || typeof res !== "object")
                return
            root.linkState = res
            if (res.prefs && typeof res.prefs === "object")
                root.linkPrefs = res.prefs
        })
    }

    function patchLink(key, value) {
        const next = Object.assign({}, root.linkPrefs)
        next[key] = value
        root.linkPrefs = next
        root.linkBusy = true
        const part = {}
        part[key] = value
        root.runCommand("huawei.link-patch", { part: part }, function (res) {
            if (!root)
                return
            root.linkBusy = false
            if (res && typeof res === "object") {
                root.linkState = res
                if (res.prefs && typeof res.prefs === "object")
                    root.linkPrefs = res.prefs
            } else {
                root.loadLinkStatus()
            }
        })
    }

    function linkSupported(key) {
        const s = root.linkState && root.linkState.support ? root.linkState.support : {}
        return s[key] === true
    }

    function linkGranted(key) {
        const g = root.linkState && root.linkState.granted ? root.linkState.granted : {}
        return g[key] !== false
    }

    function linkUsable(key) {
        if (key === "coverFallback")
            return root.linkSupported("cover") && root.linkGranted("cover")
        if (key === "appIcon")
            return root.linkSupported("appIcons") && root.linkGranted("appIcons")
        if (key === "hostGlassLink")
            return root.linkSupported("appearance") && root.linkGranted("appearance")
        return false
    }

    function linkSubtitle(key, okText) {
        if (key === "coverFallback") {
            if (!root.linkGranted("cover"))
                return qsTr("未授权：请在插件管理 → 插件授权中允许")
            if (!root.linkSupported("cover"))
                return qsTr("当前宿主未开放封面兜底接口")
        } else if (key === "appIcon") {
            if (!root.linkGranted("appIcons"))
                return qsTr("未授权：请在插件管理 → 插件授权中允许")
            if (!root.linkSupported("appIcons"))
                return qsTr("当前宿主未开放应用图标接口")
        } else if (key === "hostGlassLink") {
            if (!root.linkGranted("appearance"))
                return qsTr("未授权：请在插件管理 → 插件授权中允许")
            if (!root.linkSupported("appearance"))
                return qsTr("当前宿主未开放浮层材质覆盖")
        }
        return okText
    }
    function linkSupportKey(key) {
        return key === "coverFallback" ? "cover" : (key === "appIcon" ? "appIcons" : "appearance")
    }
    function linkActive(key) {
        const a = root.linkState && root.linkState.active ? root.linkState.active : {}
        // 后端 linkStatus().active 的键是 hostGlass，设置项键名是 hostGlassLink；
        // 不映射会导致浮层材质联动实际生效却一直显示「待生效」。
        const activeKey = key === "hostGlassLink" ? "hostGlass" : key
        return a[activeKey] === true
    }
    function linkStateLabel(key, label) {
        const sk = root.linkSupportKey(key)
        if (!root.linkSupported(sk))
            return label + qsTr("：不支持")
        if (!root.linkGranted(sk))
            return label + qsTr("：未授权")
        if (!root.linkPrefs || root.linkPrefs[key] !== true)
            return label + qsTr("：未开启")
        if (key === "hostGlassLink" && root.linkState && root.linkState.themeActive === false)
            return label + qsTr("：待启用主题")
        return label + (root.linkActive(key) ? qsTr("：已生效") : qsTr("：待生效"))
    }
    function linkStatusSummary() {
        return [
            root.linkStateLabel("coverFallback", qsTr("封面兜底")),
            root.linkStateLabel("appIcon", qsTr("应用图标")),
            root.linkStateLabel("hostGlassLink", qsTr("浮层材质"))
        ].join(" · ")
    }
    function resetLinkDefaults() {
        if (root.linkBusy)
            return
        root.linkBusy = true
        root.runCommand("huawei.link-reset", {}, function (res) {
            if (!root)
                return
            root.linkBusy = false
            if (res && typeof res === "object") {
                root.linkState = res
                if (res.prefs && typeof res.prefs === "object")
                    root.linkPrefs = res.prefs
            } else {
                root.loadLinkStatus()
            }
            root.showNotice(qsTr("已恢复默认联动设置"))
        })
    }

    function hostVal(domain, key, fallback) {
        const group = root.hostPrefs ? root.hostPrefs[domain] : null
        if (!group || group[key] === undefined || group[key] === null)
            return fallback
        return group[key]
    }

    function hostAvailable(domain, key) {
        if (!root.hostPrefsReady || !root.plugin || !root.plugin.settings)
            return false
        const group = root.hostPrefs ? root.hostPrefs[domain] : null
        return !!group && group[key] !== undefined && group[key] !== null
    }

    function patchHost(domain, patch) {
        if (!root.plugin || !root.plugin.settings || typeof root.plugin.settings.update !== "function")
            return
        const next = Object.assign({}, root.hostPrefs)
        next[domain] = Object.assign({}, next[domain] || {}, patch)
        root.hostPrefs = next
        try {
            const op = root.plugin.settings.update(domain, patch)
            root.settleOperation(op, function (ok) {
                if (!root)
                    return
                if (ok) {
                    root.hostMessage = ""
                    if (op.result)
                        root.applyHostValues(domain, op.result)
                } else {
                    root.hostMessage = qsTr("宿主设置写入失败，已重新读取当前值。")
                    root.readHostDomain(domain)
                }
            })
        } catch (error) {
            root.hostMessage = qsTr("宿主设置写入失败，已重新读取当前值。")
            root.readHostDomain(domain)
        }
    }

    function openHostSettings() {
        try {
            const nav = root.plugin && root.plugin.ui ? root.plugin.ui.navigation : null
            if (nav && typeof nav.navigate === "function") {
                const op = nav.navigate({ name: "settings" })
                root.settleOperation(op, function (ok) {
                    if (!root)
                        return
                    if (!ok)
                        root.hostMessage = qsTr("未能打开宿主设置页，请从左侧「设置」进入。")
                })
            } else {
                root.hostMessage = qsTr("当前宿主未开放页面导航，请从左侧「设置」进入。")
            }
        } catch (error) {
            root.hostMessage = qsTr("未能打开宿主设置页，请从左侧「设置」进入。")
        }
    }

    function snapshotHas(scope, part, res) {
        const src = res ? (scope === "theme" ? res.theme : res.skin) : null
        if (!src || typeof src !== "object")
            return false
        for (const k in part) {
            const a = src[k]
            const b = part[k]
            if (typeof b === "number") {
                if (typeof a !== "number" || Math.abs(a - b) > 0.51)
                    return false
            } else if (typeof b === "boolean") {
                if (a !== b)
                    return false
            } else if (String(a) !== String(b)) {
                return false
            }
        }
        return true
    }

    function patch(scope, part, attempt, done) {
        // 本地先乐观合并一次，滑块/开关即时响应；随后等宿主落盘回执确认（或回退）。
        const finish = typeof done === "function" ? done : null
        if (scope === "theme") {
            const next = Object.assign({}, root.theme)
            for (const k in part) next[k] = part[k]
            root.theme = next
        } else {
            const nextS = Object.assign({}, root.skin)
            for (const k in part) nextS[k] = part[k]
            root.skin = nextS
        }
        if (!root.plugin || typeof root.plugin.executeCommand !== "function") {
            if (finish) finish(false)
            return
        }
        root.patchSeq += 1
        const token = root.patchSeq
        root.pending = { scope: scope, part: part, token: token, done: finish }
        root.pendingTries = 0
        confirmTimer.restart()
        root.runCommand("huawei.config-patch", { scope: scope, part: part }, function (res) {
            if (!root || !root.pending || root.pending.token !== token)
                return
            const tries = typeof attempt === "number" ? attempt : 0
            if (res && res.ok === true)
                return
            // 宿主忙（上一笔还在落盘）时短暂退避重试；校验失败则立刻用真实快照回退。
            if (res && res.error === "" && tries < 3) {
                retryTimer.attempt = tries + 1
                retryTimer.restart()
                return
            }
            if (res && res.snapshot)
                root.applySnapshot(res.snapshot)
            const cb = root.pending.done
            root.pending = null
            confirmTimer.stop()
            if (cb) cb(false)
        })
    }

    // 1.2.4：整套主题预设（先写 theme，确认落盘后再写 skin，避免宿主单写队列冲突）。
    function detectDesignPreset() {
        const cur = {
            redGlow: Number(root.theme && root.theme.redGlow !== undefined ? root.theme.redGlow : 45),
            brand: root.theme && root.theme.brand !== undefined ? root.theme.brand === true : true,
            backgroundShade: Math.round(Number(root.tv("backgroundShade", 0))),
            transparency: Math.round(Number(root.tv("transparency", 0))),
            windowFrosted: root.tv("windowFrosted", false) === true,
            floatingFrosted: root.tv("floatingFrosted", false) === true,
            matteTint: root.sv("matteTint", true) !== false,
            coverTilt: root.sv("coverTilt", true) === true,
            performanceMode: String(root.sv("performanceMode", "auto"))
        }
        const keys = ["huawei", "minimal", "saver"]
        for (let i = 0; i < keys.length; i++) {
            const p = root.designPresets[keys[i]]
            if (!p) continue
            if (Number(p.theme.redGlow) === cur.redGlow && p.theme.brand === cur.brand
                && Math.round(Number(p.theme.backgroundShade || 0)) === cur.backgroundShade
                && Math.round(Number(p.theme.transparency || 0)) === cur.transparency
                && (p.theme.windowFrosted === true) === cur.windowFrosted
                && (p.theme.floatingFrosted === true) === cur.floatingFrosted
                && p.skin.matteTint === cur.matteTint && p.skin.coverTilt === cur.coverTilt
                && String(p.skin.performanceMode) === cur.performanceMode)
                return keys[i]
        }
        return ""
    }
    function applyDesignPreset(name) {
        if (root.applyingPreset)
            return
        const p = root.designPresets[name]
        if (!p)
            return
        root.captureUndo(qsTr("已应用整套预设，可撤销"))
        root.applyingPreset = true
        root.patch("theme", p.theme, 0, function () {
            root.patch("skin", p.skin, 0, function () { root.applyingPreset = false })
        })
    }
    // 1.2.4：歌词排版预设，只改歌词字号/行距/字重/字距四项。
    function detectLyricPreset() {
        const cur = {
            lyricScale: Math.round(Number(root.sv("lyricScale", 120))),
            lyricGap: Math.round(Number(root.sv("lyricGap", 130))),
            lyricWeight: Math.round(Number(root.sv("lyricWeight", 500))),
            lyricLetterSpacing: Number(root.sv("lyricLetterSpacing", 0))
        }
        const keys = ["standard", "soft", "compact"]
        for (let i = 0; i < keys.length; i++) {
            const p = root.lyricPresets[keys[i]]
            if (!p) continue
            if (p.lyricScale === cur.lyricScale && p.lyricGap === cur.lyricGap
                && p.lyricWeight === cur.lyricWeight && Math.abs(p.lyricLetterSpacing - cur.lyricLetterSpacing) < 0.051)
                return keys[i]
        }
        return ""
    }
    function applyLyricPreset(name) {
        const p = root.lyricPresets[name]
        if (!p)
            return
        root.captureUndo(qsTr("已应用歌词预设，可撤销"))
        root.patch("skin", p, 0)
    }
    // 1.2.4 · 撤销上一次应用/恢复默认：只保留最近一次内存快照，不写存储、不新增权限。
    function showNotice(text) {
        root.actionNotice = text || ""
        noticeTimer.restart()
    }
    function captureUndo(label) {
        root.undoSnapshot = root.presetSnapshot()
        root.undoLabel = label || qsTr("已更改设置，可撤销")
        root.actionNotice = ""
        undoTimer.restart()
    }
    function clearUndo() {
        root.undoSnapshot = null
        root.undoLabel = ""
        undoTimer.stop()
    }
    function undoLastChange() {
        if (!root.undoSnapshot || root.applyingPreset || root.presetBusy)
            return
        const snap = root.undoSnapshot
        root.applyingPreset = true
        root.patch("theme", snap.theme, 0, function (okTheme) {
            if (!okTheme) {
                root.applyingPreset = false
                root.presetMessage = qsTr("撤销失败，已回读实际配置。")
                return
            }
            root.patch("skin", snap.skin, 0, function (okSkin) {
                root.applyingPreset = false
                if (okSkin) {
                    root.clearUndo()
                    root.presetMessage = ""
                    root.showNotice(qsTr("已撤销上一次更改"))
                } else {
                    root.presetMessage = qsTr("撤销失败，已回读实际配置。")
                }
            })
        })
    }
    function resetThemePage() {
        root.captureUndo(qsTr("已恢复主题氛围默认，可撤销"))
        root.patch("theme", root.hostStandardTheme ? { redGlow: 45, brand: true } : { redGlow: 45, brand: true, colorMode: "default", backgroundShade: 0 })
    }
    function resetPlayerPage() {
        root.captureUndo(qsTr("已恢复播放页与歌词默认，可撤销"))
        root.patch("skin", {
            matteTint: true, coverTilt: true, wheel: true,
            lyricScale: 120, lyricGap: 130, lyricWeight: 500, lyricLetterSpacing: 0,
            uiFontFamily: "", lyricSecondaryColor: "", lyricSecondaryUseCover: false
        })
    }
    function resetPerformancePage() {
        root.captureUndo(qsTr("已恢复性能默认，可撤销"))
        root.patch("skin", { performanceMode: "auto" })
    }

    // ── 1.2.4 · 我的预设：保存 / 应用 / 删除主题氛围 + 播放页与歌词 + 性能组合 ──
    function presetSnapshot() {
        return {
            theme: {
                redGlow: Math.round(Number(root.tv("redGlow", 45))),
                brand: root.tv("brand", true) === true,
                // 0.1.17 标准项随预设一起存取，套用预设时外观模式与遮罩一并还原。
                colorMode: String(root.tv("colorMode", "default")),
                backgroundShade: Math.round(Number(root.tv("backgroundShade", 0))),
                transparency: Math.round(Number(root.tv("transparency", 0))),
                windowFrosted: root.tv("windowFrosted", false) === true,
                floatingFrosted: root.tv("floatingFrosted", false) === true
            },
            skin: {
                matteTint: root.sv("matteTint", true) !== false,
                coverTilt: root.sv("coverTilt", true) === true,
                wheel: root.sv("wheel", true) !== false,
                lyricScale: Math.round(Number(root.sv("lyricScale", 120))),
                lyricGap: Math.round(Number(root.sv("lyricGap", 130))),
                lyricWeight: Math.round(Number(root.sv("lyricWeight", 500))),
                lyricLetterSpacing: Number(root.sv("lyricLetterSpacing", 0)),
                uiFontFamily: String(root.sv("uiFontFamily", "")),
                lyricSecondaryColor: String(root.sv("lyricSecondaryColor", "")),
                lyricSecondaryUseCover: root.sv("lyricSecondaryUseCover", false) === true,
                performanceMode: String(root.sv("performanceMode", "auto"))
            }
        }
    }
    function presetValuesEqual(a, b) {
        if (typeof b === "number")
            return typeof a === "number" && Math.abs(a - b) <= 0.51
        if (typeof b === "boolean")
            return a === b
        return String(a == null ? "" : a) === String(b == null ? "" : b)
    }
    function detectCustomPreset() {
        const list = root.customPresets || []
        if (list.length === 0)
            return ""
        const cur = root.presetSnapshot()
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (!p || !p.theme || !p.skin)
                continue
            let same = true
            for (const k in p.theme) {
                if (!root.presetValuesEqual(cur.theme[k], p.theme[k])) { same = false; break }
            }
            if (same) {
                for (const k in p.skin) {
                    if (!root.presetValuesEqual(cur.skin[k], p.skin[k])) { same = false; break }
                }
            }
            if (same)
                return String(p.id || "")
        }
        return ""
    }
    function loadPresets() {
        root.runCommand("huawei.preset-read", {}, function (res) {
            if (!root)
                return
            root.customPresets = res && Array.isArray(res.presets) ? res.presets : []
            root.presetsLoaded = true
        })
    }
    function writePresets(list, okMessage, clearName) {
        if (root.presetBusy)
            return
        root.presetBusy = true
        root.presetMessage = ""
        root.runCommand("huawei.preset-write", { presets: list }, function (res) {
            if (!root)
                return
            root.presetBusy = false
            if (res && res.ok === true) {
                root.customPresets = Array.isArray(res.presets) ? res.presets : list
                root.presetDeleteId = ""
                root.presetOverwriteId = ""
                root.presetRenameId = ""
                if (clearName === true)
                    root.presetName = ""
                root.presetMessage = okMessage || ""
                if (root.customPresets.length > 0) root.presetListOpen = true
            } else {
                root.presetMessage = qsTr("预设保存失败，请稍后重试。")
            }
        })
    }
    function uniquePresetName(base) {
        const list = root.customPresets || []
        const used = {}
        for (let i = 0; i < list.length; i++)
            used[String(list[i].name || "")] = true
        const suffix = qsTr(" 副本")
        const stem = String(base || qsTr("我的预设")).replace(/\s+/g, " ").trim().slice(0, Math.max(1, 24 - suffix.length))
        let candidate = (stem + suffix).slice(0, 24)
        if (!used[candidate])
            return candidate
        let n = 2
        while (n < 100) {
            const tail = suffix + " " + n
            candidate = (stem.slice(0, Math.max(1, 24 - tail.length)) + tail).slice(0, 24)
            if (!used[candidate])
                return candidate
            n += 1
        }
        return (qsTr("我的预设 ") + Date.now()).slice(0, 24)
    }
    function saveCurrentPreset() {
        if (root.presetBusy || root.applyingPreset)
            return
        let name = String(root.presetName || "").replace(/\s+/g, " ").trim().slice(0, 24)
        const list = (root.customPresets || []).slice()
        // 1.2.4 终极大版本：重命名模式优先——保留原 id，只改名称。
        if (root.presetRenameId.length > 0) {
            const renameId = root.presetRenameId
            if (name.length === 0) {
                root.presetMessage = qsTr("请先输入新的预设名称。")
                return
            }
            let renameIndex = -1
            for (let i = 0; i < list.length; i++) {
                if (String(list[i].id || "") === renameId) { renameIndex = i; break }
            }
            if (renameIndex < 0) {
                root.presetRenameId = ""
                root.presetMessage = qsTr("要改名的预设已不存在。")
                return
            }
            for (let i = 0; i < list.length; i++) {
                if (i !== renameIndex && String(list[i].name || "") === name) {
                    root.presetMessage = qsTr("已有同名预设，请换一个名称。")
                    return
                }
            }
            list[renameIndex] = { id: renameId, name: name, theme: list[renameIndex].theme, skin: list[renameIndex].skin }
            root.presetRenameId = ""
            root.presetDeleteId = ""
            root.presetOverwriteId = ""
            root.writePresets(list, qsTr("已重命名预设为「") + name + qsTr("」"), true)
            return
        }
        if (name.length === 0) {
            let n = list.length + 1
            const used = {}
            for (let i = 0; i < list.length; i++) used[String(list[i].name || "")] = true
            while (used[qsTr("我的预设 ") + n]) n += 1
            name = qsTr("我的预设 ") + n
        }
        let index = -1
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].name || "") === name) { index = i; break }
        }
        if (index < 0 && list.length >= 6) {
            root.presetMessage = qsTr("最多保存 6 个预设，请先删除一个旧预设。")
            return
        }
        const snap = root.presetSnapshot()
        const preset = {
            id: index >= 0 ? String(list[index].id || ("preset-" + Date.now())) : ("preset-" + Date.now()),
            name: name,
            theme: snap.theme,
            skin: snap.skin
        }
        if (index >= 0)
            list[index] = preset
        else
            list.push(preset)
        root.presetDeleteId = ""
        root.presetOverwriteId = ""
        root.writePresets(list, index >= 0 ? qsTr("已更新预设「") + name + qsTr("」") : qsTr("已保存预设「") + name + qsTr("」"), true)
    }
    function applyCustomPreset(preset) {
        if (!preset || !preset.theme || !preset.skin || root.applyingPreset || root.presetBusy)
            return
        root.captureUndo(qsTr("已应用预设，可撤销"))
        root.applyingPreset = true
        root.presetDeleteId = ""
        root.presetOverwriteId = ""
        root.presetRenameId = ""
        root.presetMessage = ""
        root.patch("theme", preset.theme, 0, function (okTheme) {
            if (!okTheme) {
                root.applyingPreset = false
                root.presetMessage = qsTr("应用预设失败，已回读实际配置。")
                return
            }
            root.patch("skin", preset.skin, 0, function (okSkin) {
                root.applyingPreset = false
                root.presetMessage = okSkin
                        ? (qsTr("已应用预设「") + String(preset.name || "") + qsTr("」"))
                        : qsTr("应用预设失败，已回读实际配置。")
            })
        })
    }
    // 1.2.4 终极大版本 · 预设管理 2.0：重命名（复用名称输入框）、复制副本、覆盖二次确认。
    function startRenamePreset(preset) {
        if (!preset || root.presetBusy || root.applyingPreset)
            return
        const id = String(preset.id || "")
        if (!id)
            return
        if (root.presetRenameId === id) {
            root.presetRenameId = ""
            root.presetName = ""
            root.presetMessage = ""
            return
        }
        root.presetRenameId = id
        root.presetName = String(preset.name || "")
        root.presetDeleteId = ""
        root.presetOverwriteId = ""
        root.presetMessage = qsTr("正在改名：修改上方名称后点「保存改名」。")
    }
    function duplicateCustomPreset(preset) {
        if (!preset || !preset.theme || !preset.skin || root.presetBusy || root.applyingPreset)
            return
        const list = (root.customPresets || []).slice()
        if (list.length >= 6) {
            root.presetMessage = qsTr("最多保存 6 个预设，请先删除一个旧预设。")
            return
        }
        let src = -1
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].id || "") === String(preset.id || "")) { src = i; break }
        }
        const name = root.uniquePresetName(String(preset.name || ""))
        const copy = {
            id: "preset-" + Date.now() + "-copy",
            name: name,
            theme: preset.theme,
            skin: preset.skin
        }
        if (src >= 0)
            list.splice(src + 1, 0, copy)
        else
            list.push(copy)
        root.presetDeleteId = ""
        root.presetOverwriteId = ""
        root.presetRenameId = ""
        root.writePresets(list, qsTr("已复制预设「") + name + qsTr("」"), false)
    }
    // 1.2.4 修订 · 用当前设置为现有预设重新拍快照（保留原 id 与名称，不新建条目）；二次点击确认覆盖。
    function overwriteCustomPreset(preset) {
        if (!preset || root.presetBusy || root.applyingPreset)
            return
        const id = String(preset.id || "")
        if (!id)
            return
        if (root.presetOverwriteId !== id) {
            root.presetOverwriteId = id
            root.presetDeleteId = ""
            root.presetRenameId = ""
            root.presetMessage = qsTr("再点一次「确认覆盖」用当前设置替换预设「") + String(preset.name || "") + qsTr("」。")
            return
        }
        root.presetOverwriteId = ""
        const list = (root.customPresets || []).slice()
        let index = -1
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].id || "") === id) { index = i; break }
        }
        if (index < 0)
            return
        const snap = root.presetSnapshot()
        const oldName = String(list[index].name || "")
        list[index] = { id: id, name: oldName, theme: snap.theme, skin: snap.skin }
        root.writePresets(list, qsTr("已用当前设置覆盖预设「") + oldName + qsTr("」"), false)
    }
    function deleteCustomPreset(id) {
        if (root.presetBusy || !id)
            return
        if (root.presetDeleteId !== id) {
            root.presetDeleteId = id
            root.presetOverwriteId = ""
            return
        }
        root.presetDeleteId = ""
        const list = (root.customPresets || []).filter(function (p) { return String(p.id || "") !== String(id) })
        root.writePresets(list, qsTr("已删除预设。"), false)
    }
    function presetSummary(p) {
        if (!p || !p.theme || !p.skin)
            return ""
        const mode = String(p.skin.performanceMode || "auto")
        const modeLabel = mode === "saver" ? qsTr("省电") : (mode === "smooth" ? qsTr("流畅") : qsTr("自动"))
        const parts = [
            qsTr("红余光 ") + String(Math.round(Number(p.theme.redGlow) || 0)),
            p.theme.brand === true ? qsTr("品牌开") : qsTr("品牌关"),
            qsTr("遮罩 ") + String(Math.round(Number(p.theme.backgroundShade) || 0)),
            p.skin.matteTint === true ? qsTr("哑光") : qsTr("纯色"),
            p.skin.coverTilt === true ? qsTr("倾斜") : qsTr("无倾斜"),
            qsTr("字号 ") + String(Math.round(Number(p.skin.lyricScale) || 120)) + "%",
            modeLabel
        ]
        if (Number(p.theme.transparency || 0) > 0)
            parts.splice(3, 0, qsTr("通透 ") + String(Math.round(Number(p.theme.transparency) || 0)))
        if (p.theme.windowFrosted === true || p.theme.floatingFrosted === true)
            parts.splice(Number(p.theme.transparency || 0) > 0 ? 4 : 3, 0, qsTr("毛玻璃"))
        return parts.join(" · ")
    }

    // ── 1.2.4 · 设置项搜索：只在多页（完整四页）入口显示 ──
    function settingRows() {
        return [
            { key: "designPreset", tab: 0, title: qsTr("一键套用预设"), subtitle: qsTr("华为默认 / 通透极简 / 省电低调"), keywords: qsTr("主题 预设 整套 华为默认 通透 省电") },
            { key: "customPresets", tab: 0, title: qsTr("我的预设"), subtitle: qsTr("保存并应用主题、播放页与性能组合"), keywords: qsTr("预设 自定义 保存 应用 删除 覆盖 改名 重命名 复制 副本 缩略 色点") },
            { key: "colorMode", tab: 0, title: qsTr("深浅色模式"), subtitle: qsTr("主题默认 / 跟随软件设置 / 浅色 / 深色"), keywords: qsTr("深浅色 深色 浅色 暗色 日间 夜间 模式") },
            { key: "backgroundShade", tab: 0, title: qsTr("背景遮罩"), subtitle: qsTr("主界面与播放页背景压暗程度"), keywords: qsTr("遮罩 压暗 背景 变暗 加深") },
            { key: "redGlow", tab: 0, title: qsTr("华为红余光"), subtitle: qsTr("主题页顶部红色光晕强度"), keywords: qsTr("红光 光晕 余光 主题") },
            { key: "brand", tab: 0, title: qsTr("品牌水印"), subtitle: qsTr("显示侧栏品牌图标与字标"), keywords: qsTr("侧栏 品牌 图标 字标") },
            { key: "matteTint", tab: 1, title: qsTr("专辑哑光变色"), subtitle: qsTr("跟随当前专辑主色的低饱和哑光底色"), keywords: qsTr("播放页 底色 封面 哑光") },
            { key: "coverAccentOn", tab: 1, title: qsTr("封面副色点缀"), subtitle: qsTr("用封面副色点缀进度条光晕与收藏心"), keywords: qsTr("封面 副色 取色 点缀 光晕 收藏") },
            { key: "coverTilt", tab: 1, title: qsTr("封面倾斜与按压反馈"), subtitle: qsTr("封面的轻微倾斜与按压手感"), keywords: qsTr("封面 倾斜 按压 视差") },
            { key: "wheel", tab: 1, title: qsTr("滚轮手势"), subtitle: qsTr("封面上下切歌，进度条快退 / 快进 5 秒"), keywords: qsTr("滚轮 鼠标 手势 切歌") },
            { key: "lyricPosition", tab: 1, title: qsTr("歌词位置"), subtitle: qsTr("调节歌词在页面中的垂直位置"), keywords: qsTr("歌词 位置 垂直居中 对齐") },
            { key: "hidePassed", tab: 1, title: qsTr("隐藏已播放"), subtitle: qsTr("只显示当前与后续歌词"), keywords: qsTr("歌词 已播放 隐藏") },
            { key: "lyricSecondaryColor", tab: 1, title: qsTr("副行颜色"), subtitle: qsTr("译文、音译等副行颜色"), keywords: qsTr("歌词 译文 音译 颜色") },
            { key: "lyricPlayedColor", tab: 1, title: qsTr("已播字色"), subtitle: qsTr("歌曲已播放部分与逐字高亮"), keywords: qsTr("歌词 已播 字色 颜色") },
            { key: "lyricUnplayedColor", tab: 1, title: qsTr("未播字色"), subtitle: qsTr("未播放歌词的颜色"), keywords: qsTr("歌词 未播 字色 颜色") },
            { key: "lyricPreset", tab: 1, title: qsTr("排版预设"), subtitle: qsTr("标准 / 柔和 / 紧凑"), keywords: qsTr("歌词 排版 预设 字号 行距") },
            { key: "lyricScale", tab: 1, title: qsTr("歌词字号"), subtitle: qsTr("调节歌词文字大小"), keywords: qsTr("歌词 字号 大小") },
            { key: "lyricGap", tab: 1, title: qsTr("歌词行距"), subtitle: qsTr("调节歌词行与行之间的距离"), keywords: qsTr("歌词 行距 间距") },
            { key: "lyricWeight", tab: 1, title: qsTr("歌词字重"), subtitle: qsTr("常规 / 中等 / 半粗 / 粗体"), keywords: qsTr("歌词 字重 粗细 字体") },
            { key: "lyricLetterSpacing", tab: 1, title: qsTr("歌词字距"), subtitle: qsTr("紧凑 / 标准 / 宽松 / 更宽"), keywords: qsTr("歌词 字距 间距") },
            { key: "uiFontFamily", tab: 1, title: qsTr("播放页 / 歌词字族"), subtitle: qsTr("鸿蒙、雅黑、思源或系统字体"), keywords: qsTr("字体 字族 播放页 歌词") },
            { key: "performanceMode", tab: 2, title: qsTr("性能档位"), subtitle: qsTr("自动 / 流畅 / 省电"), keywords: qsTr("性能 流畅 省电 自动 帧率 动态 音质") },
            { key: "volumeFade", tab: 3, title: qsTr("音量渐变"), subtitle: qsTr("宿主音量调整渐变开关"), keywords: qsTr("音量 渐变 宿主") },
            { key: "volumeFadeMs", tab: 3, title: qsTr("渐变时长"), subtitle: qsTr("音量渐变持续时间"), keywords: qsTr("音量 渐变 时长 毫秒") },
            { key: "motionEnabled", tab: 3, title: qsTr("全局动效"), subtitle: qsTr("宿主全局动画与过渡效果"), keywords: qsTr("动效 动画 减少动效") },
            { key: "dynamicAlbumCover", tab: 3, title: qsTr("歌词动态封面"), subtitle: qsTr("播放时显示封面动效"), keywords: qsTr("歌词 动态 封面 宿主") },
            { key: "enableScale", tab: 3, title: qsTr("歌词缩放动效"), subtitle: qsTr("当前歌词行轻微放大强调"), keywords: qsTr("歌词 缩放 动效") },
            { key: "windowFrosted", tab: 3, title: qsTr("窗口毛玻璃"), subtitle: qsTr("主窗口背景模糊透出桌面（随主题保存）"), keywords: qsTr("毛玻璃 窗口 模糊 模糊透出") },
            { key: "floatingFrosted", tab: 3, title: qsTr("弹出层毛玻璃"), subtitle: qsTr("弹层与菜单背景模糊（随主题保存）"), keywords: qsTr("毛玻璃 浮层 弹层 菜单 模糊") },
            { key: "miniAlwaysOnTop", tab: 3, title: qsTr("迷你歌词置顶"), subtitle: qsTr("迷你歌词窗口保持在最前"), keywords: qsTr("迷你 歌词 置顶 窗口") },
            { key: "desktopAlwaysOnTop", tab: 3, title: qsTr("桌面歌词置顶"), subtitle: qsTr("桌面歌词窗口保持在最前"), keywords: qsTr("桌面 歌词 置顶 窗口") },
            { key: "coverFallback", tab: 3, title: qsTr("缺封面兜底·华为红"), subtitle: qsTr("缺封面时显示华为红图标"), keywords: qsTr("封面 兜底 缺封面 华为红") },
            { key: "appIcon", tab: 3, title: qsTr("自定义应用图标"), subtitle: qsTr("替换窗口与托盘图标"), keywords: qsTr("应用 图标 托盘 窗口") },
            { key: "hostGlassLink", tab: 3, title: qsTr("宿主浮层材质联动"), subtitle: qsTr("主题生效时微调浮层材质"), keywords: qsTr("浮层 材质 宿主 联动 毛玻璃") },
            { key: "linkReset", tab: 3, title: qsTr("恢复默认联动"), subtitle: qsTr("重置封面兜底、应用图标与浮层材质联动"), keywords: qsTr("联动 恢复 默认 重置 复位 状态 封面 图标 材质") }
        ]
    }
    function filterSettings(query) {
        const q = String(query || "").trim().toLowerCase()
        if (q.length === 0)
            return []
        const tokens = q.split(/\s+/).filter(function (t) { return t.length > 0 })
        const rows = root.settingRows()
        const out = []
        for (let i = 0; i < rows.length; i++) {
            const row = rows[i]
            const hay = [row.title, row.subtitle, row.keywords].join(" ").toLowerCase()
            let ok = true
            for (let j = 0; j < tokens.length; j++) {
                if (hay.indexOf(tokens[j]) < 0) { ok = false; break }
            }
            if (ok)
                out.push(row)
        }
        return out
    }
    function findSettingItem(item, key) {
        if (!item)
            return null
        if (item.objectName === "setting-" + key)
            return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; i++) {
            const hit = root.findSettingItem(kids[i], key)
            if (hit)
                return hit
        }
        return null
    }
    function jumpToSetting(row) {
        if (!row)
            return
        if (root.allowedTabs.indexOf(Number(row.tab)) < 0)
            return
        root.searchQuery = ""
        root.tab = Number(row.tab)
        root.highlightKey = String(row.key || "")
        highlightTimer.restart()
        Qt.callLater(function () {
            if (!root)
                return
            const target = root.findSettingItem(contentHost, row.key)
            if (!target)
                return
            const p = target.mapToItem(mainCol, 0, 0)
            flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), p.y - 96))
        })
    }
    function clearSearch() {
        root.searchQuery = ""
        root.searchIndex = 0
    }
    function moveSearchSelection(delta) {
        const n = root.searchResults.length
        if (n <= 0) {
            root.searchIndex = 0
            return
        }
        root.searchIndex = ((root.searchIndex + delta) % n + n) % n
    }
    function jumpToSelectedSearch() {
        const n = root.searchResults.length
        if (n <= 0)
            return
        const idx = Math.max(0, Math.min(n - 1, root.searchIndex))
        root.jumpToSetting(root.searchResults[idx])
    }

    Timer {
        id: highlightTimer
        interval: 1900
        repeat: false
        onTriggered: root.highlightKey = ""
    }
    Timer {
        id: undoTimer
        interval: 10000
        repeat: false
        onTriggered: {
            root.undoSnapshot = null
            root.undoLabel = ""
        }
    }
    Timer {
        id: noticeTimer
        interval: 3500
        repeat: false
        onTriggered: root.actionNotice = ""
    }
    Timer {
        interval: 3200
        running: root.presetDeleteId.length > 0 || root.presetOverwriteId.length > 0
        onTriggered: {
            root.presetDeleteId = ""
            root.presetOverwriteId = ""
        }
    }

    Timer {
        interval: 4000
        running: root.applyingPreset
        onTriggered: root.applyingPreset = false
    }

    Timer {
        id: retryTimer
        property int attempt: 0
        interval: 160
        repeat: false
        onTriggered: {
            const p = root.pending
            if (!p)
                return
            root.patch(p.scope, p.part, attempt, p.done)
        }
    }

    Timer {
        id: confirmTimer
        interval: 110
        repeat: true
        property bool busy: false
        onTriggered: {
            const p = root.pending
            if (!p) {
                stop()
                return
            }
            if (busy)
                return
            busy = true
            root.pendingTries += 1
            const tries = root.pendingTries
            root.runCommand("huawei.config-read", {}, function (res) {
                busy = false
                if (!root)
                    return
                if (!root.pending || root.pending.token !== p.token) {
                    stop()
                    return
                }
                if (res && root.snapshotHas(p.scope, p.part, res)) {
                    root.applySnapshot(res)
                    root.pending = null
                    stop()
                    if (p.done) p.done(true)
                    return
                }
                if (!res || tries >= 22) {
                    if (res)
                        root.applySnapshot(res)
                    root.pending = null
                    stop()
                    if (p.done) p.done(false)
                }
            })
        }
    }

    Component.onCompleted: {
        root.tab = root.initialTab
        root.loadConfig()
        root.loadPresets()
        if (root.visible && root.tabWatchesHost(root.tab))
            root.startLinkWatch()
    }
    Component.onDestruction: root.stopHostWatch()
    onSearchQueryChanged: root.searchIndex = 0
    // 页面会被宿主复用：从设置面板或播放页改过配置后再回到本页，重新拉一次快照避免显示旧值。
    onVisibleChanged: {
        if (root.visible) {
            root.loadConfig()
            if (root.tabWatchesHost(root.tab))
                root.startLinkWatch()
        } else {
            root.stopHostWatch()
        }
    }
    onTabChanged: {
        // 1.2.4：切页回到该页顶部，避免沿用上一页的滚动位置导致内容错位。
        if (flick) flick.contentY = 0
        // 从歌词显示页切到宿主联动页时要换成全套域订阅，先释放再按当前页重建。
        root.stopHostWatch()
        if (root.visible && root.tabWatchesHost(root.tab))
            root.startLinkWatch()
    }

    Timer {
        interval: 4000
        running: root.visible && !root.loaded
        repeat: true
        onTriggered: if (root.visible && !root.loaded) root.loadConfig()
    }

    // ── 外观中心可复用组件已拆至同目录 Center*.qml，经 host 属性读取 root 状态 ──
    // 鸿蒙 7 风线性图标（华为红描边），按名加载 assets/ 下的 SVG。
    // CenterIcon 已拆至 CenterIcon.qml

    // 1.2.3：外观中心支持 Tab 聚焦 + ←/→/Home/End 切换，不再只有鼠标可点。
    function stepTab(dir) {
        const m = root.tabModel || []
        if (m.length < 2) return
        let idx = 0
        for (let i = 0; i < m.length; ++i)
            if (m[i].tab === root.tab) { idx = i; break }
        root.tab = m[(idx + dir + m.length) % m.length].tab
    }


    // 1.2.4 · 分区恢复默认按钮：只重置当前标签页对应的插件配置，不动其他页面。
    // 宿主注入的主题设置 / 播放页皮肤设置面板底部已有宿主自带的「恢复主题默认 / 恢复默认」，
    // 插件仅在独立设置弹窗（hostPanel=false）显示分区重置，避免宿主面板里出现重复的恢复按钮。
    // CenterResetButton 已拆至 CenterResetButton.qml


    Item {
        id: backdrop
        anchors.fill: parent
        // 嵌入插件设置弹窗时不再画内层画布与顶部红光晕：直接透出宿主弹窗的白色表面，与外框融为一体。
        Rectangle {
            anchors.fill: parent
            visible: false
            radius: 20
            clip: true
            color: style.palPageBg
            border.width: 1
            border.color: style.palCardBorder
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 200
                visible: false
                gradient: Gradient {
                    GradientStop { position: 0; color: style.palAccentWashStrong }
                    GradientStop { position: 1; color: "#00f04438" }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: !root.embedded
            color: style.palPageBg
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            visible: !root.embedded
            height: 200
            gradient: Gradient {
                GradientStop { position: 0; color: style.palAccentWashStrong }
                GradientStop { position: 1; color: "#00f04438" }
            }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: root.sidePad
        anchors.rightMargin: root.sidePad
        anchors.topMargin: root.topPad
        anchors.bottomMargin: root.bottomPad
        contentWidth: width
        contentHeight: mainCol.implicitHeight + (root.embedded ? 0 : 24)
        clip: !root.embedded
        interactive: !root.embedded
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: mainCol
            // 1.2.3：内容列收窄到 640 并水平居中，卡片内滑轨约 600 宽，贴近鸿蒙 7 设置页的紧凑比例。
            width: Math.min(640, flick.width)
            x: Math.max(0, (flick.width - width) / 2)
            spacing: 16

            // 标题 + 标签栏（嵌入弹窗时宿主已显示「插件名 设置」标题，这里只留标签栏）
            Item {
                width: parent.width
                height: root.embedded ? 0 : 64
                visible: !root.embedded
                Column {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Label {
                        text: qsTr("华为外观中心")
                        color: root.fg
                        font: root.hmFont(26, Theme.boldWeight)
                    }
                    Label {
                        text: qsTr("主题氛围、播放页与歌词、性能与宿主联动的统一设置入口，改动实时写入插件设置。")
                        color: root.sub
                        font: root.hmFont(12, Theme.regularWeight)
                    }
                }
            }

            // 1.2.4 · 宿主原生风格页签：去掉分段容器与红色胶囊，改为纯文字 + 选中项底部红线，
            // 和宿主主题设置里的通透观感保持一致。
            Item {
                id: tabBar
                visible: root.allowedTabs.length > 1
                width: parent.width
                height: 42
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: root.dark ? "#16ffffff" : "#10000000"
                }
                Row {
                    id: tabRow
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    spacing: 26
                    Repeater {
                        model: root.tabModel
                        delegate: Item {
                            id: tabChip
                            required property var modelData
                            readonly property bool selected: root.tab === tabChip.modelData.tab
                            activeFocusOnTab: true
                            Accessible.role: Accessible.PageTab
                            Accessible.name: tabChip.modelData.label
                            Accessible.selected: tabChip.selected
                            Accessible.onPressAction: root.tab = tabChip.modelData.tab
                            Keys.onPressed: function (event) {
                                if (event.key === Qt.Key_Left) { event.accepted = true; root.stepTab(-1) }
                                else if (event.key === Qt.Key_Right) { event.accepted = true; root.stepTab(1) }
                                else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    event.accepted = true
                                    root.tab = tabChip.modelData.tab
                                }
                            }
                            width: tabLabel.implicitWidth + 10
                            height: 42
                            Label {
                                id: tabLabel
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabChip.modelData.label
                                color: tabChip.selected ? root.fg : root.sub
                                font: root.hmFont(14, tabChip.selected ? Theme.semiboldWeight : Theme.regularWeight)
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: tabChip.selected ? tabLabel.implicitWidth + 6 : 0
                                height: 2
                                radius: 1
                                color: root.accentRed
                                Behavior on width { enabled: root.motionAllowed; NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
                            }
                            Rectangle {
                                anchors.fill: parent
                                anchors.topMargin: 3
                                anchors.bottomMargin: 5
                                radius: 8
                                color: "transparent"
                                border.width: 1.5
                                border.color: root.accentRed
                                visible: tabChip.activeFocus && !tabChip.selected
                                Accessible.ignored: true
                            }
                            MouseArea {
                                id: tabHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: tabChip.forceActiveFocus()
                                onClicked: root.tab = tabChip.modelData.tab
                            }
                        }
                    }
                }
            }

            // 1.2.4 · 设置项搜索：完整四页弹窗显示；单页嵌入入口（主题设置 / 皮肤设置）自动隐藏。
            Item {
                id: searchBox
                visible: root.allowedTabs.length > 1
                width: parent.width
                height: 40
                Rectangle {
                    id: searchBg
                    anchors.fill: parent
                    radius: 10
                    color: root.dark ? "#2a2a2d" : "#ececee"
                    border.width: searchInput.activeFocus ? 1.5 : 0
                    border.color: root.accentRed
                }
                Shortcut {
                    sequence: "Ctrl+F"
                    enabled: root.visible && root.allowedTabs.length > 1
                    onActivated: {
                        searchInput.forceActiveFocus()
                        searchInput.selectAll()
                    }
                }
                CenterIcon {
                    id: searchIcon
                    name: "icon-search-red"
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                }
                Label {
                    visible: root.searchQuery.length === 0
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("搜索外观设置，例如「歌词」「音质」「省电」")
                    color: root.sub
                    elide: Text.ElideRight
                    font: root.hmFont(13, Theme.regularWeight)
                }
                TextInput {
                    id: searchInput
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 8
                    anchors.right: clearSearchBtn.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.searchQuery
                    color: root.fg
                    selectionColor: root.accentRed
                    selectedTextColor: "#ffffff"
                    selectByMouse: true
                    clip: true
                    font: root.hmFont(13, Theme.mediumWeight)
                    activeFocusOnTab: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: qsTr("搜索外观设置")
                    Accessible.description: qsTr("输入关键词筛选全部设置，上下方向键选择，回车跳转")
                    onTextChanged: if (root.searchQuery !== text) root.searchQuery = text
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Escape) {
                            event.accepted = true
                            root.clearSearch()
                        } else if (event.key === Qt.Key_Down) {
                            event.accepted = true
                            root.moveSearchSelection(1)
                        } else if (event.key === Qt.Key_Up) {
                            event.accepted = true
                            root.moveSearchSelection(-1)
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            root.jumpToSelectedSearch()
                        }
                    }
                }
                Rectangle {
                    id: clearSearchBtn
                    visible: root.searchQuery.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: 12
                    color: (clearSearchHover.containsMouse || clearSearchHover.activeFocus) ? (root.dark ? "#2affffff" : "#14000000") : "transparent"
                    border.width: clearSearchHover.activeFocus ? 1.5 : 0
                    border.color: root.accentRed
                    Label {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.sub
                        font: root.hmFont(16, Theme.mediumWeight)
                    }
                    MouseArea {
                        id: clearSearchHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        activeFocusOnTab: visible
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("清空搜索")
                        Accessible.onPressAction: root.clearSearch()
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                event.accepted = true
                                root.clearSearch()
                                searchInput.forceActiveFocus()
                            }
                        }
                        onPressed: clearSearchHover.forceActiveFocus()
                        onClicked: {
                            root.clearSearch()
                            searchInput.forceActiveFocus()
                        }
                    }
                }
            }

            // 1.2.4 模块升级 · 全局轻提示 / 撤销条：应用预设或恢复默认后 10 秒内可一键撤销。
            Rectangle {
                id: undoBar
                visible: root.undoSnapshot !== null || root.actionNotice.length > 0
                width: parent.width
                height: visible ? 40 : 0
                radius: 12
                color: root.dark ? "#1affffff" : "#0df04438"
                border.width: 1
                border.color: root.accentRed
                Label {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: undoBtn.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.undoSnapshot !== null ? root.undoLabel : root.actionNotice
                    color: root.fg
                    elide: Text.ElideRight
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                EchoSoftButton {
                    id: undoBtn
                    visible: root.undoSnapshot !== null
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    size: EchoControlSize.Compact
                    accent: true
                    colors: Theme.floating
                    text: qsTr("撤销")
                    enabled: !root.applyingPreset && !root.presetBusy
                    Accessible.name: qsTr("撤销上一次更改")
                    onClicked: root.undoLastChange()
                }
            }

            // 搜索结果列表：只在输入关键词时替换下方四页内容。
            Column {
                id: searchResultsCol
                visible: root.allowedTabs.length > 1 && root.searchQuery.trim().length > 0
                width: parent.width
                spacing: 8
                Label {
                    visible: root.searchResults.length > 0
                    text: qsTr("找到 ") + root.searchResults.length + qsTr(" 项设置 · ↑↓ 选择，回车跳转")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    visible: root.searchResults.length === 0
                    Label {
                        width: parent.width
                        text: qsTr("没有找到匹配的设置，换个关键词试试，例如「歌词」「音量」「毛玻璃」。")
                        color: root.sub
                        wrapMode: Text.Wrap
                        font: root.hmFont(13, Theme.regularWeight)
                    }
                }
                Repeater {
                    model: root.searchResults
                    delegate: Rectangle {
                        id: resultRow
                        required property var modelData
                        required property int index
                        readonly property bool selected: index === root.searchIndex
                        width: searchResultsCol.width
                        height: 56
                        radius: 10
                        color: resultRow.selected || resultHover.containsMouse
                               ? (root.dark ? "#18ffffff" : "#0df04438")
                               : "transparent"
                        border.width: resultRow.activeFocus ? 1.5 : 0
                        border.color: root.accentRed
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.selected: resultRow.selected
                        Accessible.name: resultRow.modelData.title + qsTr("，位于") + (root.tabNames[resultRow.modelData.tab] || "")
                        Accessible.onPressAction: root.jumpToSetting(resultRow.modelData)
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                event.accepted = true
                                root.jumpToSetting(resultRow.modelData)
                            } else if (event.key === Qt.Key_Down) {
                                event.accepted = true
                                root.searchIndex = (resultRow.index + 1) % Math.max(1, root.searchResults.length)
                            } else if (event.key === Qt.Key_Up) {
                                event.accepted = true
                                root.searchIndex = (resultRow.index - 1 + Math.max(1, root.searchResults.length)) % Math.max(1, root.searchResults.length)
                            } else if (event.key === Qt.Key_Escape) {
                                event.accepted = true
                                root.clearSearch()
                                searchInput.forceActiveFocus()
                            }
                        }
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            anchors.right: resultTabChip.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Label {
                                width: parent.width
                                text: resultRow.modelData.title
                                color: root.fg
                                elide: Text.ElideRight
                                font: root.hmFont(14, Theme.mediumWeight)
                            }
                            Label {
                                width: parent.width
                                text: resultRow.modelData.subtitle
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                        Rectangle {
                            id: resultTabChip
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: resultTabLabel.implicitWidth + 18
                            height: 24
                            radius: 12
                            color: root.dark ? "#1effffff" : "#12000000"
                            Label {
                                id: resultTabLabel
                                anchors.centerIn: parent
                                text: root.tabNames[resultRow.modelData.tab] || ""
                                color: root.sub
                                font: root.hmFont(11, Theme.mediumWeight)
                            }
                        }
                        MouseArea {
                            id: resultHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: resultRow.forceActiveFocus()
                            onClicked: root.jumpToSetting(resultRow.modelData)
                        }
                    }
                }
            }

            // 嵌在 640 设置弹窗时用 600 固定基线避免切页高度跳动；嵌在宿主抽屉/设置页（baseHeight=0）时
            // 高度跟随当前页自然高度，否则四个标签页全部开放后会按最长的「宿主联动」页留一大片空白。
            Item {
                id: contentHost
                visible: root.searchQuery.trim().length === 0
                width: parent.width
                height: root.embedded
                    ? (root.embeddedMinHeight > 0
                        ? Math.max(root.maxTabHeight, root.embeddedMinHeight - root.topPad - root.bottomPad - (root.allowedTabs.length > 1 ? 65 : 0))
                        : root.tabHeight)
                    : root.tabHeight

            // ── 0 主题氛围（theme 作用域，宿主主题页会同步显示） ──
            Column {
                id: col0
                visible: root.tab === 0
                width: contentHost.width
                y: 0
                spacing: 12
                Label {
                    text: qsTr("整套主题预设")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    CenterChoiceRow {
                        host: root
                        settingKey: "designPreset"
                        icon: "icon-glow"
                        title: qsTr("一键套用预设")
                        subtitle: qsTr("主题氛围与播放页视觉联动应用，之后仍可逐项微调")
                        options: [
                            { value: "huawei", label: qsTr("华为默认") },
                            { value: "minimal", label: qsTr("通透极简") },
                            { value: "saver", label: qsTr("省电低调") }
                        ]
                        value: root.designPreset
                        emptyLabel: qsTr("自定义")
                        onPick: function (next) { root.applyDesignPreset(next) }
                    }
                }
                Item {
                    width: parent.width
                    height: 30
                    Label {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("我的预设")
                        color: root.sub
                        font: root.hmFont(12, Theme.mediumWeight)
                    }
                    EchoSoftButton {
                        id: presetListToggle
                        visible: root.customPresets.length > 0
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        size: EchoControlSize.Small
                        colors: Theme.floating
                        text: (root.customPresets.length === 1 ? qsTr("已保存 1 个预设") : qsTr("已保存 %1 个预设").arg(root.customPresets.length)) + (root.presetListOpen ? qsTr("  ▴") : qsTr("  ▾"))
                        Accessible.name: root.presetListOpen ? qsTr("收起已保存的预设") : qsTr("展开已保存的预设")
                        onClicked: root.presetListOpen = !root.presetListOpen
                    }
                }
                CenterCard {
                    host: root
                    id: customPresetCard
                    settingKey: "customPresets"
                    // 名称输入 + 保存当前组合
                    Item {
                        width: parent.width
                        height: 36
                        Rectangle {
                            id: presetNameBox
                            anchors.left: parent.left
                            anchors.right: savePresetBtn.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            height: 36
                            radius: 6
                            // 宿主原生输入框：静息 5% 墨色、聚焦 7% 墨色 + 华为红焦点描边。
                            color: presetNameInput.activeFocus
                                   ? (root.dark ? "#1affffff" : "#12000000")
                                   : (root.dark ? "#0dffffff" : "#0d000000")
                            border.width: presetNameInput.activeFocus ? 1.5 : 0
                            border.color: root.accentRed
                            Label {
                                visible: root.presetName.length === 0
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.presetRenameId.length > 0 ? qsTr("输入新的预设名称，点右侧保存改名") : qsTr("给当前组合起个名字（可选）")
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(12, Theme.regularWeight)
                            }
                            TextInput {
                                id: presetNameInput
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                maximumLength: 24
                                text: root.presetName
                                color: root.fg
                                selectionColor: root.accentRed
                                selectedTextColor: "#ffffff"
                                selectByMouse: true
                                clip: true
                                font: root.hmFont(13, Theme.mediumWeight)
                                activeFocusOnTab: true
                                Accessible.role: Accessible.EditableText
                                Accessible.name: qsTr("预设名称")
                                onTextChanged: if (root.presetName !== text) root.presetName = text
                                Keys.onReturnPressed: root.saveCurrentPreset()
                                Keys.onEnterPressed: root.saveCurrentPreset()
                                Keys.onEscapePressed: {
                                    if (root.presetRenameId.length > 0) {
                                        root.presetRenameId = ""
                                        root.presetName = ""
                                        root.presetMessage = ""
                                    }
                                }
                            }
                        }
                        EchoButton {
                            id: savePresetBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            colors: Theme.floating
                            text: root.presetBusy ? qsTr("保存中…") : (root.presetRenameId.length > 0 ? qsTr("保存改名") : qsTr("保存当前"))
                            enabled: !root.presetBusy && !root.applyingPreset
                            Accessible.name: root.presetRenameId.length > 0 ? qsTr("保存修改后的预设名称") : qsTr("保存当前设为预设")
                            onClicked: root.saveCurrentPreset()
                        }
                    }
                    Label {
                        visible: root.presetMessage.length > 0
                        width: parent.width
                        text: root.presetMessage
                        color: root.accentRed
                        wrapMode: Text.Wrap
                        font: root.hmFont(11, Theme.mediumWeight)
                    }
                    Label {
                        visible: root.customPresets.length === 0
                        width: parent.width
                        text: qsTr("还没有自定义预设。调好当前主题、播放页与性能后，点右侧「保存当前」。")
                        color: root.sub
                        wrapMode: Text.Wrap
                        font: root.hmFont(12, Theme.regularWeight)
                    }
                    Column {
                        id: presetListBlock
                        visible: root.presetListOpen && root.customPresets.length > 0
                        width: parent.width
                        spacing: 0
                        Repeater {
                            model: root.customPresets
                        delegate: Rectangle {
                            id: presetRow
                            required property var modelData
                            required property int index
                            readonly property bool active: String(modelData.id || "") === root.activeCustomPreset
                            readonly property bool confirmingDelete: String(modelData.id || "") === root.presetDeleteId
                            readonly property bool confirmingOverwrite: String(modelData.id || "") === root.presetOverwriteId
                            readonly property bool renaming: String(modelData.id || "") === root.presetRenameId
                            property int menuIndex: 0
                            function menuLabel(i) {
                                if (i === 0)
                                    return presetRow.renaming ? qsTr("取消改名") : qsTr("改名")
                                if (i === 1)
                                    return qsTr("复制一份")
                                if (i === 2)
                                    return presetRow.confirmingOverwrite ? qsTr("确认覆盖") : qsTr("覆盖当前设置")
                                return presetRow.confirmingDelete ? qsTr("确认删除") : qsTr("删除预设")
                            }
                            function menuTextColor(i) {
                                if (i === 3)
                                    return root.accentRed
                                if (i === 2 && presetRow.confirmingOverwrite)
                                    return root.accentRed
                                return root.fg
                            }
                            function openPresetMenu() {
                                if (root.presetBusy || root.applyingPreset)
                                    return
                                presetRow.menuIndex = 0
                                presetMenu.open()
                            }
                            function runMenuAction(i) {
                                if (root.presetBusy)
                                    return
                                if (i === 0) {
                                    presetMenu.close()
                                    root.startRenamePreset(presetRow.modelData)
                                    return
                                }
                                if (i === 1) {
                                    presetMenu.close()
                                    root.duplicateCustomPreset(presetRow.modelData)
                                    return
                                }
                                if (i === 2) {
                                    if (root.applyingPreset)
                                        return
                                    const wasConfirm = presetRow.confirmingOverwrite
                                    root.overwriteCustomPreset(presetRow.modelData)
                                    if (wasConfirm)
                                        presetMenu.close()
                                    return
                                }
                                const wasDelete = presetRow.confirmingDelete
                                root.deleteCustomPreset(String(presetRow.modelData.id || ""))
                                if (wasDelete)
                                    presetMenu.close()
                            }
                            width: parent.width
                            // 收成单行 46px：名称 + 状态 + 「应用 / ⋯」，其余操作收进临时菜单，不再长期占掉两块设置行的视线。
                            height: 46
                            color: "transparent"
                            Rectangle {
                                visible: presetRow.active
                                anchors.left: parent.left
                                anchors.leftMargin: 1
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 16
                                radius: 1.5
                                color: root.accentRed
                                opacity: 0.9
                            }
                            Row {
                                id: presetNameRow
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: presetActions.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Label {
                                    width: Math.min(implicitWidth, presetNameRow.width - (currentBadge.visible ? currentBadge.width + presetNameRow.spacing : 0))
                                    text: String(presetRow.modelData.name || "")
                                    color: root.fg
                                    elide: Text.ElideRight
                                    font: root.hmFont(13, Theme.mediumWeight)
                                }
                                Rectangle {
                                    id: currentBadge
                                    visible: presetRow.active
                                    width: 34
                                    height: 18
                                    radius: 9
                                    color: Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.10)
                                    border.width: 1
                                    border.color: Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.42)
                                    Label {
                                        anchors.centerIn: parent
                                        text: qsTr("当前")
                                        color: root.accentRed
                                        font: root.hmFont(9, Theme.mediumWeight)
                                    }
                                }
                            }
                            Row {
                                id: presetActions
                                anchors.right: parent.right
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                EchoSoftButton {
                                    id: applyPresetBtn
                                    visible: !presetRow.active
                                    size: EchoControlSize.Compact
                                    colors: Theme.floating
                                    text: qsTr("应用")
                                    enabled: !presetRow.active && !root.presetBusy && !root.applyingPreset
                                    Accessible.name: qsTr("应用预设") + " " + String(presetRow.modelData.name || "")
                                    onClicked: root.applyCustomPreset(presetRow.modelData)
                                }
                                EchoSoftButton {
                                    id: presetMoreBtn
                                    size: EchoControlSize.Compact
                                    colors: Theme.floating
                                    text: "⋯"
                                    leftPadding: 8
                                    rightPadding: 8
                                    implicitWidth: 32
                                    enabled: !root.presetBusy && !root.applyingPreset
                                    Accessible.name: qsTr("预设更多操作") + " " + String(presetRow.modelData.name || "")
                                    onClicked: {
                                        if (presetMenu.opened)
                                            presetMenu.close()
                                        else
                                            presetRow.openPresetMenu()
                                    }
                                    Keys.onPressed: function (event) {
                                        if (!presetMenu.opened) {
                                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                event.accepted = true
                                                presetRow.openPresetMenu()
                                            }
                                            return
                                        }
                                        if (event.key === Qt.Key_Down) {
                                            event.accepted = true
                                            presetRow.menuIndex = (presetRow.menuIndex + 1) % 4
                                        } else if (event.key === Qt.Key_Up) {
                                            event.accepted = true
                                            presetRow.menuIndex = (presetRow.menuIndex + 3) % 4
                                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                                            event.accepted = true
                                            presetRow.runMenuAction(presetRow.menuIndex)
                                        } else if (event.key === Qt.Key_Escape) {
                                            event.accepted = true
                                            presetMenu.close()
                                        }
                                    }
                                }
                            }
                            Rectangle {
                                visible: presetRow.index < root.customPresets.length - 1
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 12
                                anchors.bottom: parent.bottom
                                height: 1
                                color: root.dark ? "#12ffffff" : "#0e000000"
                            }
                            Popup {
                                id: presetMenu
                                parent: presetRow
                                x: presetRow.width - width
                                y: presetRow.height + 4
                                width: 176
                                padding: 6
                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
                                background: Rectangle {
                                    radius: 10
                                    color: root.dark ? "#262629" : "#ffffff"
                                    border.width: 1
                                    border.color: root.dark ? "#2bffffff" : "#1a000000"
                                }
                                contentItem: Column {
                                    width: presetMenu.availableWidth
                                    spacing: 2
                                    Repeater {
                                        model: [0, 1, 2, 3]
                                        delegate: Rectangle {
                                            id: presetMenuOpt
                                            required property int modelData
                                            required property int index
                                            readonly property bool current: presetRow.menuIndex === index
                                            width: parent ? parent.width : 0
                                            height: 34
                                            radius: 7
                                            color: presetMenuOpt.current
                                                   ? (root.dark ? "#28ffffff" : "#12000000")
                                                   : (presetMenuOptHover.containsMouse ? (root.dark ? "#12ffffff" : "#08000000") : "transparent")
                                            Accessible.role: Accessible.Button
                                            Accessible.name: presetRow.menuLabel(presetMenuOpt.modelData)
                                            Accessible.onPressAction: presetRow.runMenuAction(presetMenuOpt.modelData)
                                            Label {
                                                anchors.left: parent.left
                                                anchors.leftMargin: 10
                                                anchors.right: parent.right
                                                anchors.rightMargin: 10
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: presetRow.menuLabel(presetMenuOpt.modelData)
                                                color: presetRow.menuTextColor(presetMenuOpt.modelData)
                                                elide: Text.ElideRight
                                                font: root.hmFont(12, presetMenuOpt.modelData === 2 && presetRow.confirmingOverwrite || presetMenuOpt.modelData === 3 && presetRow.confirmingDelete ? Theme.semiboldWeight : Theme.regularWeight)
                                            }
                                            MouseArea {
                                                id: presetMenuOptHover
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onEntered: presetRow.menuIndex = presetMenuOpt.index
                                                onClicked: presetRow.runMenuAction(presetMenuOpt.modelData)
                                            }
                                        }
                                    }
                                }
                                onOpened: presetRow.menuIndex = 0
                                onClosed: {
                                    const pid = String(presetRow.modelData.id || "")
                                    if (root.presetDeleteId === pid)
                                        root.presetDeleteId = ""
                                    if (root.presetOverwriteId === pid)
                                        root.presetOverwriteId = ""
                                }
                            }
                        }
                        }
                    }
                }
                Label {
                    visible: !root.hostStandardTheme
                    text: qsTr("外观模式与遮罩 · 随主题保存")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    visible: !root.hostStandardTheme
                    CenterChoiceRow {
                        host: root
                        settingKey: "colorMode"
                        icon: "icon-sun"
                        title: qsTr("深浅色模式")
                        subtitle: qsTr("默认使用主题深色，也可跟随软件设置或强制浅 / 深色")
                        options: [
                            { value: "default", label: qsTr("主题默认") },
                            { value: "inherit", label: qsTr("跟随设置") },
                            { value: "system", label: qsTr("跟随系统") },
                            { value: "light", label: qsTr("浅色") },
                            { value: "dark", label: qsTr("深色") }
                        ]
                        value: String(root.tv("colorMode", "default"))
                        onPick: function (next) { root.patch("theme", { colorMode: next }) }
                    }
                    HmSlider {
                        objectName: "setting-backgroundShade"
                        highlighted: root.highlightKey === "backgroundShade"
                        icon: "icon-opacity"
                        title: qsTr("背景遮罩")
                        value: Math.round(Number(root.tv("backgroundShade", 0)))
                        from: 0
                        to: 85
                        step: 1
                        titleColor: root.fg
                        valueColor: root.sub
                        dark: root.dark
                        width: parent.width
                        onCommit: function (v) { root.patch("theme", { backgroundShade: Math.round(v) }) }
                    }
                }
                Label {
                    text: qsTr("主题页 · 光感与品牌")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    HmSlider {
                        objectName: "setting-redGlow"
                        highlighted: root.highlightKey === "redGlow"
                        icon: "icon-glow"
                        title: qsTr("华为红余光")
                        value: root.tv("redGlow", 45)
                        titleColor: root.fg
                        valueColor: root.sub
                        dark: root.dark
                        width: parent.width
                        onCommit: function (v) { root.patch("theme", { redGlow: Math.round(v) }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "brand"
                        icon: "icon-badge"
                        title: qsTr("品牌水印")
                        subtitle: qsTr("显示侧栏品牌图标与字标")
                        checked: root.tv("brand", true) === true
                        onToggle: function (v) { root.patch("theme", { brand: v }) }
                    }
                }
                CenterResetButton {
                    hostPanel: root.hostPanel
                    dark: root.dark
                    subColor: root.sub
                    accentColor: root.accentRed
                    motionFast: motion.fast
                    fontFn: root.hmFont
                    label: qsTr("恢复本页默认")
                    onReset: root.resetThemePage()
                }
            }

            // ── 1 播放页与歌词（skin 作用域，已合并为一页） ──
            Column {
                id: col1
                visible: root.tab === 1
                width: contentHost.width
                y: 0
                spacing: 12
                Label {
                    text: qsTr("播放页与歌词 · 封面、交互与排版")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    CenterSwitch {
                        host: root
                        settingKey: "matteTint"
                        icon: "icon-cover"
                        title: qsTr("专辑哑光变色")
                        subtitle: qsTr("跟随当前专辑主色的低饱和哑光底色")
                        checked: root.sv("matteTint", true) !== false
                        onToggle: function (v) { root.patch("skin", { matteTint: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "coverAccentOn"
                        icon: "icon-cover"
                        title: qsTr("封面副色点缀")
                        subtitle: qsTr("用封面副色点缀进度条光晕与收藏心，页面主色仍是华为红")
                        checked: root.sv("coverAccentOn", false) === true
                        onToggle: function (v) { root.patch("skin", { coverAccentOn: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "coverTilt"
                        icon: "icon-tilt"
                        title: qsTr("封面倾斜与按压反馈")
                        subtitle: qsTr("仅改变封面的轻微倾斜与按压手感，不叠加背景特效")
                        checked: root.sv("coverTilt", true) === true
                        onToggle: function (v) { root.patch("skin", { coverTilt: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "wheel"
                        icon: "icon-mouse"
                        title: qsTr("滚轮手势")
                        subtitle: qsTr("封面区上下切歌，进度条快退 / 快进 5 秒")
                        checked: root.sv("wheel", true) !== false
                        onToggle: function (v) { root.patch("skin", { wheel: v }) }
                    }
                }
                Label {
                    text: qsTr("歌词显示")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    HmSlider {
                        id: lyricPositionSlider
                        objectName: "setting-lyricPosition"
                        highlighted: root.highlightKey === "lyricPosition"
                        icon: "icon-locate-red"
                        title: qsTr("歌词位置")
                        value: root.hostLyricAlign * 100
                        from: 0
                        to: 100
                        step: 5
                        suffix: "%"
                        valueText: Math.round(lyricPositionSlider.live) === 50 ? qsTr("垂直居中") : ""
                        titleColor: root.fg
                        valueColor: root.sub
                        dark: root.dark
                        width: parent.width
                        onCommit: function (v) { root.patchHost("lyrics", { alignPosition: Math.round(v) / 100 }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "hidePassed"
                        icon: "icon-eye"
                        title: qsTr("隐藏已播放")
                        subtitle: qsTr("只显示当前与后续歌词")
                        enabled: root.hostAvailable("lyrics", "hidePassedLines")
                        checked: root.hostVal("lyrics", "hidePassedLines", false) === true
                        onToggle: function (v) { root.patchHost("lyrics", { hidePassedLines: v }) }
                    }
                    CenterColorRow {
                        host: root
                        settingKey: "lyricSecondaryColor"
                        icon: "icon-translate"
                        title: qsTr("副行颜色")
                        subtitle: qsTr("译文、音译等副行；默认沿用全局设置")
                        swatch: root.lyricSecondarySwatch
                        onReset: root.patch("skin", { lyricSecondaryColor: "", lyricSecondaryUseCover: false })
                        onPick: lyricSecondaryPicker.open()
                    }
                    CenterColorRow {
                        host: root
                        settingKey: "lyricPlayedColor"
                        icon: "icon-text-size"
                        title: qsTr("已播字色")
                        subtitle: qsTr("歌曲已播放部分与逐字高亮")
                        swatch: root.lyricPlayedSwatch
                        onReset: root.patchHost("lyrics", { useCoverColor: false, textColor: "#ffffff" })
                        onPick: lyricPlayedPicker.open()
                    }
                    CenterColorRow {
                        host: root
                        settingKey: "lyricUnplayedColor"
                        icon: "icon-text-size"
                        title: qsTr("未播字色")
                        subtitle: qsTr("未播放歌词的颜色")
                        swatch: root.lyricUnplayedSwatch
                        onReset: root.patchHost("lyrics", { unplayedUseCoverColor: false, unplayedTextColor: Qt.rgba(1, 1, 1, 0.2).toString() })
                        onPick: lyricUnplayedPicker.open()
                    }
                }
                Label {
                    text: qsTr("歌词排版")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    CenterChoiceRow {
                        host: root
                        settingKey: "lyricPreset"
                        icon: "icon-text-size"
                        title: qsTr("排版预设")
                        subtitle: qsTr("一键调整字号、行距、字重与字距，下面仍可继续微调")
                        options: [
                            { value: "standard", label: qsTr("标准") },
                            { value: "soft", label: qsTr("柔和") },
                            { value: "compact", label: qsTr("紧凑") }
                        ]
                        value: root.lyricPreset
                        emptyLabel: qsTr("自定义")
                        onPick: function (next) { root.applyLyricPreset(next) }
                    }
                }
                CenterCard {
                    host: root
                    HmSlider {
                        objectName: "setting-lyricScale"
                        highlighted: root.highlightKey === "lyricScale"
                        icon: "icon-text-size"
                        title: qsTr("歌词字号")
                        value: root.sv("lyricScale", 120)
                        from: 80
                        to: 150
                        step: 1
                        titleColor: root.fg
                        valueColor: root.sub
                        dark: root.dark
                        width: parent.width
                        onCommit: function (v) { root.patch("skin", { lyricScale: Math.round(v) }) }
                    }
                    HmSlider {
                        objectName: "setting-lyricGap"
                        highlighted: root.highlightKey === "lyricGap"
                        icon: "icon-line-gap"
                        title: qsTr("歌词行距")
                        value: root.sv("lyricGap", 130)
                        from: 40
                        to: 200
                        step: 1
                        titleColor: root.fg
                        valueColor: root.sub
                        dark: root.dark
                        width: parent.width
                        onCommit: function (v) { root.patch("skin", { lyricGap: Math.round(v) }) }
                    }
                    CenterChoiceRow {
                        host: root
                        settingKey: "lyricWeight"
                        icon: "icon-text-size"
                        title: qsTr("歌词字重")
                        options: [
                            { value: "400", label: qsTr("常规") },
                            { value: "500", label: qsTr("中等") },
                            { value: "600", label: qsTr("半粗") },
                            { value: "700", label: qsTr("粗体") }
                        ]
                        value: String(root.sv("lyricWeight", 500))
                        onPick: function (next) { root.patch("skin", { lyricWeight: Number(next) }) }
                    }
                    CenterChoiceRow {
                        host: root
                        settingKey: "lyricLetterSpacing"
                        icon: "icon-line-gap"
                        title: qsTr("歌词字距")
                        options: [
                            { value: "-0.5", label: qsTr("紧凑") },
                            { value: "0", label: qsTr("标准") },
                            { value: "1", label: qsTr("宽松") },
                            { value: "2", label: qsTr("更宽") }
                        ]
                        value: String(root.sv("lyricLetterSpacing", 0))
                        onPick: function (next) { root.patch("skin", { lyricLetterSpacing: Number(next) }) }
                    }
                    CenterChoiceRow {
                        host: root
                        settingKey: "uiFontFamily"
                        icon: "icon-text-size"
                        title: qsTr("播放页 / 歌词字族")
                        options: root.uiFontChoices
                        value: String(root.sv("uiFontFamily", ""))
                        onPick: function (next) { root.patch("skin", { uiFontFamily: String(next) }) }
                    }
                }
                CenterResetButton {
                    hostPanel: root.hostPanel
                    dark: root.dark
                    subColor: root.sub
                    accentColor: root.accentRed
                    motionFast: motion.fast
                    fontFn: root.hmFont
                    label: qsTr("恢复本页默认")
                    onReset: root.resetPlayerPage()
                }
            }

            // ── 2 性能 ──
            Column {
                id: col3
                visible: root.tab === 2
                width: contentHost.width
                y: 0
                spacing: 12
                Label {
                    text: qsTr("性能档位 · 实时渲染与省电策略")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: root
                    CenterChoiceRow {
                        host: root
                        settingKey: "performanceMode"
                        icon: "icon-gauge"
                        title: qsTr("性能档位")
                        subtitle: qsTr("决定动态封面、歌词动效与时钟刷新频率")
                        options: [
                            { value: "auto", label: qsTr("自动") },
                            { value: "smooth", label: qsTr("流畅") },
                            { value: "saver", label: qsTr("省电") }
                        ]
                        value: String(root.sv("performanceMode", "auto"))
                        onPick: function (v) { root.patch("skin", { performanceMode: v }) }
                    }
                }
                CenterCard {
                    host: root
                    spacing: 7
                    Label { text: qsTr("档位说明"); color: root.fg; font: root.hmFont(13, Theme.semiboldWeight) }
                    Label { text: qsTr("自动：窗口失焦或最小化时自动降载，回到前台立即恢复实时动画"); color: root.fg; font: root.hmFont(12, Theme.mediumWeight) }
                    Label { text: qsTr("流畅优先：关闭封面 3D 倾斜与指针视差，保留动态封面与基本过渡"); color: root.sub; font: root.hmFont(12, Theme.regularWeight) }
                    Label { text: qsTr("省电：关闭动态封面与重动效，降低时钟刷新频率"); color: root.sub; font: root.hmFont(12, Theme.regularWeight) }
                    Label { text: qsTr("系统「减少动效」开启时，无论哪一档都会停掉动态帧动画"); color: style.textFaint; font: root.hmFont(11, Theme.regularWeight) }
                }
                CenterResetButton {
                    hostPanel: root.hostPanel
                    dark: root.dark
                    subColor: root.sub
                    accentColor: root.accentRed
                    motionFast: motion.fast
                    fontFn: root.hmFont
                    label: qsTr("恢复本页默认")
                    onReset: root.resetPerformancePage()
                }
            }

            // ── 3 宿主联动（1.2.3 生态融合） ──
            Column {
                id: col5
                visible: root.tab === 3
                width: contentHost.width
                y: 0
                spacing: 12

                Label {
                    text: qsTr("宿主偏好与华为联动 · 与宿主设置页实时同步")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                Label {
                    visible: text.length > 0
                    width: parent.width
                    text: root.hostMessage.length > 0
                          ? root.hostMessage
                          : (root.linkState && root.linkState.message ? String(root.linkState.message) : "")
                    color: root.accentRed
                    elide: Text.ElideRight
                    font: root.hmFont(11, Theme.mediumWeight)
                }

                // 1.2.4 模块升级 · 宿主联动状态中心：集中显示三项联动当前状态，并提供恢复默认联动。
                CenterCard {
                    host: root
                    settingKey: "linkReset"
                    Column {
                        width: parent.width
                        spacing: 8
                        Item {
                            width: parent.width
                            height: 32
                            Label {
                                anchors.left: parent.left
                                anchors.right: linkResetBtn.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("联动状态")
                                color: root.fg
                                font: root.hmFont(13, Theme.mediumWeight)
                            }
                            EchoSoftButton {
                                id: linkResetBtn
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                size: EchoControlSize.Compact
                                colors: Theme.floating
                                text: root.linkBusy ? qsTr("处理中…") : qsTr("恢复默认联动")
                                enabled: !root.linkBusy
                                Accessible.name: qsTr("恢复默认联动")
                                onClicked: root.resetLinkDefaults()
                            }
                        }
                        Label {
                            width: parent.width
                            text: root.linkStatusSummary()
                            color: root.sub
                            wrapMode: Text.Wrap
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                        Label {
                            width: parent.width
                            visible: root.linkState && root.linkState.message !== ""
                            text: root.linkState && root.linkState.message ? root.linkState.message : ""
                            color: root.accentRed
                            wrapMode: Text.Wrap
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                }

                Label {
                    text: qsTr("播放与歌词")
                    color: root.sub
                    font: root.hmFont(12, Theme.semiboldWeight)
                }
                CenterCard {
                    host: root
                    CenterSwitch {
                        host: root
                        settingKey: "volumeFade"
                        icon: "icon-volume-red"
                        title: qsTr("音量渐变")
                        enabled: root.hostAvailable("playback", "volumeFade")
                        checked: root.hostVal("playback", "volumeFade", false) === true
                        onToggle: function (v) { root.patchHost("playback", { volumeFade: v }) }
                    }
                    HmSlider {
                        objectName: "setting-volumeFadeMs"
                        highlighted: root.highlightKey === "volumeFadeMs"
                        icon: "icon-wave"
                        title: qsTr("渐变时长")
                        enabled: root.hostAvailable("playback", "volumeFadeMs") && root.hostVal("playback", "volumeFade", false) === true
                        value: Number(root.hostVal("playback", "volumeFadeMs", 150))
                        from: 0
                        to: 1000
                        step: 50
                        suffix: " ms"
                        titleColor: root.fg
                        valueColor: root.sub
                        dark: root.dark
                        width: parent.width
                        onCommit: function (v) { root.patchHost("playback", { volumeFadeMs: Math.round(v) }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "motionEnabled"
                        icon: "icon-pulse"
                        title: qsTr("全局动效")
                        enabled: root.hostAvailable("shell", "motionEnabled")
                        checked: root.hostVal("shell", "motionEnabled", true) === true
                        onToggle: function (v) { root.patchHost("shell", { motionEnabled: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "dynamicAlbumCover"
                        icon: "icon-cover"
                        title: qsTr("歌词动态封面")
                        subtitle: qsTr("播放时显示封面动效")
                        enabled: root.hostAvailable("lyrics", "dynamicAlbumCover")
                        checked: root.hostVal("lyrics", "dynamicAlbumCover", false) === true
                        onToggle: function (v) { root.patchHost("lyrics", { dynamicAlbumCover: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "enableScale"
                        icon: "icon-sparkle"
                        title: qsTr("歌词缩放动效")
                        subtitle: qsTr("当前歌词行轻微放大强调")
                        enabled: root.hostAvailable("lyrics", "enableScale")
                        checked: root.hostVal("lyrics", "enableScale", false) === true
                        onToggle: function (v) { root.patchHost("lyrics", { enableScale: v }) }
                    }
                }
                Label {
                    text: qsTr("窗口与悬浮")
                    color: root.sub
                    font: root.hmFont(12, Theme.semiboldWeight)
                }
                CenterCard {
                    host: root
                    CenterSwitch {
                        host: root
                        settingKey: "windowFrosted"
                        icon: "icon-card"
                        title: qsTr("窗口毛玻璃")
                        subtitle: qsTr("主窗口背景模糊透出桌面（随主题保存，不再改动宿主全局设置）")
                        checked: root.tv("windowFrosted", false) === true
                        onToggle: function (v) { root.patch("theme", { windowFrosted: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "floatingFrosted"
                        icon: "icon-droplet"
                        title: qsTr("弹出层毛玻璃")
                        subtitle: qsTr("弹层与菜单背景模糊（随主题保存，「宿主浮层材质联动」依赖它）")
                        checked: root.tv("floatingFrosted", false) === true
                        onToggle: function (v) { root.patch("theme", { floatingFrosted: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "miniAlwaysOnTop"
                        icon: "icon-pin"
                        title: qsTr("迷你歌词置顶")
                        subtitle: qsTr("迷你歌词窗口保持在最前")
                        enabled: root.hostAvailable("mini", "alwaysOnTop")
                        checked: root.hostVal("mini", "alwaysOnTop", false) === true
                        onToggle: function (v) { root.patchHost("mini", { alwaysOnTop: v }) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "desktopAlwaysOnTop"
                        icon: "icon-locate-red"
                        title: qsTr("桌面歌词置顶")
                        subtitle: qsTr("桌面歌词窗口保持在最前")
                        enabled: root.hostAvailable("desktop", "alwaysOnTop")
                        checked: root.hostVal("desktop", "alwaysOnTop", false) === true
                        onToggle: function (v) { root.patchHost("desktop", { alwaysOnTop: v }) }
                    }
                }
                Label {
                    text: qsTr("华为外观联动")
                    color: root.sub
                    font: root.hmFont(12, Theme.semiboldWeight)
                }
                CenterCard {
                    host: root
                    CenterSwitch {
                        host: root
                        settingKey: "coverFallback"
                        icon: "icon-glow"
                        title: qsTr("缺封面兜底·华为红")
                        subtitle: root.linkSubtitle("coverFallback", qsTr("缺封面时显示华为红图标"))
                        enabled: root.linkUsable("coverFallback") && !root.linkBusy
                        checked: root.linkPrefs.coverFallback === true
                        onToggle: function (v) { root.patchLink("coverFallback", v) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "appIcon"
                        icon: "icon-badge"
                        title: qsTr("自定义应用图标")
                        subtitle: root.linkSubtitle("appIcon", qsTr("替换窗口与托盘图标"))
                        enabled: root.linkUsable("appIcon") && !root.linkBusy
                        checked: root.linkPrefs.appIcon === true
                        onToggle: function (v) { root.patchLink("appIcon", v) }
                    }
                    CenterSwitch {
                        host: root
                        settingKey: "hostGlassLink"
                        icon: "icon-droplet"
                        title: qsTr("宿主浮层材质联动")
                        subtitle: root.linkSubtitle("hostGlassLink", qsTr("微调浮层玻璃参数，需先开启「弹出层毛玻璃」"))
                        enabled: root.linkUsable("hostGlassLink") && !root.linkBusy
                        checked: root.linkPrefs.hostGlassLink === true
                        onToggle: function (v) { root.patchLink("hostGlassLink", v) }
                    }
                }

                Item {
                    width: parent.width
                    height: 64
                    Label {
                        anchors.left: parent.left
                        anchors.right: hostOpenBtn.left
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 9
                        text: qsTr("更多宿主设置")
                        color: root.fg
                        elide: Text.ElideRight
                        font: root.hmFont(15, Theme.semiboldWeight)
                    }
                    Label {
                        anchors.left: parent.left
                        anchors.right: hostOpenBtn.left
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 34
                        text: qsTr("音质、歌词外观、透明磨砂、Mini 布局等")
                        color: root.sub
                        elide: Text.ElideRight
                        font: root.hmFont(11, Theme.regularWeight)
                    }
                    EchoSoftButton {
                        id: hostOpenBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        colors: Theme.floating
                        text: qsTr("打开设置")
                        Accessible.name: qsTr("打开宿主设置")
                        onClicked: root.openHostSettings()
                    }
                }
            }
            }
        }
    }

    // 1.2.3 · 歌词显示颜色选择器（复用宿主 EchoColorPickerDialog，风格与宿主设置一致）。
    EchoPopupLoader {
        id: lyricSecondaryPicker
        hostItem: root
        sourceComponent: Component {
            EchoColorPickerDialog {
                objectName: "huaweiLyricSecondaryColorPicker"
                title: qsTr("选择副行颜色")
                value: root.opaqueHex(root.lyricSecondarySwatch)
                presets: ["#31cfa1", "#b9b9b9", "#ffffff", "#ffd166", "#ef476f", "#118ab2", "#8b5cf6", "#f97316", "#22c55e", "#60a5fa", "#f43f5e", "#0f172a"]
                dynamicLabel: qsTr("跟随封面取色")
                dynamicColor: root.coverAccent
                dynamicSelected: root.sv("lyricSecondaryUseCover", false) === true
                onConfirmed: function (value) { root.patch("skin", { lyricSecondaryUseCover: false, lyricSecondaryColor: value }) }
                onDynamicConfirmed: function () { root.patch("skin", { lyricSecondaryColor: "", lyricSecondaryUseCover: true }) }
            }
        }
    }
    EchoPopupLoader {
        id: lyricPlayedPicker
        hostItem: root
        sourceComponent: Component {
            EchoColorPickerDialog {
                objectName: "huaweiLyricPlayedColorPicker"
                title: qsTr("选择已播字色")
                value: root.opaqueHex(root.lyricPlayedSwatch)
                presets: ["#ffffff", "#31cfa1", "#0071e3", "#ffcc00", "#ff6b6b", "#ec4899", "#8b5cf6", "#3b82f6", "#14b8a6", "#f97316", "#a3e635", "#94a3b8"]
                dynamicLabel: qsTr("封面主题色")
                dynamicColor: root.coverAccent
                dynamicSelected: root.hostVal("lyrics", "useCoverColor", false) === true
                onConfirmed: function (value) { root.patchHost("lyrics", { textColor: value, useCoverColor: false }) }
                onDynamicConfirmed: function () { root.patchHost("lyrics", { textColor: "", useCoverColor: true }) }
            }
        }
    }
    EchoPopupLoader {
        id: lyricUnplayedPicker
        hostItem: root
        sourceComponent: Component {
            EchoColorPickerDialog {
                objectName: "huaweiLyricUnplayedColorPicker"
                title: qsTr("选择未播字色")
                value: root.opaqueHex(root.lyricUnplayedSwatch)
                presets: ["#ffffff", "#b9b9b9", "#31cfa1", "#0071e3", "#ffcc00", "#ff6b6b", "#ec4899", "#8b5cf6", "#3b82f6", "#14b8a6", "#f97316", "#94a3b8"]
                dynamicLabel: qsTr("封面主题色")
                dynamicColor: root.coverAccent
                dynamicSelected: root.hostVal("lyrics", "unplayedUseCoverColor", false) === true
                onConfirmed: function (value) { root.patchHost("lyrics", { unplayedTextColor: value, unplayedUseCoverColor: false }) }
                onDynamicConfirmed: function () { root.patchHost("lyrics", { unplayedTextColor: "", unplayedUseCoverColor: true }) }
            }
        }
    }
}