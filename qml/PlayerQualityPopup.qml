pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import EchoMusic.PluginSdk
import EchoMusic.Theme
import EchoMusic.Controls
import EchoMusic.Playback
import "HmOp.js" as HmOp
// 1.2.5 拆分：播放页音质选择浮层（独立组件，root / 样式 / 动效通过属性注入）

    Item {
        id: qualityPopup
        property var hostRoot: null
        property var uiStyle: null
        property var uiMotion: null
        property Item qualityBadgeItem: null
        property Item badgeRowItem: null
        property Item coverFrameItem: null
        property Item coverStageItem: null
        visible: hostRoot.qualityOpen || qualityPopup.opacity > 0.01
        enabled: hostRoot.qualityOpen
        z: 31
        width: 228
        height: qualityColumn.implicitHeight + 16
        // mapToItem 本身不会触发绑定重算，这里显式声明几何依赖，弹层才能跟着封面浮动实时对齐。
        readonly property var badgeAnchor: {
            void qualityBadgeItem.width; void qualityBadgeItem.height
            void badgeRowItem.x; void badgeRowItem.y
            void coverFrameItem.x; void coverFrameItem.y; void coverFrameItem.floatAmt
            void coverStageItem.x; void coverStageItem.y; void coverStageItem.width; void coverStageItem.height
            return qualityBadgeItem.mapToItem(hostRoot, qualityBadgeItem.width / 2, 0)
        }
        readonly property bool openedAbove: badgeAnchor.y >= hostRoot.height - (badgeAnchor.y + qualityBadgeItem.height)
        x: Math.max(8, Math.min(hostRoot.width - width - 8, badgeAnchor.x - width / 2))
        y: openedAbove ? Math.max(8, Math.min(hostRoot.height - height - 8, badgeAnchor.y - height - 10))
                       : Math.max(8, Math.min(hostRoot.height - height - 8, badgeAnchor.y + qualityBadgeItem.height + 10))
        opacity: hostRoot.qualityOpen ? 1 : 0
        scale: hostRoot.qualityOpen ? 1 : 0.94
        transformOrigin: openedAbove ? Item.Bottom : Item.Top
        Behavior on opacity { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.base; easing.type: Easing.OutCubic } }
        Behavior on scale { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.base; easing.type: Easing.OutCubic } }
        // 与播放页音量面板同款浮层：宿主 EchoFloatingSurface + Theme.floating 实色膜，
        // 浅色 #fbfafb / 深色 #1e1d1f，描边与外侧投影都跟随宿主外观。
        EchoFloatingSurface {
            objectName: "huaweiQualitySurface"
            anchors.fill: parent
            radius: Theme.popoverRadius
            color: Theme.floating.elevated
            frostedEnabled: false
        }
        Rectangle {
            objectName: "huaweiQualitySurfaceFill"
            anchors.fill: parent
            radius: Theme.popoverRadius
            color: Theme.floating.elevated
            border.width: 1
            border.color: Theme.floating.surfaceOutline
            antialiasing: true
        }
        ColumnLayout {
            id: qualityColumn
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 1
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                Layout.bottomMargin: 2
                spacing: 1
                Label {
                    text: qsTr("音质选择")
                    color: hostRoot.qualityColors.text
                    font: hostRoot.hmFont(13, Theme.boldWeight)
                }
                Label {
                    Layout.fillWidth: true
                    text: hostRoot.snapshot.loading ? qsTr("正在切换音质…") : (hostRoot.snapshot.sourceNotice || qsTr("播放音质"))
                    color: hostRoot.qualityColors.secondaryText
                    elide: Text.ElideRight
                    font: hostRoot.hmFont(11, Theme.regularWeight)
                }
            }
            Repeater {
                model: hostRoot.qualityOptions
                delegate: Rectangle {
                    id: qualityRow
                    required property var modelData
                    readonly property bool selected: hostRoot.quality === modelData.value || (hostRoot.snapshot.sourceKind === "cloud" && modelData.value === "cloud")
                    activeFocusOnTab: true
                    Accessible.name: (modelData.label || modelData.tag || "") + (selected ? qsTr("，当前音质") : "")
                    Accessible.role: Accessible.Button
                    Accessible.onPressAction: hostRoot.applyQuality(qualityRow.modelData.value)
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            event.accepted = true
                            hostRoot.applyQuality(qualityRow.modelData.value)
                        } else if (event.key === Qt.Key_Escape) {
                            event.accepted = true
                            hostRoot.setQualityOpen(false)
                        }
                    }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: uiStyle.radiusControl
                    border.width: qualityRow.activeFocus ? 1.5 : 0
                    border.color: hostRoot.qualityColors.accent
                    color: rowHover.pressed ? hostRoot.qualityColors.neutralPressed
                           : (rowHover.containsMouse ? hostRoot.qualityColors.hover
                              : (selected ? hostRoot.qualityColors.selected : "transparent"))
                    scale: rowHover.pressed ? 0.985 : 1
                    Behavior on color { enabled: hostRoot.motionOn && !hostRoot.saverMode; ColorAnimation { duration: uiMotion.fast } }
                    Behavior on scale { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.fast; easing.type: Easing.OutCubic } }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: qualityRow.modelData.label
                                color: qualityRow.selected ? hostRoot.qualityColors.accentText : hostRoot.qualityColors.text
                                elide: Text.ElideRight
                                font: hostRoot.hmFont(14, qualityRow.selected ? Theme.semiboldWeight : Theme.regularWeight)
                                Behavior on color { enabled: hostRoot.motionOn && !hostRoot.saverMode; ColorAnimation { duration: uiMotion.fast } }
                            }
                            Label {
                                Layout.fillWidth: true
                                text: qualityRow.modelData.detail || " "
                                color: hostRoot.qualityColors.secondaryText
                                elide: Text.ElideRight
                                font: hostRoot.hmFont(11, Theme.regularWeight)
                            }
                        }
                        Rectangle {
                            id: qualityTagPill
                            // 音质品牌色在深色底上直接使用；浅色底与宿主正文色混合压深，保证小字号可读。
                            readonly property color rawAccent: qualityRow.modelData.color || hostRoot.qualityColors.accent
                            readonly property color accent: {
                                if (Theme.dark) return qualityTagPill.rawAccent
                                const t = hostRoot.qualityColors.text
                                return Qt.rgba(qualityTagPill.rawAccent.r * 0.5 + t.r * 0.5,
                                               qualityTagPill.rawAccent.g * 0.5 + t.g * 0.5,
                                               qualityTagPill.rawAccent.b * 0.5 + t.b * 0.5, 1)
                            }
                            Layout.fillWidth: false
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: qualityTagText.implicitWidth + 14
                            implicitHeight: 20
                            radius: uiStyle.radiusTag
                            color: Qt.rgba(accent.r, accent.g, accent.b, Theme.dark ? 0.14 : 0.10)
                            border.width: 1
                            border.color: Qt.rgba(accent.r, accent.g, accent.b, Theme.dark ? 0.55 : 0.40)
                            Label {
                                id: qualityTagText
                                anchors.centerIn: parent
                                text: qualityRow.modelData.tag || ""
                                color: qualityTagPill.accent
                                font: hostRoot.hmFont(10, Theme.boldWeight, 0.4)
                            }
                        }
                        Item {
                            Layout.preferredWidth: 14
                            Layout.preferredHeight: 14
                            Layout.alignment: Qt.AlignVCenter
                            opacity: qualityRow.selected ? 1 : 0
                            Behavior on opacity { enabled: hostRoot.motionOn && !hostRoot.saverMode; NumberAnimation { duration: uiMotion.fast; easing.type: Easing.OutCubic } }
                            EchoIcon {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                name: "check"
                                color: hostRoot.qualityColors.accentText
                            }
                        }
                    }
                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: qualityRow.forceActiveFocus()
                        onClicked: hostRoot.applyQuality(qualityRow.modelData.value)
                    }
                }
            }
        }
    }
