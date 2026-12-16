pragma ComponentBehavior: Bound
import QtQuick

// 悬停与按下只认这一套"白墨"，别再各写各的透明度。
// 之前同一页面上并存五种"鼠标放上去"的亮度：播控排 #1a、播放页圆钮 #1e、
// 倍速胶囊 #26、音质徽章 #33、队列行 #1a —— 手指在同一个界面里游走时，
// 反馈强弱全看离哪个控件近，这是最容易让人感觉"不精致"却最难说清的地方。
//   soft    图标按钮 / 列表行悬停（薄薄一层，不抢主体）
//   firm    按下
//   well    常驻底（播放页圆钮、实心胶囊的静息底）
//   wellHot 常驻底之上再叠一层悬停
//   rowOn   选中行（华为红薄膜）
Item {
    visible: false
    width: 0
    height: 0
    readonly property color soft: "#1affffff"
    readonly property color firm: "#2bffffff"
    readonly property color well: "#10ffffff"
    readonly property color wellHot: "#26ffffff"
    readonly property color rowOn: "#1ff04438"
}