pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme
import EchoMusic.PluginSdk

// 1.2.3 · 听歌足迹（大版本扩充）：四页报告 —— 总览 / 榜单 / 趋势 / 成就。
// 数据来自 entry.mjs 的播放监听 + 聆听时长采样 + 插件私有存储 footprint.stats；
// 页面只读报告，清空走命令。
Item {
    id: root
    HmStyle { id: style }
    HmMotion { id: motion }
    required property EchoPluginContext plugin
    // 宿主同时按「plugin/context」契约注入页面上下文；显式声明避免注入时告警。
    property var context: null

    readonly property bool dark: root.plugin && root.plugin.dark === true
    readonly property color fg: root.dark ? style.textPrimary : "#211d20"
    readonly property color sub: root.dark ? style.textSecondary : "#746d72"
    readonly property color accentRed: style.accent
    readonly property color cardBg: root.dark ? "#1affffff" : "#ffffff"
    readonly property color cardBorder: root.dark ? "#1fffffff" : "#12000000"
    readonly property color trackBg: root.dark ? "#14ffffff" : "#0f000000"

    property int tab: 0
    property string rangeKey: "all"
    // 1.2.3：自定义日期区间（YYYY-MM-DD），编码为 custom:start:end 交给后端聚合。
    property bool customOpen: false
    property string customStart: ""
    property string customEnd: ""
    property string customError: ""
    property var heatHover: null
    property var report: ({
        range: { key: "all", start: "", end: "", label: "全部" },
        totalPlays: 0, totalSeconds: 0, allPlays: 0, allSeconds: 0, allActiveDays: 0, allTracksSeen: 0, allArtistsSeen: 0,
        today: "", yesterday: "", todayCount: 0, todaySeconds: 0,
        since: "", activeDays: 0, streak: 0, longestStreak: 0,
        weekPlays: 0, weekSeconds: 0, prevWeekPlays: 0, prevWeekSeconds: 0,
        recentDays: [], last30: [], heatWeeks: [], hours: [], weekdays: [],
        monthPlays: 0, monthSeconds: 0, prevMonthPlays: 0, prevMonthSeconds: 0,
        totalTracksSeen: 0, totalArtistsSeen: 0, albums: [], achievements: [], milestones: [],
        goals: { dailyMinutes: 30, dailyPlays: 0, weeklyPlays: 0, todayCount: 0, todaySeconds: 0,
                 dailyOn: true, dailyMet: false, dailyRatio: 0, streak: 0, weekPlays: 0, weeklyRatio: 0 },
        tracks: [], artists: [], recent: []
    })
    property bool confirmingClear: false
    property string sheetMode: ""
    property var sheetPayload: null
    property bool reportOpen: false
    property bool backupOpen: false
    property bool backupBusy: false
    property string backupMessage: ""
    property var importPreview: null
    property string importToken: ""
    property string importFileName: ""
    property string achGroup: "全部"
    property var achList: []
    property var milestoneList: []

    function hmFont(pixelSize, weight, tabular) {
        return style.hmFont(pixelSize, weight, tabular)
    }

    function runCommand(name, args, callback) {
        if (!root.plugin || typeof root.plugin.executeCommand !== "function")
            return
        try {
            const op = root.plugin.executeCommand(name, args || {})
            if (!op)
                return
            const apply = function () {
                if (op.state === EchoPluginOperation.Failed || !op.result)
                    return
                if (callback)
                    callback(op.result)
            }
            if (op.completed && typeof op.completed.connect === "function")
                op.completed.connect(apply)
            apply()
        } catch (error) {}
    }

    function loadReport() {
        root.runCommand("huawei.footprint-read", { range: root.rangeKey }, function (result) {
            root.report = result
            root.refreshDerived()
        })
    }

    function refreshDerived() {
        const all = (root.report && root.report.achievements) || []
        if (root.achGroup === "全部")
            root.achList = all
        else
            root.achList = all.filter(function (item) { return item.group === root.achGroup })
        const ms = ((root.report && root.report.milestones) || []).filter(function (m) { return m.unlocked })
        ms.sort(function (a, b) { return (Number(a.at) || 0) - (Number(b.at) || 0) })
        root.milestoneList = ms
    }

    function clearReport() {
        root.confirmingClear = false
        root.runCommand("huawei.footprint-clear", { range: root.rangeKey }, function (result) {
            root.report = result
            root.heatHover = null
            root.refreshDerived()
            root.sheetMode = ""
            root.sheetPayload = null
        })
    }

    function openBackup() {
        root.backupOpen = true
        root.backupBusy = false
        root.backupMessage = ""
        root.importPreview = null
        root.importToken = ""
        root.importFileName = ""
    }

    function closeBackup() {
        if (root.backupBusy)
            return
        root.backupOpen = false
        root.backupMessage = ""
        root.importPreview = null
        root.importToken = ""
        root.importFileName = ""
    }

    function exportBackup() {
        if (root.backupBusy)
            return
        root.backupBusy = true
        root.backupMessage = qsTr("正在打开文件夹选择框…")
        root.runCommand("huawei.footprint-export", {}, function (res) {
            root.backupBusy = false
            if (!res) {
                root.backupMessage = qsTr("导出失败：插件未响应，请稍后重试。")
                return
            }
            if (res.canceled) {
                root.backupMessage = ""
                return
            }
            if (res.ok) {
                root.backupMessage = qsTr("已导出到 ") + (res.folder || qsTr("所选文件夹"))
                    + qsTr("：") + res.jsonName + qsTr("、") + res.csvName
            } else {
                root.backupMessage = res.message || qsTr("导出失败。")
            }
        })
    }

    function pickImport() {
        if (root.backupBusy)
            return
        root.backupBusy = true
        root.backupMessage = qsTr("正在打开文件选择框…")
        root.importPreview = null
        root.importToken = ""
        root.runCommand("huawei.footprint-import-read", {}, function (res) {
            root.backupBusy = false
            if (!res) {
                root.backupMessage = qsTr("读取失败：插件未响应，请稍后重试。")
                return
            }
            if (res.canceled) {
                root.backupMessage = ""
                return
            }
            if (!res.ok) {
                root.backupMessage = res.message || qsTr("读取备份失败。")
                return
            }
            root.importToken = res.token || ""
            root.importFileName = res.fileName || qsTr("听歌足迹备份")
            root.importPreview = res.backup || null
            root.backupMessage = qsTr("已读取备份，请选择合并或覆盖恢复。")
        })
    }

    function applyImport(mode) {
        if (root.backupBusy || !root.importToken.length)
            return
        root.backupBusy = true
        root.backupMessage = mode === "merge" ? qsTr("正在合并听歌足迹…") : qsTr("正在恢复听歌足迹…")
        root.runCommand("huawei.footprint-import-apply", { token: root.importToken, mode: mode }, function (res) {
            root.backupBusy = false
            if (!res) {
                root.backupMessage = qsTr("恢复失败：插件未响应，请稍后重试。")
                return
            }
            if (!res.ok) {
                root.backupMessage = res.message || qsTr("恢复失败。")
                if (res.error === "expired") {
                    root.importPreview = null
                    root.importToken = ""
                }
                return
            }
            root.backupOpen = false
            root.backupMessage = ""
            root.importPreview = null
            root.importToken = ""
            root.importFileName = ""
            if (res.report && typeof res.report === "object") {
                root.report = res.report
                root.heatHover = null
                root.refreshDerived()
            } else {
                root.loadReport()
            }
        })
    }

    function openDay(date) {
        root.runCommand("huawei.footprint-day", { date: date }, function (result) {
            root.sheetPayload = result
            root.sheetMode = "day"
        })
    }

    function openDetail(kind, key) {
        root.runCommand("huawei.footprint-detail", { kind: kind, key: key }, function (result) {
            if (!result || result.ok === false)
                return
            root.sheetPayload = result
            root.sheetMode = "detail"
        })
    }

    function openGoals() {
        root.sheetPayload = root.report.goals || null
        root.sheetMode = "goal"
    }

    function closeSheet() {
        root.sheetMode = ""
        root.sheetPayload = null
    }

    function handleGoalSaved(updatedReport) {
        root.sheetMode = ""
        root.sheetPayload = null
        if (updatedReport) {
            root.report = updatedReport
            root.refreshDerived()
        } else {
            root.loadReport()
        }
    }

    function pickRange(key) {
        if (key === "custom") {
            root.customOpen = !root.customOpen
            if (!root.customStart || !root.customEnd) {
                const today = String(root.report.today || "").slice(0, 10)
                if (today.length === 10) {
                    if (!root.customEnd) root.customEnd = today
                    if (!root.customStart) {
                        const parts = today.split("-")
                        const d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
                        d.setDate(d.getDate() - 29)
                        const m = String(d.getMonth() + 1).padStart(2, "0")
                        const day = String(d.getDate()).padStart(2, "0")
                        root.customStart = d.getFullYear() + "-" + m + "-" + day
                    }
                }
            }
            root.customError = ""
            return
        }
        root.customOpen = false
        root.customError = ""
        root.rangeKey = key
    }

    function applyCustomRange() {
        const start = root.customStart.trim()
        const end = root.customEnd.trim()
        const re = /^\d{4}-\d{2}-\d{2}$/
        if (!re.test(start) || !re.test(end)) {
            root.customError = qsTr("请按 YYYY-MM-DD 填写起止日期")
            return
        }
        if (start > end) {
            root.customError = qsTr("开始日期不能晚于结束日期")
            return
        }
        root.customError = ""
        root.customOpen = false
        root.rangeKey = "custom:" + start + ":" + end
    }

    function rangeLabel() {
        return (root.report && root.report.range && root.report.range.label) || qsTr("全部")
    }

    function goalMinutesText() {
        const g = root.report.goals || {}
        if (!(Number(g.dailyMinutes) > 0))
            return qsTr("未开启聆听目标")
        return qsTr("今日聆听 ") + root.formatDuration(g.todaySeconds || 0) + qsTr(" / ") + g.dailyMinutes + qsTr(" 分钟")
    }

    function goalPlaysText() {
        const g = root.report.goals || {}
        if (!(Number(g.dailyPlays) > 0))
            return ""
        return qsTr("播放 ") + String(g.todayCount || 0) + qsTr(" / ") + g.dailyPlays + qsTr(" 次")
    }

    function goalDailyStatus() {
        const g = root.report.goals || {}
        if (!g.dailyOn)
            return qsTr("未开启")
        if (g.dailyMet)
            return qsTr("今日已达成")
        return qsTr("今日进度 ") + Math.round((Number(g.dailyRatio) || 0) * 100) + "%"
    }

    function goalWeeklyText() {
        const g = root.report.goals || {}
        if (!(Number(g.weeklyPlays) > 0))
            return qsTr("未设置每周播放目标 · 点右侧编辑")
        return qsTr("本周播放 ") + String(g.weekPlays || 0) + qsTr(" / ") + g.weeklyPlays + qsTr(" 次")
    }

    function goalDailyBarWidth(totalWidth) {
        const g = root.report.goals || {}
        return Math.max(0, Math.min(totalWidth, totalWidth * (Number(g.dailyRatio) || 0)))
    }

    function goalWeeklyBarWidth(totalWidth) {
        const g = root.report.goals || {}
        return Math.max(0, Math.min(totalWidth, totalWidth * (Number(g.weeklyRatio) || 0)))
    }

    function nextMilestone() {
        const list = (root.report && root.report.milestones) || []
        for (let i = 0; i < list.length; i++) {
            if (!list[i].unlocked)
                return list[i]
        }
        return null
    }

    function milestoneDate(ms) {
        if (!ms)
            return ""
        const d = new Date(Number(ms) || 0)
        if (isNaN(d.getTime()) || !ms)
            return ""
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate())
    }

    function selectAchGroup(group) {
        if (root.achGroup === group)
            return
        root.achGroup = group
        root.refreshDerived()
    }

    function onReportChanged() {
        root.refreshDerived()
    }

    function pad2(n) {
        return (n < 10 ? "0" : "") + n
    }

    function dayLabel(dateText) {
        const parts = String(dateText || "").split("-")
        if (parts.length < 3)
            return String(dateText || "")
        return Number(parts[1]) + "/" + Number(parts[2])
    }

    function relativeDay(day) {
        if (!day)
            return ""
        if (day === (root.report ? root.report.today : ""))
            return qsTr("今天")
        if (day === (root.report ? root.report.yesterday : ""))
            return qsTr("昨天")
        return root.dayLabel(day)
    }

    function formatDuration(seconds) {
        const s = Math.max(0, Math.round(Number(seconds) || 0))
        if (s <= 0)
            return qsTr("0 分钟")
        if (s < 60)
            return s + qsTr(" 秒")
        const m = Math.floor(s / 60)
        if (m < 60)
            return m + qsTr(" 分钟")
        const h = Math.floor(m / 60)
        const rm = m % 60
        return rm > 0 ? (h + qsTr(" 小时 ") + rm + qsTr(" 分")) : (h + qsTr(" 小时"))
    }

    function shortDuration(seconds) {
        const s = Math.max(0, Math.round(Number(seconds) || 0))
        if (s <= 0)
            return qsTr("0 分")
        if (s < 60)
            return s + qsTr(" 秒")
        const m = Math.round(s / 60)
        if (m < 60)
            return m + qsTr(" 分")
        return (Math.round(m / 6) / 10) + qsTr(" 小时")
    }

    function trackSubtitle(track) {
        if (!track)
            return ""
        const parts = []
        const artist = String(track.artist || "").trim()
        const album = String(track.album || "").trim()
        if (artist.length > 0)
            parts.push(artist)
        if (album.length > 0)
            parts.push(album)
        if ((Number(track.seconds) || 0) >= 60)
            parts.push(root.shortDuration(track.seconds))
        return parts.join(" · ")
    }

    function recentWhen(entry) {
        if (!entry)
            return ""
        const label = root.relativeDay(entry.day)
        if (!entry.at)
            return label
        const d = new Date(Number(entry.at))
        return label + " " + root.pad2(d.getHours()) + ":" + root.pad2(d.getMinutes())
    }

    function weekFootText() {
        const r = root.report || {}
        const days = r.recentDays || []
        let best = null
        for (let i = 0; i < days.length; i++) {
            const c = Number(days[i].count) || 0
            if (c > 0 && (!best || c > Number(best.count)))
                best = days[i]
        }
        const parts = []
        if (best)
            parts.push(qsTr("单日最高 ") + best.count + qsTr(" 次（") + root.dayLabel(best.date) + qsTr("）"))
        const w = Number(r.weekPlays) || 0
        const p = Number(r.prevWeekPlays) || 0
        if (p > 0) {
            const pct = Math.round((w - p) / p * 100)
            if (pct === 0)
                parts.push(qsTr("与前 7 天持平"))
            else if (pct > 0)
                parts.push(qsTr("较前 7 天 +") + pct + "%")
            else
                parts.push(qsTr("较前 7 天 ") + pct + "%")
        } else if (w > 0) {
            parts.push(qsTr("前 7 天 0 次"))
        }
        if (parts.length === 0)
            parts.push(qsTr("近 7 天还没有播放记录，去听几首吧"))
        return parts.join(" · ")
    }

    function topArtistName() {
        const list = root.report.artists || []
        return list.length > 0 ? String(list[0].name || "") : "—"
    }

    function topArtistCount() {
        const list = root.report.artists || []
        return list.length > 0 ? (Number(list[0].count) || 0) : 0
    }

    function topTrackTitle() {
        const list = root.report.tracks || []
        return list.length > 0 ? String(list[0].title || "") : "—"
    }

    function topTrackCount() {
        const list = root.report.tracks || []
        return list.length > 0 ? (Number(list[0].count) || 0) : 0
    }

    function topHourIndex() {
        const hours = root.report.hours || []
        let best = -1
        let bestCount = 0
        for (let i = 0; i < hours.length; i++) {
            const c = Number(hours[i]) || 0
            if (c > bestCount) {
                bestCount = c
                best = i
            }
        }
        return best
    }

    function topHourText() {
        const idx = root.topHourIndex()
        return idx < 0 ? "—" : (root.pad2(idx) + ":00–" + root.pad2((idx + 1) % 24) + ":00")
    }

    function topHourCount() {
        const idx = root.topHourIndex()
        const hours = root.report.hours || []
        return idx < 0 ? 0 : (Number(hours[idx]) || 0)
    }

    function weekdayValue(orderIndex) {
        const order = [1, 2, 3, 4, 5, 6, 0]
        const w = root.report.weekdays || []
        return Number(w[order[orderIndex]]) || 0
    }

    function weekdayPeak() {
        let m = 1
        for (let i = 0; i < 7; i++)
            m = Math.max(m, root.weekdayValue(i))
        return m
    }

    function topWeekdayIndex() {
        const w = root.report.weekdays || []
        const labels = [qsTr("周日"), qsTr("周一"), qsTr("周二"), qsTr("周三"), qsTr("周四"), qsTr("周五"), qsTr("周六")]
        let best = -1
        let bestCount = 0
        for (let i = 0; i < 7; i++) {
            const c = Number(w[i]) || 0
            if (c > bestCount) {
                bestCount = c
                best = i
            }
        }
        return best
    }

    function topWeekdayText() {
        const idx = root.topWeekdayIndex()
        const labels = [qsTr("周日"), qsTr("周一"), qsTr("周二"), qsTr("周三"), qsTr("周四"), qsTr("周五"), qsTr("周六")]
        return idx < 0 ? "—" : labels[idx]
    }

    function topWeekdayCount() {
        const idx = root.topWeekdayIndex()
        const w = root.report.weekdays || []
        return idx < 0 ? 0 : (Number(w[idx]) || 0)
    }

    function weekdayBarLabel(i) {
        const labels = [qsTr("周一"), qsTr("周二"), qsTr("周三"), qsTr("周四"), qsTr("周五"), qsTr("周六"), qsTr("周日")]
        return labels[i]
    }

    function heatPeak() {
        let m = 1
        const weeks = root.report.heatWeeks || []
        for (let w = 0; w < weeks.length; w++) {
            const week = weeks[w] || []
            for (let d = 0; d < week.length; d++)
                m = Math.max(m, Number(week[d].count) || 0)
        }
        return m
    }

    function heatLevel(count, peak) {
        const c = Number(count) || 0
        if (c <= 0)
            return 0
        return Math.max(1, Math.min(4, Math.ceil(c / Math.max(1, peak) * 4)))
    }

    function heatColor(level) {
        if (level <= 0)
            return root.dark ? "#16ffffff" : "#0e000000"
        const a = level === 1 ? 0.28 : (level === 2 ? 0.48 : (level === 3 ? 0.72 : 1.0))
        return Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, a)
    }

    function last30Plays() {
        let n = 0
        const arr = root.report.last30 || []
        for (let i = 0; i < arr.length; i++) n += Number(arr[i].count) || 0
        return n
    }

    function last30Seconds() {
        let n = 0
        const arr = root.report.last30 || []
        for (let i = 0; i < arr.length; i++) n += Number(arr[i].seconds) || 0
        return n
    }

    function last30Peak() {
        let m = 1
        const arr = root.report.last30 || []
        for (let i = 0; i < arr.length; i++) m = Math.max(m, Number(arr[i].count) || 0)
        return m
    }

    function monthDeltaText() {
        const cur = Number(root.report.monthPlays) || 0
        const prev = Number(root.report.prevMonthPlays) || 0
        if (prev > 0) {
            const pct = Math.round((cur - prev) / prev * 100)
            if (pct === 0)
                return qsTr("与上月持平")
            return pct > 0 ? (qsTr("较上月 +") + pct + "%") : (qsTr("较上月 ") + pct + "%")
        }
        return cur > 0 ? qsTr("上月 0 次") : qsTr("本月暂无播放")
    }

    function monthTitle() {
        const parts = String(root.report.today || "").split("-")
        return parts.length >= 2 ? (Number(parts[1]) + qsTr(" 月")) : qsTr("本月")
    }

    function avgPerActiveDay() {
        const days = Math.max(1, Number(root.report.activeDays) || 0)
        return (Math.round((Number(root.report.totalPlays) || 0) / days * 10) / 10).toFixed(1)
    }

    function unlockedCount() {
        const list = root.report.achievements || []
        let n = 0
        for (let i = 0; i < list.length; i++) if (list[i].unlocked) n++
        return n
    }

    function achievementProgress(item) {
        if (!item)
            return ""
        const p = Math.max(0, Math.round(Number(item.progress) || 0))
        const t = Math.max(1, Number(item.target) || 1)
        if (item.unit === "seconds")
            return root.formatDuration(Math.min(p, t)) + " / " + root.formatDuration(t)
        if (item.unit === "days")
            return Math.min(p, t) + " / " + t + qsTr(" 天")
        if (item.unit === "tracks")
            return Math.min(p, t) + " / " + t + qsTr(" 首")
        if (item.unit === "artists")
            return Math.min(p, t) + " / " + t + qsTr(" 位")
        if (item.unit === "albums")
            return Math.min(p, t) + " / " + t + qsTr(" 张")
        return Math.min(p, t) + " / " + t + qsTr(" 次")
    }

    function achievementRatio(item) {
        if (!item || !(Number(item.target) > 0))
            return 0
        return Math.max(0, Math.min(1, (Number(item.progress) || 0) / Number(item.target)))
    }

    function last30BarDate(i) {
        const arr = root.report.last30 || []
        return arr.length > i ? root.dayLabel(arr[i].date) : ""
    }

    Component.onCompleted: {
        root.refreshDerived()
        root.loadReport()
    }
    onVisibleChanged: if (root.visible) root.loadReport()
    onTabChanged: {
        if (flick)
            flick.contentY = 0
        if (root.visible)
            root.loadReport()
    }
    onRangeKeyChanged: {
        if (flick)
            flick.contentY = 0
        root.heatHover = null
        if (root.visible)
            root.loadReport()
    }

    Timer {
        // 宿主会保留页面实例：只在页面可见时轮询，切走后不空转。
        interval: 5000
        running: root.visible
        repeat: true
        onTriggered: root.loadReport()
    }

    Rectangle {
        anchors.fill: parent
        color: root.dark ? "#141012" : "#f6f2f3"
    }

    // 顶部一抹华为红氛围光。
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 220
        gradient: Gradient {
            GradientStop { position: 0; color: root.dark ? "#33f04438" : "#1ff04438" }
            GradientStop { position: 1; color: "#00f04438" }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: 36
        anchors.rightMargin: 36
        anchors.topMargin: 28
        anchors.bottomMargin: 20
        contentWidth: width
        contentHeight: content.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            width: flick.width
            spacing: 14

            // 标题行
            Item {
                width: parent.width
                height: 56
                Column {
                    anchors.left: parent.left
                    anchors.right: headerActions.left
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Label {
                        text: qsTr("听歌足迹")
                        color: root.fg
                        font: root.hmFont(26, Theme.boldWeight)
                    }
                    Label {
                        width: parent.width
                        text: qsTr("从 ") + (root.report.since || "今天") + qsTr(" 开始 · 累计活跃 ")
                              + String(root.report.allActiveDays || 0) + qsTr(" 天 · 每一次播放与聆听时长都记在这里，只保存在本机插件存储里。")
                        color: root.sub
                        elide: Text.ElideRight
                        font: root.hmFont(12, Theme.regularWeight)
                    }
                }
                Row {
                    id: headerActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    // 编辑目标
                    Rectangle {
                        width: 92
                        height: 34
                        radius: 17
                        color: goalBtnHover.containsMouse ? (root.dark ? "#22ffffff" : "#14000000") : "transparent"
                        border.width: 1
                        border.color: root.dark ? "#33ffffff" : "#22000000"
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("听歌目标")
                            color: root.fg
                            font: root.hmFont(12, Theme.mediumWeight)
                        }
                        MouseArea {
                            id: goalBtnHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openGoals()
                        }
                    }
                    // 我的听歌报告
                    Rectangle {
                        width: 112
                        height: 34
                        radius: 17
                        color: reportBtnHover.pressed ? "#d63329" : (reportBtnHover.containsMouse ? "#f65b50" : root.accentRed)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("我的听歌报告")
                            color: "#ffffff"
                            font: root.hmFont(12, Theme.semiboldWeight)
                        }
                        MouseArea {
                            id: reportBtnHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.reportOpen = true
                        }
                    }
                    // 备份与恢复（导出 JSON/CSV、导入恢复）
                    Rectangle {
                        width: 104
                        height: 34
                        radius: 17
                        color: backupBtnHover.pressed ? "#33f04438" : (backupBtnHover.containsMouse ? (root.dark ? "#22ffffff" : "#14000000") : "transparent")
                        border.width: 1
                        border.color: root.dark ? "#33ffffff" : "#22000000"
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("备份与恢复")
                            color: root.fg
                            font: root.hmFont(12, Theme.mediumWeight)
                        }
                        MouseArea {
                            id: backupBtnHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openBackup()
                        }
                    }
                    // 清空足迹
                    Rectangle {
                        id: clearBtn
                        width: 96
                        height: 34
                        radius: 17
                        color: clearHover.pressed ? "#33f04438" : (clearHover.containsMouse ? (root.dark ? "#22ffffff" : "#14000000") : "transparent")
                        border.width: 1
                        border.color: root.confirmingClear ? root.accentRed : (root.dark ? "#33ffffff" : "#22000000")
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: root.confirmingClear ? qsTr("确认清空？") : qsTr("清空足迹")
                            color: root.confirmingClear ? root.accentRed : root.sub
                            font: root.hmFont(12, Theme.mediumWeight)
                        }
                        MouseArea {
                            id: clearHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.confirmingClear)
                                    root.clearReport()
                                else
                                    root.confirmingClear = true
                            }
                        }
                        Timer {
                            interval: 4000
                            running: root.confirmingClear
                            onTriggered: root.confirmingClear = false
                        }
                    }
                }
            }

            // 页签 + 时间范围筛选
            Item {
                width: parent.width
                height: 34
                Row {
                    id: tabBar
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Repeater {
                        model: [qsTr("总览"), qsTr("榜单"), qsTr("趋势"), qsTr("成就")]
                        delegate: Rectangle {
                            id: tabPill
                            required property var modelData
                            required property int index
                            activeFocusOnTab: true
                            Accessible.role: Accessible.PageTab
                            Accessible.name: tabPill.modelData
                            Accessible.selected: root.tab === tabPill.index
                            Accessible.onPressAction: root.tab = tabPill.index
                            Keys.onPressed: function (event) {
                                if (event.key === Qt.Key_Left) { event.accepted = true; root.tab = (tabPill.index + 3) % 4 }
                                else if (event.key === Qt.Key_Right) { event.accepted = true; root.tab = (tabPill.index + 1) % 4 }
                                else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    event.accepted = true; root.tab = tabPill.index
                                }
                            }
                            width: tabLabel.implicitWidth + 38
                            height: 34
                            radius: 17
                            color: root.tab === index ? root.accentRed : (tabHover.containsMouse ? (root.dark ? "#1affffff" : "#0d000000") : "transparent")
                            border.width: tabPill.activeFocus && root.tab !== tabPill.index ? 2 : (root.tab === index ? 0 : 1)
                            border.color: tabPill.activeFocus ? root.accentRed : (root.dark ? "#26ffffff" : "#1a000000")
                            Behavior on color { ColorAnimation { duration: motion.fast } }
                            Label {
                                id: tabLabel
                                anchors.centerIn: parent
                                text: tabPill.modelData
                                color: root.tab === tabPill.index ? "#ffffff" : root.sub
                                font: root.hmFont(13, root.tab === tabPill.index ? Theme.semiboldWeight : Theme.mediumWeight)
                            }
                            MouseArea {
                                id: tabHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: tabPill.forceActiveFocus()
                                onClicked: root.tab = tabPill.index
                            }
                        }
                    }
                }
                Row {
                    id: rangeBar
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("时间范围")
                        color: root.sub
                        font: root.hmFont(11, Theme.regularWeight)
                    }
                    Repeater {
                        model: [
                            { key: "all", label: qsTr("全部") },
                            { key: "7", label: qsTr("近 7 天") },
                            { key: "30", label: qsTr("近 30 天") },
                            { key: "90", label: qsTr("近 90 天") },
                            { key: "year", label: qsTr("今年") },
                            { key: "custom", label: qsTr("自定义") }
                        ]
                        delegate: Rectangle {
                            id: rangePill
                            required property var modelData
                            readonly property bool active: root.rangeKey === modelData.key
                                || (modelData.key === "custom" && String(root.rangeKey).indexOf("custom:") === 0)
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: rangePill.modelData.label
                            Accessible.checked: rangePill.active
                            Accessible.onPressAction: root.pickRange(rangePill.modelData.key)
                            Keys.onPressed: function (event) {
                                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    event.accepted = true
                                    root.pickRange(rangePill.modelData.key)
                                }
                            }
                            width: rangeLabel.implicitWidth + 24
                            height: 28
                            radius: 14
                            color: active ? (root.dark ? "#33f04438" : "#1ff04438") : (rangeHover.containsMouse ? (root.dark ? "#14ffffff" : "#0d000000") : "transparent")
                            border.width: rangePill.activeFocus ? 2 : 1
                            border.color: rangePill.activeFocus ? root.accentRed : (active ? root.accentRed : (root.dark ? "#22ffffff" : "#16000000"))
                            Behavior on color { ColorAnimation { duration: motion.fast } }
                            Label {
                                id: rangeLabel
                                anchors.centerIn: parent
                                text: rangePill.modelData.label
                                color: rangePill.active ? root.accentRed : root.sub
                                font: root.hmFont(11, rangePill.active ? Theme.semiboldWeight : Theme.regularWeight)
                            }
                            MouseArea {
                                id: rangeHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: rangePill.forceActiveFocus()
                                onClicked: root.pickRange(rangePill.modelData.key)
                            }
                        }
                    }
                }
            }

            // 1.2.3：自定义日期区间面板，收起时不占高度。
            Item {
                id: customRangePanel
                visible: root.customOpen
                width: parent.width
                height: visible ? 76 : 0
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: root.customError.length > 0 ? 72 : 52
                    radius: 16
                    color: root.cardBg
                    border.width: 1
                    border.color: root.customError.length > 0 ? root.accentRed : root.cardBorder

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 10
                        spacing: 8

                        Label {
                            width: 30
                            height: 32
                            verticalAlignment: Text.AlignVCenter
                            text: qsTr("日期")
                            color: root.sub
                            font: root.hmFont(12, Theme.mediumWeight)
                        }
                        Rectangle {
                            width: 126
                            height: 32
                            radius: 10
                            color: root.trackBg
                            border.width: 1
                            border.color: customStartInput.activeFocus ? root.accentRed : root.cardBorder
                            TextInput {
                                id: customStartInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.fg
                                selectionColor: root.accentRed
                                selectedTextColor: "#ffffff"
                                font: root.hmFont(12, Theme.mediumWeight, true)
                                text: root.customStart
                                onTextEdited: { root.customStart = text; root.customError = "" }
                                onAccepted: root.applyCustomRange()
                            }
                        }
                        Label {
                            width: 16
                            height: 32
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("至")
                            color: root.sub
                            font: root.hmFont(12, Theme.regularWeight)
                        }
                        Rectangle {
                            width: 126
                            height: 32
                            radius: 10
                            color: root.trackBg
                            border.width: 1
                            border.color: customEndInput.activeFocus ? root.accentRed : root.cardBorder
                            TextInput {
                                id: customEndInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: root.fg
                                selectionColor: root.accentRed
                                selectedTextColor: "#ffffff"
                                font: root.hmFont(12, Theme.mediumWeight, true)
                                text: root.customEnd
                                onTextEdited: { root.customEnd = text; root.customError = "" }
                                onAccepted: root.applyCustomRange()
                            }
                        }
                        Rectangle {
                            width: 62
                            height: 32
                            radius: 16
                            color: applyRangeHover.pressed ? "#d63329" : (applyRangeHover.containsMouse ? "#f65b50" : root.accentRed)
                            Behavior on color { ColorAnimation { duration: motion.fast } }
                            Label {
                                anchors.centerIn: parent
                                text: qsTr("应用")
                                color: "#ffffff"
                                font: root.hmFont(12, Theme.semiboldWeight)
                            }
                            MouseArea {
                                id: applyRangeHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.applyCustomRange()
                            }
                        }
                    }
                    Label {
                        visible: root.customError.length > 0
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 48
                        text: root.customError
                        color: root.accentRed
                        font: root.hmFont(11, Theme.mediumWeight)
                    }
                }
            }

            // ============ 总览 ============
            Column {
                visible: root.tab === 0
                width: parent.width
                spacing: 14

                // 四张统计卡
                Row {
                    width: parent.width
                    spacing: 14
                    Repeater {
                        model: [
                            {
                                label: qsTr("今日播放"), value: String(root.report.todayCount || 0), unit: qsTr("次"),
                                sub: qsTr("今日聆听 ") + root.formatDuration(root.report.todaySeconds || 0),
                                accent: true, size: 28
                            },
                            {
                                label: root.rangeKey === "all" ? qsTr("累计播放") : (root.rangeLabel() + qsTr("播放")),
                                value: String(root.report.totalPlays || 0), unit: qsTr("次"),
                                sub: qsTr("活跃 ") + String(root.report.activeDays || 0) + qsTr(" 天 · 共 ") + String(root.report.totalTracksSeen || 0) + qsTr(" 首"),
                                accent: false, size: 28
                            },
                            {
                                label: root.rangeKey === "all" ? qsTr("累计聆听") : (root.rangeLabel() + qsTr("聆听")),
                                value: root.formatDuration(root.report.totalSeconds || 0), unit: "",
                                sub: qsTr("日均 ") + root.formatDuration((Number(root.report.totalSeconds) || 0) / Math.max(1, Number(root.report.activeDays) || 0)),
                                accent: false, size: root.formatDuration(root.report.totalSeconds || 0).length > 8 ? 20 : 26
                            },
                            {
                                label: qsTr("连续听歌"), value: String(root.report.streak || 0), unit: qsTr("天"),
                                sub: qsTr("最长 ") + String(root.report.longestStreak || 0) + qsTr(" 天 · 累计活跃 ") + String(root.report.allActiveDays || 0) + qsTr(" 天"),
                                accent: (Number(root.report.streak) || 0) > 0, size: 28
                            }
                        ]
                        delegate: Rectangle {
                            id: statCard
                            required property var modelData
                            width: (content.width - 42) / 4
                            height: 100
                            radius: 18
                            color: root.cardBg
                            border.width: 1
                            border.color: root.cardBorder
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 18
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5
                                Label {
                                    text: statCard.modelData.label
                                    color: root.sub
                                    font: root.hmFont(12, Theme.regularWeight)
                                }
                                Row {
                                    spacing: 5
                                    Label {
                                        text: statCard.modelData.value
                                        color: statCard.modelData.accent ? root.accentRed : root.fg
                                        font: root.hmFont(statCard.modelData.size || 28, Theme.boldWeight, true)
                                    }
                                    Label {
                                        visible: statCard.modelData.unit.length > 0
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: (statCard.modelData.size || 28) >= 26 ? 4 : 2
                                        text: statCard.modelData.unit
                                        color: root.sub
                                        font: root.hmFont(12, Theme.regularWeight)
                                    }
                                }
                                Label {
                                    width: parent.width
                                    text: statCard.modelData.sub
                                    color: root.sub
                                    elide: Text.ElideRight
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                        }
                    }
                }

                // 听歌目标与打卡进度
                Rectangle {
                    id: goalCard
                    width: parent.width
                    height: 112
                    radius: 20
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder
                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 42
                        radius: 13
                        color: root.dark ? "#22f04438" : "#1af04438"
                        Image {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: Qt.resolvedUrl("../assets/icon-sun.svg")
                            fillMode: Image.PreserveAspectFit
                        }
                    }
                    // 今日目标
                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 74
                        anchors.right: goalDivider.left
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Item {
                            width: parent.width
                            height: 20
                            Label {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("今日听歌目标")
                                color: root.fg
                                font: root.hmFont(13, Theme.semiboldWeight)
                            }
                            Rectangle {
                                anchors.left: parent.left
                                anchors.leftMargin: 92
                                anchors.verticalCenter: parent.verticalCenter
                                visible: (root.report.goals || {}).dailyOn === true
                                width: goalStatus.implicitWidth + 16
                                height: 20
                                radius: 10
                                color: (root.report.goals || {}).dailyMet ? "#33f04438" : root.trackBg
                                Label {
                                    id: goalStatus
                                    anchors.centerIn: parent
                                    text: root.goalDailyStatus()
                                    color: (root.report.goals || {}).dailyMet ? root.accentRed : root.sub
                                    font: root.hmFont(10, Theme.semiboldWeight)
                                }
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: (root.report.goals || {}).dailyOn
                                      ? (qsTr("连续达成 ") + String((root.report.goals || {}).streak || 0) + qsTr(" 天"))
                                      : qsTr("点右侧「编辑目标」开启")
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight, true)
                            }
                        }
                        Row {
                            spacing: 10
                            Label {
                                text: root.goalMinutesText() + (root.goalPlaysText().length > 0 ? (" · " + root.goalPlaysText()) : "")
                                color: root.fg
                                font: root.hmFont(12, Theme.mediumWeight, true)
                            }
                        }
                        Rectangle {
                            id: goalDailyTrack
                            width: parent.width
                            height: 8
                            radius: 4
                            color: root.trackBg
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                height: parent.height
                                radius: 4
                                width: root.goalDailyBarWidth(goalDailyTrack.width)
                                color: (root.report.goals || {}).dailyMet ? root.accentRed : Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.72)
                                Behavior on width { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                    Rectangle {
                        id: goalDivider
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.horizontalCenterOffset: -42
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 62
                        color: root.cardBorder
                    }
                    // 本周目标
                    Column {
                        anchors.left: goalDivider.right
                        anchors.leftMargin: 24
                        anchors.right: editGoalBtn.left
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Item {
                            width: parent.width
                            height: 20
                            Label {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("本周播放目标")
                                color: root.fg
                                font: root.hmFont(13, Theme.semiboldWeight)
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: Number((root.report.goals || {}).weeklyPlays) > 0
                                      ? (Math.round((Number((root.report.goals || {}).weeklyRatio) || 0) * 100) + "%")
                                      : qsTr("未设置")
                                color: Number((root.report.goals || {}).weeklyPlays) > 0 ? root.accentRed : root.sub
                                font: root.hmFont(11, Theme.mediumWeight, true)
                            }
                        }
                        Label {
                            text: root.goalWeeklyText()
                            color: root.fg
                            font: root.hmFont(12, Theme.mediumWeight, true)
                        }
                        Rectangle {
                            id: goalWeeklyTrack
                            width: parent.width
                            height: 8
                            radius: 4
                            color: root.trackBg
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                height: parent.height
                                radius: 4
                                width: root.goalWeeklyBarWidth(goalWeeklyTrack.width)
                                color: Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, Number((root.report.goals || {}).weeklyPlays) > 0 ? 0.72 : 0)
                                Behavior on width { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                    // 编辑按钮
                    Rectangle {
                        id: editGoalBtn
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 86
                        height: 32
                        radius: 16
                        color: editGoalHover.containsMouse ? "#2ff04438" : (root.dark ? "#1fffffff" : "#10000000")
                        border.width: 1
                        border.color: editGoalHover.containsMouse ? root.accentRed : (root.dark ? "#33ffffff" : "#22000000")
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("编辑目标")
                            color: root.fg
                            font: root.hmFont(12, Theme.mediumWeight)
                        }
                        MouseArea {
                            id: editGoalHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openGoals()
                        }
                    }
                }

                // 近 7 天柱状图 + 听歌热力图
                Row {
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        width: (parent.width - 14) * 0.42
                        height: 330
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("近 7 天")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("共 ") + String(root.report.weekPlays || 0) + qsTr(" 次 · ")
                                          + root.shortDuration(root.report.weekSeconds || 0)
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight, true)
                                }
                            }
                            Item {
                                id: chart
                                width: parent.width
                                height: parent.height - 22 - 18 - 16
                                readonly property var days: root.report.recentDays || []
                                readonly property int peak: {
                                    let m = 1
                                    for (let i = 0; i < days.length; i++)
                                        m = Math.max(m, Number(days[i].count) || 0)
                                    return m
                                }
                                Row {
                                    anchors.fill: parent
                                    spacing: 10
                                    Repeater {
                                        model: chart.days
                                        delegate: Item {
                                            id: barCol
                                            required property var modelData
                                            width: (chart.width - 60) / 7
                                            height: chart.height
                                            Label {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.top: parent.top
                                                text: String(barCol.modelData.count || 0)
                                                color: barCol.modelData.date === root.report.today ? root.accentRed : root.sub
                                                font: root.hmFont(11, Theme.mediumWeight, true)
                                            }
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: barColDate.top
                                                anchors.bottomMargin: 6
                                                width: 22
                                                radius: 8
                                                height: Math.max(4, (chart.height - 58) * (Number(barCol.modelData.count) || 0) / chart.peak)
                                                color: barCol.modelData.date === root.report.today ? root.accentRed : (root.dark ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.35) : "#f3c2be")
                                                Behavior on height { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                                            }
                                            Label {
                                                id: barColDate
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                text: root.dayLabel(barCol.modelData.date)
                                                color: barCol.modelData.date === root.report.today ? root.fg : root.sub
                                                font: root.hmFont(10, Theme.regularWeight)
                                            }
                                        }
                                    }
                                }
                            }
                            Label {
                                width: parent.width
                                text: root.weekFootText()
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                    }

                    Rectangle {
                        id: heatCard
                        readonly property var weeks: root.report.heatWeeks || []
                        readonly property int peak: root.heatPeak()
                        width: (parent.width - 14) * 0.58
                        height: 330
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("听歌热力图")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("近 10 周 · 颜色越深听得越多")
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                            Row {
                                width: parent.width
                                spacing: 22
                                Row {
                                    id: heatGrid
                                    spacing: 7
                                    Repeater {
                                        model: heatCard.weeks
                                        delegate: Column {
                                            id: heatWeek
                                            required property var modelData
                                            spacing: 7
                                            Repeater {
                                                model: heatWeek.modelData
                                                delegate: Rectangle {
                                                    id: heatCell
                                                    required property var modelData
                                                    width: 27
                                                    height: 27
                                                    radius: 7
                                                    color: root.heatColor(root.heatLevel(heatCell.modelData.count, heatCard.peak))
                                                    Behavior on color { ColorAnimation { duration: motion.base } }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onEntered: root.heatHover = heatCell.modelData
                                                        onExited: {
                                                            if (root.heatHover && root.heatHover.date === heatCell.modelData.date)
                                                                root.heatHover = null
                                                        }
                                                        onClicked: root.openDay(heatCell.modelData.date)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                Column {
                                    width: parent.width - heatGrid.width - 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12
                                    Column {
                                        spacing: 2
                                        Label { text: qsTr("最活跃星期"); color: root.sub; font: root.hmFont(11, Theme.regularWeight) }
                                        Label {
                                            text: root.topWeekdayText() + (root.topWeekdayCount() > 0 ? (" · " + root.topWeekdayCount() + qsTr(" 次")) : "")
                                            color: root.fg
                                            font: root.hmFont(14, Theme.semiboldWeight)
                                        }
                                    }
                                    Column {
                                        spacing: 2
                                        Label { text: qsTr("最常听时段"); color: root.sub; font: root.hmFont(11, Theme.regularWeight) }
                                        Label {
                                            text: root.topHourText() + (root.topHourCount() > 0 ? (" · " + root.topHourCount() + qsTr(" 次")) : "")
                                            color: root.fg
                                            font: root.hmFont(14, Theme.semiboldWeight, true)
                                        }
                                    }
                                    Column {
                                        spacing: 2
                                        Label { text: root.monthTitle() + qsTr("聆听"); color: root.sub; font: root.hmFont(11, Theme.regularWeight) }
                                        Label {
                                            text: String(root.report.monthPlays || 0) + qsTr(" 次 · ") + root.shortDuration(root.report.monthSeconds || 0)
                                            color: root.fg
                                            font: root.hmFont(14, Theme.semiboldWeight, true)
                                        }
                                        Label {
                                            text: root.monthDeltaText()
                                            color: root.accentRed
                                            font: root.hmFont(11, Theme.mediumWeight)
                                        }
                                    }
                                }
                            }
                            Label {
                                width: parent.width
                                text: root.heatHover
                                      ? (root.heatHover.date + qsTr(" · ") + String(root.heatHover.count || 0) + qsTr(" 次 · ")
                                         + root.shortDuration(root.heatHover.seconds || 0) + qsTr(" · 点击查看当天"))
                                      : qsTr("每一格是一天 · 点任意一格查看那天在听什么")
                                color: root.heatHover ? root.fg : root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight, !!root.heatHover)
                            }
                        }
                    }
                }

                // 听歌画像四格
                Row {
                    width: parent.width
                    spacing: 14
                    Repeater {
                        model: [
                            { label: qsTr("最爱歌手"), value: root.topArtistName(), sub: root.topArtistCount() > 0 ? (root.topArtistCount() + qsTr(" 次")) : qsTr("暂无") },
                            { label: qsTr("单曲循环王"), value: root.topTrackTitle(), sub: root.topTrackCount() > 0 ? (root.topTrackCount() + qsTr(" 次")) : qsTr("暂无") },
                            { label: qsTr("最常听时段"), value: root.topHourText(), sub: root.topHourCount() > 0 ? (root.topHourCount() + qsTr(" 次")) : qsTr("暂无") },
                            { label: qsTr("最活跃星期"), value: root.topWeekdayText(), sub: root.topWeekdayCount() > 0 ? (root.topWeekdayCount() + qsTr(" 次")) : qsTr("暂无") }
                        ]
                        delegate: Rectangle {
                            id: insightCard
                            required property var modelData
                            width: (content.width - 42) / 4
                            height: 92
                            radius: 18
                            color: root.cardBg
                            border.width: 1
                            border.color: root.cardBorder
                            Rectangle {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 4
                                height: 40
                                radius: 2
                                color: root.accentRed
                                opacity: 0.85
                            }
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 30
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5
                                Label {
                                    text: insightCard.modelData.label
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                                Label {
                                    width: parent.width
                                    text: insightCard.modelData.value
                                    color: root.fg
                                    elide: Text.ElideMiddle
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    text: insightCard.modelData.sub
                                    color: root.accentRed
                                    font: root.hmFont(11, Theme.mediumWeight, true)
                                }
                            }
                        }
                    }
                }

                // 最近播放（总览）
                Rectangle {
                    width: parent.width
                    height: 300
                    radius: 20
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder
                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        anchors.topMargin: 18
                        anchors.bottomMargin: 16
                        spacing: 8
                        Item {
                            width: parent.width
                            height: 22
                            Label {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("最近播放")
                                color: root.fg
                                font: root.hmFont(15, Theme.semiboldWeight)
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("最近 ") + String((root.report.recent || []).length) + qsTr(" 条")
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                        ListView {
                            width: parent.width
                            height: (root.report.recent || []).length === 0 ? 0 : parent.height - 30
                            clip: true
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.report.recent || []
                            delegate: Rectangle {
                                id: recentRow
                                required property var modelData
                                required property int index
                                width: ListView.view ? ListView.view.width : 0
                                height: 40
                                radius: 12
                                color: recentHover.containsMouse ? (root.dark ? "#14ffffff" : "#0c000000") : "transparent"
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28
                                    height: 28
                                    radius: 9
                                    color: root.dark ? "#22f04438" : "#1af04438"
                                    Label {
                                        anchors.centerIn: parent
                                        text: String(recentRow.modelData.title || "?").substring(0, 1)
                                        color: root.accentRed
                                        font: root.hmFont(12, Theme.semiboldWeight)
                                    }
                                }
                                Column {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 44
                                    anchors.right: whenLabel.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    Label {
                                        width: parent.width
                                        text: String(recentRow.modelData.title || "")
                                        color: root.fg
                                        elide: Text.ElideRight
                                        font: root.hmFont(13, Theme.mediumWeight)
                                    }
                                    Label {
                                        width: parent.width
                                        text: {
                                            const a = String(recentRow.modelData.artist || "")
                                            const al = String(recentRow.modelData.album || "")
                                            return al.length > 0 ? (a.length > 0 ? a + " · " + al : al) : a
                                        }
                                        visible: text.length > 0
                                        color: root.sub
                                        elide: Text.ElideRight
                                        font: root.hmFont(11, Theme.regularWeight)
                                    }
                                }
                                Label {
                                    id: whenLabel
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.recentWhen(recentRow.modelData)
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight, true)
                                }
                                MouseArea {
                                    id: recentHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }
                            }
                        }
                        Label {
                            visible: (root.report.recent || []).length === 0
                            width: parent.width
                            height: 150
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: qsTr("还没有最近播放记录。播几首歌，这里就会有足迹。")
                            color: root.sub
                            font: root.hmFont(12, Theme.regularWeight)
                        }
                    }
                }
            }

            // ============ 榜单 ============
            Column {
                visible: root.tab === 1
                width: parent.width
                spacing: 14

                Row {
                    width: parent.width
                    spacing: 14

                    // 最常听的歌
                    Rectangle {
                        width: (parent.width - 28) / 3
                        height: 520
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("最常听的歌")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("共 ") + String(root.report.totalTracksSeen || 0) + qsTr(" 首")
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                            ListView {
                                width: parent.width
                                height: (root.report.tracks || []).length === 0 ? 0 : parent.height - 30
                                clip: true
                                spacing: 3
                                boundsBehavior: Flickable.StopAtBounds
                                model: root.report.tracks || []
                                delegate: Rectangle {
                                    id: trackRow
                                    required property var modelData
                                    required property int index
                                    width: ListView.view ? ListView.view.width : 0
                                    height: 44
                                    radius: 12
                                    color: trackHover.containsMouse ? (root.dark ? "#14ffffff" : "#0c000000") : "transparent"
                                    Label {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 26
                                        text: String(trackRow.index + 1)
                                        color: trackRow.index < 3 ? root.accentRed : root.sub
                                        font: root.hmFont(13, trackRow.index < 3 ? Theme.boldWeight : Theme.mediumWeight, true)
                                    }
                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 40
                                        anchors.right: countChip.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        Label {
                                            width: parent.width
                                            text: String(trackRow.modelData.title || "")
                                            color: root.fg
                                            elide: Text.ElideRight
                                            font: root.hmFont(13, Theme.mediumWeight)
                                        }
                                        Label {
                                            width: parent.width
                                            text: root.trackSubtitle(trackRow.modelData)
                                            visible: text.length > 0
                                            color: root.sub
                                            elide: Text.ElideRight
                                            font: root.hmFont(11, Theme.regularWeight)
                                        }
                                    }
                                    Rectangle {
                                        id: countChip
                                        anchors.right: parent.right
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: countLabel.implicitWidth + 18
                                        height: 24
                                        radius: 12
                                        color: root.dark ? "#22f04438" : "#1af04438"
                                        Label {
                                            id: countLabel
                                            anchors.centerIn: parent
                                            text: String(trackRow.modelData.count || 0) + qsTr(" 次")
                                            color: root.accentRed
                                            font: root.hmFont(11, Theme.semiboldWeight, true)
                                        }
                                    }
                                    MouseArea {
                                        id: trackHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.openDetail("track", trackRow.modelData.id)
                                    }
                                }
                            }
                            Label {
                                visible: (root.report.tracks || []).length === 0
                                width: parent.width
                                height: 150
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: qsTr("还没有记录到播放。播几首歌，这里就会有足迹了。")
                                color: root.sub
                                font: root.hmFont(12, Theme.regularWeight)
                            }
                        }
                    }

                    // 常听歌手
                    Rectangle {
                        id: artistsCard
                        readonly property var list: root.report.artists || []
                        readonly property int peak: {
                            let m = 1
                            for (let i = 0; i < list.length; i++)
                                m = Math.max(m, Number(list[i].count) || 0)
                            return m
                        }
                        width: (parent.width - 28) / 3
                        height: 520
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("常听歌手")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("共 ") + String(root.report.totalArtistsSeen || 0) + qsTr(" 位")
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                            ListView {
                                width: parent.width
                                height: artistsCard.list.length === 0 ? 0 : parent.height - 30
                                clip: true
                                spacing: 6
                                boundsBehavior: Flickable.StopAtBounds
                                model: artistsCard.list
                                delegate: Item {
                                    id: artistRow
                                    required property var modelData
                                    required property int index
                                    width: ListView.view ? ListView.view.width : 0
                                    height: 40
                                    Label {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 24
                                        text: String(artistRow.index + 1)
                                        color: artistRow.index < 3 ? root.accentRed : root.sub
                                        font: root.hmFont(12, artistRow.index < 3 ? Theme.boldWeight : Theme.mediumWeight, true)
                                    }
                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 30
                                        anchors.right: artistCount.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4
                                        Label {
                                            width: parent.width
                                            text: String(artistRow.modelData.name || "")
                                            color: root.fg
                                            elide: Text.ElideRight
                                            font: root.hmFont(13, Theme.mediumWeight)
                                        }
                                        Rectangle {
                                            width: parent.width
                                            height: 6
                                            radius: 3
                                            color: root.trackBg
                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                height: parent.height
                                                radius: 3
                                                width: Math.max(6, parent.width * (Number(artistRow.modelData.count) || 0) / artistsCard.peak)
                                                color: artistRow.index === 0 ? root.accentRed : Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, root.dark ? 0.55 : 0.45)
                                                Behavior on width { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                                            }
                                        }
                                    }
                                    Label {
                                        id: artistCount
                                        anchors.right: parent.right
                                        anchors.rightMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 56
                                        horizontalAlignment: Text.AlignRight
                                        text: String(artistRow.modelData.count || 0) + qsTr(" 次")
                                        color: artistRow.index === 0 ? root.accentRed : root.sub
                                        font: root.hmFont(11, artistRow.index === 0 ? Theme.semiboldWeight : Theme.regularWeight, true)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.openDetail("artist", artistRow.modelData.name)
                                    }
                                }
                            }
                            Label {
                                visible: artistsCard.list.length === 0
                                width: parent.width
                                height: 150
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: qsTr("还没有歌手统计。")
                                color: root.sub
                                font: root.hmFont(12, Theme.regularWeight)
                            }
                        }
                    }

                    // 最爱专辑
                    Rectangle {
                        width: (parent.width - 28) / 3
                        height: 520
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("最爱专辑")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("按播放次数")
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                            ListView {
                                width: parent.width
                                height: (root.report.albums || []).length === 0 ? 0 : parent.height - 30
                                clip: true
                                spacing: 6
                                boundsBehavior: Flickable.StopAtBounds
                                model: root.report.albums || []
                                delegate: Rectangle {
                                    id: albumRow
                                    required property var modelData
                                    required property int index
                                    width: ListView.view ? ListView.view.width : 0
                                    height: 46
                                    radius: 12
                                    color: albumHover.containsMouse ? (root.dark ? "#14ffffff" : "#0c000000") : "transparent"
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32
                                        height: 32
                                        radius: 10
                                        color: root.dark ? "#22f04438" : "#1af04438"
                                        Label {
                                            anchors.centerIn: parent
                                            text: String(albumRow.modelData.name || "?").substring(0, 1)
                                            color: root.accentRed
                                            font: root.hmFont(13, Theme.semiboldWeight)
                                        }
                                    }
                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 46
                                        anchors.right: albumChip.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        Label {
                                            width: parent.width
                                            text: String(albumRow.modelData.name || "")
                                            color: root.fg
                                            elide: Text.ElideRight
                                            font: root.hmFont(13, Theme.mediumWeight)
                                        }
                                        Label {
                                            width: parent.width
                                            text: String(albumRow.modelData.artist || "")
                                            visible: text.length > 0
                                            color: root.sub
                                            elide: Text.ElideRight
                                            font: root.hmFont(11, Theme.regularWeight)
                                        }
                                    }
                                    Rectangle {
                                        id: albumChip
                                        anchors.right: parent.right
                                        anchors.rightMargin: 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: albumLabel.implicitWidth + 16
                                        height: 22
                                        radius: 11
                                        color: root.dark ? "#22f04438" : "#1af04438"
                                        Label {
                                            id: albumLabel
                                            anchors.centerIn: parent
                                            text: String(albumRow.modelData.count || 0) + qsTr(" 次")
                                            color: root.accentRed
                                            font: root.hmFont(11, Theme.semiboldWeight, true)
                                        }
                                    }
                                    MouseArea {
                                        id: albumHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.openDetail("album", albumRow.modelData.name)
                                    }
                                }
                            }
                            Label {
                                visible: (root.report.albums || []).length === 0
                                width: parent.width
                                height: 150
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: qsTr("还没有专辑统计。")
                                color: root.sub
                                font: root.hmFont(12, Theme.regularWeight)
                            }
                        }
                    }
                }
            }

            // ============ 趋势 ============
            Column {
                visible: root.tab === 2
                width: parent.width
                spacing: 14

                // 月度/30 天摘要
                Row {
                    width: parent.width
                    spacing: 14
                    Repeater {
                        model: [
                            { label: root.rangeLabel() + qsTr("播放"), value: String(root.report.totalPlays || 0), unit: qsTr("次"), sub: qsTr("活跃 ") + String(root.report.activeDays || 0) + qsTr(" 天"), accent: true },
                            { label: root.rangeLabel() + qsTr("聆听"), value: root.formatDuration(root.report.totalSeconds || 0), unit: "", sub: root.monthTitle() + qsTr(" ") + String(root.report.monthPlays || 0) + qsTr(" 次 · ") + root.monthDeltaText(), accent: false },
                            { label: qsTr("近 30 天"), value: String(root.last30Plays()), unit: qsTr("次"), sub: root.shortDuration(root.last30Seconds()), accent: false },
                            { label: qsTr("日均播放"), value: root.avgPerActiveDay(), unit: qsTr("次"), sub: qsTr("按活跃天数计"), accent: false }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: (content.width - 42) / 4
                            height: 104
                            radius: 18
                            color: root.cardBg
                            border.width: 1
                            border.color: root.cardBorder
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 18
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5
                                Label {
                                    text: modelData.label
                                    color: root.sub
                                    font: root.hmFont(12, Theme.regularWeight)
                                }
                                Row {
                                    spacing: 5
                                    Label {
                                        text: modelData.value
                                        color: modelData.accent ? root.accentRed : root.fg
                                        font: root.hmFont(modelData.value.length > 7 ? 20 : 26, Theme.boldWeight, true)
                                    }
                                    Label {
                                        visible: modelData.unit.length > 0
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 3
                                        text: modelData.unit
                                        color: root.sub
                                        font: root.hmFont(12, Theme.regularWeight)
                                    }
                                }
                                Label {
                                    width: parent.width
                                    text: modelData.sub
                                    color: root.sub
                                    elide: Text.ElideRight
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                        }
                    }
                }

                // 近 30 天趋势
                Rectangle {
                    width: parent.width
                    height: 236
                    radius: 20
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder
                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        anchors.topMargin: 18
                        anchors.bottomMargin: 14
                        spacing: 8
                        Item {
                            width: parent.width
                            height: 22
                            Label {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("近 30 天趋势")
                                color: root.fg
                                font: root.hmFont(15, Theme.semiboldWeight)
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("共 ") + String(root.last30Plays()) + qsTr(" 次 · ") + root.shortDuration(root.last30Seconds())
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight, true)
                            }
                        }
                        Item {
                            id: trend30
                            width: parent.width
                            height: parent.height - 30
                            readonly property var days: root.report.last30 || []
                            readonly property int peak: root.last30Peak()
                            Row {
                                anchors.fill: parent
                                spacing: 4
                                Repeater {
                                    model: trend30.days
                                    delegate: Item {
                                        id: trendCol
                                        required property var modelData
                                        required property int index
                                        width: (trend30.width - 29 * 4) / 30
                                        height: trend30.height
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: trendDate.top
                                            anchors.bottomMargin: 6
                                            width: Math.min(16, parent.width - 4)
                                            radius: 5
                                            height: Math.max(3, (trend30.height - 34) * (Number(trendCol.modelData.count) || 0) / trend30.peak)
                                            color: trendCol.index === trend30.days.length - 1 ? root.accentRed : (Number(trendCol.modelData.count) > 0 ? (root.dark ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.5) : "#e9a39d") : (root.dark ? "#14ffffff" : "#0f000000"))
                                            Behavior on height { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                                        }
                                        Label {
                                            id: trendDate
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            visible: trendCol.index === 0 || trendCol.index === 5 || trendCol.index === 10 || trendCol.index === 15 || trendCol.index === 20 || trendCol.index === 25 || trendCol.index === trend30.days.length - 1
                                            text: root.dayLabel(trendCol.modelData.date)
                                            color: trendCol.index === trend30.days.length - 1 ? root.fg : root.sub
                                            font: root.hmFont(10, Theme.regularWeight)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // 时段分布 + 星期分布
                Row {
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        id: hoursCard
                        readonly property var buckets: root.report.hours || []
                        readonly property int peak: {
                            let m = 1
                            for (let i = 0; i < buckets.length; i++) m = Math.max(m, Number(buckets[i]) || 0)
                            return m
                        }
                        width: (parent.width - 14) * 0.58
                        height: 300
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("时段分布")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.topHourCount() > 0
                                          ? (qsTr("最常 ") + root.topHourText() + qsTr(" · ") + root.topHourCount() + qsTr(" 次"))
                                          : qsTr("还没有记录")
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight, true)
                                }
                            }
                            Item {
                                id: hoursChart
                                width: parent.width
                                height: parent.height - 30
                                Row {
                                    anchors.fill: parent
                                    spacing: 4
                                    Repeater {
                                        model: hoursCard.buckets
                                        delegate: Item {
                                            id: hourCol
                                            required property var modelData
                                            required property int index
                                            width: (hoursChart.width - 23 * 4) / 24
                                            height: hoursChart.height
                                            readonly property int value: Number(modelData) || 0
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: hourLabel.top
                                                anchors.bottomMargin: 6
                                                width: Math.min(18, parent.width)
                                                radius: 5
                                                height: Math.max(3, (hoursChart.height - 36) * hourCol.value / hoursCard.peak)
                                                color: hourCol.index === root.topHourIndex() && hourCol.value > 0 ? root.accentRed
                                                       : (hourCol.value > 0 ? (root.dark ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.45) : "#e9a39d") : (root.dark ? "#14ffffff" : "#0f000000"))
                                                Behavior on height { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                                            }
                                            Label {
                                                id: hourLabel
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                visible: hourCol.index === 0 || hourCol.index === 6 || hourCol.index === 12 || hourCol.index === 18 || hourCol.index === 23
                                                text: hourCol.index === 0 ? "0" : (hourCol.index === 23 ? "23" : String(hourCol.index))
                                                color: root.sub
                                                font: root.hmFont(10, Theme.regularWeight, true)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: (parent.width - 14) * 0.42
                        height: 300
                        radius: 20
                        color: root.cardBg
                        border.width: 1
                        border.color: root.cardBorder
                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            anchors.topMargin: 18
                            anchors.bottomMargin: 16
                            spacing: 8
                            Item {
                                width: parent.width
                                height: 22
                                Label {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("星期分布")
                                    color: root.fg
                                    font: root.hmFont(15, Theme.semiboldWeight)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.topWeekdayCount() > 0
                                          ? (qsTr("最常 ") + root.topWeekdayText() + qsTr(" · ") + root.topWeekdayCount() + qsTr(" 次"))
                                          : qsTr("还没有记录")
                                    color: root.sub
                                    font: root.hmFont(11, Theme.regularWeight)
                                }
                            }
                            Item {
                                id: weekChart
                                width: parent.width
                                height: parent.height - 30
                                readonly property int peak: root.weekdayPeak()
                                Row {
                                    anchors.fill: parent
                                    spacing: 10
                                    Repeater {
                                        model: 7
                                        delegate: Item {
                                            id: weekCol
                                            required property int index
                                            width: (weekChart.width - 60) / 7
                                            height: weekChart.height
                                            readonly property int value: root.weekdayValue(weekCol.index)
                                            Label {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.top: parent.top
                                                text: String(weekCol.value)
                                                color: weekCol.value > 0 && weekCol.value === weekChart.peak ? root.accentRed : root.sub
                                                font: root.hmFont(11, Theme.mediumWeight, true)
                                            }
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: weekLabel.top
                                                anchors.bottomMargin: 6
                                                width: 24
                                                radius: 8
                                                height: Math.max(4, (weekChart.height - 58) * weekCol.value / weekChart.peak)
                                                color: weekCol.value > 0 && weekCol.value === weekChart.peak ? root.accentRed
                                                       : (weekCol.value > 0 ? (root.dark ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.35) : "#f3c2be") : (root.dark ? "#14ffffff" : "#0f000000"))
                                                Behavior on height { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                                            }
                                            Label {
                                                id: weekLabel
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                text: root.weekdayBarLabel(weekCol.index)
                                                color: root.sub
                                                font: root.hmFont(10, Theme.regularWeight)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

// ============ 成就 ============
            Column {
                id: achievementsTab
                visible: root.tab === 3
                width: parent.width
                spacing: 14

                Rectangle {
                    width: parent.width
                    height: 84
                    radius: 20
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder
                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 42
                        radius: 13
                        color: root.dark ? "#22f04438" : "#1af04438"
                        Image {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: Qt.resolvedUrl("../assets/icon-badge.svg")
                            fillMode: Image.PreserveAspectFit
                        }
                    }
                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 74
                        anchors.right: countWrap.left
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5
                        Label {
                            text: qsTr("听歌成就")
                            color: root.fg
                            font: root.hmFont(15, Theme.semiboldWeight)
                        }
                        Label {
                            width: parent.width
                            text: qsTr("已经点亮 ") + root.unlockedCount() + qsTr(" 枚勋章 · 继续听歌，把剩下的也收进足迹里。")
                            color: root.sub
                            elide: Text.ElideRight
                            font: root.hmFont(12, Theme.regularWeight)
                        }
                    }
                    Label {
                        id: countWrap
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.unlockedCount() + " / " + (root.report.achievements || []).length
                        color: root.accentRed
                        font: root.hmFont(24, Theme.boldWeight, true)
                    }
                }

                // 生涯里程碑时间线
                Rectangle {
                    id: milestoneCard
                    readonly property int rows: Math.max(1, Math.ceil(Math.max(1, root.milestoneList.length) / 3))
                    readonly property var nextM: root.nextMilestone()
                    width: parent.width
                    height: 18 + 22 + 8 + rows * 48 + Math.max(0, rows - 1) * 10 + 12 + 20 + 16
                    radius: 20
                    color: root.cardBg
                    border.width: 1
                    border.color: root.cardBorder
                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        anchors.topMargin: 18
                        spacing: 8
                        Item {
                            width: parent.width
                            height: 22
                            Label {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("听歌生涯里程碑")
                                color: root.fg
                                font: root.hmFont(15, Theme.semiboldWeight)
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("已解锁 ") + root.milestoneList.length + qsTr(" / ") + (root.report.milestones || []).length
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight, true)
                            }
                        }
                        Flow {
                            width: parent.width
                            spacing: 10
                            visible: root.milestoneList.length > 0
                            Repeater {
                                model: root.milestoneList
                                delegate: Rectangle {
                                    id: milestoneCell
                                    required property var modelData
                                    width: (milestoneCard.width - 40 - 20) / 3
                                    height: 48
                                    radius: 12
                                    color: root.trackBg
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 30
                                        height: 30
                                        radius: 10
                                        color: root.dark ? "#26f04438" : "#1cf04438"
                                        Image {
                                            anchors.centerIn: parent
                                            width: 16
                                            height: 16
                                            source: Qt.resolvedUrl("../assets/icon-" + String(milestoneCell.modelData.icon || "sparkle") + ".svg")
                                            fillMode: Image.PreserveAspectFit
                                        }
                                    }
                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 46
                                        anchors.right: parent.right
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        Label {
                                            width: parent.width
                                            text: String(milestoneCell.modelData.title || "")
                                            color: root.fg
                                            elide: Text.ElideRight
                                            font: root.hmFont(12, Theme.semiboldWeight)
                                        }
                                        Label {
                                            width: parent.width
                                            text: root.milestoneDate(milestoneCell.modelData.at)
                                            color: root.sub
                                            elide: Text.ElideRight
                                            font: root.hmFont(10, Theme.regularWeight, true)
                                        }
                                    }
                                }
                            }
                        }
                        Label {
                            visible: root.milestoneList.length === 0
                            width: parent.width
                            height: 48
                            verticalAlignment: Text.AlignVCenter
                            text: qsTr("还没有解锁里程碑。播几首歌，第一个节点就会点亮。")
                            color: root.sub
                            font: root.hmFont(12, Theme.regularWeight)
                        }
                        Item {
                            width: parent.width
                            height: 20
                            visible: milestoneCard.nextM !== null
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: root.accentRed
                                opacity: 0.7
                            }
                            Label {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: milestoneCard.nextM !== null
                                      ? (qsTr("下一站 · ") + milestoneCard.nextM.title + "：" + milestoneCard.nextM.desc)
                                      : qsTr("全部里程碑已点亮")
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                    }
                }

                // 成就分类筛选
                Row {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: [qsTr("全部"), qsTr("坚持"), qsTr("探索"), qsTr("时长"), qsTr("回响"), qsTr("时刻")]
                        delegate: Rectangle {
                            id: groupPill
                            required property var modelData
                            readonly property bool active: root.achGroup === modelData
                            width: groupLabel.implicitWidth + 28
                            height: 30
                            radius: 15
                            color: active ? (root.dark ? "#33f04438" : "#1ff04438") : (groupHover.containsMouse ? (root.dark ? "#14ffffff" : "#0d000000") : "transparent")
                            border.width: 1
                            border.color: active ? root.accentRed : (root.dark ? "#22ffffff" : "#16000000")
                            Behavior on color { ColorAnimation { duration: motion.fast } }
                            Label {
                                id: groupLabel
                                anchors.centerIn: parent
                                text: groupPill.modelData
                                color: groupPill.active ? root.accentRed : root.sub
                                font: root.hmFont(12, groupPill.active ? Theme.semiboldWeight : Theme.mediumWeight)
                            }
                            MouseArea {
                                id: groupHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectAchGroup(groupPill.modelData)
                            }
                        }
                    }
                }

                Grid {
                    id: achGrid
                    width: parent.width
                    columns: 3
                    columnSpacing: 14
                    rowSpacing: 14
                    height: root.achList.length === 0 ? 1 : Math.ceil(root.achList.length / 3) * 112 + (Math.ceil(root.achList.length / 3) - 1) * 14
                    Repeater {
                        model: root.achList
                        delegate: Rectangle {
                            id: achCard
                            required property var modelData
                            width: (achGrid.width - 28) / 3
                            height: 112
                            radius: 18
                            color: root.cardBg
                            border.width: 1
                            border.color: achCard.modelData.unlocked ? (root.dark ? "#44f04438" : "#2ef04438") : root.cardBorder
                            Rectangle {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.top: parent.top
                                anchors.topMargin: 16
                                width: 40
                                height: 40
                                radius: 12
                                color: achCard.modelData.unlocked ? (root.dark ? "#26f04438" : "#1cf04438") : root.trackBg
                                Image {
                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    source: Qt.resolvedUrl("../assets/icon-" + String(achCard.modelData.icon || "sparkle") + ".svg")
                                    fillMode: Image.PreserveAspectFit
                                    opacity: achCard.modelData.unlocked ? 1.0 : 0.35
                                }
                            }
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 68
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.top: parent.top
                                anchors.topMargin: 14
                                spacing: 2
                                Row {
                                    width: parent.width
                                    spacing: 8
                                    Label {
                                        text: String(achCard.modelData.title || "")
                                        color: achCard.modelData.unlocked ? root.fg : root.sub
                                        font: root.hmFont(14, Theme.semiboldWeight)
                                    }
                                    Label {
                                        visible: !!achCard.modelData.unlocked
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: qsTr("已点亮")
                                        color: root.accentRed
                                        font: root.hmFont(10, Theme.semiboldWeight)
                                    }
                                }
                                Row {
                                    width: parent.width
                                    spacing: 6
                                    Label {
                                        text: String(achCard.modelData.desc || "")
                                        color: root.sub
                                        font: root.hmFont(11, Theme.regularWeight)
                                    }
                                }
                                Label {
                                    text: String(achCard.modelData.group || "")
                                    color: root.dark ? "#8f888d" : "#9a8f92"
                                    font: root.hmFont(10, Theme.regularWeight)
                                }
                            }
                            Item {
                                anchors.left: parent.left
                                anchors.leftMargin: 68
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 14
                                height: 26
                                Rectangle {
                                    id: achBar
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: achText.top
                                    anchors.bottomMargin: 5
                                    height: 6
                                    radius: 3
                                    color: root.trackBg
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: parent.height
                                        radius: 3
                                        width: Math.max(3, parent.width * root.achievementRatio(achCard.modelData))
                                        color: achCard.modelData.unlocked ? root.accentRed : Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.55)
                                        Behavior on width { NumberAnimation { duration: motion.slow; easing.type: Easing.OutCubic } }
                                    }
                                }
                                Label {
                                    id: achText
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    text: root.achievementProgress(achCard.modelData)
                                    color: root.sub
                                    font: root.hmFont(10, Theme.regularWeight, true)
                                }
                                Label {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    text: achCard.modelData.unlocked ? qsTr("已达成") : (Math.round(root.achievementRatio(achCard.modelData) * 100) + "%")
                                    color: achCard.modelData.unlocked ? root.accentRed : root.sub
                                    font: root.hmFont(10, Theme.mediumWeight, true)
                                }
                            }
                        }
                    }
                }
                Label {
                    visible: root.achList.length === 0
                    width: parent.width
                    height: 80
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("这个分类还没有成就。")
                    color: root.sub
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }
        }
    }

    // 1.2.3 · 全插件整体化：弹层与报告改为按需加载，平时不创建 8 页报告和详情弹层的绑定与节点。
    Loader {
        id: footprintSheetLoader
        anchors.fill: parent
        z: 60
        active: root.sheetMode.length > 0
        visible: root.sheetMode.length > 0
        source: "FootprintSheet.qml"
        onLoaded: {
            if (!item) return
            item.plugin = Qt.binding(function () { return root.plugin })
            item.report = Qt.binding(function () { return root.report })
            item.mode = Qt.binding(function () { return root.sheetMode })
            item.payload = Qt.binding(function () { return root.sheetPayload })
            item.dark = Qt.binding(function () { return root.dark })
            item.close.connect(function () { root.closeSheet() })
            item.saved.connect(function (updatedReport) { root.handleGoalSaved(updatedReport) })
        }
    }

    // 我的听歌报告（全屏海报，按需加载）
    Loader {
        id: footprintReportLoader
        anchors.fill: parent
        z: 70
        active: root.reportOpen
        visible: root.reportOpen
        source: "FootprintReport.qml"
        onLoaded: {
            if (!item) return
            item.plugin = Qt.binding(function () { return root.plugin })
            item.report = Qt.binding(function () { return root.report })
            item.dark = Qt.binding(function () { return root.dark })
            item.close.connect(function () { root.reportOpen = false })
        }
    }

    // 1.2.3 · 听歌足迹 2.1：备份与恢复（导出 JSON/CSV，导入前预览，合并或覆盖恢复）。
    HmModal {
        id: backupDialog
        anchors.fill: parent
        z: 80
        visible: root.backupOpen
        dark: root.dark
        title: qsTr("备份与恢复")
        subtitle: qsTr("备份只写入你选择的文件夹；导入先预览，确认后才应用。")
        dialogWidth: 640
        dialogHeight: root.importPreview ? 560 : 440
        closeOnScrim: false
        onCloseRequested: root.closeBackup()

        Column {
            anchors.fill: parent
            spacing: 12

            Rectangle {
                width: parent.width
                height: exportCol.implicitHeight + 30
                radius: 18
                color: root.dark ? "#12ffffff" : "#0a000000"
                border.width: 1
                border.color: root.dark ? "#1cffffff" : "#14000000"
                Column {
                    id: exportCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    anchors.topMargin: 15
                    spacing: 8
                    Row {
                        spacing: 10
                        Label {
                            id: exportTitle
                            text: qsTr("导出备份")
                            color: root.fg
                            height: 22
                            verticalAlignment: Text.AlignVCenter
                            font: root.hmFont(14, Theme.semiboldWeight)
                        }
                        Label {
                            text: qsTr("JSON 可恢复 · CSV 看榜单与统计")
                            color: root.sub
                            height: 22
                            verticalAlignment: Text.AlignVCenter
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                    Label {
                        width: parent.width
                        text: qsTr("JSON 包含累计统计、最近 120 天明细、听歌目标与里程碑；CSV 包含概览、歌曲榜、歌手榜和每日趋势。")
                        color: root.sub
                        wrapMode: Text.WordWrap
                        font: root.hmFont(12, Theme.regularWeight)
                    }
                    Rectangle {
                        width: 156
                        height: 34
                        radius: 17
                        opacity: root.backupBusy ? 0.5 : 1
                        color: exportHover.pressed ? "#d63329" : (exportHover.containsMouse ? "#f65b50" : root.accentRed)
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                        Label {
                            anchors.centerIn: parent
                            text: root.backupBusy ? qsTr("请稍候…") : qsTr("导出 JSON 与 CSV")
                            color: "#ffffff"
                            font: root.hmFont(12, Theme.semiboldWeight)
                        }
                        MouseArea {
                            id: exportHover
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !root.backupBusy
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.exportBackup()
                        }
                    }
                }
            }

            Label {
                visible: root.backupMessage.length > 0
                width: parent.width
                text: root.backupMessage
                color: root.backupBusy ? root.sub : root.accentRed
                wrapMode: Text.WordWrap
                font: root.hmFont(12, Theme.mediumWeight)
            }

            Rectangle {
                width: parent.width
                height: importCol.implicitHeight + 30
                radius: 18
                color: root.dark ? "#12ffffff" : "#0a000000"
                border.width: 1
                border.color: root.dark ? "#1cffffff" : "#14000000"
                Column {
                    id: importCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    anchors.topMargin: 15
                    spacing: 10
                    Row {
                        spacing: 10
                        Label {
                            text: qsTr("从备份恢复")
                            color: root.fg
                            font: root.hmFont(14, Theme.semiboldWeight)
                        }
                        Label {
                            text: qsTr("只读取你选择的 JSON 文件")
                            color: root.sub
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                    Row {
                        id: importCardRow
                        spacing: 10
                        Rectangle {
                            width: 132
                            height: 34
                            radius: 17
                            color: pickHover.pressed ? "#33f04438" : (pickHover.containsMouse ? (root.dark ? "#22ffffff" : "#14000000") : "transparent")
                            border.width: 1
                            border.color: root.dark ? "#33ffffff" : "#22000000"
                            Behavior on color { ColorAnimation { duration: motion.fast } }
                            Label {
                                anchors.centerIn: parent
                                text: qsTr("选择备份文件")
                                color: root.fg
                                font: root.hmFont(12, Theme.mediumWeight)
                            }
                            MouseArea {
                                id: pickHover
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.backupBusy
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pickImport()
                            }
                        }
                        Label {
                            visible: root.importPreview !== null
                            text: root.importFileName
                            color: root.sub
                            height: 34
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            width: Math.max(0, importCardRow.width - 150)
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                    Rectangle {
                        visible: root.importPreview !== null
                        width: parent.width
                        height: previewCol.implicitHeight + 24
                        radius: 14
                        color: root.dark ? "#0fffffff" : "#08000000"
                        border.width: 1
                        border.color: root.dark ? "#1affffff" : "#14000000"
                        Column {
                            id: previewCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 12
                            spacing: 10
                            Label {
                                text: qsTr("备份预览")
                                color: root.fg
                                font: root.hmFont(12, Theme.semiboldWeight)
                            }
                            Row {
                                width: parent.width
                                spacing: 16
                                Repeater {
                                    model: root.importPreview ? [
                                        { label: qsTr("累计播放"), value: String(root.importPreview.totalPlays || 0) + qsTr(" 次") },
                                        { label: qsTr("聆听时长"), value: root.formatDuration(root.importPreview.totalSeconds || 0) },
                                        { label: qsTr("活跃天数"), value: String(root.importPreview.activeDays || 0) + qsTr(" 天") },
                                        { label: qsTr("听过歌曲"), value: String(root.importPreview.tracksSeen || 0) + qsTr(" 首") }
                                    ] : []
                                    delegate: Column {
                                        id: prevStat
                                        required property var modelData
                                        width: (previewCol.width - 48) / 4
                                        spacing: 3
                                        Label {
                                            text: prevStat.modelData.value
                                            color: root.fg
                                            elide: Text.ElideRight
                                            width: parent.width
                                            font: root.hmFont(14, Theme.semiboldWeight, true)
                                        }
                                        Label {
                                            text: prevStat.modelData.label
                                            color: root.sub
                                            font: root.hmFont(11, Theme.regularWeight)
                                        }
                                    }
                                }
                            }
                            Label {
                                width: parent.width
                                text: root.importPreview
                                      ? qsTr("记录区间：") + (root.importPreview.firstDay || root.importPreview.since || qsTr("未知"))
                                        + (root.importPreview.lastDay ? " ~ " + root.importPreview.lastDay : "")
                                      : ""
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                            Label {
                                width: parent.width
                                text: qsTr("合并导入：相同日期与歌曲取较大值，保留当前目标；覆盖恢复：用备份完整替换当前足迹，恢复前会自动在插件私有存储留一份快照。")
                                color: root.sub
                                wrapMode: Text.WordWrap
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                            Row {
                                spacing: 10
                                Rectangle {
                                    width: 104
                                    height: 34
                                    radius: 17
                                    opacity: root.backupBusy ? 0.5 : 1
                                    color: mergeHover.pressed ? "#33f04438" : (mergeHover.containsMouse ? (root.dark ? "#22ffffff" : "#14000000") : "transparent")
                                    border.width: 1
                                    border.color: root.dark ? "#33ffffff" : "#22000000"
                                    Behavior on color { ColorAnimation { duration: motion.fast } }
                                    Label {
                                        anchors.centerIn: parent
                                        text: qsTr("合并导入")
                                        color: root.fg
                                        font: root.hmFont(12, Theme.mediumWeight)
                                    }
                                    MouseArea {
                                        id: mergeHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.backupBusy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.applyImport("merge")
                                    }
                                }
                                Rectangle {
                                    width: 104
                                    height: 34
                                    radius: 17
                                    opacity: root.backupBusy ? 0.5 : 1
                                    color: overwriteHover.pressed ? "#b52a22" : (overwriteHover.containsMouse ? "#d63329" : root.accentRed)
                                    Behavior on color { ColorAnimation { duration: motion.fast } }
                                    Label {
                                        anchors.centerIn: parent
                                        text: qsTr("覆盖恢复")
                                        color: "#ffffff"
                                        font: root.hmFont(12, Theme.semiboldWeight)
                                    }
                                    MouseArea {
                                        id: overwriteHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.backupBusy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.applyImport("replace")
                                    }
                                }
                                Rectangle {
                                    width: 86
                                    height: 34
                                    radius: 17
                                    opacity: root.backupBusy ? 0.5 : 1
                                    color: "transparent"
                                    Label {
                                        anchors.centerIn: parent
                                        text: qsTr("重新选择")
                                        color: root.sub
                                        font: root.hmFont(12, Theme.mediumWeight)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !root.backupBusy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.pickImport()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}