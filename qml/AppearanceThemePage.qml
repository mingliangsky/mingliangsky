pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Controls
import EchoMusic.Theme
import EchoMusic.PluginSdk
import "HmOp.js" as HmOp
// 华为外观中心 · 页 0 主题氛围（独立页组件，hostRoot 引用由 hostRoot 注入）
            Column {
                id: col0
    property var hostRoot: null
    property var uiStyle: null
    property var uiMotion: null
                visible: hostRoot.tab === 0
                width: parent ? parent.width : 0
                y: 0
                spacing: 12
                Label {
                    text: qsTr("整套主题预设")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "designPreset"
                        icon: "icon-glow"
                        title: qsTr("一键套用预设")
                        subtitle: qsTr("主题氛围与播放页视觉联动应用，之后仍可逐项微调")
                        options: [
                            { value: "huawei", label: qsTr("华为默认") },
                            { value: "minimal", label: qsTr("通透极简") },
                            { value: "saver", label: qsTr("省电低调") }
                        ]
                        value: hostRoot.designPreset
                        emptyLabel: qsTr("自定义")
                        onPick: function (next) { hostRoot.applyDesignPreset(next) }
                    }
                }
                Item {
                    width: parent.width
                    height: 30
                    Label {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("我的预设")
                        color: hostRoot.sub
                        font: hostRoot.hmFont(12, Theme.mediumWeight)
                    }
                    EchoSoftButton {
                        id: presetListToggle
                        visible: hostRoot.customPresets.length > 0
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        size: EchoControlSize.Small
                        colors: Theme.floating
                        text: (hostRoot.customPresets.length === 1 ? qsTr("已保存 1 个预设") : qsTr("已保存 %1 个预设").arg(hostRoot.customPresets.length)) + (hostRoot.presetListOpen ? qsTr("  ▴") : qsTr("  ▾"))
                        Accessible.name: hostRoot.presetListOpen ? qsTr("收起已保存的预设") : qsTr("展开已保存的预设")
                        onClicked: hostRoot.presetListOpen = !hostRoot.presetListOpen
                    }
                }
                CenterCard {
                    host: hostRoot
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
                                   ? (hostRoot.dark ? "#1affffff" : "#12000000")
                                   : (hostRoot.dark ? "#0dffffff" : "#0d000000")
                            border.width: presetNameInput.activeFocus ? 1.5 : 0
                            border.color: hostRoot.accentRed
                            Label {
                                visible: hostRoot.presetName.length === 0
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: hostRoot.presetRenameId.length > 0 ? qsTr("输入新的预设名称，点右侧保存改名") : qsTr("给当前组合起个名字（可选）")
                                color: hostRoot.sub
                                elide: Text.ElideRight
                                font: hostRoot.hmFont(12, Theme.regularWeight)
                            }
                            TextInput {
                                id: presetNameInput
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                maximumLength: 24
                                text: hostRoot.presetName
                                color: hostRoot.fg
                                selectionColor: hostRoot.accentRed
                                selectedTextColor: "#ffffff"
                                selectByMouse: true
                                clip: true
                                font: hostRoot.hmFont(13, Theme.mediumWeight)
                                activeFocusOnTab: true
                                Accessible.role: Accessible.EditableText
                                Accessible.name: qsTr("预设名称")
                                onTextChanged: if (hostRoot.presetName !== text) hostRoot.presetName = text
                                Keys.onReturnPressed: hostRoot.saveCurrentPreset()
                                Keys.onEnterPressed: hostRoot.saveCurrentPreset()
                                Keys.onEscapePressed: {
                                    if (hostRoot.presetRenameId.length > 0) {
                                        hostRoot.presetRenameId = ""
                                        hostRoot.presetName = ""
                                        hostRoot.presetMessage = ""
                                    }
                                }
                            }
                        }
                        EchoButton {
                            id: savePresetBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            colors: Theme.floating
                            text: hostRoot.presetBusy ? qsTr("保存中…") : (hostRoot.presetRenameId.length > 0 ? qsTr("保存改名") : qsTr("保存当前"))
                            enabled: !hostRoot.presetBusy && !hostRoot.applyingPreset
                            Accessible.name: hostRoot.presetRenameId.length > 0 ? qsTr("保存修改后的预设名称") : qsTr("保存当前设为预设")
                            onClicked: hostRoot.saveCurrentPreset()
                        }
                    }
                    Label {
                        visible: hostRoot.presetMessage.length > 0
                        width: parent.width
                        text: hostRoot.presetMessage
                        color: hostRoot.accentText
                        wrapMode: Text.Wrap
                        font: hostRoot.hmFont(11, Theme.mediumWeight)
                    }
                    Label {
                        visible: hostRoot.customPresets.length === 0
                        width: parent.width
                        text: qsTr("还没有自定义预设。调好当前主题、播放页与性能后，点右侧「保存当前」。")
                        color: hostRoot.sub
                        wrapMode: Text.Wrap
                        font: hostRoot.hmFont(12, Theme.regularWeight)
                    }
                    Column {
                        id: presetListBlock
                        visible: hostRoot.presetListOpen && hostRoot.customPresets.length > 0
                        width: parent.width
                        spacing: 0
                        Repeater {
                            model: hostRoot.customPresets
                        delegate: Rectangle {
                            id: presetRow
                            required property var modelData
                            required property int index
                            readonly property bool active: String(modelData.id || "") === hostRoot.activeCustomPreset
                            readonly property bool confirmingDelete: String(modelData.id || "") === hostRoot.presetDeleteId
                            readonly property bool confirmingOverwrite: String(modelData.id || "") === hostRoot.presetOverwriteId
                            readonly property bool renaming: String(modelData.id || "") === hostRoot.presetRenameId
                            property int menuIndex: 0
                            function menuLabel(i) {
                                if (i === 0)
                                    return presetRow.renaming ? qsTr("取消改名") : qsTr("改名")
                                if (i === 1)
                                    return qsTr("复制一份")
                                if (i === 2)
                                    return presetRow.confirmingOverwrite ? qsTr("确认覆盖") : qsTr("覆盖当前设置")
                                if (i === 3)
                                    return presetRow.confirmingDelete ? qsTr("确认删除") : qsTr("删除预设")
                                return qsTr("导出文本码")
                            }
                            function menuTextColor(i) {
                                if (i === 3)
                                    return hostRoot.accentRed
                                if (i === 2 && presetRow.confirmingOverwrite)
                                    return hostRoot.accentRed
                                return hostRoot.fg
                            }
                            function openPresetMenu() {
                                if (hostRoot.presetBusy || hostRoot.applyingPreset)
                                    return
                                presetRow.menuIndex = 0
                                presetMenu.open()
                            }
                            function runMenuAction(i) {
                                if (hostRoot.presetBusy)
                                    return
                                if (i === 0) {
                                    presetMenu.close()
                                    hostRoot.startRenamePreset(presetRow.modelData)
                                    return
                                }
                                if (i === 1) {
                                    presetMenu.close()
                                    hostRoot.duplicateCustomPreset(presetRow.modelData)
                                    return
                                }
                                if (i === 2) {
                                    if (hostRoot.applyingPreset)
                                        return
                                    const wasConfirm = presetRow.confirmingOverwrite
                                    hostRoot.overwriteCustomPreset(presetRow.modelData)
                                    if (wasConfirm)
                                        presetMenu.close()
                                    return
                                }
                                if (i === 4) {
                                    presetMenu.close()
                                    hostRoot.exportPresetToCode(presetRow.modelData)
                                    return
                                }
                                const wasDelete = presetRow.confirmingDelete
                                hostRoot.deleteCustomPreset(String(presetRow.modelData.id || ""))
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
                                color: hostRoot.accentRed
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
                                    color: hostRoot.fg
                                    elide: Text.ElideRight
                                    font: hostRoot.hmFont(13, Theme.mediumWeight)
                                }
                                Rectangle {
                                    id: currentBadge
                                    visible: presetRow.active
                                    width: 34
                                    height: 18
                                    radius: 9
                                    color: Qt.rgba(hostRoot.accentRed.r, hostRoot.accentRed.g, hostRoot.accentRed.b, 0.10)
                                    border.width: 1
                                    border.color: Qt.rgba(hostRoot.accentRed.r, hostRoot.accentRed.g, hostRoot.accentRed.b, 0.42)
                                    Label {
                                        anchors.centerIn: parent
                                        text: qsTr("当前")
                                        color: hostRoot.accentText
                                        font: hostRoot.hmFont(9, Theme.mediumWeight)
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
                                    enabled: !presetRow.active && !hostRoot.presetBusy && !hostRoot.applyingPreset
                                    Accessible.name: qsTr("应用预设") + " " + String(presetRow.modelData.name || "")
                                    onClicked: hostRoot.applyCustomPreset(presetRow.modelData)
                                }
                                EchoSoftButton {
                                    id: presetMoreBtn
                                    size: EchoControlSize.Compact
                                    colors: Theme.floating
                                    text: "⋯"
                                    leftPadding: 8
                                    rightPadding: 8
                                    implicitWidth: 32
                                    enabled: !hostRoot.presetBusy && !hostRoot.applyingPreset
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
                                            presetRow.menuIndex = (presetRow.menuIndex + 1) % 5
                                        } else if (event.key === Qt.Key_Up) {
                                            event.accepted = true
                                            presetRow.menuIndex = (presetRow.menuIndex + 4) % 5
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
                                visible: presetRow.index < hostRoot.customPresets.length - 1
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 12
                                anchors.bottom: parent.bottom
                                height: 1
                                color: hostRoot.dark ? "#12ffffff" : "#0e000000"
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
                                    color: hostRoot.dark ? "#262629" : "#ffffff"
                                    border.width: 1
                                    border.color: hostRoot.dark ? "#2bffffff" : "#1a000000"
                                }
                                contentItem: Column {
                                    width: presetMenu.availableWidth
                                    spacing: 2
                                    Repeater {
                                        model: [0, 1, 2, 3, 4]
                                        delegate: Rectangle {
                                            id: presetMenuOpt
                                            required property int modelData
                                            required property int index
                                            readonly property bool current: presetRow.menuIndex === index
                                            width: parent ? parent.width : 0
                                            height: 34
                                            radius: 7
                                            color: presetMenuOpt.current
                                                   ? (hostRoot.dark ? "#28ffffff" : "#12000000")
                                                   : (presetMenuOptHover.containsMouse ? (hostRoot.dark ? "#12ffffff" : "#08000000") : "transparent")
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
                                                font: hostRoot.hmFont(12, presetMenuOpt.modelData === 2 && presetRow.confirmingOverwrite || presetMenuOpt.modelData === 3 && presetRow.confirmingDelete ? Theme.semiboldWeight : Theme.regularWeight)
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
                                    if (hostRoot.presetDeleteId === pid)
                                        hostRoot.presetDeleteId = ""
                                    if (hostRoot.presetOverwriteId === pid)
                                        hostRoot.presetOverwriteId = ""
                                }
                            }
                        }
                        }
                    }
                }
                CenterCard {
                    id: presetCodeCard
                    host: hostRoot
                    settingKey: "presetCode"
                    spacing: 8
                    // 批次 2（实验版 D）：预设文本码导出 / 导入（默认折叠，不挤占视线）。
                    Item {
                        width: parent.width
                        height: 38
                        implicitHeight: 38
                        Column {
                            anchors.left: parent.left
                            anchors.right: presetCodeToggle.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Label {
                                text: qsTr("预设文本码")
                                color: hostRoot.fg
                                font: hostRoot.hmFont(13, Theme.mediumWeight)
                            }
                            Label {
                                width: parent.width
                                text: qsTr("编码分享预设，或粘贴文本码导入（不新增权限）")
                                color: hostRoot.sub
                                elide: Text.ElideRight
                                font: hostRoot.hmFont(11, Theme.regularWeight)
                            }
                        }
                        EchoSoftButton {
                            id: presetCodeToggle
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            size: EchoControlSize.Small
                            colors: Theme.floating
                            text: hostRoot.presetCodeOpen ? qsTr("收起") : qsTr("展开")
                            Accessible.name: hostRoot.presetCodeOpen ? qsTr("收起预设文本码面板") : qsTr("展开预设文本码面板")
                            onClicked: hostRoot.presetCodeOpen = !hostRoot.presetCodeOpen
                        }
                    }
                    Column {
                        visible: hostRoot.presetCodeOpen
                        width: parent.width
                        spacing: 8
                        Item {
                            width: parent.width
                            height: 36
                            implicitHeight: 36
                            Label {
                                anchors.left: parent.left
                                anchors.right: exportCurrentBtn.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: hostRoot.presetExportLabel.length > 0 ? hostRoot.presetExportLabel : qsTr("点预设右侧 ⋯ 可导出单个预设，或直接导出当前组合")
                                color: hostRoot.sub
                                elide: Text.ElideRight
                                font: hostRoot.hmFont(11, Theme.regularWeight)
                            }
                            EchoSoftButton {
                                id: exportCurrentBtn
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                colors: Theme.floating
                                text: qsTr("导出当前组合")
                                enabled: !hostRoot.presetBusy && !hostRoot.applyingPreset
                                Accessible.name: qsTr("把当前组合导出为文本码")
                                onClicked: hostRoot.exportCurrentToCode()
                            }
                        }
                        Item {
                            visible: hostRoot.presetExportCode.length > 0
                            width: parent.width
                            height: visible ? 36 : 0
                            implicitHeight: visible ? 36 : 0
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: copyCodeBtn.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                height: 36
                                radius: 6
                                color: exportCodeInput.activeFocus ? (hostRoot.dark ? "#1affffff" : "#12000000") : (hostRoot.dark ? "#0dffffff" : "#0d000000")
                                border.width: exportCodeInput.activeFocus ? 1.5 : 0
                                border.color: hostRoot.accentRed
                                TextInput {
                                    id: exportCodeInput
                                    objectName: "presetExportCodeInput"
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    readOnly: true
                                    text: hostRoot.presetExportCode
                                    color: hostRoot.fg
                                    selectionColor: hostRoot.accentRed
                                    selectedTextColor: "#ffffff"
                                    selectByMouse: true
                                    clip: true
                                    font: hostRoot.hmFont(12, Theme.regularWeight)
                                    Accessible.role: Accessible.EditableText
                                    Accessible.name: qsTr("导出的预设文本码")
                                }
                            }
                            EchoSoftButton {
                                id: copyCodeBtn
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                colors: Theme.floating
                                text: qsTr("全选复制")
                                Accessible.name: qsTr("全选并复制导出的文本码")
                                onClicked: {
                                    exportCodeInput.forceActiveFocus()
                                    exportCodeInput.selectAll()
                                    exportCodeInput.copy()
                                    hostRoot.presetCodeMessage = qsTr("已复制到剪贴板，可直接粘贴分享。")
                                }
                            }
                        }
                        Item {
                            width: parent.width
                            height: 36
                            implicitHeight: 36
                            Rectangle {
                                id: importCodeBox
                                anchors.left: parent.left
                                anchors.right: importCodeBtn.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                height: 36
                                radius: 6
                                color: importCodeInput.activeFocus ? (hostRoot.dark ? "#1affffff" : "#12000000") : (hostRoot.dark ? "#0dffffff" : "#0d000000")
                                border.width: importCodeInput.activeFocus ? 1.5 : 0
                                border.color: hostRoot.accentRed
                                Label {
                                    visible: hostRoot.presetImportText.length === 0
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("粘贴 HM1. 开头的预设文本码")
                                    color: hostRoot.sub
                                    elide: Text.ElideRight
                                    font: hostRoot.hmFont(12, Theme.regularWeight)
                                }
                                TextInput {
                                    id: importCodeInput
                                    objectName: "presetImportCodeInput"
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: hostRoot.presetImportText
                                    color: hostRoot.fg
                                    selectionColor: hostRoot.accentRed
                                    selectedTextColor: "#ffffff"
                                    selectByMouse: true
                                    clip: true
                                    font: hostRoot.hmFont(12, Theme.regularWeight)
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.EditableText
                                    Accessible.name: qsTr("待导入的预设文本码")
                                    onTextChanged: {
                                        if (hostRoot.presetImportText !== text) hostRoot.presetImportText = text
                                        if (hostRoot.presetPendingImport !== null) hostRoot.cancelImportPreview()
                                    }
                                    Keys.onReturnPressed: hostRoot.importPresetFromCode(text)
                                    Keys.onEnterPressed: hostRoot.importPresetFromCode(text)
                                }
                            }
                            EchoButton {
                                id: importCodeBtn
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                colors: Theme.floating
                                text: hostRoot.presetBusy ? qsTr("导入中…") : (hostRoot.presetPendingImport !== null ? qsTr("重新预览") : qsTr("导入"))
                                enabled: !hostRoot.presetBusy && !hostRoot.applyingPreset && hostRoot.presetImportText.trim().length > 0
                                Accessible.name: hostRoot.presetPendingImport !== null ? qsTr("重新解析文本码并刷新导入预览") : qsTr("解析文本码并查看导入预览")
                                onClicked: hostRoot.importPresetFromCode(hostRoot.presetImportText)
                            }
                        }
                        // 1.2.5 · S5 / A3 导入预览：先展示会新增的预设名与相对当前设置会改动的项，确认后才写入。
                        Rectangle {
                            visible: hostRoot.presetPendingImport !== null
                            width: parent.width
                            height: visible ? previewCol.implicitHeight + 20 : 0
                            implicitHeight: visible ? previewCol.implicitHeight + 20 : 0
                            radius: 6
                            color: hostRoot.dark ? "#14ff7a66" : "#12c2341e"
                            border.width: 1
                            border.color: hostRoot.dark ? "#40ff7a66" : "#33c2341e"
                            Column {
                                id: previewCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 8
                                Label {
                                    objectName: "presetImportPreviewText"
                                    width: parent.width
                                    text: hostRoot.presetPendingPreview
                                    color: hostRoot.fg
                                    wrapMode: Text.Wrap
                                    font: hostRoot.hmFont(11, Theme.mediumWeight)
                                }
                                Item {
                                    width: parent.width
                                    height: 32
                                    implicitHeight: 32
                                    Label {
                                        anchors.left: parent.left
                                        anchors.right: previewConfirmBtn.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: qsTr("确认后写入预设列表；可随时用下方回滚快照撤销本次导入。")
                                        color: hostRoot.sub
                                        elide: Text.ElideRight
                                        font: hostRoot.hmFont(11, Theme.regularWeight)
                                    }
                                    EchoSoftButton {
                                        id: previewCancelBtn
                                        anchors.right: previewConfirmBtn.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        size: EchoControlSize.Small
                                        colors: Theme.floating
                                        text: qsTr("取消")
                                        Accessible.name: qsTr("取消本次预设导入")
                                        onClicked: hostRoot.cancelImportPreview()
                                    }
                                    EchoButton {
                                        id: previewConfirmBtn
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        colors: Theme.floating
                                        text: qsTr("确认导入")
                                        enabled: !hostRoot.presetBusy && !hostRoot.applyingPreset
                                        Accessible.name: qsTr("按预览确认导入预设")
                                        onClicked: hostRoot.confirmImportPresetCode()
                                    }
                                }
                            }
                        }
                        // 1.2.5 · S5 / A3 回滚快照：成功导入后保留导入前的预设列表，一键还原（再次导入或回滚后释放）。
                        Item {
                            visible: hostRoot.presetImportRollback !== null
                            width: parent.width
                            height: visible ? 32 : 0
                            implicitHeight: visible ? 32 : 0
                            Label {
                                anchors.left: parent.left
                                anchors.right: rollbackImportBtn.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: hostRoot.presetRollbackLabel.length > 0 ? hostRoot.presetRollbackLabel : qsTr("本次导入可回滚")
                                color: hostRoot.accentText
                                elide: Text.ElideRight
                                font: hostRoot.hmFont(11, Theme.mediumWeight)
                            }
                            EchoSoftButton {
                                id: rollbackImportBtn
                                objectName: "presetImportRollbackBtn"
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                size: EchoControlSize.Small
                                colors: Theme.floating
                                text: qsTr("回滚本次导入")
                                enabled: !hostRoot.presetBusy && !hostRoot.applyingPreset
                                Accessible.name: qsTr("把预设列表回滚到本次导入之前")
                                onClicked: hostRoot.rollbackPresetImport()
                            }
                        }
                        Label {
                            visible: hostRoot.presetCodeMessage.length > 0
                            width: parent.width
                            text: hostRoot.presetCodeMessage
                            color: hostRoot.accentText
                            wrapMode: Text.Wrap
                            font: hostRoot.hmFont(11, Theme.mediumWeight)
                        }
                        Label {
                            width: parent.width
                            text: qsTr("导入先显示预览，确认后才写入；自动避开重名，最多 6 个。")
                            color: hostRoot.sub
                            wrapMode: Text.Wrap
                            font: hostRoot.hmFont(11, Theme.regularWeight)
                        }
                    }
                }
                Label {
                    visible: !hostRoot.hostStandardTheme
                    text: qsTr("外观模式与遮罩 · 随主题保存")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    visible: !hostRoot.hostStandardTheme
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "colorMode"
                        icon: "icon-sun"
                        title: qsTr("深浅色模式")
                        subtitle: qsTr("默认跟随软件设置，也可选主题默认或强制浅 / 深色")
                        options: [
                            { value: "inherit", label: qsTr("跟随设置") },
                            { value: "default", label: qsTr("主题默认") },
                            { value: "system", label: qsTr("跟随系统") },
                            { value: "light", label: qsTr("浅色") },
                            { value: "dark", label: qsTr("深色") }
                        ]
                        value: String(hostRoot.tv("colorMode", "inherit"))
                        onPick: function (next) { hostRoot.patch("theme", { colorMode: next }) }
                    }
                    HmSlider {
                        objectName: "setting-backgroundShade"
                        highlighted: hostRoot.highlightKey === "backgroundShade"
                        icon: "icon-opacity"
                        title: qsTr("背景遮罩")
                        value: Math.round(Number(hostRoot.tv("backgroundShade", 0)))
                        from: 0
                        to: 85
                        step: 1
                        titleColor: hostRoot.fg
                        valueColor: hostRoot.sub
                        dark: hostRoot.dark
                        width: parent.width
                        onCommit: function (v) { hostRoot.patch("theme", { backgroundShade: Math.round(v) }) }
                    }
                }
                Label {
                    text: qsTr("主题页 · 光感与品牌")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    HmSlider {
                        objectName: "setting-redGlow"
                        highlighted: hostRoot.highlightKey === "redGlow"
                        icon: "icon-glow"
                        title: qsTr("华为红余光")
                        value: hostRoot.tv("redGlow", 45)
                        titleColor: hostRoot.fg
                        valueColor: hostRoot.sub
                        dark: hostRoot.dark
                        width: parent.width
                        onCommit: function (v) { hostRoot.patch("theme", { redGlow: Math.round(v) }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "brand"
                        icon: "icon-badge"
                        title: qsTr("品牌水印")
                        subtitle: qsTr("显示侧栏品牌图标与字标")
                        checked: hostRoot.tv("brand", true) === true
                        onToggle: function (v) { hostRoot.patch("theme", { brand: v }) }
                    }
                }
                CenterResetButton {
                    hostPanel: hostRoot.hostPanel
                    dark: hostRoot.dark
                    subColor: hostRoot.sub
                    accentColor: hostRoot.accentRed
                    motionFast: uiMotion.fast
                    fontFn: hostRoot.hmFont
                    label: qsTr("恢复本页默认")
                    onReset: hostRoot.resetThemePage()
                }
            }
