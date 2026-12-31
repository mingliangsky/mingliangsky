import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Theme

// 1.2.4 · 宿主原生风格下拉行：左侧纯文字标题（可带说明），右侧与宿主「主题设置 / EchoSelect」同款
// 36px 高、6px 圆角填充式下拉框；点击展开与下拉框等宽的选项浮层。
// 浮层、选项行高、选中染色、字重和箭头旋转全部对齐宿主 EchoSelect / EchoSelectOption。
// 窄面板（播放页换肤抽屉）自动改为上下排，功能与读写信号不变。
Item {
    id: ccr
    required property var host
    property string settingKey: ""
    objectName: settingKey.length > 0 ? "setting-" + settingKey : ""
    // 保留 icon 属性兼容既有调用，宿主原生风格不渲染行首图标。
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property var options: []
    property string value: ""
    // 自定义组合（如手动微调后不再命中任何内置预设）时 value 为空串，必须显示占位文案，避免下拉框整格空白。
    property string emptyLabel: qsTr("自定义")
    signal pick(string next)
    width: parent ? parent.width : 0
    // 窄面板（播放页皮肤设置抽屉）自动改为「标题/说明在上、下拉框在下」，避免标题被下拉框挤到只剩一个字。
    readonly property bool narrow: width > 0 && width < 360
    readonly property bool stacked: ccr.narrow
    readonly property real selectWidth: ccr.stacked ? width : Math.min(212, Math.max(142, width * 0.34))
    readonly property int matchedIndex: {
        for (let i = 0; i < ccr.options.length; i++) {
            if (String(ccr.options[i].value) === String(ccr.value))
                return i
        }
        return -1
    }
    readonly property bool hasSelection: ccr.matchedIndex >= 0
    readonly property int currentIndex: ccr.hasSelection ? ccr.matchedIndex : 0
    readonly property string currentLabel: {
        if (ccr.hasSelection)
            return String(ccr.options[ccr.matchedIndex].label || "")
        return ccr.value.length > 0 ? ccr.value : ccr.emptyLabel
    }
    property int menuIndex: -1
    // 宿主 ThemeColors.mutedSurface / hover / neutralPressed：用 tone 5% / 10% / 14% 墨色叠在宿主底板上，
    // 不再写死 #ececee / #2c2c2f，深浅色和自定义毛玻璃底色下都能与宿主原生控件一致。
    function toneWash(alpha) {
        return ccr.host && ccr.host.dark ? Qt.rgba(1, 1, 1, alpha) : Qt.rgba(0, 0, 0, alpha)
    }
    function accentWash(alpha) {
        return Qt.rgba(ccr.host.accentRed.r, ccr.host.accentRed.g, ccr.host.accentRed.b, alpha)
    }
    function openMenu() {
        if (!ccr.enabled || ccr.options.length === 0) return
        ccr.menuIndex = ccr.hasSelection ? ccr.currentIndex : -1
        menu.open()
    }
    function chooseAt(i) {
        if (i < 0 || i >= ccr.options.length) return
        menu.close()
        ccr.pick(String(ccr.options[i].value))
    }
    height: ccr.stacked
            ? (7 + crTitle.implicitHeight + (ccr.subtitle.length > 0 ? 2 + crSub.implicitHeight : 0) + 8 + 36 + 8)
            : (ccr.subtitle.length > 0 ? 60 : 48)
    opacity: ccr.enabled ? 1 : 0.42
    activeFocusOnTab: ccr.enabled
    Accessible.role: Accessible.ComboBox
    Accessible.name: ccr.title
    Accessible.description: ccr.subtitle.length > 0 ? (ccr.subtitle + qsTr("，当前：") + ccr.currentLabel) : (qsTr("当前：") + ccr.currentLabel)
    Accessible.onPressAction: ccr.openMenu()
    Keys.onPressed: function (event) {
        if (!ccr.enabled) return
        if (menu.opened) {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                event.accepted = true
                const nDown = Math.max(1, ccr.options.length)
                ccr.menuIndex = ccr.menuIndex < 0 ? 0 : (ccr.menuIndex + 1) % nDown
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                event.accepted = true
                const nUp = Math.max(1, ccr.options.length)
                ccr.menuIndex = ccr.menuIndex < 0 ? nUp - 1 : (ccr.menuIndex - 1 + nUp) % nUp
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                event.accepted = true
                ccr.chooseAt(ccr.menuIndex)
            } else if (event.key === Qt.Key_Escape) {
                event.accepted = true
                menu.close()
            }
            return
        }
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
            event.accepted = true
            if (ccr.options.length > 0) {
                const n = ccr.options.length
                const idx = ccr.hasSelection ? (ccr.currentIndex + 1) % n : 0
                ccr.pick(String(ccr.options[idx].value))
            }
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
            event.accepted = true
            if (ccr.options.length > 0) {
                const n = ccr.options.length
                const idx = ccr.hasSelection ? (ccr.currentIndex - 1 + n) % n : n - 1
                ccr.pick(String(ccr.options[idx].value))
            }
        } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true
            ccr.openMenu()
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        radius: 8
        color: Qt.rgba(host.accentRed.r, host.accentRed.g, host.accentRed.b, host.dark ? 0.14 : 0.09)
        border.width: 1.5
        border.color: host.accentRed
        visible: host.highlightKey.length > 0 && host.highlightKey === ccr.settingKey
        Accessible.ignored: true
    }
    MouseArea {
        anchors.fill: parent
        enabled: ccr.enabled
        cursorShape: Qt.PointingHandCursor
        onPressed: ccr.forceActiveFocus()
        onClicked: {
            if (menu.opened) menu.close()
            else ccr.openMenu()
        }
    }
    Label {
        id: crTitle
        anchors.left: parent.left
        anchors.right: ccr.stacked ? parent.right : selectBox.left
        anchors.rightMargin: ccr.stacked ? 0 : 14
        anchors.verticalCenter: (!ccr.stacked && ccr.subtitle.length === 0) ? parent.verticalCenter : undefined
        anchors.top: (ccr.stacked || ccr.subtitle.length > 0) ? parent.top : undefined
        anchors.topMargin: ccr.stacked ? 7 : 10
        text: ccr.title
        color: host.fg
        elide: Text.ElideRight
        font: host.hmFont(15, Theme.semiboldWeight)
    }
    Label {
        id: crSub
        visible: ccr.subtitle.length > 0
        anchors.left: parent.left
        anchors.right: ccr.stacked ? parent.right : selectBox.left
        anchors.rightMargin: ccr.stacked ? 0 : 14
        anchors.top: crTitle.bottom
        anchors.topMargin: 2
        text: ccr.subtitle
        color: host.sub
        wrapMode: Text.Wrap
        maximumLineCount: ccr.stacked ? 2 : 2
        elide: Text.ElideRight
        lineHeight: 1.15
        font: host.hmFont(11, Theme.regularWeight)
    }
    Rectangle {
        id: selectBox
        x: ccr.stacked ? 0 : parent.width - width
        y: ccr.stacked ? (crSub.visible ? crSub.y + crSub.height + 8 : crTitle.y + crTitle.height + 8) : (parent.height - height) / 2
        width: ccr.selectWidth
        height: 36
        radius: Theme.controlRadius
        // 对齐宿主 EchoSelect：静息 mutedSurface(5%)、悬停 hover(10%)、按压 neutralPressed(14%)、展开 accent(12%)。
        color: menu.opened
               ? ccr.accentWash(0.12)
               : selectHover.pressed ? ccr.toneWash(0.14)
               : selectHover.containsMouse ? ccr.toneWash(0.10)
               : ccr.toneWash(0.05)
        border.width: 0
        border.color: host.accentRed
        Behavior on color { enabled: host.motionAllowed; ColorAnimation { duration: host.uiMotion.fast } }
        Label {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: chevron.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: ccr.currentLabel
            color: menu.opened ? host.accentText : host.fg
            elide: Text.ElideRight
            font: host.hmFont(13, Theme.mediumWeight)
        }
        Canvas {
            id: chevron
            width: 14
            height: 14
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            rotation: menu.opened ? 180 : 0
            property color strokeColor: menu.opened ? host.accentRed : host.sub
            onStrokeColorChanged: requestPaint()
            Behavior on rotation {
                enabled: host.motionAllowed
                NumberAnimation { duration: host.uiMotion.fast }
            }
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = strokeColor
                ctx.lineWidth = 1.6
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(3.5, 5.5)
                ctx.lineTo(7, 9)
                ctx.lineTo(10.5, 5.5)
                ctx.stroke()
            }
            Accessible.ignored: true
        }
        MouseArea {
            id: selectHover
            anchors.fill: parent
            enabled: ccr.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: ccr.forceActiveFocus()
            onClicked: {
                if (menu.opened) menu.close()
                else ccr.openMenu()
            }
        }
    }
    Popup {
        id: menu
        parent: ccr
        x: ccr.stacked ? 0 : ccr.width - width
        y: selectBox.y + selectBox.height + 6
        width: selectBox.width
        padding: 6
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        // 宿主原生下拉浮层同款：10px 圆角、实色 elevated 底 + surfaceOutline 细描边，避免底层按钮/文字透出来。
        background: Rectangle {
            radius: Theme.popoverRadius
            color: host.dark ? "#262629" : "#ffffff"
            border.width: 1
            border.color: host.dark ? "#1affffff" : "#1a000000"
        }
        contentItem: Column {
            width: menu.availableWidth
            spacing: 2
            Repeater {
                model: ccr.options
                delegate: Rectangle {
                    id: optRow
                    required property var modelData
                    required property int index
                    readonly property bool selected: optRow.index === ccr.matchedIndex
                    readonly property bool active: index === ccr.menuIndex
                    width: parent ? parent.width : 0
                    height: 36
                    radius: Theme.controlRadius
                    // 对齐宿主 EchoSelectOption：选中项用 12% 强调色底（悬停 18%、按压 22%），未选中用中性悬停层。
                    color: optRow.selected
                           ? ccr.accentWash(optRow.active ? 0.22 : optHover.containsMouse ? 0.18 : 0.12)
                           : optRow.active ? ccr.toneWash(host.dark ? 0.16 : 0.14)
                           : optHover.containsMouse ? ccr.toneWash(host.dark ? 0.10 : 0.08)
                           : "transparent"
                    Label {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: optCheck.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: String(optRow.modelData.label || "")
                        color: optRow.selected ? host.accentText : host.fg
                        elide: Text.ElideRight
                        font: host.hmFont(13, Theme.semiboldWeight)
                    }
                    Label {
                        id: optCheck
                        visible: optRow.selected
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✓"
                        color: host.accentRed
                        font: host.hmFont(12, Theme.semiboldWeight)
                    }
                    MouseArea {
                        id: optHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: ccr.menuIndex = optRow.index
                        onClicked: ccr.chooseAt(optRow.index)
                    }
                }
            }
        }
        onOpened: ccr.menuIndex = ccr.hasSelection ? ccr.currentIndex : -1
    }
}