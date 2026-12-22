pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Controls
import EchoMusic.Theme
import EchoMusic.PluginSdk

// 1.2.3 · 华为外观中心：把主题页设置、播放页设置、歌词、性能与快捷键收进同一张插件页。
// 读写通过 entry.mjs 的 huawei.config-read / huawei.config-patch 桥（themeLease / skinLease 各自的 configuration）。
Item {
    id: root
    HmStyle { id: style }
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
    // 1.2.3 · 整体化：同一个外观中心组件同时服务插件设置弹窗、宿主主题设置与换肤设置。
    // 1.2.3 · 统一外观中心：插件设置弹窗、宿主主题设置与换肤设置共用全部五页；
    // allowedTabs 默认五页全开（歌词页已并入播放页与歌词）；initialTab 指定入口默认页；
    // embeddedMinHeight 为嵌入时的最小内容高度（插件设置弹窗用 600 固定基线，宿主设置面板天然高度传 0）。
    property var allowedTabs: [0, 1, 2, 3, 4]
    property int initialTab: 0
    property real embeddedMinHeight: 600
    readonly property int sidePad: root.hostPanel ? 0 : (root.embedded ? 20 : 36)
    readonly property int topPad: root.hostPanel ? 4 : (root.embedded ? 18 : 28)
    readonly property int bottomPad: root.hostPanel ? 8 : (root.embedded ? 18 : 12)
    // 嵌入画布固定基线（与 AppearanceCenterSettings.baseHeight 保持一致），单位逻辑像素。
    readonly property real embeddedBaseHeight: 600
    readonly property real maxTabHeight: {
        const cols = [col0, col1, col3, col4, col5]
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
        : root.tab === 3 ? col4.implicitHeight
        : col5.implicitHeight
    implicitHeight: root.embedded ? mainCol.implicitHeight + root.topPad + root.bottomPad : 0

    readonly property bool dark: root.plugin && root.plugin.dark === true
    // 嵌入宿主弹窗/面板时走平面模式：不再给设置分组套圆角玻璃卡片，只留细分隔线，直接铺在宿主白底上。
    readonly property bool flatSurface: root.embedded || root.hostPanel
    readonly property color fg: root.dark ? style.textPrimary : "#211d20"
    readonly property color sub: root.dark ? style.textSecondary : "#746d72"
    readonly property color accentRed: style.accent

    property var theme: ({})
    property var skin: ({})
    property int tab: 0
    property bool loaded: false
    // 未落盘的乐观补丁：宿主的 configuration.patch 是异步持久化，values 要等落盘后才更新。
    property var pending: null
    property int patchSeq: 0
    property int pendingTries: 0

    // 1.2.3 · 生态融合：宿主联动页数据（插件侧联动偏好 + 宿主设置实时读写/观察）。
    property var linkPrefs: ({ coverFallback: true, appIcon: false, hostGlassLink: false, footprints: true })
    property var linkState: ({ support: {}, granted: {}, active: {}, message: "" })
    property bool linkBusy: false
    property var hostPrefs: ({ playback: {}, shell: {}, appearance: {}, lyrics: {}, mini: {}, desktop: {} })
    property bool hostPrefsReady: false
    property var hostLeases: []
    property bool hostWatching: false
    property string hostMessage: ""
    readonly property var hostDomains: ["playback", "shell", "appearance", "lyrics", "mini", "desktop"]

    readonly property var tabNames: [qsTr("主题氛围"), qsTr("播放页与歌词"), qsTr("性能"), qsTr("快捷键"), qsTr("宿主联动")]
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
    readonly property color lyricPlayedSwatch: root.hostLyricColor("textColor", "useCoverColor", "playedColor", "followCoverColor", "#ffffff")
    readonly property color lyricUnplayedSwatch: root.hostLyricColor("unplayedTextColor", "unplayedUseCoverColor", "unplayedColor", "unplayedFollowCoverColor", "#e6d8d0d5")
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
            let finished = false
            const settle = function () {
                if (finished)
                    return
                finished = true
                // 宿主操作对象可能同步完成，也可能稍后发 completed；只结算一次并断开回连，避免定时器/页面被悬挂或重复回调。
                try { if (op.completed && typeof op.completed.disconnect === "function") op.completed.disconnect(settle) } catch (error) {}
                if (Number(op.state) === EchoPluginOperation.Failed) {
                    done(null)
                    return
                }
                done(op.result == null ? null : op.result)
            }
            if (op.completed && typeof op.completed.connect === "function")
                op.completed.connect(settle)
            if (typeof op.state === "number" && op.state >= 2)
                settle()
            else if (!op.completed)
                settle()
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
        if (!op) {
            cb(false)
            return
        }
        let done = false
        const settle = function () {
            if (done)
                return
            done = true
            cb(Number(op.state) === 2)
        }
        if (op.completed && typeof op.completed.connect === "function")
            op.completed.connect(settle)
        if (typeof op.state === "number" && op.state >= 2)
            settle()
        else if (!op.completed)
            settle()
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
        return tab === 1 || tab === 4
    }
    function startLinkWatch() {
        if (!root.plugin || !root.visible || !root.tabWatchesHost(root.tab))
            return
        if (!root.hostWatching) {
            root.hostWatching = true
            const all = root.tab === 4
            const domains = all ? root.hostDomains : ["lyrics"]
            for (let i = 0; i < domains.length; i++) {
                const domain = domains[i]
                root.readHostDomain(domain)
                root.observeHostDomain(domain)
            }
        }
        if (root.tab === 4)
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

    function patch(scope, part, attempt) {
        // 本地先乐观合并一次，滑块/开关即时响应；随后等宿主落盘回执确认（或回退）。
        if (scope === "theme") {
            const next = Object.assign({}, root.theme)
            for (const k in part) next[k] = part[k]
            root.theme = next
        } else {
            const nextS = Object.assign({}, root.skin)
            for (const k in part) nextS[k] = part[k]
            root.skin = nextS
        }
        if (!root.plugin || typeof root.plugin.executeCommand !== "function")
            return
        root.patchSeq += 1
        const token = root.patchSeq
        root.pending = { scope: scope, part: part, token: token }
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
            root.pending = null
            confirmTimer.stop()
        })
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
            root.patch(p.scope, p.part, attempt)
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
                    return
                }
                if (!res || tries >= 22) {
                    if (res)
                        root.applySnapshot(res)
                    root.pending = null
                    stop()
                }
            })
        }
    }

    Component.onCompleted: {
        root.tab = root.initialTab
        root.loadConfig()
        if (root.visible && root.tabWatchesHost(root.tab))
            root.startLinkWatch()
    }
    Component.onDestruction: root.stopHostWatch()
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

    // ── 可复用小控件（内联组件，共享 root 作用域） ──
    // 鸿蒙 7 风线性图标（华为红描边），按名加载 assets/ 下的 SVG。
    component CenterIcon: Image {
        property string name: ""
        width: 20
        height: 20
        visible: name.length > 0
        source: name.length > 0 ? Qt.resolvedUrl("../assets/" + name + ".svg") : ""
        fillMode: Image.PreserveAspectFit
        smooth: true
        Accessible.ignored: true
    }

    // 分组卡片：对应鸿蒙 7 设置页里一张圆角大卡包住一组条目。
    component CenterCard: Rectangle {
        id: ccd
        default property alias content: cbody.data
        property alias spacing: cbody.spacing
        width: parent ? parent.width : 0
        height: cbody.implicitHeight + 40
        radius: root.flatSurface ? 0 : 20
        color: root.flatSurface ? "transparent" : (root.dark ? "#12ffffff" : "#ffffff")
        border.width: root.flatSurface ? 0 : 1
        border.color: root.dark ? "#1cffffff" : "#1a000000"
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            visible: root.flatSurface
            color: root.dark ? "#1effffff" : "#14000000"
        }
        Column {
            id: cbody
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 14
            spacing: 2
        }
    }

    // 1.2.3：外观中心支持 Tab 聚焦 + ←/→/Home/End 切换，不再只有鼠标可点。
    function stepTab(dir) {
        const m = root.tabModel || []
        if (m.length < 2) return
        let idx = 0
        for (let i = 0; i < m.length; ++i)
            if (m[i].tab === root.tab) { idx = i; break }
        root.tab = m[(idx + dir + m.length) % m.length].tab
    }

    component CenterSwitch: Item {
        id: csw
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal toggle(bool next)
        width: parent ? parent.width : 0
        height: csw.subtitle.length > 0 ? Math.max(58, 32 + swSub.implicitHeight + 10) : 48
        opacity: csw.enabled ? 1 : 0.42
        activeFocusOnTab: csw.enabled
        Accessible.role: Accessible.CheckBox
        Accessible.name: csw.title
        Accessible.description: csw.subtitle
        Accessible.checked: csw.checked
        Accessible.onPressAction: if (csw.enabled) csw.toggle(!csw.checked)
        Keys.onPressed: function (event) {
            if (!csw.enabled) return
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true
                csw.toggle(!csw.checked)
            }
        }
        CenterIcon {
            id: swIcon
            name: csw.icon
            x: 0
            y: csw.subtitle.length > 0 ? 9 : 14
        }
        Label {
            anchors.left: swIcon.visible ? swIcon.right : parent.left
            anchors.leftMargin: swIcon.visible ? 12 : 0
            anchors.right: swBox.left
            anchors.rightMargin: 16
            anchors.top: parent.top
            anchors.topMargin: csw.subtitle.length > 0 ? 9 : 0
            anchors.bottom: csw.subtitle.length > 0 ? undefined : parent.bottom
            verticalAlignment: Text.AlignVCenter
            text: csw.title
            color: root.fg
            elide: Text.ElideRight
            font: root.hmFont(14, Theme.mediumWeight)
        }
        Label {
            id: swSub
            visible: csw.subtitle.length > 0
            anchors.left: swIcon.visible ? swIcon.right : parent.left
            anchors.leftMargin: swIcon.visible ? 12 : 0
            anchors.right: swBox.left
            anchors.rightMargin: 16
            anchors.top: parent.top
            anchors.topMargin: 32
            text: csw.subtitle
            color: root.sub
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font: root.hmFont(11, Theme.regularWeight)
        }
        Rectangle {
            id: swBox
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 26
            radius: 13
            color: csw.checked ? root.accentRed : (root.dark ? "#28ffffff" : "#22000000")
            Behavior on color { ColorAnimation { duration: motion.fast } }
            Rectangle {
                width: 20
                height: 20
                radius: 10
                y: 3
                x: csw.checked ? 21 : 3
                color: "#ffffff"
                Behavior on x { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
            }
        Rectangle {
                id: switcherRing
                anchors.fill: swBox
                anchors.margins: -4
                radius: 17
                color: "transparent"
                border.width: 1.5
                border.color: root.accentRed
                visible: csw.activeFocus
                Accessible.ignored: true
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: csw.enabled
            cursorShape: Qt.PointingHandCursor
            onPressed: csw.forceActiveFocus()
            onClicked: csw.toggle(!csw.checked)
        }
    }

    component CenterChips: Item {
        id: cch
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property var options: []
        property string value: ""
        signal pick(string next)
        Accessible.role: Accessible.Grouping
        Accessible.name: cch.title
        width: parent ? parent.width : 0
        height: 94
        CenterIcon {
            id: chIcon
            name: cch.icon
            x: 0
            y: 2
        }
        Label {
            anchors.left: chIcon.visible ? chIcon.right : parent.left
            anchors.leftMargin: chIcon.visible ? 12 : 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 1
            text: cch.title
            color: root.fg
            font: root.hmFont(14, Theme.mediumWeight)
        }
        Label {
            visible: cch.subtitle.length > 0
            anchors.left: chIcon.visible ? chIcon.right : parent.left
            anchors.leftMargin: chIcon.visible ? 12 : 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 25
            text: cch.subtitle
            color: root.sub
            elide: Text.ElideRight
            font: root.hmFont(11, Theme.regularWeight)
        }
        Row {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            spacing: 8
            Repeater {
                model: cch.options
                delegate: Rectangle {
                    id: optChip
                    required property var modelData
                    readonly property bool selected: cch.value === modelData.value
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: optChip.modelData.label
                    Accessible.checked: optChip.selected
                    Accessible.onPressAction: cch.pick(optChip.modelData.value)
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            cch.pick(optChip.modelData.value)
                        }
                    }
                    width: chipLabel.implicitWidth + 26
                    height: 30
                    radius: 15
                    border.width: optChip.activeFocus ? 2 : 1
                    border.color: optChip.activeFocus ? root.accentRed : (selected ? root.accentRed : (root.dark ? "#26ffffff" : "#1c000000"))
                    color: optHover.pressed ? "#33f04438" : (selected ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, root.dark ? 0.34 : 0.16) : (optHover.containsMouse ? (root.dark ? "#1effffff" : "#10000000") : "transparent"))
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                    Label {
                        id: chipLabel
                        anchors.centerIn: parent
                        text: optChip.modelData.label
                        color: optChip.selected ? root.accentRed : root.sub
                        font: root.hmFont(12, optChip.selected ? Theme.semiboldWeight : Theme.regularWeight)
                    }
                    MouseArea {
                        id: optHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: optChip.forceActiveFocus()
                        onClicked: cch.pick(optChip.modelData.value)
                    }
                }
            }
        }
    }

    // 1.2.3：单行选项（标题在左、胶囊在右），用于外观中心歌词页的字重/字距——
    // 比双行 CenterChips 更紧凑，和其他设置行保持同一水平基线，避免歌词页被撑得过高。
    component CenterChoiceRow: Item {
        id: ccr
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property var options: []
        property string value: ""
        signal pick(string next)
        width: parent ? parent.width : 0
        // 窄面板（播放页右侧皮肤设置）自动改为「标题在上、选项在下」，避免标题被选项胶囊挤到只剩一个字。
        readonly property bool narrow: width > 0 && width < 500
        height: ccr.narrow
                ? (ccr.subtitle.length > 0 ? 84 : 68)
                : (ccr.subtitle.length > 0 ? 58 : 48)
        CenterIcon {
            id: crIcon
            name: ccr.icon
            x: 0
            y: ccr.narrow ? (ccr.subtitle.length > 0 ? 9 : 11) : (ccr.subtitle.length > 0 ? 18 : 14)
        }
        Label {
            id: crTitle
            anchors.left: crIcon.visible ? crIcon.right : parent.left
            anchors.leftMargin: crIcon.visible ? 12 : 0
            anchors.right: ccr.narrow ? parent.right : crRow.left
            anchors.rightMargin: ccr.narrow ? 0 : 12
            anchors.verticalCenter: (!ccr.narrow && ccr.subtitle.length === 0) ? parent.verticalCenter : undefined
            anchors.top: (ccr.narrow || ccr.subtitle.length > 0) ? parent.top : undefined
            anchors.topMargin: ccr.narrow ? 7 : 9
            text: ccr.title
            color: root.fg
            elide: Text.ElideRight
            font: root.hmFont(14, Theme.mediumWeight)
        }
        Label {
            visible: ccr.subtitle.length > 0
            anchors.left: crTitle.left
            anchors.right: crTitle.right
            anchors.top: crTitle.bottom
            anchors.topMargin: 2
            text: ccr.subtitle
            color: root.sub
            elide: Text.ElideRight
            font: root.hmFont(11, Theme.regularWeight)
        }
        Row {
            id: crRow
            anchors.left: ccr.narrow ? crTitle.left : undefined
            anchors.right: ccr.narrow ? undefined : parent.right
            anchors.top: ccr.narrow ? parent.top : undefined
            anchors.topMargin: ccr.narrow ? (ccr.subtitle.length > 0 ? 48 : 32) : 0
            anchors.verticalCenter: ccr.narrow ? undefined : parent.verticalCenter
            spacing: 6
            Repeater {
                model: ccr.options
                delegate: Rectangle {
                    id: crChip
                    required property var modelData
                    readonly property bool selected: ccr.value === String(modelData.value)
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: crChip.modelData.label
                    Accessible.checked: crChip.selected
                    Accessible.onPressAction: ccr.pick(String(crChip.modelData.value))
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            ccr.pick(String(crChip.modelData.value))
                        }
                    }
                    width: crLabel.implicitWidth + 22
                    height: 28
                    radius: 14
                    border.width: crChip.activeFocus ? 2 : 1
                    border.color: crChip.activeFocus ? root.accentRed : (selected ? root.accentRed : (root.dark ? "#26ffffff" : "#1c000000"))
                    color: crHover.pressed ? "#33f04438" : (selected ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, root.dark ? 0.34 : 0.16) : (crHover.containsMouse ? (root.dark ? "#1effffff" : "#10000000") : "transparent"))
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                    Label {
                        id: crLabel
                        anchors.centerIn: parent
                        text: crChip.modelData.label
                        color: crChip.selected ? root.accentRed : root.sub
                        font: root.hmFont(12, crChip.selected ? Theme.semiboldWeight : Theme.regularWeight)
                    }
                    MouseArea {
                        id: crHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: crChip.forceActiveFocus()
                        onClicked: ccr.pick(String(crChip.modelData.value))
                    }
                }
            }
        }
    }

    // 1.2.3 · 歌词显示字色行：标题在左，「恢复默认 + 更改(带色块)」在右，对应宿主歌词设置的同一套操作；
    // 窄面板（播放页皮肤设置抽屉）自动改为「标题/说明在上、按钮在下」两行布局，避免标题被按钮挤掉。
    component CenterColorRow: Item {
        id: ccr
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property color swatch: "#ffffff"
        signal reset()
        signal pick()
        width: parent ? parent.width : 0
        readonly property bool narrow: width > 0 && width < 500
        height: ccr.narrow
                ? (ccr.subtitle.length > 0 ? 96 : 76)
                : (ccr.subtitle.length > 0 ? 58 : 48)
        CenterIcon {
            id: colorIcon
            name: ccr.icon
            x: 0
            y: ccr.narrow ? (ccr.subtitle.length > 0 ? 9 : 11) : (ccr.subtitle.length > 0 ? 11 : 14)
        }
        Column {
            anchors.left: colorIcon.visible ? colorIcon.right : parent.left
            anchors.leftMargin: colorIcon.visible ? 12 : 0
            anchors.right: ccr.narrow ? parent.right : colorButtons.left
            anchors.rightMargin: ccr.narrow ? 0 : 12
            anchors.top: ccr.narrow ? parent.top : undefined
            anchors.topMargin: ccr.narrow ? 8 : 0
            anchors.verticalCenter: ccr.narrow ? undefined : parent.verticalCenter
            spacing: 2
            Label {
                width: parent.width
                text: ccr.title
                color: root.fg
                elide: Text.ElideRight
                font: root.hmFont(14, Theme.mediumWeight)
            }
            Label {
                width: parent.width
                visible: ccr.subtitle.length > 0
                text: ccr.subtitle
                color: root.sub
                wrapMode: Text.Wrap
                maximumLineCount: ccr.narrow ? 2 : 1
                elide: Text.ElideRight
                font: root.hmFont(11, Theme.regularWeight)
            }
        }
        Row {
            id: colorButtons
            anchors.right: parent.right
            anchors.rightMargin: 0
            anchors.bottom: ccr.narrow ? parent.bottom : undefined
            anchors.bottomMargin: ccr.narrow ? 10 : 0
            anchors.verticalCenter: ccr.narrow ? undefined : parent.verticalCenter
            spacing: 8
            Rectangle {
                id: resetBtn
                width: resetLabel.implicitWidth + 28
                height: 32
                radius: 10
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: ccr.title + qsTr("恢复默认")
                Accessible.onPressAction: ccr.reset()
                color: resetHover.pressed ? "#33f04438" : (resetHover.containsMouse ? (root.dark ? "#24ffffff" : "#14000000") : (root.dark ? "#19ffffff" : "#0d000000"))
                border.width: resetBtn.activeFocus ? 2 : 1
                border.color: resetBtn.activeFocus ? root.accentRed : (root.dark ? "#22ffffff" : "#18000000")
                Behavior on color { ColorAnimation { duration: motion.fast } }
                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        ccr.reset()
                    }
                }
                Label {
                    id: resetLabel
                    anchors.centerIn: parent
                    text: qsTr("恢复默认")
                    color: root.fg
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                MouseArea {
                    id: resetHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: resetBtn.forceActiveFocus()
                    onClicked: ccr.reset()
                }
            }
            Rectangle {
                id: pickBtn
                width: pickBody.implicitWidth + 28
                height: 32
                radius: 10
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: ccr.title + qsTr("更改")
                Accessible.onPressAction: ccr.pick()
                color: pickHover.pressed ? "#33f04438" : (pickHover.containsMouse ? (root.dark ? "#24ffffff" : "#14000000") : (root.dark ? "#19ffffff" : "#0d000000"))
                border.width: pickBtn.activeFocus ? 2 : 1
                border.color: pickBtn.activeFocus ? root.accentRed : (root.dark ? "#22ffffff" : "#18000000")
                Behavior on color { ColorAnimation { duration: motion.fast } }
                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        event.accepted = true
                        ccr.pick()
                    }
                }
                Row {
                    id: pickBody
                    anchors.centerIn: parent
                    spacing: 8
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("更改")
                        color: root.fg
                        font: root.hmFont(12, Theme.mediumWeight)
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22
                        height: 22
                        radius: 7
                        color: ccr.swatch
                        border.width: 1
                        border.color: root.dark ? "#33ffffff" : "#33000000"
                    }
                }
                MouseArea {
                    id: pickHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: pickBtn.forceActiveFocus()
                    onClicked: ccr.pick()
                }
            }
        }
    }

    Item {
        id: backdrop
        anchors.fill: parent
        // 嵌入插件设置弹窗时不再画内层画布与顶部红光晕：直接透出宿主弹窗的白色表面，与外框融为一体。
        Rectangle {
            anchors.fill: parent
            visible: false
            radius: 20
            clip: true
            color: root.dark ? "#141012" : "#f6f2f3"
            border.width: 1
            border.color: root.dark ? "#1cffffff" : "#1a000000"
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 200
                visible: false
                gradient: Gradient {
                    GradientStop { position: 0; color: root.dark ? "#33f04438" : "#1ff04438" }
                    GradientStop { position: 1; color: "#00f04438" }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: !root.embedded
            color: root.dark ? "#141012" : "#f6f2f3"
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            visible: !root.embedded
            height: 200
            gradient: Gradient {
                GradientStop { position: 0; color: root.dark ? "#33f04438" : "#1ff04438" }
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
                        text: qsTr("主题氛围、播放页与歌词、性能、快捷键与宿主联动的统一设置入口，改动实时写入插件设置。")
                        color: root.sub
                        font: root.hmFont(12, Theme.regularWeight)
                    }
                }
            }

            // 统一外观中心的五页标签：宽度足够（640 弹窗）时单行；播放页 360 抽屉内自动换行，不横向溢出。
            Flow {
                id: tabBar
                visible: root.allowedTabs.length > 1
                width: parent.width
                spacing: 8
                Repeater {
                    model: root.tabModel
                    delegate: Rectangle {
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
                                event.accepted = true; root.tab = tabChip.modelData.tab
                            }
                        }
                        width: tabLabel.implicitWidth + 30
                        height: 32
                        radius: 16
                        color: tabHover.pressed ? "#33f04438" : (selected ? root.accentRed : (tabHover.containsMouse ? (root.dark ? "#1effffff" : "#10000000") : "transparent"))
                        border.width: tabChip.activeFocus && !selected ? 2 : (selected ? 0 : 1)
                        border.color: tabChip.activeFocus ? root.accentRed : (root.dark ? "#26ffffff" : "#1c000000")
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: tabChip.modelData.label
                            color: tabChip.selected ? "#ffffff" : root.sub
                            font: root.hmFont(13, tabChip.selected ? Theme.semiboldWeight : Theme.regularWeight)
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

            Rectangle {
                visible: root.allowedTabs.length > 1
                width: parent.width
                height: 1
                color: root.dark ? "#1effffff" : "#14000000"
            }

            // 嵌在 640 设置弹窗时用 600 固定基线避免切页高度跳动；嵌在宿主抽屉/设置页（baseHeight=0）时
            // 高度跟随当前页自然高度，否则五个标签页全部开放后会按最长的「宿主联动」页留一大片空白。
            Item {
                id: contentHost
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
                    text: qsTr("主题页 · 光感与品牌")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    HmSlider {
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
                        icon: "icon-badge"
                        title: qsTr("品牌水印")
                        subtitle: qsTr("显示侧栏品牌图标与字标")
                        checked: root.tv("brand", true) === true
                        onToggle: function (v) { root.patch("theme", { brand: v }) }
                    }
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
                    CenterSwitch {
                        icon: "icon-cover"
                        title: qsTr("专辑哑光变色")
                        subtitle: qsTr("跟随当前专辑主色的低饱和哑光底色")
                        checked: root.sv("matteTint", true) !== false
                        onToggle: function (v) { root.patch("skin", { matteTint: v }) }
                    }
                    CenterSwitch {
                        icon: "icon-tilt"
                        title: qsTr("封面倾斜与按压反馈")
                        subtitle: qsTr("仅改变封面的轻微倾斜与按压手感，不叠加背景特效")
                        checked: root.sv("coverTilt", true) === true
                        onToggle: function (v) { root.patch("skin", { coverTilt: v }) }
                    }
                }
                Label {
                    text: qsTr("歌词显示")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    HmSlider {
                        id: lyricPositionSlider
                        icon: "icon-locate"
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
                        icon: "icon-eye"
                        title: qsTr("隐藏已播放")
                        subtitle: qsTr("只显示当前与后续歌词")
                        enabled: root.hostAvailable("lyrics", "hidePassedLines")
                        checked: root.hostVal("lyrics", "hidePassedLines", false) === true
                        onToggle: function (v) { root.patchHost("lyrics", { hidePassedLines: v }) }
                    }
                    CenterColorRow {
                        icon: "icon-translate"
                        title: qsTr("副行颜色")
                        subtitle: qsTr("译文、音译等副行；默认沿用全局设置")
                        swatch: root.lyricSecondarySwatch
                        onReset: root.patch("skin", { lyricSecondaryColor: "", lyricSecondaryUseCover: false })
                        onPick: lyricSecondaryPicker.open()
                    }
                    CenterColorRow {
                        icon: "icon-text-size"
                        title: qsTr("已播字色")
                        subtitle: qsTr("歌曲已播放部分与逐字高亮")
                        swatch: root.lyricPlayedSwatch
                        onReset: root.patchHost("lyrics", { useCoverColor: false, textColor: "#ffffff" })
                        onPick: lyricPlayedPicker.open()
                    }
                    CenterColorRow {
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
                    HmSlider {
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
                        icon: "icon-text-size"
                        title: qsTr("播放页 / 歌词字族")
                        options: root.uiFontChoices
                        value: String(root.sv("uiFontFamily", ""))
                        onPick: function (next) { root.patch("skin", { uiFontFamily: String(next) }) }
                    }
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
                    CenterChoiceRow {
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
                    spacing: 7
                    Label { text: qsTr("档位说明"); color: root.fg; font: root.hmFont(13, Theme.semiboldWeight) }
                    Label { text: qsTr("自动：窗口失焦或最小化时自动降载，回到前台立即恢复实时动画"); color: root.fg; font: root.hmFont(12, Theme.mediumWeight) }
                    Label { text: qsTr("流畅优先：停掉封面浮起与背景循环，保留指针视差"); color: root.sub; font: root.hmFont(12, Theme.regularWeight) }
                    Label { text: qsTr("省电：关闭动态封面与重动效，降低时钟刷新频率"); color: root.sub; font: root.hmFont(12, Theme.regularWeight) }
                    Label { text: qsTr("系统「减少动效」开启时，无论哪一档都会停掉动态帧动画"); color: style.textFaint; font: root.hmFont(11, Theme.regularWeight) }
                }
            }

            // ── 3 快捷键 ──
            Column {
                id: col4
                visible: root.tab === 3
                width: contentHost.width
                y: 0
                spacing: 12
                Label {
                    text: qsTr("键盘操作与按键速查")
                    color: root.sub
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    CenterSwitch {
                        icon: "icon-keyboard"
                        title: qsTr("播放页键盘快捷键")
                        subtitle: qsTr("关闭后 Space / ←→ / ↑↓ / ? 都不再响应，Esc 仍可退出播放页")
                        checked: root.sv("keyboard", true) !== false
                        onToggle: function (v) { root.patch("skin", { keyboard: v }) }
                    }
                    CenterSwitch {
                        icon: "icon-mouse"
                        title: qsTr("滚轮手势")
                        subtitle: qsTr("封面区上下切歌，进度条上快退 / 快进 5 秒")
                        checked: root.sv("wheel", true) !== false
                        onToggle: function (v) { root.patch("skin", { wheel: v }) }
                    }
                }
                CenterCard {
                    spacing: 10
                    Label { text: qsTr("播放页按键（按 ? 或 F1 可在播放页内随时唤出速查）"); color: root.fg; font: root.hmFont(13, Theme.semiboldWeight) }
                    Repeater {
                        model: [
                            { keys: "Space", label: qsTr("播放 / 暂停") },
                            { keys: "← / →", label: qsTr("快退 / 快进 5 秒；队列面板打开时切换预览队列") },
                            { keys: "↑ / ↓", label: qsTr("音量 +5 / -5") },
                            { keys: "?", label: qsTr("快捷键速查（F1 同样可用）") },
                            { keys: "Esc", label: qsTr("依次退出速查 → 聚焦 → 面板 / 播放页") }
                        ]
                        delegate: Item {
                            id: scRow
                            required property var modelData
                            width: parent ? parent.width : 0
                            height: 26
                            Rectangle {
                                id: scKey
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 84
                                height: 22
                                radius: 7
                                color: root.dark ? "#1cffffff" : "#12000000"
                                Label {
                                    anchors.centerIn: parent
                                    text: scRow.modelData.keys
                                    color: root.fg
                                    font: root.hmFont(11, Theme.semiboldWeight)
                                }
                            }
                            Label {
                                anchors.left: scKey.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: scRow.modelData.label
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(12, Theme.regularWeight)
                            }
                        }
                    }
                }
            }

            // ── 4 宿主联动（1.2.3 生态融合） ──
            Column {
                id: col5
                visible: root.tab === 4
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

                // 两列成对卡片：宽弹窗（≥540）左/右等宽，播放页 360 抽屉里自动改为单列，避免卡片被挤到放不下文字。
                Grid {
                    id: linkGridA
                    readonly property int cols: root.width < 540 ? 1 : 2
                    readonly property real colW: (width - (cols - 1) * 12) / cols
                    width: parent.width
                    columns: cols
                    spacing: 12

                    Column {
                        width: linkGridA.colW
                        spacing: 12

                        CenterCard {
                            CenterSwitch {
                                icon: "icon-volume"
                                title: qsTr("音量渐变")
                                enabled: root.hostAvailable("playback", "volumeFade")
                                checked: root.hostVal("playback", "volumeFade", false) === true
                                onToggle: function (v) { root.patchHost("playback", { volumeFade: v }) }
                            }
                            HmSlider {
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
                                icon: "icon-pulse"
                                title: qsTr("全局动效")
                                enabled: root.hostAvailable("shell", "motionEnabled")
                                checked: root.hostVal("shell", "motionEnabled", true) === true
                                onToggle: function (v) { root.patchHost("shell", { motionEnabled: v }) }
                            }
                        }
                    }

                    Column {
                        width: linkGridA.colW
                        spacing: 12

                        CenterCard {
                            CenterSwitch {
                                icon: "icon-cover"
                                title: qsTr("歌词动态封面")
                                subtitle: qsTr("播放时显示封面动效")
                                enabled: root.hostAvailable("lyrics", "dynamicAlbumCover")
                                checked: root.hostVal("lyrics", "dynamicAlbumCover", false) === true
                                onToggle: function (v) { root.patchHost("lyrics", { dynamicAlbumCover: v }) }
                            }
                            CenterSwitch {
                                icon: "icon-sparkle"
                                title: qsTr("歌词缩放动效")
                                subtitle: qsTr("当前歌词行轻微放大强调")
                                enabled: root.hostAvailable("lyrics", "enableScale")
                                checked: root.hostVal("lyrics", "enableScale", false) === true
                                onToggle: function (v) { root.patchHost("lyrics", { enableScale: v }) }
                            }
                        }
                    }
                }

                Grid {
                    id: linkGridB
                    readonly property int cols: root.width < 540 ? 1 : 2
                    readonly property real colW: (width - (cols - 1) * 12) / cols
                    width: parent.width
                    columns: cols
                    spacing: 12

                    Column {
                        width: linkGridB.colW
                        spacing: 12

                        CenterCard {
                            CenterSwitch {
                                icon: "icon-card"
                                title: qsTr("宿主窗口毛玻璃")
                                subtitle: qsTr("主窗口背景模糊透出桌面")
                                enabled: root.hostAvailable("appearance", "windowFrosted")
                                checked: root.hostVal("appearance", "windowFrosted", false) === true
                                onToggle: function (v) { root.patchHost("appearance", { windowFrosted: v }) }
                            }
                            CenterSwitch {
                                icon: "icon-droplet"
                                title: qsTr("宿主浮层毛玻璃")
                                subtitle: qsTr("弹层与菜单背景模糊")
                                enabled: root.hostAvailable("appearance", "floatingFrosted")
                                checked: root.hostVal("appearance", "floatingFrosted", false) === true
                                onToggle: function (v) { root.patchHost("appearance", { floatingFrosted: v }) }
                            }
                            CenterSwitch {
                                icon: "icon-pin"
                                title: qsTr("迷你歌词置顶")
                                subtitle: qsTr("迷你歌词窗口保持在最前")
                                enabled: root.hostAvailable("mini", "alwaysOnTop")
                                checked: root.hostVal("mini", "alwaysOnTop", false) === true
                                onToggle: function (v) { root.patchHost("mini", { alwaysOnTop: v }) }
                            }
                            CenterSwitch {
                                icon: "icon-locate"
                                title: qsTr("桌面歌词置顶")
                                subtitle: qsTr("桌面歌词窗口始终保持在最前")
                                enabled: root.hostAvailable("desktop", "alwaysOnTop")
                                checked: root.hostVal("desktop", "alwaysOnTop", false) === true
                                onToggle: function (v) { root.patchHost("desktop", { alwaysOnTop: v }) }
                            }
                        }
                    }

                    Column {
                        width: linkGridB.colW
                        spacing: 12

                        CenterCard {
                            CenterSwitch {
                                icon: "icon-glow"
                                title: qsTr("缺封面兜底·华为红")
                                subtitle: root.linkSubtitle("coverFallback", qsTr("缺封面时显示华为红图标"))
                                enabled: root.linkUsable("coverFallback") && !root.linkBusy
                                checked: root.linkPrefs.coverFallback === true
                                onToggle: function (v) { root.patchLink("coverFallback", v) }
                            }
                            CenterSwitch {
                                icon: "icon-badge"
                                title: qsTr("华为红应用图标")
                                subtitle: root.linkSubtitle("appIcon", qsTr("替换窗口与托盘图标"))
                                enabled: root.linkUsable("appIcon") && !root.linkBusy
                                checked: root.linkPrefs.appIcon === true
                                onToggle: function (v) { root.patchLink("appIcon", v) }
                            }
                            CenterSwitch {
                                icon: "icon-droplet"
                                title: qsTr("宿主浮层材质联动")
                                subtitle: root.linkSubtitle("hostGlassLink", qsTr("主题生效时微调浮层材质"))
                                enabled: root.linkUsable("hostGlassLink") && !root.linkBusy
                                checked: root.linkPrefs.hostGlassLink === true
                                onToggle: function (v) { root.patchLink("hostGlassLink", v) }
                            }
                            CenterSwitch {
                                icon: "icon-gauge"
                                title: qsTr("听歌足迹")
                                subtitle: qsTr("关闭后隐藏侧栏入口并停止记录播放统计")
                                enabled: !root.linkBusy
                                checked: root.linkPrefs.footprints === true
                                onToggle: function (v) { root.patchLink("footprints", v) }
                            }
                            }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 70
                    radius: root.flatSurface ? 0 : 20
                    color: root.flatSurface
                           ? (hostOpenHover.containsMouse ? (root.dark ? "#14ffffff" : "#0df04438") : "transparent")
                           : (root.dark ? "#12ffffff" : "#ffffff")
                    border.width: root.flatSurface ? 0 : 1
                    border.color: hostOpenHover.containsMouse
                                  ? root.accentRed
                                  : (root.dark ? "#1cffffff" : "#1a000000")
                    Behavior on border.color { ColorAnimation { duration: motion.fast } }
                    CenterIcon {
                        id: hostOpenIcon
                        name: "icon-grid"
                        x: 20
                        y: 25
                    }
                    Label {
                        anchors.left: hostOpenIcon.right
                        anchors.leftMargin: 12
                        anchors.right: hostOpenBtn.left
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 12
                        text: qsTr("更多宿主设置")
                        color: root.fg
                        elide: Text.ElideRight
                        font: root.hmFont(14, Theme.mediumWeight)
                    }
                    Label {
                        anchors.left: hostOpenIcon.right
                        anchors.leftMargin: 12
                        anchors.right: hostOpenBtn.left
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 35
                        text: qsTr("音质、歌词外观、透明磨砂、Mini 布局等")
                        color: root.sub
                        elide: Text.ElideRight
                        font: root.hmFont(11, Theme.regularWeight)
                    }
                    Rectangle {
                        id: hostOpenBtn
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 96
                        height: 32
                        radius: 16
                        color: hostOpenHover.pressed ? "#d63329" : (hostOpenHover.containsMouse ? "#f65b50" : root.accentRed)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("打开设置")
                            color: "#ffffff"
                            font: root.hmFont(12, Theme.semiboldWeight)
                        }
                    }
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        visible: root.flatSurface
                        color: root.dark ? "#1effffff" : "#14000000"
                    }
                    MouseArea {
                        id: hostOpenHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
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