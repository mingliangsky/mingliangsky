pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Controls
import EchoMusic.Theme
import EchoMusic.PluginSdk
import "HmOp.js" as HmOp
// 华为外观中心 · 页 3 宿主联动（独立页组件，hostRoot 引用由 hostRoot 注入）
            Column {
                id: col5
    property var hostRoot: null
    property var uiStyle: null
    property var uiMotion: null
                visible: hostRoot.tab === 3
                width: parent ? parent.width : 0
                y: 0
                spacing: 12

                Label {
                    text: qsTr("宿主偏好与华为联动 · 与宿主设置页实时同步")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                Label {
                    visible: text.length > 0
                    width: parent.width
                    text: hostRoot.hostMessage.length > 0
                          ? hostRoot.hostMessage
                          : (hostRoot.linkState && hostRoot.linkState.message ? String(hostRoot.linkState.message) : "")
                    color: hostRoot.accentText
                    elide: Text.ElideRight
                    font: hostRoot.hmFont(11, Theme.mediumWeight)
                }

                // 1.2.4 模块升级 · 宿主联动状态中心：集中显示三项联动当前状态，并提供恢复默认联动。
                CenterCard {
                    host: hostRoot
                    settingKey: "linkReset"
                    Column {
                        width: parent.width
                        spacing: 8
                        Item {
                            width: parent.width
                            height: 32
                            Label {
                                anchors.left: parent.left
                                anchors.right: linkResetBtn.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("联动状态")
                                color: hostRoot.fg
                                font: hostRoot.hmFont(13, Theme.mediumWeight)
                            }
                            EchoSoftButton {
                                id: linkResetBtn
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                size: EchoControlSize.Compact
                                colors: Theme.floating
                                text: hostRoot.linkBusy ? qsTr("处理中…") : qsTr("恢复默认联动")
                                enabled: !hostRoot.linkBusy
                                Accessible.name: qsTr("恢复默认联动")
                                onClicked: hostRoot.resetLinkDefaults()
                            }
                        }
                        Label {
                            width: parent.width
                            text: hostRoot.linkStatusSummary()
                            color: hostRoot.sub
                            wrapMode: Text.Wrap
                            font: hostRoot.hmFont(11, Theme.regularWeight)
                        }
                        Label {
                            width: parent.width
                            visible: hostRoot.linkState && hostRoot.linkState.message !== ""
                            text: hostRoot.linkState && hostRoot.linkState.message ? hostRoot.linkState.message : ""
                            color: hostRoot.accentText
                            wrapMode: Text.Wrap
                            font: hostRoot.hmFont(11, Theme.regularWeight)
                        }
                    }
                }

                Label {
                    text: qsTr("播放与歌词")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.semiboldWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "volumeFade"
                        icon: "icon-volume-red"
                        title: qsTr("音量渐变")
                        enabled: hostRoot.hostAvailable("playback", "volumeFade")
                        checked: hostRoot.hostVal("playback", "volumeFade", false) === true
                        onToggle: function (v) { hostRoot.patchHost("playback", { volumeFade: v }) }
                    }
                    HmSlider {
                        objectName: "setting-volumeFadeMs"
                        highlighted: hostRoot.highlightKey === "volumeFadeMs"
                        icon: "icon-wave"
                        title: qsTr("渐变时长")
                        enabled: hostRoot.hostAvailable("playback", "volumeFadeMs") && hostRoot.hostVal("playback", "volumeFade", false) === true
                        value: Number(hostRoot.hostVal("playback", "volumeFadeMs", 150))
                        from: 0
                        to: 1000
                        step: 50
                        suffix: " ms"
                        titleColor: hostRoot.fg
                        valueColor: hostRoot.sub
                        dark: hostRoot.dark
                        width: parent.width
                        onCommit: function (v) { hostRoot.patchHost("playback", { volumeFadeMs: Math.round(v) }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "motionEnabled"
                        icon: "icon-pulse"
                        title: qsTr("全局动效")
                        enabled: hostRoot.hostAvailable("shell", "motionEnabled")
                        checked: hostRoot.hostVal("shell", "motionEnabled", true) === true
                        onToggle: function (v) { hostRoot.patchHost("shell", { motionEnabled: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "dynamicAlbumCover"
                        icon: "icon-cover"
                        title: qsTr("歌词动态封面")
                        subtitle: qsTr("播放时显示封面动效")
                        enabled: hostRoot.hostAvailable("lyrics", "dynamicAlbumCover")
                        checked: hostRoot.hostVal("lyrics", "dynamicAlbumCover", false) === true
                        onToggle: function (v) { hostRoot.patchHost("lyrics", { dynamicAlbumCover: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "enableScale"
                        icon: "icon-sparkle"
                        title: qsTr("歌词缩放动效")
                        subtitle: qsTr("当前歌词行轻微放大强调")
                        enabled: hostRoot.hostAvailable("lyrics", "enableScale")
                        checked: hostRoot.hostVal("lyrics", "enableScale", false) === true
                        onToggle: function (v) { hostRoot.patchHost("lyrics", { enableScale: v }) }
                    }
                }
                Label {
                    text: qsTr("窗口与悬浮")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.semiboldWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "windowFrosted"
                        icon: "icon-card"
                        title: qsTr("窗口毛玻璃")
                        subtitle: qsTr("主窗口背景模糊透出桌面（随主题保存，不再改动宿主全局设置）")
                        checked: hostRoot.tv("windowFrosted", false) === true
                        onToggle: function (v) { hostRoot.patch("theme", { windowFrosted: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "floatingFrosted"
                        icon: "icon-droplet"
                        title: qsTr("弹出层毛玻璃")
                        subtitle: qsTr("弹层与菜单背景模糊（随主题保存，「宿主浮层材质联动」依赖它）")
                        checked: hostRoot.tv("floatingFrosted", false) === true
                        onToggle: function (v) { hostRoot.patch("theme", { floatingFrosted: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "miniAlwaysOnTop"
                        icon: "icon-pin"
                        title: qsTr("迷你歌词置顶")
                        subtitle: qsTr("迷你歌词窗口保持在最前")
                        enabled: hostRoot.hostAvailable("mini", "alwaysOnTop")
                        checked: hostRoot.hostVal("mini", "alwaysOnTop", false) === true
                        onToggle: function (v) { hostRoot.patchHost("mini", { alwaysOnTop: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "desktopAlwaysOnTop"
                        icon: "icon-locate-red"
                        title: qsTr("桌面歌词置顶")
                        subtitle: qsTr("桌面歌词窗口保持在最前")
                        enabled: hostRoot.hostAvailable("desktop", "alwaysOnTop")
                        checked: hostRoot.hostVal("desktop", "alwaysOnTop", false) === true
                        onToggle: function (v) { hostRoot.patchHost("desktop", { alwaysOnTop: v }) }
                    }
                }
                Label {
                    text: qsTr("华为外观联动")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.semiboldWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "coverFallback"
                        icon: "icon-glow"
                        title: qsTr("缺封面兜底·华为红")
                        subtitle: hostRoot.linkSubtitle("coverFallback", qsTr("缺封面时显示华为红图标"))
                        enabled: hostRoot.linkUsable("coverFallback") && !hostRoot.linkBusy
                        checked: hostRoot.linkPrefs.coverFallback === true
                        onToggle: function (v) { hostRoot.patchLink("coverFallback", v) }
                    }
                    // 1.2.5 大改版：移除自定义应用图标开关。
                    // 1.2.5 · 宿主 0.1.18 修复卸载闪退（Issue #98）后恢复浮层材质联动，
                    // 原试用开关已移除，默认关闭、仍需先开启「弹出层毛玻璃」。
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "hostGlassLink"
                        icon: "icon-droplet"
                        title: qsTr("宿主浮层材质联动")
                        subtitle: hostRoot.linkSubtitle("hostGlassLink", qsTr("微调浮层玻璃参数，需先开启「弹出层毛玻璃」"))
                        enabled: hostRoot.linkUsable("hostGlassLink") && !hostRoot.linkBusy
                        checked: hostRoot.linkPrefs.hostGlassLink === true
                        onToggle: function (v) { hostRoot.patchLink("hostGlassLink", v) }
                    }
                }

                Item {
                    width: parent.width
                    height: 64
                    Label {
                        anchors.left: parent.left
                        anchors.right: hostOpenBtn.left
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 9
                        text: qsTr("更多宿主设置")
                        color: hostRoot.fg
                        elide: Text.ElideRight
                        font: hostRoot.hmFont(15, Theme.semiboldWeight)
                    }
                    Label {
                        anchors.left: parent.left
                        anchors.right: hostOpenBtn.left
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 34
                        text: qsTr("音质、歌词外观、透明磨砂、Mini 布局等")
                        color: hostRoot.sub
                        elide: Text.ElideRight
                        font: hostRoot.hmFont(11, Theme.regularWeight)
                    }
                    EchoSoftButton {
                        id: hostOpenBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        colors: Theme.floating
                        text: qsTr("打开设置")
                        Accessible.name: qsTr("打开宿主设置")
                        onClicked: hostRoot.openHostSettings()
                    }
                }
            }
