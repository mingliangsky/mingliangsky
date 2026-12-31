pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Controls
import EchoMusic.Theme
import EchoMusic.PluginSdk
import "HmOp.js" as HmOp
// 华为外观中心 · 页 2 性能（独立页组件，hostRoot 引用由 hostRoot 注入）
            Column {
                id: col3
    property var hostRoot: null
    property var uiStyle: null
    property var uiMotion: null
                visible: hostRoot.tab === 2
                width: parent ? parent.width : 0
                y: 0
                spacing: 12
                Label {
                    text: qsTr("性能档位 · 实时渲染与省电策略")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "performanceMode"
                        icon: "icon-gauge"
                        title: qsTr("性能档位")
                        subtitle: qsTr("决定动态封面、歌词动效与时钟刷新频率")
                        options: [
                            { value: "auto", label: qsTr("自动") },
                            { value: "smooth", label: qsTr("流畅") },
                            { value: "saver", label: qsTr("省电") }
                        ]
                        value: String(hostRoot.sv("performanceMode", "auto"))
                        onPick: function (v) { hostRoot.patch("skin", { performanceMode: v }) }
                    }
                }
                CenterCard {
                    host: hostRoot
                    spacing: 7
                    Label { text: qsTr("档位说明"); color: hostRoot.fg; font: hostRoot.hmFont(13, Theme.semiboldWeight) }
                    Label { text: qsTr("自动：窗口失焦或最小化时自动降载，回到前台立即恢复实时动画"); color: hostRoot.fg; font: hostRoot.hmFont(12, Theme.mediumWeight) }
                    Label { text: qsTr("流畅优先：关闭封面 3D 倾斜与指针视差，保留动态封面与基本过渡"); color: hostRoot.sub; font: hostRoot.hmFont(12, Theme.regularWeight) }
                    Label { text: qsTr("省电：关闭动态封面与重动效，降低时钟刷新频率"); color: hostRoot.sub; font: hostRoot.hmFont(12, Theme.regularWeight) }
                    Label { text: qsTr("系统「减少动效」开启时，无论哪一档都会停掉动态帧动画"); color: uiStyle.textFaint; font: hostRoot.hmFont(11, Theme.regularWeight) }
                }
                CenterResetButton {
                    hostPanel: hostRoot.hostPanel
                    dark: hostRoot.dark
                    subColor: hostRoot.sub
                    accentColor: hostRoot.accentRed
                    motionFast: uiMotion.fast
                    fontFn: hostRoot.hmFont
                    label: qsTr("恢复本页默认")
                    onReset: hostRoot.resetPerformancePage()
                }
            }
