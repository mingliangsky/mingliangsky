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

    // HarmonyOS Sans SC 是系统已安装字体，直接按字族名取用，不再随包携带 20MB 字体文件。
    function hmFont(pixelSize, weight) {
        return Qt.font({ family: "HarmonyOS Sans SC", pixelSize: pixelSize, weight: weight })
    }
    required property var player
    signal closed
    // 5.9.5：同上，玻璃开关真正生效。
    property bool glass: true

    // 5.8.5：和音量面板同一套进场/退场 —— 淡入 + 上浮 8px，关闭时反向 120ms 再销毁。
    property bool closing: false
    function dismiss() {
        if (root.closing)
            return
        root.closing = true
        outro.restart()
    }
    Component.onCompleted: if (Theme.store.motionEnabled) intro.restart()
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
    readonly property var queue: playerReady && player.queue ? player.queue : null
    readonly property string currentTitle: playerReady && player.title ? String(player.title) : ""
    readonly property string currentArtist: playerReady && player.artist ? String(player.artist) : ""
    readonly property bool playing: playerReady && player.playing === true

    // 队列模型变化时强制刷新行数据与当前曲目定位。
    property int queueVersion: 0
    readonly property int totalCount: {
        root.queueVersion
        return root.queueCount()
    }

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
    function playRow(index, current) {
        if (!root.playerReady) return;
        if (current) {
            if (typeof root.player.toggle === "function") {
                try { root.player.toggle() } catch (error) { console.warn("[huawei-music] 播放/暂停暂不可用：", error && error.message ? error.message : error); }
            }
            return;
        }
        if (typeof root.player.playIndex === "function") {
            try { root.player.playIndex(index) } catch (error) { console.warn("[huawei-music] 切歌暂不可用：", error && error.message ? error.message : error); }
        }
    }
    function removeRow(index) {
        if (!root.playerReady || typeof root.player.remove !== "function") return;
        try { root.player.remove(index) } catch (error) { console.warn("[huawei-music] 队列删除暂不可用：", error && error.message ? error.message : error); }
    }
    function clearQueue() {
        if (!root.playerReady || typeof root.player.clear !== "function") return;
        try { root.player.clear() } catch (error) { console.warn("[huawei-music] 清空队列暂不可用：", error && error.message ? error.message : error); }
    }
    function locateCurrent(center) {
        if (root.currentRow < 0) return;
        list.positionViewAtIndex(root.currentRow, center ? ListView.Center : ListView.Contain);
    }
    readonly property int currentRow: {
        root.queueVersion
        root.currentTitle
        root.currentArtist
        if (!queue || typeof queue.row !== "function") return -1;
        const count = root.queueCount();
        for (let i = 0; i < count; ++i) {
            if (root.isCurrentRowData(queue.row(i))) return i;
        }
        return -1;
    }
    width: 440
    height: 560
    z: 30

    // 先铺深色底，再叠玻璃：顺序不能反。子项永远画在父项之后，
    // 所以「把深色块塞进 GlassPanel 里再给 z:-1」会盖掉渐变与 1px 边。
    Rectangle {
        anchors.fill: parent
        radius: 22
        color: Qt.rgba(0.055, 0.047, 0.064, 0.985)
        border.width: 1
        border.color: "#1cffffff"
    }
    GlassPanel {
        anchors.fill: parent
        strength: root.glass ? 0.07 : 0
        radius: 22
    }
    // 面板空白区自己吃掉点击，避免穿透到后面的「点遮罩关闭」层而把面板误关掉。
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
    }

    // —— 头部：标题 + 曲目数 + 回到顶部 / 定位当前 / 清空，结构参考宿主播放队列抽屉 ——
    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 82

        Label {
            id: title
            x: 18
            y: 14
            text: qsTr("播放列表")
            color: "#f8f5f6"
            font: root.hmFont(16, Theme.boldWeight)
        }
        Label {
            id: countText
            x: 18
            y: 45
            text: qsTr("%1 首").arg(root.totalCount)
            color: "#a29ca1"
            font: root.hmFont(11, Theme.mediumWeight)
        }
        Label {
            anchors.left: countText.right
            anchors.leftMargin: 10
            y: 45
            visible: root.currentRow >= 0 && root.totalCount > 0
            text: qsTr("正在播放第 %1 首").arg(root.currentRow + 1)
            color: "#cfc6ca"
            font: root.hmFont(11, Theme.regularWeight)
        }

        Row {
            id: headerActions
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.top: parent.top
            anchors.topMargin: 39
            spacing: 2
            Repeater {
                model: [
                    { key: "top", icon: "icon-chevron-up.svg", tip: qsTr("回到顶部"), active: list.contentY > 1 },
                    { key: "locate", icon: "icon-locate.svg", tip: qsTr("定位当前播放"), active: root.currentRow >= 0 },
                    { key: "clear", icon: "icon-trash.svg", tip: qsTr("清空播放列表"), active: root.totalCount > 0 }
                ]
                delegate: Item {
                    id: actionButton
                    required property int index
                    required property var modelData
                    width: 28
                    height: 28
                    opacity: modelData.active ? 1 : 0.35
                    Behavior on opacity { NumberAnimation { duration: motion.fast } }
                    Rectangle {
                        anchors.fill: parent
                        radius: 9
                        color: actionHover.pressed ? ink.firm : (actionHover.containsMouse ? ink.soft : "transparent")
                        Behavior on color { ColorAnimation { duration: motion.fast } }
                    }
                    IconGlyph {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        source: Qt.resolvedUrl("../assets/" + actionButton.modelData.icon)
                        opacity: 0.92
                    }
                    EchoToolTip {
                        parent: actionButton
                        requestedVisible: actionHover.containsMouse
                        text: actionButton.modelData.tip
                    }
                    MouseArea {
                        id: actionHover
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: actionButton.modelData.active
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (actionButton.index === 0) list.positionViewAtBeginning()
                            else if (actionButton.index === 1) root.locateCurrent(true)
                            else root.clearQueue()
                        }
                    }
                }
            }
        }

        // 关闭键 28×28 圆角热区，与播放页圆钮同一档反馈。
        Item {
            id: closeButton
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 12
            anchors.topMargin: 10
            width: 28
            height: 28
            Accessible.name: qsTr("关闭")
            Rectangle {
                anchors.fill: parent
                radius: 9
                color: closeHover.pressed ? ink.firm : (closeHover.containsMouse ? ink.soft : "transparent")
                Behavior on color { ColorAnimation { duration: motion.fast } }
            }
            IconGlyph {
                anchors.centerIn: parent
                width: 13
                height: 13
                source: Qt.resolvedUrl("../assets/icon-close-small.svg")
            }
            MouseArea {
                id: closeHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dismiss()
            }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            height: 1
            color: "#12ffffff"
        }
    }

    ListView {
        id: list
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.top: header.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        clip: true
        spacing: 2
        model: root.queue
        currentIndex: root.currentRow
        reuseItems: true
        boundsBehavior: Flickable.StopAtBounds
        Component.onCompleted: if (root.currentRow >= 0) Qt.callLater(function() { list.positionViewAtIndex(root.currentRow, ListView.Center) })
        ScrollBar.vertical: ScrollBar {
            id: vbar
            policy: list.count > 0 && list.contentHeight > list.height + 1 ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            minimumSize: 0.08
            width: 8
            rightPadding: 2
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
            readonly property var track: {
                root.queueVersion
                return root.queue ? (root.queue.row(index) || ({})) : ({})
            }
            readonly property string rowTitle: String(track.title || track.name || qsTr("未知曲目"))
            readonly property string rowArtist: String(track.artistText || track.artist || track.artistName || track.singer || track.author || "")
            readonly property string rowCover: String(track.coverUrl || track.cover || track.coverUri || track.albumCover || "")
            readonly property bool current: root.isCurrentRowData(track)
            width: ListView.view.width
            height: 58

            HoverHandler { id: rowHover; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad }

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 2
                anchors.rightMargin: 4
                radius: 12
                color: row.current ? ink.rowOn : (rowHover.hovered ? ink.soft : "transparent")
                border.width: row.current ? 1 : 0
                border.color: "#30f04438"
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
                color: "#f04438"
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
                onDoubleClicked: root.playRow(row.index, row.current)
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
                    color: row.current ? "#26f04438" : (leadHover.pressed ? ink.firm : (leadHover.containsMouse ? ink.wellHot : ink.well))
                    border.width: row.current ? 1 : 0
                    border.color: "#3df04438"
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                IconGlyph {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    source: Qt.resolvedUrl(row.current && root.playing ? "../assets/icon-pause-fill.svg" : "../assets/icon-play-fill.svg")
                }
                MouseArea {
                    id: leadHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.playRow(row.index, row.current)
                }
            }
            Label {
                visible: !row.current && !rowHover.hovered
                anchors.horizontalCenter: leadButton.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                text: row.index + 1
                color: "#9f999e"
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
                anchors.right: removeButton.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Label {
                    width: parent.width
                    text: row.rowTitle
                    color: row.current ? "#ffffff" : "#f0ecee"
                    elide: Text.ElideRight
                    font: root.hmFont(13, row.current ? Theme.semiboldWeight : Theme.mediumWeight)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: row.rowArtist
                    color: row.current ? "#e2b6b2" : "#a9a3a7"
                    elide: Text.ElideRight
                    font: root.hmFont(12, Theme.regularWeight)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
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
                    onClicked: root.removeRow(row.index)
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

    // 空队列占位：比原来只有一行字更像完整的播放列表状态。
    Item {
        anchors.fill: list
        visible: root.totalCount === 0
        Rectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -18
            width: 56
            height: 56
            radius: 28
            color: ink.well
            border.width: 1
            border.color: "#1affffff"
            IconGlyph {
                anchors.centerIn: parent
                width: 26
                height: 26
                source: Qt.resolvedUrl("../assets/icon-queue.svg")
                opacity: 0.68
            }
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 50
            text: qsTr("播放列表还是空的")
            color: "#d9d3d6"
            font: root.hmFont(13, Theme.mediumWeight)
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 74
            text: qsTr("播放歌曲后会自动加入这里")
            color: "#928c91"
            font: root.hmFont(11, Theme.regularWeight)
        }
    }

    Connections {
        target: root.queue
        function onChanged() { root.queueVersion += 1 }
    }
    Connections {
        target: root
        function onCurrentRowChanged() {
            if (root.currentRow >= 0)
                Qt.callLater(function() { list.positionViewAtIndex(root.currentRow, ListView.Contain) })
        }
    }
}