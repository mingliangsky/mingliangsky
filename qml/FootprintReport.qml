pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme
import EchoMusic.PluginSdk

// 1.2.3 · 听歌足迹 2.0「我的听歌报告」：全屏分页海报，8 页左右翻页，末页可复制文字摘要。
Item {
    id: root
    HmStyle { id: style }
    HmMotion { id: motion }
    property var plugin: null
    property var report: null
    property bool dark: true
    signal close()
    property int page: 0
    property bool copied: false
    readonly property int pageCount: 8
    readonly property var r: root.report || ({})
    readonly property color fg: root.dark ? "#f5f3f4" : "#211d20"
    readonly property color sub: root.dark ? "#cdc5c9" : "#746d72"
    readonly property color accentRed: style.accent
    readonly property color tileBg: root.dark ? "#16ffffff" : "#0c000000"
    readonly property color tileBorder: root.dark ? "#1fffffff" : "#14000000"

    function hmFont(pixelSize, weight, tabular) {
        return style.hmFont(pixelSize, weight, tabular)
    }

    function pad2(n) { return n < 10 ? "0" + n : "" + n }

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
        const m = Math.round(s / 60)
        if (m < 60)
            return m + qsTr(" 分钟")
        return (Math.round(m / 6) / 10) + qsTr(" 小时")
    }

    function generationDate() {
        const d = new Date()
        return d.getFullYear() + "-" + root.pad2(d.getMonth() + 1) + "-" + root.pad2(d.getDate())
    }

    function topArtist() {
        const list = root.r.artists || []
        return list.length > 0 ? list[0] : ({ name: "—", count: 0, seconds: 0 })
    }

    function topTrack() {
        const list = root.r.tracks || []
        return list.length > 0 ? list[0] : ({ title: "—", artist: "", album: "", count: 0, seconds: 0 })
    }

    function topHourIndex() {
        const hours = root.r.hours || []
        let best = -1
        let bestCount = 0
        for (let i = 0; i < hours.length; i++) {
            const c = Number(hours[i]) || 0
            if (c > bestCount) { bestCount = c; best = i }
        }
        return best
    }

    function topHourText() {
        const idx = root.topHourIndex()
        return idx < 0 ? "—" : (root.pad2(idx) + ":00–" + root.pad2((idx + 1) % 24) + ":00")
    }

    function topWeekdayText() {
        const w = root.r.weekdays || []
        const labels = [qsTr("周日"), qsTr("周一"), qsTr("周二"), qsTr("周三"), qsTr("周四"), qsTr("周五"), qsTr("周六")]
        let best = -1
        let bestCount = 0
        for (let i = 0; i < 7; i++) {
            const c = Number(w[i]) || 0
            if (c > bestCount) { bestCount = c; best = i }
        }
        return best < 0 ? "—" : (labels[best] + qsTr(" · ") + bestCount + qsTr(" 次"))
    }

    function hoursPeak() {
        let m = 1
        const arr = root.r.hours || []
        for (let i = 0; i < arr.length; i++) m = Math.max(m, Number(arr[i]) || 0)
        return m
    }

    function weekdayOrderValue(orderIndex) {
        const order = [1, 2, 3, 4, 5, 6, 0]
        const w = root.r.weekdays || []
        return Number(w[order[orderIndex]]) || 0
    }

    function weekdayPeak() {
        let m = 1
        for (let i = 0; i < 7; i++) m = Math.max(m, root.weekdayOrderValue(i))
        return m
    }

    function weekdayOrderLabel(i) {
        return [qsTr("一"), qsTr("二"), qsTr("三"), qsTr("四"), qsTr("五"), qsTr("六"), qsTr("日")][i]
    }

    function heatPeak() {
        let m = 1
        const weeks = root.r.heatWeeks || []
        for (let w = 0; w < weeks.length; w++) {
            const week = weeks[w] || []
            for (let d = 0; d < week.length; d++) m = Math.max(m, Number(week[d].count) || 0)
        }
        return m
    }

    function heatLevel(count) {
        const c = Number(count) || 0
        if (c <= 0) return 0
        return Math.max(1, Math.min(4, Math.ceil(c / root.heatPeak() * 4)))
    }

    function heatColor(level) {
        if (level <= 0)
            return root.dark ? "#16ffffff" : "#12000000"
        const a = level === 1 ? 0.28 : (level === 2 ? 0.48 : (level === 3 ? 0.72 : 1.0))
        return Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, a)
    }

    function heatBestDay() {
        let best = null
        const weeks = root.r.heatWeeks || []
        for (let w = 0; w < weeks.length; w++) {
            const week = weeks[w] || []
            for (let d = 0; d < week.length; d++) {
                const item = week[d]
                if ((Number(item.count) || 0) > 0 && (!best || Number(item.count) > Number(best.count)))
                    best = item
            }
        }
        return best
    }

    function topArtists() {
        return (root.r.artists || []).slice(0, 4)
    }

    function topTracks() {
        return (root.r.tracks || []).slice(0, 4)
    }

    function unlockedCount() {
        const list = root.r.achievements || []
        let n = 0
        for (let i = 0; i < list.length; i++) if (list[i].unlocked) n++
        return n
    }

    function summaryText() {
        const ta = root.topArtist()
        const tt = root.topTrack()
        const lines = []
        lines.push(qsTr("我的听歌足迹 · ECHO MUSIC"))
        lines.push(qsTr("记录自 ") + String(root.r.since || "") + qsTr(" 至今 · 生成于 ") + root.generationDate())
        lines.push(qsTr("累计播放：") + String(root.r.allPlays || 0) + qsTr(" 次"))
        lines.push(qsTr("累计聆听：") + root.formatDuration(root.r.allSeconds || 0))
        lines.push(qsTr("活跃天数：") + String(root.r.allActiveDays || 0) + qsTr(" 天 · 当前连续 ") + String(root.r.streak || 0) + qsTr(" 天 / 最长 ") + String(root.r.longestStreak || 0) + qsTr(" 天"))
        lines.push(qsTr("本命歌手：") + String(ta.name || "—") + qsTr("（") + String(ta.count || 0) + qsTr(" 次）"))
        lines.push(qsTr("单曲循环：") + String(tt.title || "—") + qsTr("（") + String(tt.count || 0) + qsTr(" 次）"))
        lines.push(qsTr("最常听时段：") + root.topHourText() + qsTr(" · 最活跃：") + root.topWeekdayText())
        lines.push(qsTr("已点亮成就：") + root.unlockedCount() + " / " + (root.r.achievements || []).length)
        return lines.join("\n")
    }

    function copySummary() {
        if (!root.plugin || !root.plugin.clipboard || typeof root.plugin.clipboard.write !== "function")
            return
        try {
            const op = root.plugin.clipboard.write(root.summaryText())
            const done = function () {
                root.copied = true
                copiedTimer.restart()
            }
            if (op && op.completed && typeof op.completed.connect === "function")
                op.completed.connect(done)
            done()
        } catch (error) {}
    }

    function go(delta) {
        const next = Math.max(0, Math.min(root.pageCount - 1, root.page + delta))
        if (next !== root.page)
            root.page = next
    }

    onVisibleChanged: {
        if (root.visible) {
            root.page = 0
            root.copied = false
        }
    }

    Timer {
        id: copiedTimer
        interval: 2200
        repeat: false
        onTriggered: root.copied = false
    }

    // 背景
    Rectangle {
        anchors.fill: parent
        color: root.dark ? "#100c0f" : "#f6f2f3"
    }
    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        width: parent.width * 0.6
        height: parent.height * 0.55
        radius: width / 2
        gradient: Gradient {
            GradientStop { position: 0; color: root.dark ? "#55f04438" : "#33f04438" }
            GradientStop { position: 1; color: "#00f04438" }
        }
        opacity: 0.6
    }

    // 顶部栏
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 36
        anchors.rightMargin: 36
        anchors.topMargin: 18
        height: 40
        Label {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("我的听歌报告")
            color: root.fg
            font: root.hmFont(20, Theme.boldWeight)
        }
        Label {
            anchors.left: parent.left
            anchors.leftMargin: 150
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("第 ") + String(root.page + 1) + qsTr(" / ") + String(root.pageCount) + qsTr(" 页")
            color: root.sub
            font: root.hmFont(12, Theme.regularWeight, true)
        }
        HmCloseButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            dark: root.dark
            fg: root.fg
            onClicked: root.close()
        }
    }

    // 海报卡片
    Rectangle {
        id: poster
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 68
        width: Math.min(760, parent.width - 80)
        height: parent.height - 136
        radius: 28
        color: root.dark ? "#1a1215" : "#ffffff"
        border.width: 1
        border.color: root.dark ? "#33ffffff" : "#16000000"
        clip: true

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            width: 420
            height: 420
            radius: 210
            gradient: Gradient {
                GradientStop { position: 0; color: root.dark ? "#44f04438" : "#26f04438" }
                GradientStop { position: 1; color: "#00f04438" }
            }
        }

        // ===== 第 1 页：封面 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 0
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 16
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("ECHO MUSIC · 听歌报告")
                    color: root.accentRed
                    font: root.hmFont(12, Theme.semiboldWeight)
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 164
                    height: 164
                    radius: 82
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#ff6a5d" }
                        GradientStop { position: 0.55; color: "#f04438" }
                        GradientStop { position: 1; color: "#8e1d18" }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 112
                        height: 112
                        radius: 56
                        color: "#22ffffff"
                        border.width: 1
                        border.color: "#55ffffff"
                        Label {
                            anchors.centerIn: parent
                            text: "♪"
                            color: "#ffffff"
                            font: root.hmFont(44, Theme.boldWeight)
                        }
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("我的听歌足迹")
                    color: root.fg
                    font: root.hmFont(32, Theme.boldWeight)
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(root.r.since || "今天") + qsTr(" 至今 · 只保存在本机的听歌记忆")
                    color: root.sub
                    font: root.hmFont(13, Theme.regularWeight)
                }
                Item { width: 1; height: 6 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 46
                    Column {
                        spacing: 4
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: String(root.r.allPlays || 0)
                            color: root.fg
                            font: root.hmFont(24, Theme.boldWeight, true)
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("累计播放（次）")
                            color: root.sub
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                    Column {
                        spacing: 4
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.shortDuration(root.r.allSeconds || 0)
                            color: root.accentRed
                            font: root.hmFont(24, Theme.boldWeight, true)
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("累计聆听")
                            color: root.sub
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                    Column {
                        spacing: 4
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: String(root.r.allActiveDays || 0)
                            color: root.fg
                            font: root.hmFont(24, Theme.boldWeight, true)
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("活跃天数")
                            color: root.sub
                            font: root.hmFont(11, Theme.regularWeight)
                        }
                    }
                }
                Item { width: 1; height: 10 }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("向右翻页，看看这一路听过的风景 →")
                    color: root.sub
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
        }

        // ===== 第 2 页：陪伴时长 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 1
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 14
                Label { text: qsTr("01 / 陪伴"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label { text: qsTr("我把时间交给了音乐"); color: root.fg; font: root.hmFont(26, Theme.boldWeight) }
                Label {
                    text: root.formatDuration(root.r.allSeconds || 0)
                    color: root.accentRed
                    font: root.hmFont(46, Theme.boldWeight, true)
                }
                Label { text: qsTr("累计聆听时长"); color: root.sub; font: root.hmFont(12, Theme.regularWeight) }
                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 12
                    Repeater {
                        model: [
                            { label: qsTr("累计播放"), value: String(root.r.allPlays || 0) + qsTr(" 次") },
                            { label: qsTr("今日聆听"), value: root.formatDuration(root.r.todaySeconds || 0) },
                            { label: qsTr("当前连续"), value: String(root.r.streak || 0) + qsTr(" 天") },
                            { label: qsTr("最长连续"), value: String(root.r.longestStreak || 0) + qsTr(" 天") }
                        ]
                        delegate: Rectangle {
                            id: coverTile
                            required property var modelData
                            width: (poster.width - 84 - 12) / 2
                            height: 72
                            radius: 14
                            color: root.tileBg
                            border.width: 1
                            border.color: root.tileBorder
                            Column {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3
                                Label { text: coverTile.modelData.label; color: root.sub; font: root.hmFont(11, Theme.regularWeight) }
                                Label { text: coverTile.modelData.value; color: root.fg; font: root.hmFont(18, Theme.boldWeight, true) }
                            }
                        }
                    }
                }
                Label {
                    width: parent.width
                    text: qsTr("最近 7 天播放 ") + String(root.r.weekPlays || 0) + qsTr(" 次 · 共 ") + root.formatDuration(root.r.weekSeconds || 0)
                          + qsTr("；本月已听 ") + String(root.r.monthPlays || 0) + qsTr(" 次。")
                    color: root.sub
                    wrapMode: Text.WordWrap
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }
        }

        // ===== 第 3 页：本命歌手 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 2
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12
                Label { text: qsTr("02 / 本命歌手"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label { text: root.topArtist().name || "—"; color: root.fg; font: root.hmFont(34, Theme.boldWeight) }
                Label {
                    text: root.topArtist().count > 0
                          ? (qsTr("共听 ") + String(root.topArtist().count) + qsTr(" 次 · 累计 ") + root.formatDuration(root.topArtist().seconds || 0))
                          : qsTr("还没有常听歌手")
                    color: root.accentRed
                    font: root.hmFont(14, Theme.mediumWeight, true)
                }
                Item { width: 1; height: 4 }
                Repeater {
                    model: root.topArtists()
                    delegate: Item {
                        id: artistLine
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 38
                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            radius: 8
                            color: artistLine.index === 0 ? root.accentRed : root.tileBg
                            Label {
                                anchors.centerIn: parent
                                text: String(artistLine.index + 1)
                                color: artistLine.index === 0 ? "#ffffff" : root.sub
                                font: root.hmFont(11, Theme.boldWeight, true)
                            }
                        }
                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 32
                            anchors.right: artistLineCount.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(artistLine.modelData.name || "")
                            color: root.fg
                            elide: Text.ElideRight
                            font: root.hmFont(13, Theme.mediumWeight)
                        }
                        Label {
                            id: artistLineCount
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(artistLine.modelData.count || 0) + qsTr(" 次")
                            color: artistLine.index === 0 ? root.accentRed : root.sub
                            font: root.hmFont(12, Theme.semiboldWeight, true)
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: 32
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 4
                            radius: 2
                            color: root.tileBg
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                height: parent.height
                                radius: 2
                                width: parent.width * (Number(artistLine.modelData.count) || 0) / Math.max(1, Number(root.topArtist().count) || 1)
                                color: artistLine.index === 0 ? root.accentRed : Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.55)
                            }
                        }
                    }
                }
                Label {
                    text: qsTr("共听过 ") + String(root.r.allArtistsSeen || 0) + qsTr(" 位歌手")
                    color: root.sub
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
        }

        // ===== 第 4 页：单曲循环 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 3
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12
                Label { text: qsTr("03 / 单曲循环"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label {
                    width: parent.width
                    text: root.topTrack().title || "—"
                    color: root.fg
                    elide: Text.ElideRight
                    font: root.hmFont(30, Theme.boldWeight)
                }
                Label {
                    width: parent.width
                    text: [String(root.topTrack().artist || ""), String(root.topTrack().album || "")].filter(function (s) { return s.length > 0 }).join(" · ")
                    color: root.sub
                    elide: Text.ElideRight
                    font: root.hmFont(13, Theme.regularWeight)
                }
                Label {
                    text: root.topTrack().count > 0
                          ? (qsTr("播放 ") + String(root.topTrack().count) + qsTr(" 次") + ((root.topTrack().seconds || 0) > 0 ? (qsTr(" · 累计 ") + root.formatDuration(root.topTrack().seconds)) : ""))
                          : qsTr("还没有播放记录")
                    color: root.accentRed
                    font: root.hmFont(14, Theme.mediumWeight, true)
                }
                Item { width: 1; height: 2 }
                Repeater {
                    model: root.topTracks()
                    delegate: Rectangle {
                        id: trackLine
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 40
                        radius: 12
                        color: index === 0 ? (root.dark ? "#22f04438" : "#1af04438") : root.tileBg
                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            text: String(trackLine.index + 1)
                            color: trackLine.index === 0 ? root.accentRed : root.sub
                            font: root.hmFont(12, Theme.boldWeight, true)
                        }
                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 38
                            anchors.right: trackLineCount.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(trackLine.modelData.title || "") + (trackLine.modelData.artist ? (" · " + trackLine.modelData.artist) : "")
                            color: root.fg
                            elide: Text.ElideRight
                            font: root.hmFont(12, Theme.mediumWeight)
                        }
                        Label {
                            id: trackLineCount
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(trackLine.modelData.count || 0) + qsTr(" 次")
                            color: trackLine.index === 0 ? root.accentRed : root.sub
                            font: root.hmFont(11, Theme.semiboldWeight, true)
                        }
                    }
                }
                Label {
                    text: qsTr("共听过 ") + String(root.r.allTracksSeen || 0) + qsTr(" 首不同的歌")
                    color: root.sub
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
        }

        // ===== 第 5 页：时段人格 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 4
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12
                Label { text: qsTr("04 / 听歌时刻"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label {
                    text: root.topHourIndex() < 0 ? qsTr("还没有时段画像") : (qsTr("最常在 ") + root.topHourText() + qsTr(" 听歌"))
                    color: root.fg
                    font: root.hmFont(24, Theme.boldWeight)
                }
                Label {
                    text: qsTr("最活跃的星期：") + root.topWeekdayText()
                    color: root.accentRed
                    font: root.hmFont(13, Theme.mediumWeight, true)
                }
                // 24 小时分布
                Rectangle {
                    width: parent.width
                    height: 128
                    radius: 16
                    color: root.tileBg
                    border.width: 1
                    border.color: root.tileBorder
                    Item {
                        anchors.fill: parent
                        anchors.margins: 14
                        Row {
                            anchors.fill: parent
                            spacing: 4
                            Repeater {
                                model: root.r.hours || []
                                delegate: Item {
                                    id: reportHourCol
                                    required property var modelData
                                    required property int index
                                    width: (parent.width - 23 * 4) / 24
                                    height: parent.height
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: reportHourLabel.top
                                        anchors.bottomMargin: 4
                                        width: Math.min(14, parent.width)
                                        radius: 4
                                        height: Math.max(3, (parent.height - 22) * (Number(reportHourCol.modelData) || 0) / root.hoursPeak())
                                        color: reportHourCol.index === root.topHourIndex() && (Number(reportHourCol.modelData) || 0) > 0
                                               ? root.accentRed
                                               : ((Number(reportHourCol.modelData) || 0) > 0 ? Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.45) : (root.dark ? "#14ffffff" : "#0f000000"))
                                    }
                                    Label {
                                        id: reportHourLabel
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        visible: reportHourCol.index === 0 || reportHourCol.index === 6 || reportHourCol.index === 12 || reportHourCol.index === 18 || reportHourCol.index === 23
                                        text: String(reportHourCol.index)
                                        color: root.sub
                                        font: root.hmFont(9, Theme.regularWeight, true)
                                    }
                                }
                            }
                        }
                    }
                }
                // 星期分布
                Row {
                    width: parent.width
                    spacing: 10
                    Repeater {
                        model: 7
                        delegate: Item {
                            id: reportWeekCol
                            required property int index
                            width: (parent.width - 60) / 7
                            height: 96
                            readonly property int value: root.weekdayOrderValue(reportWeekCol.index)
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                text: String(reportWeekCol.value)
                                color: reportWeekCol.value > 0 && reportWeekCol.value === root.weekdayPeak() ? root.accentRed : root.sub
                                font: root.hmFont(10, Theme.mediumWeight, true)
                            }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: reportWeekLabel.top
                                anchors.bottomMargin: 4
                                width: 20
                                radius: 6
                                height: Math.max(3, (parent.height - 42) * reportWeekCol.value / root.weekdayPeak())
                                color: reportWeekCol.value > 0 && reportWeekCol.value === root.weekdayPeak() ? root.accentRed : Qt.rgba(root.accentRed.r, root.accentRed.g, root.accentRed.b, 0.35)
                            }
                            Label {
                                id: reportWeekLabel
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                text: root.weekdayOrderLabel(reportWeekCol.index)
                                color: root.sub
                                font: root.hmFont(10, Theme.regularWeight)
                            }
                        }
                    }
                }
            }
        }

        // ===== 第 6 页：热力足迹 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 5
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12
                Label { text: qsTr("05 / 热力足迹"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label { text: qsTr("最近 10 周的听歌节奏"); color: root.fg; font: root.hmFont(24, Theme.boldWeight) }
                Label {
                    text: root.heatBestDay() !== null
                          ? (qsTr("最投入的一天是 ") + root.heatBestDay().date + qsTr("，听了 ") + String(root.heatBestDay().count) + qsTr(" 次"))
                          : qsTr("还没有热力记录，去听几首歌吧")
                    color: root.accentRed
                    font: root.hmFont(13, Theme.mediumWeight, true)
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        model: root.r.heatWeeks || []
                        delegate: Column {
                            id: reportHeatWeek
                            required property var modelData
                            spacing: 8
                            Repeater {
                                model: reportHeatWeek.modelData
                                delegate: Rectangle {
                                    id: reportHeatCell
                                    required property var modelData
                                    width: 30
                                    height: 30
                                    radius: 8
                                    color: root.heatColor(root.heatLevel(reportHeatCell.modelData.count))
                                }
                            }
                        }
                    }
                }
                Item { width: 1; height: 2 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 18
                    Repeater {
                        model: [
                            { label: qsTr("活跃天数"), value: String(root.r.allActiveDays || 0) + qsTr(" 天") },
                            { label: qsTr("当前连续"), value: String(root.r.streak || 0) + qsTr(" 天") },
                            { label: qsTr("本月播放"), value: String(root.r.monthPlays || 0) + qsTr(" 次") }
                        ]
                        delegate: Column {
                            id: reportHeatStat
                            required property var modelData
                            spacing: 3
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: reportHeatStat.modelData.value
                                color: root.fg
                                font: root.hmFont(18, Theme.boldWeight, true)
                            }
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: reportHeatStat.modelData.label
                                color: root.sub
                                font: root.hmFont(11, Theme.regularWeight)
                            }
                        }
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("颜色越深，那天听得越多")
                    color: root.sub
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
        }

        // ===== 第 7 页：成就墙 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 6
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12
                Label { text: qsTr("06 / 成就墙"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label {
                    text: qsTr("已点亮 ") + root.unlockedCount() + qsTr(" / ") + (root.r.achievements || []).length + qsTr(" 枚勋章")
                    color: root.fg
                    font: root.hmFont(24, Theme.boldWeight)
                }
                Grid {
                    width: parent.width
                    columns: 6
                    columnSpacing: 8
                    rowSpacing: 8
                    Repeater {
                        model: root.r.achievements || []
                        delegate: Rectangle {
                            id: reportAch
                            required property var modelData
                            readonly property bool on: !!modelData.unlocked
                            width: (poster.width - 84 - 40) / 6
                            height: 66
                            radius: 12
                            color: reportAch.on ? (root.dark ? "#22f04438" : "#1af04438") : root.tileBg
                            border.width: 1
                            border.color: reportAch.on ? (root.dark ? "#55f04438" : "#33f04438") : root.tileBorder
                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.topMargin: 8
                                width: 20
                                height: 20
                                source: Qt.resolvedUrl("../assets/icon-" + String(reportAch.modelData.icon || "sparkle") + ".svg")
                                fillMode: Image.PreserveAspectFit
                                opacity: reportAch.on ? 1.0 : 0.3
                            }
                            Label {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 6
                                anchors.leftMargin: 3
                                anchors.rightMargin: 3
                                horizontalAlignment: Text.AlignHCenter
                                text: String(reportAch.modelData.title || "")
                                color: reportAch.on ? root.fg : root.sub
                                elide: Text.ElideRight
                                font: root.hmFont(10, reportAch.on ? Theme.semiboldWeight : Theme.regularWeight)
                            }
                        }
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("未点亮的勋章会随下一次播放继续前进")
                    color: root.sub
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
        }

        // ===== 第 8 页：结语 =====
        Item {
            anchors.fill: parent
            anchors.margins: 42
            visible: root.page === 7
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: motion.base } }
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 14
                Label { text: qsTr("07 / 写在最后"); color: root.accentRed; font: root.hmFont(12, Theme.semiboldWeight) }
                Label {
                    width: parent.width
                    text: qsTr("音乐不必记住每一刻，\n但足迹会替你记得。")
                    color: root.fg
                    wrapMode: Text.WordWrap
                    font: root.hmFont(26, Theme.boldWeight)
                    lineHeight: 1.25
                }
                Label {
                    width: parent.width
                    text: qsTr("从 ") + String(root.r.since || "今天") + qsTr(" 到现在，你一共播放了 ") + String(root.r.allPlays || 0)
                          + qsTr(" 次、聆听了 ") + root.formatDuration(root.r.allSeconds || 0) + qsTr("，最常陪伴你的是 ")
                          + String(root.topArtist().name || "音乐") + qsTr("。")
                    color: root.sub
                    wrapMode: Text.WordWrap
                    font: root.hmFont(13, Theme.regularWeight)
                    lineHeight: 1.35
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 200
                    height: 42
                    radius: 21
                    color: copyHover.pressed ? "#d63329" : (copyHover.containsMouse ? "#f65b50" : root.accentRed)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                    Label {
                        anchors.centerIn: parent
                        text: root.copied ? qsTr("已复制文字摘要") : qsTr("复制听歌报告文字")
                        color: "#ffffff"
                        font: root.hmFont(13, Theme.semiboldWeight)
                    }
                    MouseArea {
                        id: copyHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copySummary()
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("生成于 ") + root.generationDate() + qsTr(" · 听歌足迹只保存在本机")
                    color: root.sub
                    font: root.hmFont(11, Theme.regularWeight, true)
                }
            }
        }
    }

    // 底部翻页导航
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        spacing: 14
        Rectangle {
            width: 36
            height: 36
            radius: 18
            opacity: root.page > 0 ? 1 : 0.32
            color: prevHover.containsMouse && root.page > 0 ? (root.dark ? "#2bffffff" : "#18000000") : (root.dark ? "#1affffff" : "#10000000")
            border.width: 1
            border.color: root.dark ? "#2bffffff" : "#18000000"
            Label {
                anchors.centerIn: parent
                text: "‹"
                color: root.fg
                font: root.hmFont(22, Theme.mediumWeight)
            }
            MouseArea {
                id: prevHover
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.page > 0
                cursorShape: Qt.PointingHandCursor
                onClicked: root.go(-1)
            }
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            Repeater {
                model: root.pageCount
                delegate: Rectangle {
                    id: pageDot
                    required property int index
                    width: root.page === pageDot.index ? 20 : 8
                    height: 8
                    radius: 4
                    color: root.page === pageDot.index ? root.accentRed : (root.dark ? "#44ffffff" : "#33000000")
                    Behavior on width { NumberAnimation { duration: motion.base } }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.page = pageDot.index
                    }
                }
            }
        }
        Rectangle {
            width: 36
            height: 36
            radius: 18
            opacity: root.page < root.pageCount - 1 ? 1 : 0.32
            color: nextHover.containsMouse && root.page < root.pageCount - 1 ? "#f65b50" : root.accentRed
            Behavior on color { ColorAnimation { duration: motion.fast } }
            Label {
                anchors.centerIn: parent
                text: "›"
                color: "#ffffff"
                font: root.hmFont(22, Theme.mediumWeight)
            }
            MouseArea {
                id: nextHover
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.page < root.pageCount - 1
                cursorShape: Qt.PointingHandCursor
                onClicked: root.go(1)
            }
        }
    }
}