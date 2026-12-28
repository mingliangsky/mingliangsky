.pragma library

// 1.2.4 修订 · 宿主操作（EchoPluginOperation）统一结算。
// SDK 只有 state / changed / completed，没有 finished；各处原先各写一套，判定还分成
// `state >= 2` 与 `state === 2` 两种，Failed=3 / Canceled=4 的结论因此不一致。
// 这里统一成一份：只结算一次、结算后断开信号，失败态按 mode 决定成败。
var Pending = 0
var Running = 1
var Succeeded = 2
var Failed = 3
var Canceled = 4

// op    宿主返回的操作对象（可为空）
// cb    function(ok, result)：ok 是否按 mode 算成功，result 为 op.result（失败时为具体值也照传）
// mode  "done"       state >= 2 即算完成（默认，等价旧代码的 state >= 2）
//       "succeeded"  只有 state === 2 才算成功（取消/失败一律 ok=false）
function settle(op, cb, mode) {
    var callback = typeof cb === "function" ? cb : function () {}
    if (!op) {
        callback(false, null)
        return
    }
    var done = false
    function finish() {
        if (done)
            return
        var state = -1
        try { state = Number(op.state) } catch (error) { state = -1 }
        // 0 / 1 是进行中；其余（含拿不到 state 的情况）都按已结束处理，避免操作被永远挂着。
        if (state === Pending || state === Running)
            return
        done = true
        try { if (op.changed && op.changed.disconnect) op.changed.disconnect(finish) } catch (error) {}
        try { if (op.completed && op.completed.disconnect) op.completed.disconnect(finish) } catch (error) {}
        var result = null
        try { result = op.result === undefined ? null : op.result } catch (error) { result = null }
        callback(mode === "succeeded" ? state === Succeeded : state >= 2, result)
    }
    try { if (op.changed && op.changed.connect) op.changed.connect(finish) } catch (error) {}
    try { if (op.completed && op.completed.connect) op.completed.connect(finish) } catch (error) {}
    finish()
}
