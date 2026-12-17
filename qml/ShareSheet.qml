pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import EchoMusic.Theme
import EchoMusic.PluginSdk

// 宿主右侧工具列「分享」点开后的华为风分享卡：
// 宿主把这一轮分享交给插件（ctx.sharing.registerHandler），这里弹出与播放页同一张卡面，
// 三个动作：复制链接（宿主生成）/ 复制文字 / 复制分享卡图片。
// 播放页不再自带分享按钮，全页只有宿主工具列这一个分享入口。
Item {
    id: root
    required property EchoPluginContext plugin
    required property EchoPluginDialog dialog

    property var payload: ({})
    property bool busy: false
    property bool writeStarted: false
    property bool exporting: false

    readonly property bool dark: root.plugin && root.plugin.dark === true
    readonly property var livePlayer: root.plugin ? root.plugin.player : null

    readonly property color fg: root.dark ? "#f7f3f4" : "#211d20"
    readonly property color sub: root.dark ? "#cfc5cb" : "#746d72"
    readonly property color faint: root.dark ? "#8d858a" : "#8d858a"
    readonly property string accentRed: "#f04438"

    function hmFont(pixelSize, weight) {
        return Qt.font({ family: "HarmonyOS Sans SC", pixelSize: pixelSize, weight: weight })
    }

    // 宿主 coverUrl 是酷狗 240px 缩略图；分享卡封面 304 逻辑像素（导出图更大），
    // 换成同路径的 1000px 档位，加载失败再回退原始地址。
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
    function field(key) {
        const value = root.payload ? root.payload[key] : ""
        return typeof value === "string" ? value : ""
    }

    readonly property string songTitle: {
        const t = root.field("title")
        if (t.length > 0) return t
        return root.livePlayer && root.livePlayer.title ? String(root.livePlayer.title) : ""
    }
    readonly property string songArtist: {
        const a = root.field("artist")
        if (a.length > 0) return a
        return root.livePlayer && root.livePlayer.artist ? String(root.livePlayer.artist) : ""
    }
    readonly property string songAlbum: {
        const a = root.field("album")
        if (a.length > 0) return a
        return root.livePlayer && root.livePlayer.album ? String(root.livePlayer.album) : ""
    }
    readonly property string trackHash: {
        const h = root.field("hash")
        if (h.length > 0) return h
        const p = root.livePlayer
        const s = p && p.snapshot ? p.snapshot : null
        return s && s.track && s.track.hash ? String(s.track.hash) : ""
    }
    readonly property string coverRaw: {
        const c = root.field("cover")
        if (c.length > 0) return String(c)
        const p = root.livePlayer
        return p && p.coverUrl ? String(p.coverUrl) : ""
    }
    readonly property string coverSource: root.hmHdCover(root.coverRaw, 1000)

    signal closed

    ImageCapture { id: capture }

    // 弹窗自己的上下文里 toast 会画在弹窗底部，弹窗一关就跟着消失。
    // 所以把提示写进插件共享的 ui.state（shareNotice），由播放页的 PlayerSkin 接住后
    // 在主窗口弹正式提示；setState 不可用时退回本上下文 toast。
    function notify(kind, message) {
        let ok = false
        try {
            if (root.plugin && root.plugin.ui && typeof root.plugin.ui.setState === "function") {
                ok = root.plugin.ui.setState({ "shareNotice": { "seq": Date.now(), "kind": kind, "text": message } }) !== false
            }
        } catch (error) { ok = false }
        if (ok) return
        try {
            if (root.plugin && root.plugin.toast) {
                if (kind === "warn") root.plugin.toast.warning(message)
                else root.plugin.toast.success(message)
            }
        } catch (error) {}
    }
    function toastOk(message) { root.notify("ok", message) }
    function toastWarn(message) { root.notify("warn", message) }

    function shareText() {
        const rows = []
        if (root.songTitle.length > 0) rows.push(root.songTitle)
        if (root.songArtist.length > 0) rows.push(root.songArtist)
        if (root.songAlbum.length > 0) rows.push("专辑：" + root.songAlbum)
        rows.push("—— 来自 EchoMusicNext")
        return rows.join("\n")
    }

    function closeSelf() {
        try { root.dialog.close() } catch (error) {}
    }

    // 剪贴板写入是异步操作，必须等它落定（state 2）再给提示并关窗：
// 弹窗一关，挂在弹窗上下文里的操作会被一起取消，写在半路就没了。
    function copyText() {
        let op = null
        try { op = root.plugin && root.plugin.clipboard ? root.plugin.clipboard.write(root.shareText()) : null } catch (error) { op = null }
        if (!op) { root.toastWarn(qsTr("剪贴板暂不可用")); return }
        let settled = false
        const done = function () {
            if (settled) return
            let st = -1
            try { st = Number(op.state) } catch (error) { return }
            if (st === 2) {
                settled = true
                try { if (op.changed) op.changed.disconnect(done) } catch (error) {}
                try { if (op.completed) op.completed.disconnect(done) } catch (error) {}
                // 先关窗，提示交给主窗口弹（见 notify）。
                root.toastOk(qsTr("曲目信息已复制"))
                root.closeSelf()
            } else if (st >= 3) {
                settled = true
                try { if (op.changed) op.changed.disconnect(done) } catch (error) {}
                try { if (op.completed) op.completed.disconnect(done) } catch (error) {}
                try { root.toastWarn(op.errorMessage ? String(op.errorMessage) : qsTr("剪贴板暂不可用")) } catch (error) {}
            }
        }
        try { if (op.changed) op.changed.connect(done) } catch (error) {}
        try { if (op.completed) op.completed.connect(done) } catch (error) {}
        done()
    }

    // 复制链接：交给宿主生成（sharing.copy 明确绕过分享处理器，不会再弹回这张卡），
    // 复制出来的地址和宿主右侧工具列「分享」给出的完全一致。
    // 宿主的操作对象完成之后还会补一次 changed，那时窗口可能已经关了，所以只结算一次、先断信号。
    function copyLink() {
        const id = String(root.trackHash || "")
        if (id.length === 0) { root.toastWarn(qsTr("宿主暂未提供分享链接")); return }
        let op = null
        try {
            if (root.plugin && root.plugin.sharing && typeof root.plugin.sharing.copy === "function")
                op = root.plugin.sharing.copy({ "type": "song", "id": id }, root.songTitle)
        } catch (error) { op = null }
        if (!op) { root.toastWarn(qsTr("宿主暂未提供分享链接")); return }
        let settled = false
        const done = function () {
            if (settled) return
            let st = -1
            try { st = Number(op.state) } catch (error) { return }
            if (st === 2) {
                settled = true
                try { if (op.changed) op.changed.disconnect(done) } catch (error) {}
                try { if (op.completed) op.completed.disconnect(done) } catch (error) {}
                try { root.toastOk(qsTr("分享链接已复制")) } catch (error) {}
                try { root.closed() } catch (error) {}
                root.closeSelf()
            } else if (st >= 3) {
                settled = true
                try { root.toastWarn(op.errorMessage ? String(op.errorMessage) : qsTr("分享链接复制失败")) } catch (error) {}
            }
        }
        try { if (op.changed) op.changed.connect(done) } catch (error) {}
        try { if (op.completed) op.completed.connect(done) } catch (error) {}
        done()
    }

    // 先把卡片渲染成 2× PNG，再交给剪贴板；拿到租约才算成功，失败退回复制文字。
    // 导出时先切到「纯净卡面」（藏掉三个动作钮），等一帧重绘完再截。
    function copyImage() {
        if (root.busy) return
        if (!capture || typeof capture.encode !== "function") { root.copyText(); return }
        root.busy = true
        root.exporting = true
        encodeDelay.restart()
    }

    function encodeCard() {
        let lease = null
        try {
            lease = capture.encode(card, Math.round(card.width * 2), Math.round(card.height * 2), "png", 94)
        } catch (error) { lease = null }
        if (!lease) { root.finishImage(); root.copyText(); return }
        let settled = false
        const settle = function () {
            if (settled) return
            const status = String(lease.status || "").toLowerCase()
            if (lease.ready === true) {
                settled = true
                let op = null
                try { op = root.plugin && root.plugin.clipboard ? root.plugin.clipboard.writeImageCapture(lease) : null } catch (error) { op = null }
                let imageSettled = false
                const done = function () {
                    if (imageSettled) return
                    let st = -1
                    try { st = Number(op.state) } catch (error) { return }
                    if (st < 2) return
                    imageSettled = true
                    try { if (op.changed) op.changed.disconnect(done) } catch (error) {}
                    try { if (op.completed) op.completed.disconnect(done) } catch (error) {}
                    try {
                        if (st === 2) root.toastOk(qsTr("分享卡已复制到剪贴板"))
                        else root.toastWarn(op.errorMessage ? String(op.errorMessage) : qsTr("剪贴板暂不可用"))
                    } catch (error) {}
                    try { if (typeof lease.dispose === "function") lease.dispose() } catch (error) {}
                    root.finishImage()
                }
                if (op) {
                    try { if (op.changed) op.changed.connect(done) } catch (error) {}
                    try { if (op.completed) op.completed.connect(done) } catch (error) {}
                    done()
                } else {
                    root.toastWarn(qsTr("剪贴板暂不可用"))
                    root.finishImage()
                }
                return
            }
            if (status.indexOf("fail") >= 0 || status.indexOf("error") >= 0 || status.indexOf("cancel") >= 0) {
                settled = true
                root.toastWarn(lease.errorString ? String(lease.errorString) : qsTr("分享卡生成失败"))
                root.finishImage()
            }
        }
        try { if (lease.changed) lease.changed.connect(settle) } catch (error) {}
        settle()
    }

    function finishImage() {
        root.exporting = false
        root.busy = false
        root.closed()
        root.closeSelf()
    }


    Timer {
        id: encodeDelay
        interval: 70
        repeat: false
        onTriggered: root.encodeCard()
    }

    // 处理器在弹出前会把本轮分享的数据写进插件存储，这里读回来渲染。
    function loadPayload() {
        try {
            const op = root.plugin.io.readValue("share.panel")
            const take = function () {
                let value = op && op.result
                if (typeof value === "string" && value.length > 0) {
                    try { value = JSON.parse(value) } catch (error) { value = null }
                }
                if (value && typeof value === "object") root.payload = value
            }
            take()
            if (op && (op.state === 0 || op.state === 1) && op.completed) op.completed.connect(take)
        } catch (error) {}
    }

    Component.onCompleted: root.loadPayload()

    // 卡面：导出时高度收成 486（藏掉动作区），正常时铺满整个弹窗内容区。
    Rectangle {
        id: card
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.width
        height: root.exporting ? 486 : root.height
        // 弹窗本身已经是圆角深色玻璃底板：常态不再铺一层矩形底色（否则框里套方框），
        // 只有导出分享卡图片时才铺回纯色卡面。
        color: root.exporting ? (root.dark ? "#241f21" : "#ffffff") : "transparent"

        Rectangle {
            visible: root.exporting
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 140
            gradient: Gradient {
                GradientStop { position: 0; color: root.dark ? "#0dffffff" : "#08000000" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }

        Item {
            id: coverBox
            width: 304
            height: 304
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 26

            Image {
                id: coverImage
                anchors.fill: parent
                source: root.coverSource
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                sourceSize.width: 768
                sourceSize.height: 768
                visible: status === Image.Ready
                onStatusChanged: {
                    if (status === Image.Error && root.coverRaw.length > 0 && String(source) !== root.coverRaw) {
                        const fb = root.coverRaw
                        source = ""
                        source = fb
                    }
                }
                layer.enabled: visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                    autoPaddingEnabled: false
                    maskSource: coverMask
                }
            }
            Item {
                id: coverMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true
                Rectangle {
                    anchors.fill: parent
                    radius: 20
                    antialiasing: true
                    color: "white"
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: 20
                color: root.dark ? "#1effffff" : "#0d000000"
                visible: coverImage.status !== Image.Ready
                Label {
                    anchors.centerIn: parent
                    text: "♪"
                    color: root.dark ? "#80ffffff" : "#33000000"
                    font: root.hmFont(64, Theme.regularWeight)
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: 20
                color: "transparent"
                border.width: 1
                border.color: root.dark ? "#26ffffff" : "#12000000"
            }
        }

        Label {
            id: songLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 34
            anchors.rightMargin: 34
            anchors.top: coverBox.bottom
            anchors.topMargin: 18
            text: root.songTitle
            color: root.fg
            elide: Text.ElideRight
            font: root.hmFont(19, Theme.semiboldWeight)
        }

        Label {
            id: artistLabel
            anchors.left: songLabel.left
            anchors.right: songLabel.right
            anchors.top: songLabel.bottom
            anchors.topMargin: 6
            text: root.songArtist
            color: root.sub
            elide: Text.ElideRight
            font: root.hmFont(13, Theme.regularWeight)
        }

        Label {
            id: albumLabel
            anchors.left: songLabel.left
            anchors.right: songLabel.right
            anchors.top: artistLabel.bottom
            anchors.topMargin: 4
            text: root.songAlbum.length > 0 ? qsTr("专辑 · ") + root.songAlbum : ""
            visible: text.length > 0
            color: root.faint
            elide: Text.ElideRight
            font: root.hmFont(11, Theme.regularWeight)
        }

        Rectangle {
            id: hairline
            anchors.left: songLabel.left
            anchors.right: songLabel.right
            anchors.top: albumLabel.visible ? albumLabel.bottom : artistLabel.bottom
            anchors.topMargin: 18
            height: 1
            color: root.dark ? "#1affffff" : "#0f000000"
        }

        Item {
            id: brandRow
            anchors.left: songLabel.left
            anchors.right: songLabel.right
            anchors.top: hairline.bottom
            anchors.topMargin: 15
            height: 18

            Rectangle {
                id: brandDot
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: root.accentRed
            }
            Label {
                anchors.left: brandDot.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "EchoMusicNext"
                color: root.fg
                font: root.hmFont(12, Theme.semiboldWeight)
            }
            Label {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("华为音乐主题")
                color: root.faint
                font: root.hmFont(11, Theme.regularWeight)
            }
        }

        Column {
            id: actionRow
            visible: !root.exporting
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: brandRow.bottom
            anchors.topMargin: 18
            spacing: 10

            Row {
                spacing: 10
                anchors.horizontalCenter: parent.horizontalCenter

                // 主按钮：链接由宿主生成，贴出去别人点得到。
                Rectangle {
                    id: linkButton
                    width: 150
                    height: 40
                    radius: 20
                    color: linkHover.containsMouse ? "#f65b50" : root.accentRed
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("复制链接")
                        color: "#ffffff"
                        font: root.hmFont(13, Theme.semiboldWeight)
                    }
                    MouseArea {
                        id: linkHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyLink()
                    }
                }

                Rectangle {
                    id: textButton
                    width: 150
                    height: 40
                    radius: 20
                    color: textHover.containsMouse ? (root.dark ? "#24ffffff" : "#14000000") : (root.dark ? "#14ffffff" : "#0a000000")
                    border.width: 1
                    border.color: root.dark ? "#26ffffff" : "#12000000"
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Label {
                        anchors.centerIn: parent
                        text: qsTr("复制文字")
                        color: root.fg
                        font: root.hmFont(13, Theme.mediumWeight)
                    }
                    MouseArea {
                        id: textHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyText()
                    }
                }
            }

            Rectangle {
                id: imageButton
                anchors.horizontalCenter: parent.horizontalCenter
                width: 310
                height: 40
                radius: 20
                color: imageHover.containsMouse ? (root.dark ? "#24ffffff" : "#14000000") : (root.dark ? "#14ffffff" : "#0a000000")
                border.width: 1
                border.color: root.dark ? "#26ffffff" : "#12000000"
                Behavior on color { ColorAnimation { duration: 140 } }
                Label {
                    anchors.centerIn: parent
                    text: root.busy ? qsTr("生成中…") : qsTr("复制分享卡")
                    color: root.fg
                    font: root.hmFont(13, Theme.mediumWeight)
                }
                MouseArea {
                    id: imageHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyImage()
                }
            }
        }
    }
}