pragma ComponentBehavior: Bound
import QtQuick

// 1.2.5 · 播放页静态目录：音质简称与音质列表单独收在这里，
// 避免标签顺序、配色和名称在播放页各处重复维护。
Item {
    visible: false
    width: 0
    height: 0

    readonly property var qualityTags: ({
        "standard": "SD", "higher": "HQ", "flac": "SQ", "hi_res": "HR",
        "viper_tape": "VPT", "viper_clear": "VPC", "viper_atmos": "VPA", "cloud": "CLD"
    })

    // 封面音质徽章跟随宿主音质标签的配色（与音质面板里的彩色标签同一套色）。
    readonly property var qualityOptions: [
        { value: "cloud", label: qsTr("云盘文件"), detail: qsTr("云盘音频"), tag: "CLD", color: "#9aa3b2" },
        { value: "standard", label: qsTr("标准"), detail: qsTr("标准音质"), tag: "SD", color: "#c3c8d0" },
        { value: "higher", label: qsTr("高品质"), detail: qsTr("高品质音频"), tag: "HQ", color: "#9d86ff" },
        { value: "flac", label: qsTr("无损"), detail: qsTr("无损音频"), tag: "SQ", color: "#4ea8ff" },
        { value: "hi_res", label: qsTr("Hi-Res"), detail: qsTr("超高清音频"), tag: "HR", color: "#e8b34a" },
        { value: "viper_tape", label: qsTr("蝰蛇母带"), detail: qsTr("需超级VIP"), tag: "VPT", color: "#f06a6a" },
        { value: "viper_clear", label: qsTr("蝰蛇超清"), detail: qsTr("需超级VIP"), tag: "VPC", color: "#3fc8e8" },
        { value: "viper_atmos", label: qsTr("蝰蛇全景声"), detail: qsTr("需超级VIP"), tag: "VPA", color: "#a78bfa" }
    ]
}