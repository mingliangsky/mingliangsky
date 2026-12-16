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
    function clearQueue() {
        if (!root.playerReady || typeof root.player.clear !== "function") return;
        try { root.player.clear() } catch (error) { console.warn("[huawei-music] 清空队列暂不可用：", error && error.message ? error.message : error); }
    }
    readonly property int currentRow: {
        if (!queue || typeof queue.row !== "function") return -1;
        const count = root.queueCount();
        for (let i = 0; i < count; ++i) {
            if (root.isCurrentRowData(queue.row(i))) return i;
        }
        return -1;
    }
    width: 280
    height: 210
    z: 30

    // 先铺深色底，再叠玻璃：顺序不能反。子项永远画在父项之后，
    // 所以「把深色块塞进 GlassPanel 里再给 z:-1」会盖掉渐变与 1px 边。
    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Qt.rgba(0.05, 0.04, 0.06, 0.86)
        border.width: 1
        border.color: "#1affffff"
    }
    GlassPanel {
        anchors.fill: parent
        strength: root.glass ? 0.18 : 0
        radius: 20
    }
    Label {
        id: title
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: 18
        text: qsTr("播放列表")
        color: "#f5f3f4"
        font: root.hmFont(14, Theme.semiboldWeight)
    }
    // 曲目数做成小胶囊，跟播放页上的音质徽章、倍速胶囊同一套写法：薄底 + 1px 边。
    Rectangle {
        id: countPill
        anchors.left: title.right
        anchors.leftMargin: 8
        anchors.verticalCenter: title.verticalCenter
        width: countLabel.implicitWidth + 14
        height: 18
        radius: 9
        color: ink.well
        border.width: 1
        border.color: "#1affffff"
        Label {
            id: countLabel
            anchors.centerIn: parent
            text: list.count
            color: "#d5ced1"
            font: root.hmFont(10, Theme.mediumWeight)
        }
    }
    // 关闭键做成 26×26 的圆角热区：悬停才显墨色，跟播放页圆钮同一档反馈，
    // 不再是那个裸着贴在角上的「×」。
    Item {
        id: closeButton
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        width: 26
        height: 26
        Accessible.name: qsTr("关闭")
        Rectangle {
            anchors.fill: parent
            radius: 9
            color: closeHover.pressed ? ink.firm : (closeHover.containsMouse ? ink.soft : "transparent")
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        Label {
            anchors.centerIn: parent
            text: "×"
            color: closeHover.containsMouse ? "#ffffff" : "#e2dcdf"
            font: root.hmFont(17, Theme.regularWeight)
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        MouseArea {
            id: closeHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.dismiss()
        }
    }
    // 标题与列表之间的 1px 分隔线，跟华为面板的"头/身"分层一致。
    Rectangle {
        id: headerRule
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: title.bottom
        anchors.topMargin: 10
        height: 1
        color: "#12ffffff"
    }
    ListView {
        id: list
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: headerRule.bottom
        anchors.bottom: parent.bottom
        anchors.margins: 8
        anchors.topMargin: 8
        anchors.bottomMargin: 38
        clip: true
        spacing: 2
        model: root.queue
        currentIndex: root.currentRow
        Component.onCompleted: if (root.currentRow >= 0) list.positionViewAtIndex(root.currentRow, ListView.Contain)
        delegate: Rectangle {
            id: row
            required property int index
            readonly property var track: root.queue ? root.queue.row(index) : ({})
            readonly property string artist: row.track.artistText || row.track.artist || row.track.artistName || row.track.singer || row.track.author || ""
            readonly property bool current: root.isCurrentRowData(row.track)
            width: ListView.view.width
            height: 48
            radius: 12
            color: row.current ? ink.rowOn : (hover.containsMouse ? ink.soft : "transparent")
            Behavior on color { ColorAnimation { duration: motion.fast } }
            // 正在播的那行左侧一道 3px 的华为红：比整行泛红更克制，扫一眼就知道播到哪。
            Rectangle {
                id: currentBar
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: 16
                radius: 1.5
                color: "#f04438"
                opacity: row.current ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
            }
            Column {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 34
                anchors.topMargin: 7
                spacing: 2
                Label {
                    width: parent.width
                    text: row.track.title || row.track.name || qsTr("未知曲目")
                    color: row.current ? "#ffffff" : "#eee9ec"
                    elide: Text.ElideRight
                    font: root.hmFont(13, row.current ? Theme.semiboldWeight : Theme.mediumWeight)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    width: parent.width
                    visible: text.length > 0
                    text: row.artist
                    color: row.current ? "#cfc4c6" : "#a9a3a7"
                    elide: Text.ElideRight
                    font: root.hmFont(11, Theme.regularWeight)
                }
            }
            Item {
                id: removeButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 10
                width: 26
                height: 26
                opacity: hover.containsMouse ? 1 : 0
                visible: opacity > 0
                Accessible.name: qsTr("移除")
                Behavior on opacity { NumberAnimation { duration: motion.fast } }
                Rectangle {
                    anchors.fill: parent
                    radius: 9
                    color: removeHover.pressed ? ink.firm : (removeHover.containsMouse ? ink.wellHot : ink.well)
                    Behavior on color { ColorAnimation { duration: motion.fast } }
                }
                Label {
                    anchors.centerIn: parent
                    text: "−"
                    color: "#efe9ec"
                    font: root.hmFont(15, Theme.mediumWeight)
                }
                MouseArea {
                    id: removeHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.playerReady && typeof root.player.remove === "function") {
                            try { root.player.remove(row.index) } catch (error) { console.warn("[huawei-music] 队列删除暂不可用：", error && error.message ? error.message : error); }
                        }
                    }
                }
            }
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.playerReady && typeof root.player.playIndex === "function") root.player.playIndex(row.index); root.dismiss(); }
            }
        }
    }
    Rectangle {
        id: clearFooter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 8
        height: 32
        radius: 12
        color: clearHover.pressed ? ink.firm : (clearHover.containsMouse ? ink.soft : "transparent")
        visible: list.count > 0
        Label {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("清空队列")
            color: clearHover.containsMouse ? "#f0b4b0" : "#d89b98"
            font: root.hmFont(12, Theme.mediumWeight)
            Behavior on color { ColorAnimation { duration: motion.fast } }
        }
        MouseArea {
            id: clearHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clearQueue()
        }
    }
    Connections {
        target: root
        function onCurrentRowChanged() { if (root.currentRow >= 0) list.positionViewAtIndex(root.currentRow, ListView.Contain); }
    }
    Label {
        anchors.centerIn: parent
        visible: list.count === 0
        text: qsTr("当前队列为空")
        color: "#aaa5a9"
        font: root.hmFont(13, Theme.regularWeight)
    }
}
