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
    // 悬停/按下墨色，见 HmInk.qml。
    HmInk { id: ink }
    // 1.2.2：强调色、浮层材质、圆角与字体统一走 HmStyle。
    HmStyle { id: style }

    // 头部按钮的向下提示气泡：宿主 EchoToolTip 只能优先在锚点上方弹出，
    // 放在头部会盖住标题行，这里用面板内自绘气泡固定在按钮下方。

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    function hmFont(pixelSize, weight, tabular) {
        return style.hmFont(pixelSize, weight, tabular)
    }
    property var player: null
    property var playlist: null
    property var plugin: null
    signal closed
    // 5.9.5：同上，玻璃开关真正生效。
    property bool glass: true

    // 5.8.5：和音量面板同一套进场/退场 —— 淡入 + 上浮 8px，关闭时反向 120ms 再销毁。
    property bool closing: false
    function dismiss() {
        if (root.closing)
            return
        root.addMenuOpen = false
        root.closing = true
        // 宿主关闭了动效偏好时直接收掉，不再硬播 120ms 退场。
        if (!root.motionAllowed) {
            root.closed()
            return
        }
        outro.restart()
    }
    Component.onCompleted: {
        if (root.motionAllowed) intro.restart()
        root.reloadViewRows()
    }
    ParallelAnimation {
        id: intro
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: motion.slow; easing.type: Easing.OutCubic }
        NumberAnimation { target: shift; property: "y"; from: 8; to: 0; duration: motion.slow; easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: motion.fast; easing.type: Easing.InCubic }
        NumberAnimation { target: shift; property: "y"; to: 6; duration: motion.fast; easing.type: Easing.InCubic }
        onFinished: root.closed()
    }
    transform: Translate { id: shift }
    readonly property bool playerReady: player !== null && typeof player === "object"
    readonly property bool playlistReady: playlist !== null && typeof playlist === "object"
    readonly property var queue: playerReady && player.queue ? player.queue : null
    readonly property string currentTitle: playerReady && player.title ? String(player.title) : ""
    readonly property string currentArtist: playerReady && player.artist ? String(player.artist) : ""
    readonly property bool playing: playerReady && player.playing === true
    // 宿主切歌/缓冲中（player.loading）：当前行播放键换成旋转弧线，和宿主队列行的 loading 态同义。
    readonly property bool loading: playerReady && player.loading === true
    readonly property bool motionAllowed: !Theme.store || Theme.store.motionEnabled !== false

    // 队列模型变化时强制刷新行数据与当前曲目定位。
    property int queueVersion: 0
    // 宿主队列目录（多队列 / 队列曲目 / 当前索引）变化时刷新。
    property int playlistVersion: 0
    // 空字符串表示跟随宿主当前激活队列；非空表示正在预览目录里的另一条队列。
    property string previewKey: ""
    signal searchFocusReleased
    property bool addMenuOpen: false
    property bool confirmClearOpen: false
    // 1.1.0：队列内搜索与滚动跟随锁。
    property bool searchOpen: false
    property string searchText: ""
    property real searchReturnY: 0
    property bool followCurrent: true
    property bool programmaticScroll: false
    readonly property bool searchActive: root.searchText.trim().length > 0
    readonly property var modelRows: {
        const src = root.viewRows
        const q = root.searchText.trim().toLowerCase()
        if (!q.length) return src
        const out = []
        for (let i = 0; i < src.length; ++i) {
            const row = src[i] || ({})
            const hay = (String(row.title || "") + " " + String(row.artistText || "")).toLowerCase()
            if (hay.indexOf(q) >= 0) out.push(row)
        }
        return out
    }
    function displayIndexForQueue(queueIndex) {
        if (queueIndex < 0) return -1
        const rows = root.modelRows
        for (let i = 0; i < rows.length; ++i) {
            if (Number(rows[i].queueIndex) === queueIndex) return i
        }
        return -1
    }
    readonly property int displayCurrentIndex: root.previewingOther ? -1 : root.displayIndexForQueue(root.currentRow)
    // 拖动排序状态：源行、落点行、指针在面板内的 y、被拖起的曲目与操作占用。
    property bool dragActive: false
    property int dragFrom: -1
    property int dragTo: -1
    property real dragY: 0
    property bool dragBusy: false
    property var dragTrack: null
    readonly property string dragTitle: {
        const t = root.dragTrack || ({})
        return String(t.title || t.name || qsTr("未知曲目"))
    }
    readonly property string dragArtist: {
        const t = root.dragTrack || ({})
        return String(t.artistText || t.artist || t.artistName || t.singer || t.author || "")
    }
    readonly property string dragCover: {
        const t = root.dragTrack || ({})
        return String(t.coverUrl || t.cover || t.coverUri || t.albumCover || "")
    }
    // 面板曲目行统一取自 playlist.tracks 快照，避免宿主切换队列后 player.queue 读模型滞后。
    property var viewRows: []
    property string rowsKey: ""
    property string rowsRevision: ""
    property int rowsCount: -1

    function snapshotArray() {
        if (!root.playlistReady) return []
        const raw = root.playlist.snapshot
        if (!raw) return []
        const out = []
        for (let i = 0; i < raw.length; ++i) {
            const entry = raw[i]
            if (!entry || !entry.key) continue
            const rawIndex = Number(entry.currentIndex)
            out.push({
                key: String(entry.key),
                title: String(entry.title || ""),
                count: Math.max(0, Number(entry.count) || 0),
                currentIndex: isFinite(rawIndex) ? Math.floor(rawIndex) : -1,
                revision: String(entry.revision || ""),
                active: entry.active === true
            })
        }
        return out
    }
    // 目录里会把空的 default 占位也带出来；切换队列时只保留真实队列与当前激活队列。
    readonly property var queueSnapshots: {
        root.playlistVersion
        root.queueVersion
        root.currentTitle
        root.currentArtist
        root.playing
        if (root.playerReady) {
            const revision = root.player.revision
        }
        const all = root.snapshotArray()
        const out = []
        for (let i = 0; i < all.length; ++i) {
            if (all[i].active || all[i].count > 0) out.push(all[i])
        }
        return out
    }
    readonly property var activeEntry: {
        const list = root.queueSnapshots
        for (let i = 0; i < list.length; ++i) {
            if (list[i].active) return list[i]
        }
        return null
    }
    readonly property string activeKey: root.activeEntry ? root.activeEntry.key : ""
    readonly property var viewEntry: {
        if (root.previewKey.length) {
            const list = root.queueSnapshots
            for (let i = 0; i < list.length; ++i) {
                if (list[i].key === root.previewKey) return list[i]
            }
        }
        return root.activeEntry
    }
    readonly property string viewKey: root.viewEntry ? root.viewEntry.key : ""
    readonly property bool previewingOther: root.playlistReady && root.activeEntry !== null && root.viewEntry !== null && root.viewKey !== root.activeKey
    readonly property bool viewingActive: !root.previewingOther
    readonly property int previewIndex: {
        if (!root.viewEntry) return -1
        const list = root.queueSnapshots
        for (let i = 0; i < list.length; ++i) {
            if (list[i].key === root.viewEntry.key) return i
        }
        return -1
    }
    readonly property int previewCount: root.queueSnapshots.length
    function canStepQueue(delta) {
        const target = root.previewIndex + delta
        return root.previewCount > 1 && target >= 0 && target < root.previewCount && target !== root.previewIndex
    }
    function stepQueue(delta) {
        if (!root.canStepQueue(delta)) return
        const target = root.queueSnapshots[root.previewIndex + delta]
        if (!target) return
        root.addMenuOpen = false
        root.confirmClearOpen = false
        root.releaseSearchFocus()
        root.searchText = ""
        root.searchOpen = false
        root.followCurrent = true
        root.previewKey = target.active ? "" : target.key
    }
    function beginDrag(index, rootY) {
        if (root.dragBusy || root.searchActive || index < 0 || index >= root.viewRows.length) return
        root.addMenuOpen = false
        root.confirmClearOpen = false
        root.dragFrom = index
        root.dragTo = index
        root.dragY = rootY
        root.dragTrack = root.viewRows[index] || null
        root.dragActive = true
        list.interactive = false
    }
    function updateDragTarget() {
        if (!root.dragActive) return
        const count = root.viewRows.length
        if (count <= 0) return
        // 行高 58 + 行距 2 = 60，把指针换算到列表内容坐标后取所在行。
        const contentPointerY = root.dragY - list.y + list.contentY
        root.dragTo = Math.max(0, Math.min(count - 1, Math.floor(contentPointerY / 60)))
    }
    function updateDrag(rootY) {
        if (!root.dragActive) return
        root.dragY = rootY
        root.updateDragTarget()
    }
    // 1.2.5 · S2 宿主 aboutToClose 同步收口：正在拖动排序时按当前落点提交，不丢用户刚排好的顺序。
    function commitPending() {
        if (root.dragActive) root.finishDrag()
    }
    function finishDrag() {
        if (!root.dragActive) return
        const from = root.dragFrom
        const to = root.dragTo
        root.dragActive = false
        list.interactive = true
        root.dragFrom = -1
        root.dragTo = -1
        root.dragTrack = null
        if (from >= 0 && to >= 0 && from !== to) root.moveRow(from, to)
    }
    function cancelDrag() {
        if (!root.dragActive) return
        root.dragActive = false
        list.interactive = true
        root.dragFrom = -1
        root.dragTo = -1
        root.dragTrack = null
    }
    function moveRow(from, to) {
        if (!root.playlistReady || !root.viewEntry || !root.viewKey.length) return
        root.dragBusy = true
        let operation = null
        try {
            operation = root.playlist.move(root.viewKey, root.viewEntry.revision, from, to)
        } catch (error) {
            console.warn("[huawei-music] 队列排序暂不可用：", error && error.message ? error.message : error)
            root.dragBusy = false
            root.showToast(qsTr("移动失败"), "warning")
            return
        }
        const done = function () {
            root.dragBusy = false
            if (!operation) return
            const code = operation.errorCode ? String(operation.errorCode) : ""
            if (code === "StaleQueue") {
                root.showToast(qsTr("队列刚刚发生变化，请重试"), "warning")
            } else if (code.length > 0 || operation.state === 3) {
                root.showToast(operation.errorMessage || qsTr("移动失败"), "warning")
            }
        }
        if (operation && typeof operation.state === "number" && operation.state < 2
                && operation.completed && typeof operation.completed.connect === "function") {
            operation.completed.connect(done)
        } else {
            done()
        }
    }

    readonly property int totalCount: {
        root.queueVersion
        root.playlistVersion
        return root.queueCount()
    }
    readonly property int viewCount: root.viewEntry ? root.viewEntry.count : root.totalCount
    function queueCount() {
        if (!queue) return 0;
        if (typeof queue.count === "number") return queue.count;
        let count = 0;
        for (let i = 0; i < 500; ++i) {
            const data = queue.row(i);
            if (!data || (!data.title && !data.name && !data.resourceId)) break;
            count = i + 1;
        }
        return count;
    }
    function isCurrentRowData(data) {
        if (!data) return false;
        if (data.isCurrent === true) return true;
        if (!currentTitle.length) return false;
        const rowTitle = data.title || data.name || "";
        if (rowTitle !== currentTitle) return false;
        if (!currentArtist.length) return true;
        const rowArtist = data.artistText || data.artist || data.artistName || data.singer || data.author || "";
        return rowArtist.length === 0 || rowArtist === currentArtist;
    }
    readonly property int currentRow: {
        root.queueVersion
        root.playlistVersion
        root.currentTitle
        root.currentArtist
        if (root.playerReady) {
            const revision = root.player.revision
        }
        if (root.activeEntry && root.activeEntry.currentIndex >= 0 && root.activeEntry.currentIndex < root.activeEntry.count)
            return root.activeEntry.currentIndex
        if (root.viewingActive) {
            for (let i = 0; i < root.viewRows.length; ++i) {
                if (root.isCurrentRowData(root.viewRows[i])) return i
            }
        }
        if (!queue || typeof queue.row !== "function") return -1;
        const count = root.queueCount();
        for (let i = 0; i < count; ++i) {
            if (root.isCurrentRowData(queue.row(i))) return i;
        }
        return -1;
    }
    readonly property bool canAddCurrent: root.playlistReady && root.activeKey.length > 0 && root.currentRow >= 0 && !root.previewingOther

    function normalizeTrack(raw) {
        const data = raw || ({})
        return {
            title: String(data.title || data.name || ""),
            artistText: String(data.artist || data.artistText || data.artistName || ""),
            coverUrl: String(data.cover || data.coverUrl || ""),
            isCurrent: data.isCurrent === true
        }
    }
    function fallbackQueueRows() {
        const out = []
        if (!root.queue || typeof root.queue.row !== "function") return out
        for (let i = 0; i < 5000; ++i) {
            const data = root.queue.row(i)
            if (!data || (!data.title && !data.name && !data.resourceId)) break
            const row = root.normalizeTrack(data)
            row.queueIndex = out.length
            out.push(row)
        }
        return out
    }
    function scrollToQueueRow(queueIndex, mode) {
        const display = root.displayIndexForQueue(queueIndex)
        if (display < 0) return false
        root.programmaticScroll = true
        if (typeof list.forceLayout === "function") list.forceLayout()
        list.positionViewAtIndex(display, mode)
        Qt.callLater(function() { root.programmaticScroll = false })
        return true
    }
    function queueScrollAfterReload() {
        root.followCurrent = true
        if (root.searchActive) return
        Qt.callLater(function() {
            if (root.previewingOther) list.positionViewAtBeginning()
            else if (!root.searchActive && root.currentRow >= 0)
                root.scrollToQueueRow(root.currentRow, ListView.Center)
        })
    }
    function releaseSearchFocus() {
        if (searchInput) searchInput.focus = false
        root.searchFocusReleased()
    }
    function restoreQueueScroll() {
        Qt.callLater(function() {
            if (root.previewingOther || root.searchActive) return
            if (root.followCurrent && root.currentRow >= 0) {
                root.scrollToQueueRow(root.currentRow, ListView.Center)
                return
            }
            root.programmaticScroll = true
            // 搜索过滤后 ListView 的行布局与 contentHeight 可能还没刷新，先强制布局再按原位置还原。
            if (typeof list.forceLayout === "function") list.forceLayout()
            const maxY = Math.max(0, list.contentHeight - list.height)
            list.contentY = Math.max(0, Math.min(maxY, root.searchReturnY))
            Qt.callLater(function() { root.programmaticScroll = false })
        })
    }
    function closeSearch(clearText) {
        const wasOpen = root.searchOpen || root.searchActive
        if (clearText) root.searchText = ""
        if (!wasOpen) return
        root.searchOpen = false
        root.releaseSearchFocus()
        root.restoreQueueScroll()
    }
    function clearSearchText() {
        if (!root.searchActive) return
        root.searchText = ""
        root.restoreQueueScroll()
    }
    // 头部工具按钮共用入口：鼠标点击与读屏激活走同一条逻辑。
    function triggerHeaderAction(key) {
        if (key === "search") root.toggleSearch()
        else if (key === "top") {
            root.followCurrent = false
            list.positionViewAtBeginning()
        } else if (key === "locate") root.locateCurrent(true)
        else if (key === "add") {
            if (root.previewingOther) root.showToast(qsTr("预览其他队列时，请先返回正在播放再添加"), "info")
            else root.addMenuOpen = !root.addMenuOpen
        } else root.requestClear()
    }
    function toggleSearch() {
        if (root.searchOpen) {
            root.closeSearch(true)
        } else {
            root.searchReturnY = list.contentY
            root.searchOpen = true
            Qt.callLater(function() { if (searchInput) searchInput.forceActiveFocus() })
        }
    }
    function returnToCurrent() {
        if (root.previewingOther || root.currentRow < 0) return
        root.followCurrent = true
        if (root.searchOpen || root.searchActive)
            root.closeSearch(true)
        Qt.callLater(function() { root.scrollToQueueRow(root.currentRow, ListView.Center) })
    }
    // 按当前显示的队列重建行数据；队列大小最多 5000 行，tracks 单次最多 500 条，分批读取。
    function reloadViewRows() {
        const entry = root.viewEntry
        if (!root.playlistReady || !entry) {
            if (!root.viewingActive) {
                if (root.viewRows.length > 0) root.viewRows = []
                root.rowsKey = ""
                root.rowsRevision = ""
                root.rowsCount = -1
                return
            }
            const fallback = root.fallbackQueueRows()
            const fallbackKey = "__host_queue__"
            if (root.rowsKey === fallbackKey && root.rowsCount === fallback.length) return
            const fallbackChanged = root.rowsKey !== fallbackKey
            root.rowsKey = fallbackKey
            root.rowsRevision = ""
            root.rowsCount = fallback.length
            root.viewRows = fallback
            if (fallbackChanged || fallback.length === 0) root.queueScrollAfterReload()
            return
        }
        if (root.rowsKey === entry.key && root.rowsRevision === entry.revision && root.rowsCount === entry.count) return
        const keyChanged = root.rowsKey !== entry.key
        const out = []
        const total = Math.min(entry.count, 5000)
        let offset = 0
        while (offset < total) {
            const span = Math.min(500, total - offset)
            let chunk = []
            try { chunk = root.playlist.tracks(entry.key, offset, span) || [] } catch (error) { chunk = [] }
            if (!chunk.length) break
            for (let i = 0; i < chunk.length; ++i) {
                const row = root.normalizeTrack(chunk[i])
                row.queueIndex = offset + i
                out.push(row)
            }
            offset += chunk.length
            if (chunk.length < span) break
        }
        root.rowsKey = entry.key
        root.rowsRevision = entry.revision
        root.rowsCount = entry.count
        root.viewRows = out
        if (keyChanged || out.length === 0) root.queueScrollAfterReload()
    }

    function showToast(message, kind) {
        try {
            const toast = root.plugin && root.plugin.toast ? root.plugin.toast : null
            if (!toast || typeof toast[kind] !== "function") return
            toast[kind](String(message))
        } catch (error) { console.warn("[huawei-music] 轻提示暂不可用：", error && error.message ? error.message : error) }
    }
    function activeRevision() {
        const list = root.snapshotArray()
        for (let i = 0; i < list.length; ++i) {
            if (list[i].active) return list[i].revision
        }
        return ""
    }
    function notifyOperation(operation, successText, beforeRevision) {
        const finish = function () {
            if (operation && operation.errorCode && String(operation.errorCode).length > 0) {
                root.showToast(operation.errorMessage || qsTr("操作失败"), "warning")
            } else if (successText) {
                // 宿主队列按曲目去重：对已经在队列里的歌执行 append 不会改变 revision，只提示已在队列中。
                if (beforeRevision && beforeRevision.length > 0 && root.activeRevision() === beforeRevision) {
                    root.showToast(qsTr("这首歌已经在队列里了"), "info")
                } else {
                    root.showToast(successText, "success")
                }
            }
        }
        if (!operation) {
            finish()
            return
        }
        // 0=等待 1=执行中 2=成功 3=失败 4=取消
        if (typeof operation.state === "number" && operation.state >= 2) {
            finish()
            return
        }
        try {
            if (operation.completed && typeof operation.completed.connect === "function") {
                operation.completed.connect(finish)
                return
            }
        } catch (error) {}
        finish()
    }
    function playRow(index, current) {
        if (root.previewingOther) {
            if (!root.playlistReady || !root.viewKey.length) {
                root.showToast(qsTr("队列暂时不可用，请重试"), "warning")
                return
            }
            try {
                const operation = root.playlist.play(root.viewKey, index)
                root.notifyOperation(operation, "")
            } catch (error) {
                console.warn("[huawei-music] 切换队列播放暂不可用：", error && error.message ? error.message : error)
                root.showToast(qsTr("切换播放失败，请重试"), "warning")
            }
            return
        }
        if (!root.playerReady) {
            root.showToast(qsTr("播放器暂时不可用，请稍后再试"), "warning")
            return;
        }
        if (current) {
            if (typeof root.player.toggle === "function") {
                try { root.player.toggle() } catch (error) {
                    console.warn("[huawei-music] 播放/暂停暂不可用：", error && error.message ? error.message : error);
                    root.showToast(qsTr("播放/暂停没有生效，请重试"), "warning")
                }
            } else {
                root.showToast(qsTr("播放器暂时不可用，请稍后再试"), "warning")
            }
            return;
        }
        if (typeof root.player.playIndex === "function") {
            try { root.player.playIndex(index) } catch (error) {
                console.warn("[huawei-music] 切歌暂不可用：", error && error.message ? error.message : error);
                root.showToast(qsTr("切歌失败，请重试"), "warning")
            }
        } else {
            root.showToast(qsTr("播放器暂时不可用，请稍后再试"), "warning")
        }
    }
    function removeRow(index) {
        if (root.previewingOther) {
            if (!root.playlistReady || !root.viewEntry) {
                root.showToast(qsTr("队列暂时不可用，请重试"), "warning")
                return
            }
            try {
                const operation = root.playlist.remove(root.viewKey, root.viewEntry.revision, index)
                root.notifyOperation(operation, "")
            } catch (error) {
                console.warn("[huawei-music] 移出队列暂不可用：", error && error.message ? error.message : error)
                root.showToast(qsTr("移出队列失败，请重试"), "warning")
            }
            return
        }
        if (!root.playerReady || typeof root.player.remove !== "function") {
            root.showToast(qsTr("队列暂时不可用，请重试"), "warning")
            return;
        }
        try { root.player.remove(index) } catch (error) {
            console.warn("[huawei-music] 队列删除暂不可用：", error && error.message ? error.message : error);
            root.showToast(qsTr("移出队列失败，请重试"), "warning")
        }
    }
    function requestClear() {
        if (root.viewCount <= 0) return
        root.addMenuOpen = false
        root.confirmClearOpen = true
    }
    function clearQueue() {
        root.confirmClearOpen = false
        if (root.viewCount <= 0) return
        if (root.previewingOther) {
            if (!root.playlistReady || !root.viewEntry) {
                root.showToast(qsTr("队列暂时不可用，请重试"), "warning")
                return
            }
            const key = root.viewKey
            const revision = root.viewEntry.revision
            try {
                const operation = root.playlist.clear(key, revision)
                root.notifyOperation(operation, "")
            } catch (error) {
                console.warn("[huawei-music] 清空队列暂不可用：", error && error.message ? error.message : error)
                root.showToast(qsTr("清空队列失败，请重试"), "warning")
            }
            return
        }
        if (!root.playerReady || typeof root.player.clear !== "function") {
            root.showToast(qsTr("队列暂时不可用，请重试"), "warning")
            return;
        }
        try { root.player.clear() } catch (error) {
            console.warn("[huawei-music] 清空队列暂不可用：", error && error.message ? error.message : error);
            root.showToast(qsTr("清空队列失败，请重试"), "warning")
        }
    }
    function locateCurrent(center) {
        if (root.previewingOther || root.currentRow < 0) return;
        root.followCurrent = true
        if (root.searchOpen || root.searchActive)
            root.closeSearch(true)
        Qt.callLater(function() {
            root.scrollToQueueRow(root.currentRow, center ? ListView.Center : ListView.Contain)
        })
    }
    function addCurrent(placement) {
        if (root.previewingOther) {
            root.addMenuOpen = false
            root.showToast(qsTr("预览其他队列时，请先返回正在播放再添加"), "info")
            return false
        }
        if (!root.playlistReady || !root.activeKey.length) return false
        let index = root.activeEntry ? root.activeEntry.currentIndex : -1
        if (index < 0) index = root.currentRow
        if (index < 0) {
            root.addMenuOpen = false
            root.showToast(qsTr("当前没有可添加的歌曲"), "warning")
            return false
        }
        let track = null
        try {
            const rows = root.playlist.tracks(root.activeKey, index, 1)
            if (rows && rows.length > 0) track = rows[0]
        } catch (error) { track = null }
        if (!track) {
            root.addMenuOpen = false
            root.showToast(qsTr("未能读取当前歌曲"), "warning")
            return false
        }
        root.addMenuOpen = false
        const beforeRevision = root.activeEntry ? root.activeEntry.revision : ""
        try {
            const operation = root.playlist.append(root.activeKey, [track], placement)
            root.notifyOperation(operation, placement === "next" ? qsTr("已设为下一首播放") : qsTr("已加入排队候播"), beforeRevision)
            return true
        } catch (error) {
            console.warn("[huawei-music] 添加到候播暂不可用：", error && error.message ? error.message : error)
            root.showToast(qsTr("添加到候播失败"), "warning")
            return false
        }
    }

    // 给 PlayerSkin 的 Esc 两级关闭用：先收浮层菜单，再收整个面板。
    function actionActive(key) {
        if (key === "search") return root.searchOpen || root.searchActive
        if (key === "top") return list.contentY > 1
        if (key === "locate") return !root.previewingOther && root.currentRow >= 0
        if (key === "add") return root.canAddCurrent
        if (key === "clear") return root.viewCount > 0
        return false
    }
    function dismissOverlay() {
        if (root.searchActive) {
            root.clearSearchText()
            return true
        }
        if (root.searchOpen) {
            root.closeSearch(false)
            return true
        }
        if (root.confirmClearOpen) {
            root.confirmClearOpen = false
            return true
        }
        if (root.dragActive) {
            root.cancelDrag()
            return true
        }
        if (root.addMenuOpen) {
            root.addMenuOpen = false
            return true
        }
        return false
    }
    // 队列内搜索：命中的歌名/歌手片段用华为红提亮；所有文本先转义，避免歌名里的 < > & 被当成富文本。
    function highlightText(rawText) {
        const raw = String(rawText || "")
        const esc = function (s) {
            return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        }
        const needle = root.searchText.trim()
        if (!needle.length) return esc(raw)
        const pattern = new RegExp(needle.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "gi")
        let out = ""
        let last = 0
        let match = null
        while ((match = pattern.exec(raw)) !== null) {
            if (!match[0].length) break
            out += esc(raw.slice(last, match.index))
                + "<font color=\"#ff9d95\"><b>" + esc(match[0]) + "</b></font>"
            last = match.index + match[0].length
        }
        return out + esc(raw.slice(last))
    }

    width: 440
    height: 560
    z: 30

    // 先铺深色底，再叠玻璃：顺序不能反。子项永远画在父项之后，
    // 所以「把深色块塞进 GlassPanel 里再给 z:-1」会盖掉渐变与 1px 边。
    Rectangle {
        anchors.fill: parent
        radius: style.radiusSheet
        color: style.panelFill
        border.width: 1
        border.color: style.panelBorder
    }
    GlassPanel {
        anchors.fill: parent
        kind: "panel"
        strength: root.glass ? style.glassStrengthPanel : 0
        radius: style.radiusSheet
    }
    // 面板空白区自己吃掉点击，避免穿透到后面的「点遮罩关闭」层而把面板误关掉。
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
    }

    // —— 头部：标题 + 曲目数 + 队列切换 + 回到顶部 / 定位当前 / 添加到 / 清空，结构参考宿主播放队列抽屉 ——
    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 82
        z: 12

        // 仿宿主队列抽屉的标题行：不再写固定的「播放列表」，
        // 直接显示「当前 / 预览 + 队列名」，右侧补正在播放第几首。
        Item {
            id: headingRow
            x: 18
            y: 10
            width: header.width - x - 48
            height: 26
            Label {
                id: viewStatusLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.previewingOther ? qsTr("预览") : qsTr("当前")
                color: root.previewingOther ? "#f0b3ad" : style.textMuted
                font: root.hmFont(12, Theme.mediumWeight)
            }
            Label {
                id: queueTitleLabel
                anchors.left: viewStatusLabel.right
                anchors.leftMargin: 6
                anchors.right: headingSubtitle.visible ? headingSubtitle.left : parent.right
                anchors.rightMargin: headingSubtitle.visible ? 8 : 0
                anchors.verticalCenter: parent.verticalCenter
                text: root.viewEntry && root.viewEntry.title.length ? root.viewEntry.title : qsTr("播放列表")
                color: root.previewingOther ? "#f4eeee" : style.textStrong
                font: root.hmFont(15, Theme.boldWeight)
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                textFormat: Text.PlainText
            }
            Label {
                id: headingSubtitle
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.previewingOther && text.length > 0
                text: root.currentRow >= 0 && root.viewCount > 0 ? qsTr("正在播放第 %1 首").arg(root.currentRow + 1) : ""
                color: style.textMuted
                font: root.hmFont(11, Theme.regularWeight)
            }
        }
        // 仿宿主队列抽屉：曲目数固定 54 宽、切换箭头固定起点和 12 间距，
        // 切队列时数字从 30 变 101 也不会把箭头挤得左右跑。
        Label {
            id: countText
            x: 18
            y: 39
            width: 54
            height: 28
            text: root.searchActive ? qsTr("匹配 %1").arg(root.modelRows.length) : qsTr("%1 首").arg(root.viewCount)
            color: style.textMuted
            font: root.hmFont(11, Theme.mediumWeight)
            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        Row {
            id: queueSwitcher
            x: countText.x + countText.width + 10
            y: 39
            z: 20
            visible: root.previewCount > 1
            width: visible ? implicitWidth : 0
            height: 28
            spacing: 12
            Repeater {
                model: [-1, 1]
                delegate: Item {
                    id: switchButton
                    required property int modelData
                    readonly property bool available: root.canStepQueue(modelData)
                    width: 24
                    height: 28
                    opacity: available ? 0.95 : 0.25
                    Behavior on opacity { NumberAnimation { duration: motion.fast } }
                    Rectangle {
                        anchors.fill: parent
                        radius: style.radiusTooltip
                        color: switchHover.pressed ? ink.firm : (switchHover.containsMouse && switchButton.available ? ink.soft : "transparent")
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    IconGlyph {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        source: Qt.resolvedUrl(switchButton.modelData < 0 ? "../assets/icon-chevron-left.svg" : "../assets/icon-chevron-right.svg")
                    }
                    QueueHoverTip {
                        host: root
                        trigger: switchHover.containsMouse && switchButton.available && !root.confirmClearOpen
                        text: switchButton.modelData < 0 ? qsTr("上一队列") : qsTr("下一队列")
                    }
                    MouseArea {
                        id: switchHover
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: switchButton.available
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        Accessible.name: switchButton.modelData < 0 ? qsTr("上一队列") : qsTr("下一队列")
                        Accessible.role: Accessible.Button
                        Accessible.onPressAction: if (switchButton.available) root.stepQueue(switchButton.modelData)
                        onClicked: root.stepQueue(switchButton.modelData)
                    }
                }
            }
        }
        Row {
            id: headerActions
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.top: parent.top
            anchors.topMargin: 39
            z: 20
            spacing: 2
            Repeater {
                // 这里不能再把随滚动变化的 active 塞进 model：每滚一帧都会重建四个按钮，
                // 提示气泡被销毁、滚动时也跟着掉帧。model 保持静态，可用状态在 delegate 里算。
                model: [
                    { key: "search", icon: "icon-search.svg", tip: root.searchOpen ? qsTr("收起搜索") : qsTr("搜索队列") },
                    { key: "top", icon: "icon-chevron-up.svg", tip: qsTr("回到顶部") },
                    { key: "locate", icon: "icon-locate.svg", tip: qsTr("定位当前播放") },
                    { key: "add", icon: "icon-plus.svg", tip: root.previewingOther ? qsTr("预览中不可添加，请先返回正在播放") : qsTr("添加到") },
                    { key: "clear", icon: "icon-trash.svg", tip: root.previewingOther ? qsTr("清空当前显示的队列") : qsTr("清空播放列表") }
                ]
                delegate: Item {
                    id: actionButton
                    required property int index
                    required property var modelData
                    readonly property bool isActive: root.actionActive(modelData.key)
                    width: 28
                    height: 28
                    // 透明度只作用在按钮底与图标上，提示气泡保持全亮。
                    Rectangle {
                        anchors.fill: parent
                        radius: style.radiusControl
                        opacity: actionButton.isActive ? 1 : 0.35
                        color: actionHover.pressed ? ink.firm
                               : ((actionHover.containsMouse || (actionButton.modelData.key === "add" && root.addMenuOpen)) ? ink.soft : "transparent")
                        Behavior on opacity { NumberAnimation { duration: motion.fast } }
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    IconGlyph {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        source: Qt.resolvedUrl("../assets/" + actionButton.modelData.icon)
                        opacity: (actionButton.isActive ? 1 : 0.35) * 0.92
                        Behavior on opacity { NumberAnimation { duration: motion.fast } }
                    }
                    QueueHoverTip {
                        host: root
                        trigger: actionHover.containsMouse && !(actionButton.modelData.key === "add" && root.addMenuOpen) && !root.confirmClearOpen
                        text: actionButton.modelData.tip
                        x: {
                            let v = Math.round((actionButton.width - width) / 2)
                            const bx = headerActions.x + actionButton.x
                            if (bx + v + width > root.width - 8) v = root.width - 8 - width - bx
                            if (bx + v < 8) v = 8 - bx
                            return Math.round(v)
                        }
                    }
                    MouseArea {
                        id: actionHover
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: actionButton.isActive || actionButton.modelData.key === "add" || actionButton.modelData.key === "search"
                        cursorShape: enabled && (actionButton.isActive || actionButton.modelData.key === "search" || actionButton.modelData.key === "add") ? Qt.PointingHandCursor : Qt.ArrowCursor
                        Accessible.name: actionButton.modelData.tip
                        Accessible.role: Accessible.Button
                        Accessible.onPressAction: if (enabled) root.triggerHeaderAction(actionButton.modelData.key)
                        onClicked: root.triggerHeaderAction(actionButton.modelData.key)
                    }
                }
            }
        }

        // 1.2.3 · 全插件整体化：统一关闭热区（HmCloseButton）。
        HmCloseButton {
            id: closeButton
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 11
            anchors.topMargin: 9
            size: 30
            dark: true
            onClicked: root.dismiss()
        }
        // 底部细分段进度条：借宿主队列抽屉的写法，标出当前预览/播放在第几条队列。
        Row {
            id: queueTrack
            visible: root.previewCount > 1
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            spacing: 2
            Repeater {
                model: root.previewCount
                delegate: Rectangle {
                    required property int index
                    width: (parent.width - (Math.max(1, root.previewCount) - 1) * 2) / Math.max(1, root.previewCount)
                    height: 1
                    color: "#1fffffff"
                }
            }
        }
        Rectangle {
            id: queueThumb
            visible: root.previewCount > 1 && root.previewIndex >= 0
            anchors.bottom: parent.bottom
            height: 2
            radius: 1
            width: root.previewCount ? (parent.width - (root.previewCount - 1) * 2) / root.previewCount : parent.width
            x: Math.max(0, root.previewIndex) * (width + 2)
            color: style.accent
            Behavior on x { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            visible: root.previewCount <= 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 1
            color: style.hairline
        }
    }

    // 1.1.0：队列内搜索条（歌名 / 歌手本地筛选），收起时高度归零不占列表空间。
    Item {
        id: searchSlot
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        height: root.searchOpen ? 42 : 0
        clip: true
        Behavior on height { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            x: 12
            y: 4
            width: parent.width - 24
            height: 34
            radius: style.radiusBar
            color: style.surfaceField
            border.width: 1
            border.color: searchInput.activeFocus ? style.accentFocusBorder : style.panelBorderStrong
            Behavior on border.color { ColorAnimation { duration: motion.fast } }

            IconGlyph {
                id: searchIcon
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13
                source: Qt.resolvedUrl("../assets/icon-search.svg")
                opacity: 0.72
            }
            Label {
                anchors.left: searchIcon.right
                anchors.leftMargin: 8
                anchors.right: searchClear.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: root.searchText.length === 0
                text: qsTr("搜索歌名或歌手")
                color: style.textFaint
                font: root.hmFont(12, Theme.regularWeight)
            }
            TextInput {
                id: searchInput
                anchors.left: searchIcon.right
                anchors.leftMargin: 8
                anchors.right: searchClear.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                height: 24
                color: style.textPrimary
                selectionColor: style.accentBorder
                selectedTextColor: "#ffffff"
                font: root.hmFont(12, Theme.regularWeight)
                clip: true
                text: root.searchText
                onTextEdited: root.searchText = text
                // 搜索框失去焦点（点了列表里的歌、点了空白或面板正在退场）时，把键盘焦点还给播放页；
                // 否则焦点悬空，插件自己的 Esc 浮层处理会收不到按键。
                onActiveFocusChanged: {
                    if (!activeFocus && root.searchOpen && root.visible && !root.closing)
                        root.releaseSearchFocus()
                }
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        root.dismissOverlay()
                        event.accepted = true
                    }
                }
            }
            Item {
                id: searchClear
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 22
                visible: root.searchText.length > 0
                Rectangle {
                    anchors.fill: parent
                    radius: style.radiusTooltip
                    color: clearHover.pressed ? ink.firm : (clearHover.containsMouse ? ink.soft : "transparent")
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    source: Qt.resolvedUrl("../assets/icon-close-small.svg")
                }
                MouseArea {
                    id: clearHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.name: qsTr("清空搜索内容")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.clearSearchText()
                    onClicked: {
                        root.clearSearchText()
                        searchInput.forceActiveFocus()
                    }
                }
            }
        }
    }

    // 预览其他队列时，头部下方保留一条「继续播放 <歌名>」入口（仿宿主预览工具栏，做成华为红胶囊），不打断当前播放。
    Item {
        id: previewSlot
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: searchSlot.bottom
        height: root.previewingOther ? 46 : 0
        clip: true
        Behavior on height { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            id: previewBar
            visible: root.previewingOther
            x: 12
            y: 6
            width: parent.width - 24
            height: 34
            radius: style.radiusBar
            // 主操作「继续播放」用华为红渐隐胶囊：悬停/按下逐档提亮，和面板里的次要墨色按钮拉开层级。
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: 0.0
                    color: previewHover.pressed ? style.accentPressedWash : (previewHover.containsMouse ? style.accentHoverWash : style.accentWash)
                }
                GradientStop {
                    position: 1.0
                    color: previewHover.pressed ? "#33e84026" : (previewHover.containsMouse ? "#26e84026" : "#14e84026")
                }
            }
            border.width: 1
            border.color: previewHover.containsMouse || previewHover.pressed ? style.accentBorder : style.accentBorderSoft
            Behavior on border.color { ColorAnimation { duration: motion.fast } }
            IconGlyph {
                id: previewIcon
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 11
                height: 11
                source: Qt.resolvedUrl("../assets/icon-play-fill.svg")
                opacity: 0.95
            }
            Label {
                id: previewAction
                anchors.left: previewIcon.right
                anchors.leftMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("继续播放")
                color: "#ffffff"
                font: root.hmFont(12, Theme.semiboldWeight)
            }
            Label {
                anchors.left: previewAction.right
                anchors.leftMargin: 6
                anchors.right: previewArrow.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: root.currentTitle.length ? root.currentTitle : qsTr("当前歌曲")
                color: style.accentSoftText
                font: root.hmFont(12, Theme.mediumWeight)
                elide: Text.ElideRight
                maximumLineCount: 1
                wrapMode: Text.NoWrap
            }
            IconGlyph {
                id: previewArrow
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 11
                height: 11
                source: Qt.resolvedUrl("../assets/icon-chevron-right.svg")
                opacity: 0.7
            }
            MouseArea {
                id: previewHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.name: qsTr("返回正在播放的队列")
                Accessible.role: Accessible.Button
                Accessible.onPressAction: root.previewKey = ""
                onClicked: root.previewKey = ""
            }
        }
    }

    ListView {
        id: list
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.top: previewSlot.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        clip: true
        spacing: 2
        model: root.modelRows
        currentIndex: root.previewingOther ? -1 : root.displayCurrentIndex
        reuseItems: true
        // 1.2.3：长队列只为视口上下多保留一屏的 delegate，降低切歌/滚动时的常驻对象数量。
        cacheBuffer: 480
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: {
            if (!root.programmaticScroll && !root.dragActive && !root.searchActive && !root.previewingOther)
                root.followCurrent = false
        }
        onFlickStarted: {
            if (!root.programmaticScroll && !root.dragActive && !root.searchActive && !root.previewingOther)
                root.followCurrent = false
        }
        ScrollBar.vertical: ScrollBar {
            id: vbar
            policy: list.count > 0 && list.contentHeight > list.height + 1 ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            minimumSize: 0.08
            width: 8
            rightPadding: 2
            onPressedChanged: if (pressed && !root.programmaticScroll && !root.previewingOther) root.followCurrent = false
            background: Item {}
            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: vbar.pressed ? "#99ffffff" : (vbar.hovered ? "#66ffffff" : "#3dffffff")
                Behavior on color { ColorAnimation { duration: motion.fast } }
            }
        }

        delegate: Item {
            id: row
            required property int index
            readonly property var track: root.modelRows[index] || ({})
            readonly property int queueIndex: Number(track.queueIndex)
            readonly property string rowTitle: String(track.title || track.name || qsTr("未知曲目"))
            readonly property string rowArtist: String(track.artistText || track.artist || track.artistName || track.singer || track.author || "")
            readonly property string rowCover: String(track.coverUrl || track.cover || track.coverUri || track.albumCover || "")
            readonly property bool current: !root.previewingOther && root.viewingActive && root.currentRow === row.queueIndex
            width: ListView.view.width
            height: 58
            // 屏幕阅读器：整行读成「第 N 首 · 歌名 · 歌手」，激活即切换到这首。
            readonly property string rowA11yName: qsTr("第 %1 首 %2 %3").arg(row.index + 1).arg(row.rowTitle).arg(row.rowArtist).trim()
                + (row.current ? qsTr("，正在播放") : "")
            Accessible.name: row.rowA11yName
            Accessible.role: Accessible.ListItem
            Accessible.onPressAction: root.playRow(row.queueIndex, row.current)
            opacity: root.dragActive && root.dragFrom === row.index ? 0.18 : 1
            Behavior on opacity { NumberAnimation { duration: motion.fast } }

            HoverHandler { id: rowHover; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad }

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 2
                anchors.rightMargin: 4
                radius: style.radiusCard
                color: row.current ? ink.rowOn : (rowHover.hovered ? ink.soft : "transparent")
                border.width: row.current ? 1 : 0
                border.color: style.accentBorderSoft
                Behavior on color { ColorAnimation { duration: motion.fast } }
            }
            // 正在播的那行左侧一道华为红细条，和旧面板保持同一识别语言。
            Rectangle {
                id: currentBar
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 18
                radius: 1.5
                color: style.accent
                opacity: row.current ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
            }
            // 与宿主队列行一致：双击整行播放/切换，单击左侧圆形播放键即时播放或暂停；
            // 单击整行不再切歌，避免连续点击时第二下误触当前行的暂停。
            MouseArea {
                id: rowClick
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onDoubleClicked: root.playRow(row.queueIndex, row.current)
            }

            Item {
                id: leadButton
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                visible: row.current || rowHover.hovered
                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: row.current ? style.accentWash : (leadHover.pressed ? ink.firm : (leadHover.containsMouse ? ink.wellHot : ink.well))
                    border.width: row.current ? 1 : 0
                    border.color: style.accentBorderSoft
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    visible: !(row.current && root.loading)
                    width: 13
                    height: 13
                    source: Qt.resolvedUrl(row.current && root.playing ? "../assets/icon-pause-fill.svg" : "../assets/icon-play-fill.svg")
                }
                // 正在切歌/缓冲（宿主 player.loading）：当前行播放键换成旋转弧线（减少动效时停成静止弧）。
                Item {
                    id: loadingSpinner
                    visible: row.current && root.loading
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    Canvas {
                        anchors.fill: parent
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            ctx.strokeStyle = "#ffffff"
                            ctx.lineWidth = 1.6
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.arc(width / 2, height / 2, 5, -Math.PI * 0.5, Math.PI * 0.85)
                            ctx.stroke()
                        }
                    }
                    RotationAnimator {
                        target: loadingSpinner
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                        running: loadingSpinner.visible && root.motionAllowed
                    }
                }
                MouseArea {
                    id: leadHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.name: row.current && root.playing ? qsTr("暂停") : qsTr("播放")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.playRow(row.queueIndex, row.current)
                    onClicked: root.playRow(row.queueIndex, row.current)
                }
            }
            Label {
                visible: !row.current && !rowHover.hovered
                anchors.horizontalCenter: leadButton.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                text: row.queueIndex + 1
                color: style.textMuted
                font: root.hmFont(12, Theme.mediumWeight)
            }

            EchoCover {
                id: rowCover
                x: 52
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                height: 44
                colors: Theme.floating
                source: row.rowCover
                resourceActive: root.visible
            }

            Column {
                anchors.left: rowCover.right
                anchors.leftMargin: 10
                anchors.right: dragHandle.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Label {
                    width: parent.width
                    text: root.highlightText(row.rowTitle)
                    textFormat: Text.RichText
                    color: row.current ? "#ffffff" : "#f0ecee"
                    elide: Text.ElideRight
                    font: root.hmFont(13, row.current ? Theme.semiboldWeight : Theme.mediumWeight)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: root.highlightText(row.rowArtist)
                    textFormat: Text.RichText
                    color: row.current ? style.accentSoftText : "#a9a3a7"
                    elide: Text.ElideRight
                    font: root.hmFont(12, Theme.regularWeight)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
            }

            Item {
                id: dragHandle
                anchors.right: removeButton.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 28
                opacity: (!root.searchActive && (rowHover.hovered || (root.dragActive && root.dragFrom === row.index))) ? (root.dragBusy ? 0.35 : 1) : 0
                visible: opacity > 0.001
                Accessible.name: qsTr("拖动排序")
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: dragHover.pressed ? ink.firm : (dragHover.containsMouse ? ink.soft : "transparent")
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: 15
                    height: 15
                    source: Qt.resolvedUrl("../assets/icon-drag-handle.svg")
                    opacity: 0.86
                }
                EchoToolTip {
                    parent: dragHandle
                    requestedVisible: dragHover.containsMouse && !root.dragActive && !root.dragBusy && !root.searchActive
                    text: root.searchActive ? qsTr("清空搜索后可拖动排序") : qsTr("按住拖动排序")
                }
                MouseArea {
                    id: dragHover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    enabled: !root.dragBusy && !root.searchActive
                    cursorShape: root.dragActive && root.dragFrom === row.index ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property bool dragging: false
                    onPressed: (mouse) => {
                        if (root.dragBusy) return
                        const p = root.mapFromItem(dragHover, mouse.x, mouse.y)
                        root.beginDrag(row.index, p.y)
                        dragging = root.dragActive
                    }
                    onPositionChanged: (mouse) => {
                        if (!dragging || !root.dragActive) return
                        const p = root.mapFromItem(dragHover, mouse.x, mouse.y)
                        root.updateDrag(p.y)
                    }
                    onReleased: {
                        if (dragging && root.dragActive) root.finishDrag()
                        dragging = false
                    }
                    onCanceled: {
                        if (dragging && root.dragActive) root.cancelDrag()
                        dragging = false
                    }
                }
            }

            Item {
                id: removeButton
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24
                opacity: rowHover.hovered ? 1 : 0
                visible: opacity > 0.001
                Accessible.name: qsTr("移出队列")
                Accessible.role: Accessible.Button
                Accessible.onPressAction: root.removeRow(row.queueIndex)
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: removeHover.pressed ? ink.firm : (removeHover.containsMouse ? ink.wellHot : ink.well)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: 11
                    height: 11
                    source: Qt.resolvedUrl("../assets/icon-close-small.svg")
                    opacity: 0.88
                }
                EchoToolTip {
                    parent: removeButton
                    requestedVisible: removeHover.containsMouse
                    text: qsTr("移出队列")
                }
                MouseArea {
                    id: removeHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.removeRow(row.queueIndex)
                }
            }
        }
    }

    // 列表上下边缘柔和渐隐，滚动时露出的半行不会硬切在标题分隔线上。
    Item {
        anchors.left: list.left
        anchors.right: list.right
        anchors.top: list.top
        anchors.bottom: list.bottom
        z: 3
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 24
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#f21b181f" }
                GradientStop { position: 1.0; color: "#001b181f" }
            }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 24
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#00171419" }
                GradientStop { position: 1.0; color: "#f2171419" }
            }
        }
    }

    // 拖动排序浮层：跟手小卡片 + 红色落点线 + 贴边自动滚动。
    Item {
        id: dragLayer
        anchors.left: list.left
        anchors.right: list.right
        anchors.top: list.top
        anchors.bottom: list.bottom
        z: 20
        visible: root.dragActive
        clip: true

        Rectangle {
            id: dropIndicator
            visible: root.dragTo >= 0 && root.dragTo !== root.dragFrom
            x: 8
            width: parent.width - 16
            height: 2
            radius: 1
            color: style.accent
            y: (root.dragTo < root.dragFrom ? root.dragTo * 60 : (root.dragTo + 1) * 60) - list.contentY - 1
            Rectangle {
                x: -2
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: style.accent
            }
        }

        Timer {
            interval: 16
            repeat: true
            running: root.dragActive
            onTriggered: {
                const local = root.dragY - list.y
                const edge = 46
                let delta = 0
                if (local < edge) delta = -Math.max(4, Math.min(18, Math.ceil((edge - local) / 3)))
                else if (local > list.height - edge) delta = Math.max(4, Math.min(18, Math.ceil((local - (list.height - edge)) / 3)))
                if (delta !== 0) {
                    const maxY = Math.max(0, list.contentHeight - list.height)
                    const next = Math.max(0, Math.min(maxY, list.contentY + delta))
                    if (next !== list.contentY) {
                        list.contentY = next
                        root.updateDragTarget()
                    }
                }
            }
        }

        Rectangle {
            anchors.fill: dragCard
            anchors.topMargin: 3
            anchors.bottomMargin: -4
            anchors.leftMargin: 2
            anchors.rightMargin: 2
            radius: style.radiusCard
            color: "#55000000"
            opacity: 0.7
        }
        Rectangle {
            id: dragCard
            x: 2
            width: parent.width - 6
            height: 58
            radius: style.radiusCard
            color: style.tooltipFill
            border.width: 1
            border.color: style.accentBorder
            scale: 1.015
            y: Math.max(2, Math.min(parent.height - height - 2, root.dragY - list.y - height / 2))
            Rectangle {
                id: dragLead
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: 14
                color: style.accentWash
                border.width: 1
                border.color: style.accentBorderSoft
                IconGlyph {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    source: Qt.resolvedUrl("../assets/icon-drag-handle.svg")
                    opacity: 0.9
                }
            }
            EchoCover {
                id: dragCover
                x: 52
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                height: 44
                colors: Theme.floating
                source: root.dragCover
                resourceActive: root.dragActive
            }
            Column {
                anchors.left: dragCover.right
                anchors.leftMargin: 10
                anchors.right: dragCardHandle.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Label {
                    width: parent.width
                    text: root.dragTitle
                    color: style.textStrong
                    elide: Text.ElideRight
                    font: root.hmFont(13, Theme.semiboldWeight)
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: root.dragArtist
                    color: style.accentSoftText
                    elide: Text.ElideRight
                    font: root.hmFont(12, Theme.regularWeight)
                }
            }
            IconGlyph {
                id: dragCardHandle
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 15
                height: 15
                source: Qt.resolvedUrl("../assets/icon-drag-handle.svg")
                opacity: 0.55
            }
        }
    }

    // 1.1.0：手动滚动后暂停自动跟随，在列表底部给出「回到当前播放」入口。
    Rectangle {
        id: followCurrentPill
        z: 24
        visible: !root.previewingOther && !root.searchActive && !root.followCurrent
                 && root.currentRow >= 0 && !root.dragActive && !root.confirmClearOpen
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        width: followLabel.implicitWidth + 42
        height: 32
        radius: style.radiusPill
        color: style.tooltipFill
        border.width: 1
        border.color: style.bubbleBorder
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: motion.fast } }
        Rectangle {
            id: followDot
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: style.accent
        }
        Label {
            id: followLabel
            anchors.left: followDot.right
            anchors.leftMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("回到当前播放")
            color: style.textPrimary
            font: root.hmFont(12, Theme.mediumWeight)
        }
        MouseArea {
            id: followHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.name: qsTr("回到当前播放")
            Accessible.role: Accessible.Button
            Accessible.onPressAction: root.returnToCurrent()
            onClicked: root.returnToCurrent()
        }
    }

    // 空队列占位：比原来只有一行字更像完整的播放列表状态。
    Item {
        anchors.fill: list
        visible: root.viewCount === 0 || (root.searchActive && root.modelRows.length === 0)
        Rectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -18
            width: 56
            height: 56
            radius: 28
            color: ink.well
            border.width: 1
            border.color: style.panelBorder
            IconGlyph {
                anchors.centerIn: parent
                width: 26
                height: 26
                source: Qt.resolvedUrl(root.searchActive && root.viewCount > 0 ? "../assets/icon-search.svg" : "../assets/icon-queue.svg")
                opacity: 0.68
            }
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 50
            text: root.searchActive && root.viewCount > 0
                  ? qsTr("没有匹配的歌曲")
                  : (root.previewingOther ? qsTr("这个队列还是空的") : qsTr("播放列表还是空的"))
            color: style.textSecondary
            font: root.hmFont(13, Theme.mediumWeight)
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 74
            text: root.searchActive && root.viewCount > 0
                  ? qsTr("换个关键词，或清空搜索查看全部")
                  : qsTr("播放歌曲后会自动加入这里")
            color: style.textFaint
            font: root.hmFont(11, Theme.regularWeight)
        }
    }

    // 添加到候播：宿主当前曲目的「下一首播放 / 排队候播」，复用 ctx.playlist.append。
    MouseArea {
        id: addMenuShade
        anchors.fill: parent
        z: 45
        visible: root.addMenuOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        onClicked: root.addMenuOpen = false
    }
    Item {
        id: addMenu
        z: 50
        visible: root.addMenuOpen
        width: 214
        height: 134
        x: Math.max(12, root.width - width - 12)
        y: 72
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: motion.fast } }
        Behavior on scale { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: style.radiusCard
            color: style.menuFill
            border.width: 1
            border.color: style.panelBorderStrong
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
        }
        Column {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Item {
                width: parent.width
                height: 36
                Label {
                    x: 8
                    y: 3
                    text: qsTr("添加到候播")
                    color: style.textMuted
                    font: root.hmFont(10, Theme.mediumWeight)
                }
                Label {
                    x: 8
                    y: 17
                    width: parent.width - 16
                    text: root.currentTitle.length ? root.currentTitle : qsTr("当前歌曲")
                    color: style.textPrimary
                    font: root.hmFont(12, Theme.semiboldWeight)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                }
            }
            Repeater {
                model: [
                    { placement: "next", label: qsTr("下一首播放"), hint: qsTr("插到候播最前面"), icon: "icon-next.svg" },
                    { placement: "after", label: qsTr("排队候播"), hint: qsTr("接在候播最后面"), icon: "icon-queue.svg" }
                ]
                delegate: Item {
                    id: addMenuItem
                    required property var modelData
                    width: 202
                    height: 42
                    Rectangle {
                        anchors.fill: parent
                        radius: style.radiusControl
                        color: itemHover.pressed ? ink.firm : (itemHover.containsMouse ? ink.wellHot : "transparent")
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    Item {
                        id: itemIconWell
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26
                        height: 26
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: ink.well
                        }
                        IconGlyph {
                            anchors.centerIn: parent
                            width: 13
                            height: 13
                            source: Qt.resolvedUrl("../assets/" + addMenuItem.modelData.icon)
                            opacity: 0.9
                        }
                    }
                    Label {
                        anchors.left: itemIconWell.right
                        anchors.leftMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        text: addMenuItem.modelData.label
                        color: style.textPrimary
                        font: root.hmFont(12, Theme.mediumWeight)
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: addMenuItem.modelData.hint
                        color: style.textFaint
                        font: root.hmFont(10, Theme.regularWeight)
                    }
                    MouseArea {
                        id: itemHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        Accessible.name: String(addMenuItem.modelData.label || "") + "，" + String(addMenuItem.modelData.hint || "")
                        Accessible.role: Accessible.Button
                        Accessible.onPressAction: root.addCurrent(addMenuItem.modelData.placement)
                        onClicked: root.addCurrent(addMenuItem.modelData.placement)
                    }
                }
            }
        }
    }

    // 清空队列二次确认，避免误触清掉上千首的队列。
    Rectangle {
        anchors.fill: parent
        radius: style.radiusSheet
        color: "#4d000000"
        z: 60
        visible: root.confirmClearOpen
    }
    MouseArea {
        anchors.fill: parent
        z: 61
        visible: root.confirmClearOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        onClicked: root.confirmClearOpen = false
    }
    Item {
        id: confirmDialog
        z: 62
        anchors.centerIn: parent
        width: 326
        height: 156
        visible: root.confirmClearOpen
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: motion.fast } }
        Behavior on scale { NumberAnimation { duration: motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: style.radiusDialog
            color: style.dialogFill
            border.width: 1
            border.color: style.panelBorderStrong
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
        }
        Rectangle {
            id: confirmIconWell
            x: 20
            y: 18
            width: 30
            height: 30
            radius: 15
            color: style.accentWash
            border.width: 1
            border.color: style.accentHoverWash
            IconGlyph {
                anchors.centerIn: parent
                width: 14
                height: 14
                source: Qt.resolvedUrl("../assets/icon-trash.svg")
                opacity: 0.92
            }
        }
        Label {
            anchors.left: confirmIconWell.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: confirmIconWell.verticalCenter
            text: root.previewingOther && root.viewEntry && root.viewEntry.title.length
                  ? qsTr("清空「%1」？").arg(root.viewEntry.title)
                  : qsTr("清空播放列表？")
            color: style.textStrong
            font: root.hmFont(15, Theme.boldWeight)
            elide: Text.ElideRight
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }
        Label {
            x: 20
            y: 58
            width: parent.width - 40
            text: qsTr("将移除队列中的 %1 首歌曲，清空后无法恢复。").arg(root.viewCount)
            color: style.textMuted
            font: root.hmFont(12, Theme.regularWeight)
            lineHeight: 1.25
            wrapMode: Text.Wrap
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            spacing: 8
            Item {
                id: confirmCancel
                width: 76
                height: 34
                Rectangle {
                    anchors.fill: parent
                    radius: style.radiusControl
                    color: confirmCancelHover.pressed ? ink.firm : (confirmCancelHover.containsMouse ? ink.soft : ink.soft)
                    border.width: 1
                    border.color: style.bubbleBorder
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    anchors.centerIn: parent
                    text: qsTr("取消")
                    color: style.textSecondary
                    font: root.hmFont(12, Theme.mediumWeight)
                }
                MouseArea {
                    id: confirmCancelHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.name: qsTr("取消清空")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.confirmClearOpen = false
                    onClicked: root.confirmClearOpen = false
                }
            }
            Item {
                id: confirmClear
                width: 76
                height: 34
                Rectangle {
                    anchors.fill: parent
                    radius: style.radiusControl
                    color: confirmClearHover.pressed ? style.accentPressedWash : (confirmClearHover.containsMouse ? style.accentHoverWash : style.accentWash)
                    border.width: 1
                    border.color: style.accentBorder
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    anchors.centerIn: parent
                    text: qsTr("清空")
                    color: style.accentDangerText
                    font: root.hmFont(12, Theme.semiboldWeight)
                }
                MouseArea {
                    id: confirmClearHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.name: qsTr("确认清空队列")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: root.clearQueue()
                    onClicked: root.clearQueue()
                }
            }
        }
    }
    Timer {
        interval: 2500
        running: root.dragBusy
        onTriggered: root.dragBusy = false
    }

    Connections {
        target: root.queue
        function onChanged() { root.queueVersion += 1 }
    }
    Connections {
        target: root.playlist
        function onChanged() {
            root.playlistVersion += 1
            if (root.previewKey.length) {
                const raw = root.playlistReady ? root.playlist.snapshot : null
                let found = false
                let isActive = false
                if (raw) {
                    for (let i = 0; i < raw.length; ++i) {
                        if (raw[i] && String(raw[i].key) === root.previewKey) {
                            found = true
                            isActive = raw[i].active === true
                            break
                        }
                    }
                }
                if (!found || isActive) root.previewKey = ""
            }
        }
    }
    Connections {
        target: root
        function onPreviewingOtherChanged() {
            root.addMenuOpen = false
            root.confirmClearOpen = false
            root.releaseSearchFocus()
            root.searchText = ""
            root.searchOpen = false
            root.followCurrent = true
            if (root.dragActive) root.cancelDrag()
            root.reloadViewRows()
            if (root.previewingOther) {
                root.programmaticScroll = true
                Qt.callLater(function() {
                    list.positionViewAtBeginning()
                    Qt.callLater(function() { root.programmaticScroll = false })
                })
            } else if (root.currentRow >= 0) {
                Qt.callLater(function() { root.scrollToQueueRow(root.currentRow, ListView.Center) })
            }
        }
        function onPlaylistVersionChanged() {
            if (root.dragActive && !root.dragBusy) root.cancelDrag()
            root.reloadViewRows()
        }
        function onQueueVersionChanged() {
            if (!root.playlistReady) root.reloadViewRows()
        }
        function onViewKeyChanged() {
            root.reloadViewRows()
        }
        function onCurrentRowChanged() {
            if (!root.previewingOther && root.followCurrent && !root.searchActive && root.currentRow >= 0)
                Qt.callLater(function() {
                    if (root.followCurrent && !root.searchActive && !root.previewingOther)
                        root.scrollToQueueRow(root.currentRow, ListView.Contain)
                })
        }
    }
}