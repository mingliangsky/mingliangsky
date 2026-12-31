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
// 1.2.5 拆分：封面聚焦层（独立组件，root / 样式 / 动效通过属性注入）

    Item {
        id: coverFocusLayer
        property var hostRoot: null
        property var uiStyle: null
        property var uiMotion: null
        anchors.fill: parent
        z: 22
        visible: opacity > 0.001
        enabled: hostRoot.coverFocus
        opacity: hostRoot.coverFocus ? 1 : 0
        Behavior on opacity { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.slow; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            color: "#b80a090e"
        }
        Image {
            anchors.centerIn: parent
            width: Math.min(hostRoot.width, hostRoot.height) * 1.32
            height: width
            source: "../assets/glow-red.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: false
            opacity: 0
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.ArrowCursor
            onClicked: hostRoot.setCoverFocus(false)
        }
        Item {
            id: coverFocusStage
            readonly property real cardSize: Math.min(hostRoot.width * 0.50, hostRoot.height * 0.66, 560)
            readonly property real cardRadius: uiStyle.radiusDialog
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -36
            width: cardSize
            height: cardSize
            // 预烘焙柔影 + 很近的红色余晖，让聚焦封面浮在暗场之上。
            Image {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 24
                width: parent.width * 1.32
                height: width
                source: "../assets/cover-shadow.png"
                smooth: true
                sourceSize.width: 256
                sourceSize.height: 256
                opacity: 0.72
            }
            Item {
                id: focusCard
                width: parent.width
                height: parent.height
                scale: hostRoot.coverFocus ? 1 : 0.94
                x: hostRoot.lightSceneOn ? hostRoot.pointerNX * 8 : 0
                y: hostRoot.lightSceneOn ? hostRoot.pointerNY * 5 : 0
                Behavior on scale { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.page; easing.type: Easing.OutQuint } }
                Behavior on x { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.page; easing.type: Easing.OutQuint } }
                Behavior on y { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.page; easing.type: Easing.OutQuint } }
                Item {
                    id: focusCoverClip
                    anchors.fill: parent
                    layer.enabled: hostRoot.coverFocus && hostRoot.renderActive
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                        autoPaddingEnabled: false
                        maskSource: focusMask
                    }
                    Image {
                        anchors.fill: parent
                        source: hostRoot.cover ? hostRoot.hmHdCover(hostRoot.cover, 1500) : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        cache: true
                        sourceSize.width: 1400
                        sourceSize.height: 1400
                    }
                    Loader {
                        id: focusDynamicLoader
                        anchors.fill: parent
                        active: hostRoot.coverFocus && !hostRoot.saverMode && hostRoot.sceneActive
                        opacity: active && item && item.ready ? 1 : 0
                        Behavior on opacity { enabled: hostRoot.motionOn; NumberAnimation { duration: uiMotion.slow; easing.type: Easing.OutCubic } }
                        sourceComponent: EchoPluginDynamicCover {
                            anchors.fill: parent
                            view: hostRoot.page
                            radius: uiStyle.radiusDialog
                        }
                    }
                }
                Item {
                    id: focusMask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: hostRoot.coverFocus && hostRoot.renderActive
                    layer.smooth: true
                    Rectangle {
                        anchors.fill: parent
                        radius: coverFocusStage.cardRadius
                        color: "white"
                    }
                }
                // 1.2.3 纯净播放页：聚焦态去掉玻璃高光、扫光与描边，只保留封面与文字。
                Rectangle {
                    anchors.fill: parent
                    radius: coverFocusStage.cardRadius
                    visible: false
                    opacity: 0
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#30ffffff" }
                        GradientStop { position: 0.2; color: "#0effffff" }
                        GradientStop { position: 0.5; color: "#00ffffff" }
                    }
                }
                Rectangle {
                    id: focusGlint
                    anchors.fill: parent
                    radius: coverFocusStage.cardRadius
                    visible: false
                    opacity: 0
                    readonly property real gp: 0.5 + hostRoot.pointerNX * 0.30
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#00ffffff" }
                        GradientStop { position: Math.max(0, focusGlint.gp - 0.16); color: "#00ffffff" }
                        GradientStop { position: focusGlint.gp; color: "#38ffffff" }
                        GradientStop { position: Math.min(1, focusGlint.gp + 0.16); color: "#00ffffff" }
                        GradientStop { position: 1; color: "#00ffffff" }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: coverFocusStage.cardRadius
                    visible: false
                    color: "transparent"
                    border.width: 0
                    border.color: "transparent"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: hostRoot.setCoverFocus(false)
                }
            }
            Column {
                anchors.top: focusCard.bottom
                anchors.topMargin: 26
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width + 120, hostRoot.width - 96)
                spacing: 6
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: hostRoot.title
                    color: uiStyle.textStrong
                    font: hostRoot.hmFont(Math.round(Math.max(22, hostRoot.height * hostRoot.hostScale * 0.030)), Theme.semiboldWeight)
                    elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: hostRoot.artist
                    color: uiStyle.textSecondary
                    font: hostRoot.hmFont(15, Theme.regularWeight)
                    elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("点击任意位置或按 Esc 退出聚焦")
                    color: uiStyle.textFaint
                    font: hostRoot.hmFont(12, Theme.regularWeight)
                }
            }
        }
    }
