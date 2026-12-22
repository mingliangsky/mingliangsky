pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme
import EchoMusic.PluginSdk

// 1.2.3 · 听歌足迹弹层：当日详情 / 歌曲·歌手·专辑档案 / 听歌目标设置，共用一层华为玻璃风弹窗。
Item {
    id: root
    HmStyle { id: style }
    property var plugin: null
    property var report: null
    property string mode: ""
    property var payload: null
    property bool dark: true
    signal close()
    signal saved(var updatedReport)

    readonly property color fg: root.dark ? style.textPrimary : "#211d20"
    readonly property color sub: root.dark ? style.textSecondary : "#a29ca1"
    readonly property color accentRed: style.accent
    readonly property color cardBg: root.dark ? "#1affffff" : "#ffffff"
    readonly property color cardBorder: root.dark ? "#1fffffff" : "#12000000"
    readonly property color innerBg: root.dark ? "#12ffffff" : "#0a000000"
    readonly property color trackBg: root.dark ? "#14ffffff" : "#0f000000"
    property int draftDailyMinutes: 30
    property int draftDailyPlays: 0
    property int draftWeeklyPlays: 0
    property bool sending: false
    visible: root.mode.length > 0

    readonly property var dayData: (root.mode === "day" && root.payload && root.payload.date)
        ? root.payload
        : ({ date: "", plays: 0, seconds: 0, hours: [], tracks: [], recent: [], hasHours: false, isToday: false })
    readonly property var detailData: (root.mode === "detail" && root.payload && root.payload.kind)
        ? root.payload
        : ({ kind: "", title: "", subtitle: "", count: 0, seconds: 0, firstAt: 0, lastAt: 0, trend: [], items: [], meta: [] })

    function hmFont(pixelSize, weight, tabular) {
        return style.hmFont(pixelSize, weight, tabular)
    }

    function pad2(n) { return n < 10 ? "0" + n : "" + n }

    function dayLabel(dateText) {
        const parts = String(dateText || "").split("-")
        if (parts.length < 3)
            return String(dateText || "")
        return Number(parts[1]) + "/" + Number(parts[2])
    }

    function relativeDay(day) {
        if (!day)
            return ""
        const today = (root.report && root.report.today) || ""
        const yesterday = (root.report && root.report.yesterday) || ""
        if (day === today)
            return qsTr("今天")
        if (day === yesterday)
            return qsTr("昨天")
        return ""
    }

    function dateText(ms) {
        if (!ms)
            return "—"
        const d = new Date(Number(ms) || 0)
        if (isNaN(d.getTime()))
            return "—"
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate())
    }

    function dateTimeText(ms) {
        if (!ms)
            return "—"
        const d = new Date(Number(ms) || 0)
        if (isNaN(d.getTime()))
            return "—"
        return root.dateText(ms) + " " + root.pad2(d.getHours()) + ":" + root.pad2(d.getMinutes())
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
            return qsTr("0 秒")
        if (s < 60)
            return s + qsTr(" 秒")
        const m = Math.floor(s / 60)
        if (m < 60)
            return m + qsTr(" 分钟")
        const h = Math.floor(m / 60)
        const rm = m % 60
        return rm > 0 ? (h + qsTr(" 小时 ") + rm + qsTr(" 分")) : (h + qsTr(" 小时"))
    }

    function dayTitle() {
        const rel = root.relativeDay(root.dayData.date)
        return root.dayData.date + (rel.length > 0 ? (" · " + rel) : "")
    }

    function dayHoursPeak() {
        let m = 1
        const arr = root.dayData.hours || []
        for (let i = 0; i < arr.length; i++) m = Math.max(m, Number(arr[i]) || 0)
        return m
    }

    function detailTrendPeak() {
        let m = 1
        const arr = root.detailData.trend || []
        for (let i = 0; i < arr.length; i++) m = Math.max(m, Number(arr[i].count) || 0)
        return m
    }

    function detailTrendTotal() {
        let n = 0
        const arr = root.detailData.trend || []
        for (let i = 0; i < arr.length; i++) n += Number(arr[i].count) || 0
        return n
    }

    function detailKindLabel() {
        if (root.detailData.kind === "track") return qsTr("歌曲档案")
        if (root.detailData.kind === "artist") return qsTr("歌手档案")
        if (root.detailData.kind === "album") return qsTr("专辑档案")
        return qsTr("档案")
    }

    function detailItemsTitle() {
        if (root.detailData.kind === "track") return qsTr("近 30 天每日记录")
        if (root.detailData.kind === "artist") return qsTr("代表歌曲")
        return qsTr("专辑歌曲")
    }

    function detailEmptyText() {
        if (root.detailData.kind === "track")
            return qsTr("近 30 天没有新的播放明细（升级前的历史只保留累计数据）。")
        return qsTr("暂无更多明细。")
    }

    function detailItemTitle(item) {
        if (!item)
            return ""
        if (root.detailData.kind === "track")
            return root.dayLabel(item.date) + qsTr(" · ") + (root.relativeDay(item.date) || qsTr("当天"))
        return String(item.title || "")
    }

    function detailItemSub(item) {
        if (!item)
            return ""
        if (root.detailData.kind === "track")
            return root.shortDuration(item.seconds || 0)
        const parts = []
        const a = String(item.artist || "")
        const al = String(item.album || "")
        if (a.length > 0) parts.push(a)
        if (al.length > 0) parts.push(al)
        if ((Number(item.seconds) || 0) >= 60) parts.push(root.shortDuration(item.seconds))
        return parts.join(" · ")
    }

    function detailItemCount(item) {
        return String((item && item.count) || 0) + qsTr(" 次")
    }

    function saveGoals() {
        if (root.sending || !root.plugin || typeof root.plugin.executeCommand !== "function")
            return
        root.sending = true
        try {
            const op = root.plugin.executeCommand("huawei.footprint-goal", {
                dailyMinutes: root.draftDailyMinutes,
                dailyPlays: root.draftDailyPlays,
                weeklyPlays: root.draftWeeklyPlays,
                range: (root.report && root.report.range && root.report.range.key) || "all"
            })
            const apply = function () {
                root.sending = false
                if (!op || op.state === EchoPluginOperation.Failed || !op.result)
                    return
                if (op.result.report)
                    root.saved(op.result.report)
                else
                    root.close()
            }
            if (op && op.completed && typeof op.completed.connect === "function")
                op.completed.connect(apply)
            if (op)
                apply()
            else
                root.sending = false
        } catch (error) {
            root.sending = false
        }
    }

    onModeChanged: {
        if (root.mode === "goal") {
            const g = (root.report && root.report.goals) || {}
            root.draftDailyMinutes = Math.max(0, Math.min(180, Math.round(Number(g.dailyMinutes) || 0)))
            root.draftDailyPlays = Math.max(0, Math.min(100, Math.round(Number(g.dailyPlays) || 0)))
            root.draftWeeklyPlays = Math.max(0, Math.min(300, Math.round(Number(g.weeklyPlays) || 0)))
        }
        root.sending = false
    }

    // 1.2.3 · 全插件整体化：套用 HmModal（统一遮罩 / 24 圆角 / 顶部红光晕 / 关闭热区）。
    HmModal {
        id: modal
        anchors.fill: parent
        dark: root.dark
        dialogWidth: 780
        dialogHeight: root.mode === "goal" ? 540 : 620
        title: root.mode === "day" ? root.dayTitle()
               : (root.mode === "detail" ? root.detailData.title : qsTr("听歌目标"))
        subtitle: root.mode === "day" ? qsTr("那天在听什么")
                  : (root.mode === "detail"
                     ? (root.detailKindLabel() + (root.detailData.subtitle ? (" · " + root.detailData.subtitle) : ""))
                     : qsTr("设置每日与每周目标，达成情况会显示在足迹总览里"))
        onCloseRequested: root.close()

        Column {
            id: sheetColumn
            anchors.fill: parent
            spacing: 12

            // ============ 当日详情 ============
            Column {
                visible: root.mode === "day"
                width: parent.width
                spacing: 12
                Row {
                    width: parent.width
                    spacing: 12
                    Repeater {
                        model: [
                            { label: qsTr("播放次数"), value: String(root.dayData.plays || 0) + qsTr(" 次") },
                            { label: qsTr("聆听时长"), value: root.formatDuration(root.dayData.seconds || 0) },
                            { label: qsTr("当天歌曲"), value: String((root.dayData.tracks || []).length) + qsTr(" 首") }
                        ]
                        delegate: Rectangle {
                            id: dayMetric
                            required property var modelData
                            width: (modal.dialog.width - 52 - 24) / 3
                            height: 72
                            radius: 14
                            color: root.innerBg
                            border.width: 1
                            border.color: root.cardBorder
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                Label { text: dayMetric.modelData.label; color: root.sub; font: root.hmFont(11, Theme.regularWeight) }
                                Label {
                                    text: dayMetric.modelData.value
                                    color: root.dark ? "#f5f3f4" : "#211d20"
                                    font: root.hmFont(17, Theme.boldWeight, true)
                                }
                            }
                        }
                    }
                }
                // 时段分布
                Rectangle {
                    width: parent.width
                    height: 124
                    radius: 16
                    color: root.innerBg
                    border.width: 1
                    border.color: root.cardBorder
                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.topMargin: 10
                        anchors.bottomMargin: 8
                        spacing: 4
                        Label {
                            text: qsTr("当天时段分布")
                            color: root.fg
                            font: root.hmFont(12, Theme.semiboldWeight)
                        }
                        Item {
                            width: parent.width
                            height: parent.height - 22
                            Row {
                                anchors.fill: parent
                                spacing: 3
                                Repeater {
                                    model: root.dayData.hours || []
                                    delegate: Item {
                                        id: dayHourCol
                                        required property var modelData
                                        required property int index
                                        width: (parent.width - 23 * 3) / 24
                                        height: parent.height
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: dayHourLabel.top
                                            anchors.bottomMargin: 4
                                            width: Math.min(14, parent.width)
                                            radius: 4
                                            height: Math.max(3, (parent.height - 24) * (Number(dayHourCol.modelData) || 0) / root.dayHoursPeak())
                                            color: (Number(dayHourCol.modelData) || 0) > 0 ? root.accentRed : (root.dark ? "#14ffffff" : "#0f000000")
                                        }
                                        Label {
                                            id: dayHourLabel
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            visible: dayHourCol.index === 0 || dayHourCol.index === 6 || dayHourCol.index === 12 || dayHourCol.index === 18 || dayHourCol.index === 23
                                            text: String(dayHourCol.index)
                                            color: root.sub
                                            font: root.hmFont(9, Theme.regularWeight, true)
                                        }
                                    }
                                }
                            }
                            Label {
                                anchors.centerIn: parent
                                visible: !root.dayData.hasHours
                                text: qsTr("这一天的历史数据只保留了汇总，没有时段明细")
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                    }
                }
                // 歌曲列表
                Label {
                    text: qsTr("当天听过的歌")
                    color: root.fg
                    font: root.hmFont(13, Theme.semiboldWeight)
                }
                ListView {
                    width: parent.width
                    height: (root.dayData.tracks || []).length === 0 ? 0 : 196
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.dayData.tracks || []
                    delegate: Rectangle {
                        id: dayTrackRow
                        required property var modelData
                        required property int index
                        width: ListView.view ? ListView.view.width : 0
                        height: 42
                        radius: 12
                        color: dayTrackHover.containsMouse ? (root.dark ? "#14ffffff" : "#0c000000") : "transparent"
                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            text: String(dayTrackRow.index + 1)
                            color: dayTrackRow.index < 3 ? root.accentRed : root.sub
                            font: root.hmFont(12, dayTrackRow.index < 3 ? Theme.boldWeight : Theme.mediumWeight, true)
                        }
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 38
                            anchors.right: dayCountChip.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Label {
                                width: parent.width
                                text: String(dayTrackRow.modelData.title || "")
                                color: root.fg
                                elide: Text.ElideRight
                                font: root.hmFont(13, Theme.mediumWeight)
                            }
                            Label {
                                width: parent.width
                                text: {
                                    const parts = []
                                    const a = String(dayTrackRow.modelData.artist || "")
                                    const al = String(dayTrackRow.modelData.album || "")
                                    if (a.length > 0) parts.push(a)
                                    if (al.length > 0) parts.push(al)
                                    if ((Number(dayTrackRow.modelData.seconds) || 0) >= 60) parts.push(root.shortDuration(dayTrackRow.modelData.seconds))
                                    return parts.join(" · ")
                                }
                                visible: text.length > 0
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                        Rectangle {
                            id: dayCountChip
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: dayCountLabel.implicitWidth + 16
                            height: 24
                            radius: 12
                            color: root.dark ? "#22f04438" : "#1af04438"
                            Label {
                                id: dayCountLabel
                                anchors.centerIn: parent
                                text: String(dayTrackRow.modelData.count || 0) + qsTr(" 次")
                                color: root.accentRed
                                font: root.hmFont(11, Theme.semiboldWeight, true)
                            }
                        }
                        MouseArea {
                            id: dayTrackHover
                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }
                }
                Label {
                    visible: (root.dayData.tracks || []).length === 0
                    width: parent.width
                    height: 200
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: root.dayData.plays > 0
                          ? qsTr("这一天的历史数据只保留了汇总，没有歌曲明细。")
                          : qsTr("这一天没有播放记录。")
                    color: root.sub
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }

            // ============ 档案详情 ============
            Column {
                visible: root.mode === "detail"
                width: parent.width
                spacing: 12
                Row {
                    width: parent.width
                    spacing: 12
                    Repeater {
                        model: [
                            { label: qsTr("播放次数"), value: String(root.detailData.count || 0) + qsTr(" 次") },
                            { label: qsTr("累计聆听"), value: (root.detailData.seconds || 0) > 0 ? root.formatDuration(root.detailData.seconds) : "—" },
                            { label: qsTr("首次记录"), value: root.dateText(root.detailData.firstAt) },
                            { label: qsTr("最近播放"), value: root.dateText(root.detailData.lastAt) }
                        ]
                        delegate: Rectangle {
                            id: detailMetric
                            required property var modelData
                            width: (modal.dialog.width - 52 - 36) / 4
                            height: 72
                            radius: 14
                            color: root.innerBg
                            border.width: 1
                            border.color: root.cardBorder
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                Label { text: detailMetric.modelData.label; color: root.sub; font: root.hmFont(11, Theme.regularWeight) }
                                Label {
                                    width: parent.width
                                    text: detailMetric.modelData.value
                                    color: root.dark ? "#f5f3f4" : "#211d20"
                                    elide: Text.ElideRight
                                    font: root.hmFont(16, Theme.boldWeight, true)
                                }
                            }
                        }
                    }
                }
                // 近 30 天趋势
                Rectangle {
                    width: parent.width
                    height: 132
                    radius: 16
                    color: root.innerBg
                    border.width: 1
                    border.color: root.cardBorder
                    Column {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.topMargin: 10
                        anchors.bottomMargin: 8
                        spacing: 4
                        Item {
                            width: parent.width
                            height: 20
                            Label {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("近 30 天趋势")
                                color: root.fg
                                font: root.hmFont(12, Theme.semiboldWeight)
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("共 ") + root.detailTrendTotal() + qsTr(" 次")
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight, true)
                            }
                        }
                        Item {
                            id: detailTrend
                            width: parent.width
                            height: parent.height - 24
                            readonly property var days: root.detailData.trend || []
                            readonly property int peak: root.detailTrendPeak()
                            Row {
                                anchors.fill: parent
                                spacing: 4
                                Repeater {
                                    model: detailTrend.days
                                    delegate: Item {
                                        id: detailTrendCol
                                        required property var modelData
                                        required property int index
                                        width: (detailTrend.width - 29 * 4) / 30
                                        height: detailTrend.height
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 4
                                            width: Math.min(14, parent.width - 2)
                                            radius: 4
                                            height: Math.max(3, (detailTrend.height - 8) * (Number(detailTrendCol.modelData.count) || 0) / detailTrend.peak)
                                            color: Number(detailTrendCol.modelData.count) > 0 ? root.accentRed : (root.dark ? "#14ffffff" : "#0f000000")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Label {
                    text: root.detailItemsTitle()
                    color: root.fg
                    font: root.hmFont(13, Theme.semiboldWeight)
                }
                ListView {
                    width: parent.width
                    height: (root.detailData.items || []).length === 0 ? 0 : 196
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.detailData.items || []
                    delegate: Rectangle {
                        id: detailRow
                        required property var modelData
                        required property int index
                        width: ListView.view ? ListView.view.width : 0
                        height: 44
                        radius: 12
                        color: detailHover.containsMouse ? (root.dark ? "#14ffffff" : "#0c000000") : "transparent"
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: detailChip.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Label {
                                width: parent.width
                                text: root.detailItemTitle(detailRow.modelData)
                                color: root.fg
                                elide: Text.ElideRight
                                font: root.hmFont(13, Theme.mediumWeight)
                            }
                            Label {
                                width: parent.width
                                text: root.detailItemSub(detailRow.modelData)
                                visible: text.length > 0
                                color: root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                        Rectangle {
                            id: detailChip
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: detailChipLabel.implicitWidth + 16
                            height: 24
                            radius: 12
                            color: root.dark ? "#22f04438" : "#1af04438"
                            Label {
                                id: detailChipLabel
                                anchors.centerIn: parent
                                text: root.detailItemCount(detailRow.modelData)
                                color: root.accentRed
                                font: root.hmFont(11, Theme.semiboldWeight, true)
                            }
                        }
                        MouseArea {
                            id: detailHover
                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }
                }
                Label {
                    visible: (root.detailData.items || []).length === 0
                    width: parent.width
                    height: 200
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: root.detailEmptyText()
                    color: root.sub
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }

            // ============ 目标设置 ============
            Column {
                visible: root.mode === "goal"
                width: parent.width
                spacing: 6
                Rectangle {
                    width: parent.width
                    height: 54
                    radius: 14
                    color: root.innerBg
                    border.width: 1
                    border.color: root.cardBorder
                    Label {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("目标进度会按自然日累计，全部时间有效；把滑块拖到最左（0）即不设该项目标。")
                        color: root.sub
                        wrapMode: Text.WordWrap
                        font: root.hmFont(11, Theme.regularWeight)
                    }
                }
                HmSlider {
                    width: parent.width
                    icon: "icon-sun"
                    title: qsTr("每日聆听目标")
                    dark: root.dark
                    titleColor: root.fg
                    valueColor: root.sub
                    from: 0
                    to: 180
                    step: 5
                    value: root.draftDailyMinutes
                    valueText: root.draftDailyMinutes > 0 ? (root.draftDailyMinutes + qsTr(" 分钟")) : qsTr("不设目标")
                    onCommit: function (next) { root.draftDailyMinutes = Math.round(next) }
                }
                HmSlider {
                    width: parent.width
                    icon: "icon-pulse"
                    title: qsTr("每日播放次数目标")
                    dark: root.dark
                    titleColor: root.fg
                    valueColor: root.sub
                    from: 0
                    to: 100
                    step: 5
                    value: root.draftDailyPlays
                    valueText: root.draftDailyPlays > 0 ? (root.draftDailyPlays + qsTr(" 次")) : qsTr("不设目标")
                    onCommit: function (next) { root.draftDailyPlays = Math.round(next) }
                }
                HmSlider {
                    width: parent.width
                    icon: "icon-wave"
                    title: qsTr("每周播放次数目标")
                    dark: root.dark
                    titleColor: root.fg
                    valueColor: root.sub
                    from: 0
                    to: 300
                    step: 10
                    value: root.draftWeeklyPlays
                    valueText: root.draftWeeklyPlays > 0 ? (root.draftWeeklyPlays + qsTr(" 次")) : qsTr("不设目标")
                    onCommit: function (next) { root.draftWeeklyPlays = Math.round(next) }
                }
                Item { width: parent.width; height: 6 }
                Row {
                    width: parent.width
                    spacing: 12
                    Item { width: parent.width - 252; height: 1 }
                    Rectangle {
                        width: 110
                        height: 38
                        radius: 19
                        color: cancelHover.containsMouse ? (root.dark ? "#22ffffff" : "#14000000") : "transparent"
                        border.width: 1
                        border.color: root.dark ? "#33ffffff" : "#22000000"
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("取消")
                            color: root.sub
                            font: root.hmFont(13, Theme.mediumWeight)
                        }
                        MouseArea {
                            id: cancelHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.close()
                        }
                    }
                    Rectangle {
                        width: 130
                        height: 38
                        radius: 19
                        color: saveHover.pressed ? "#d63329" : (saveHover.containsMouse ? "#f65b50" : root.accentRed)
                        opacity: root.sending ? 0.6 : 1.0
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Label {
                            anchors.centerIn: parent
                            text: qsTr("保存目标")
                            color: "#ffffff"
                            font: root.hmFont(13, Theme.semiboldWeight)
                        }
                        MouseArea {
                            id: saveHover
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !root.sending
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.saveGoals()
                        }
                    }
                }
            }
        }
    }
}