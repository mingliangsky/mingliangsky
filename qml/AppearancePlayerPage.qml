pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import EchoMusic.Controls
import EchoMusic.Theme
import EchoMusic.PluginSdk
import "HmOp.js" as HmOp
// 华为外观中心 · 页 1 播放页与歌词（独立页组件，hostRoot 引用由 hostRoot 注入）
            Column {
                id: col1
    property var hostRoot: null
    property var uiStyle: null
    property var uiMotion: null
                visible: hostRoot.tab === 1
                width: parent ? parent.width : 0
                y: 0
                spacing: 12
                Label {
                    text: qsTr("播放页与歌词 · 封面、交互与排版")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "coverAccentOn"
                        icon: "icon-cover"
                        title: qsTr("封面副色点缀")
                        subtitle: qsTr("用封面副色点缀进度条光晕与收藏心，页面主色仍是华为红")
                        checked: hostRoot.sv("coverAccentOn", false) === true
                        onToggle: function (v) { hostRoot.patch("skin", { coverAccentOn: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "coverTilt"
                        icon: "icon-tilt"
                        title: qsTr("封面倾斜与按压反馈")
                        subtitle: qsTr("仅改变封面的轻微倾斜与按压手感，不叠加背景特效")
                        checked: hostRoot.sv("coverTilt", true) === true
                        onToggle: function (v) { hostRoot.patch("skin", { coverTilt: v }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "wheel"
                        icon: "icon-mouse"
                        title: qsTr("滚轮手势")
                        subtitle: qsTr("封面区上下切歌，进度条快退 / 快进 5 秒")
                        checked: hostRoot.sv("wheel", true) !== false
                        onToggle: function (v) { hostRoot.patch("skin", { wheel: v }) }
                    }
                }
                Label {
                    text: qsTr("歌词显示")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    HmSlider {
                        id: lyricPositionSlider
                        objectName: "setting-lyricPosition"
                        highlighted: hostRoot.highlightKey === "lyricPosition"
                        icon: "icon-locate-red"
                        title: qsTr("歌词位置")
                        value: hostRoot.hostLyricAlign * 100
                        from: 0
                        to: 100
                        step: 5
                        suffix: "%"
                        valueText: Math.round(lyricPositionSlider.live) === 50 ? qsTr("垂直居中") : ""
                        titleColor: hostRoot.fg
                        valueColor: hostRoot.sub
                        dark: hostRoot.dark
                        width: parent.width
                        onCommit: function (v) { hostRoot.patchHost("lyrics", { alignPosition: Math.round(v) / 100 }) }
                    }
                    CenterSwitch {
                        host: hostRoot
                        settingKey: "hidePassed"
                        icon: "icon-eye"
                        title: qsTr("隐藏已播放")
                        subtitle: qsTr("只显示当前与后续歌词")
                        enabled: hostRoot.hostAvailable("lyrics", "hidePassedLines")
                        checked: hostRoot.hostVal("lyrics", "hidePassedLines", false) === true
                        onToggle: function (v) { hostRoot.patchHost("lyrics", { hidePassedLines: v }) }
                    }
                    CenterColorRow {
                        host: hostRoot
                        settingKey: "lyricSecondaryColor"
                        icon: "icon-translate"
                        title: qsTr("副行颜色")
                        subtitle: qsTr("译文、音译等副行；默认沿用全局设置")
                        swatch: hostRoot.lyricSecondarySwatch
                        base: hostRoot.colorGuardBase
                        minContrast: 2.8
                        onReset: hostRoot.patch("skin", { lyricSecondaryColor: "", lyricSecondaryUseCover: false })
                        onPick: lyricSecondaryPicker.open()
                    }
                    CenterColorRow {
                        host: hostRoot
                        settingKey: "lyricPlayedColor"
                        icon: "icon-text-size"
                        title: qsTr("已播字色")
                        subtitle: qsTr("歌曲已播放部分与逐字高亮")
                        swatch: hostRoot.lyricPlayedSwatch
                        base: hostRoot.colorGuardBase
                        minContrast: 2.8
                        onReset: hostRoot.patchHost("lyrics", { useCoverColor: false, textColor: "#ffffff" })
                        onPick: lyricPlayedPicker.open()
                    }
                    CenterColorRow {
                        host: hostRoot
                        settingKey: "lyricUnplayedColor"
                        icon: "icon-text-size"
                        title: qsTr("未播字色")
                        subtitle: qsTr("未播放歌词的颜色")
                        swatch: hostRoot.lyricUnplayedSwatch
                        base: hostRoot.colorGuardBase
                        minContrast: 1.6
                        onReset: hostRoot.patchHost("lyrics", { unplayedUseCoverColor: false, unplayedTextColor: Qt.rgba(1, 1, 1, 0.2).toString() })
                        onPick: lyricUnplayedPicker.open()
                    }
                }
                Label {
                    text: qsTr("歌词排版")
                    color: hostRoot.sub
                    font: hostRoot.hmFont(12, Theme.mediumWeight)
                }
                CenterCard {
                    host: hostRoot
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "lyricPreset"
                        icon: "icon-text-size"
                        title: qsTr("排版预设")
                        subtitle: qsTr("一键调整字号、行距、字重与字距，下面仍可继续微调")
                        options: [
                            { value: "standard", label: qsTr("标准") },
                            { value: "soft", label: qsTr("柔和") },
                            { value: "compact", label: qsTr("紧凑") }
                        ]
                        value: hostRoot.lyricPreset
                        emptyLabel: qsTr("自定义")
                        onPick: function (next) { hostRoot.applyLyricPreset(next) }
                    }
                }
                CenterCard {
                    host: hostRoot
                    HmSlider {
                        objectName: "setting-lyricScale"
                        highlighted: hostRoot.highlightKey === "lyricScale"
                        icon: "icon-text-size"
                        title: qsTr("歌词字号")
                        value: hostRoot.sv("lyricScale", 120)
                        from: 80
                        to: 150
                        step: 1
                        titleColor: hostRoot.fg
                        valueColor: hostRoot.sub
                        dark: hostRoot.dark
                        width: parent.width
                        onCommit: function (v) { hostRoot.patch("skin", { lyricScale: Math.round(v) }) }
                    }
                    HmSlider {
                        objectName: "setting-lyricGap"
                        highlighted: hostRoot.highlightKey === "lyricGap"
                        icon: "icon-line-gap"
                        title: qsTr("歌词行距")
                        value: hostRoot.sv("lyricGap", 130)
                        from: 40
                        to: 200
                        step: 1
                        titleColor: hostRoot.fg
                        valueColor: hostRoot.sub
                        dark: hostRoot.dark
                        width: parent.width
                        onCommit: function (v) { hostRoot.patch("skin", { lyricGap: Math.round(v) }) }
                    }
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "lyricWeight"
                        icon: "icon-text-size"
                        title: qsTr("歌词字重")
                        options: [
                            { value: "400", label: qsTr("常规") },
                            { value: "500", label: qsTr("中等") },
                            { value: "600", label: qsTr("半粗") },
                            { value: "700", label: qsTr("粗体") }
                        ]
                        value: String(hostRoot.sv("lyricWeight", 500))
                        onPick: function (next) { hostRoot.patch("skin", { lyricWeight: Number(next) }) }
                    }
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "lyricLetterSpacing"
                        icon: "icon-line-gap"
                        title: qsTr("歌词字距")
                        options: [
                            { value: "-0.5", label: qsTr("紧凑") },
                            { value: "0", label: qsTr("标准") },
                            { value: "1", label: qsTr("宽松") },
                            { value: "2", label: qsTr("更宽") }
                        ]
                        value: String(hostRoot.sv("lyricLetterSpacing", 0))
                        onPick: function (next) { hostRoot.patch("skin", { lyricLetterSpacing: Number(next) }) }
                    }
                    CenterChoiceRow {
                        host: hostRoot
                        settingKey: "uiFontFamily"
                        icon: "icon-text-size"
                        title: qsTr("播放页 / 歌词字族")
                        options: hostRoot.uiFontChoices
                        value: String(hostRoot.sv("uiFontFamily", ""))
                        onPick: function (next) { hostRoot.patch("skin", { uiFontFamily: String(next) }) }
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
                    onReset: hostRoot.resetPlayerPage()
                }
            }
