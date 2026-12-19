pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Rozwiązywanie ikon przez natywny backend Go (kstore-backend icons) – bez Pythona i bez silnika motywów Qt.
Singleton {
    id: ic
    property var files: ({})
    property int rev: 0
    property var pending: []
    property var asked: ({})

    function get(n, fallback) {
        const r = ic.rev
        const p = one(n)
        if (p !== "") return p
        if (typeof fallback === "string" && fallback !== "") return one(fallback)
        return ""
    }
    function src(u) {
        const r = ic.rev
        if (!u) return ""
        u = String(u)
        if (u.indexOf("image://icon/") !== 0) return u
        let n = u.substring(13), dir = ""
        const q = n.indexOf("?")
        if (q >= 0) {
            const m = /(?:^|&)path=([^&]*)/.exec(n.substring(q + 1))
            if (m) { try { dir = decodeURIComponent(m[1]) } catch (e) { dir = m[1] } }
            n = n.substring(0, q)
        }
        try { n = decodeURIComponent(n) } catch (e) {}
        const p = one(dir !== "" ? n + "|" + dir : n)
        return p !== "" ? p : one("application-x-executable")
    }
    function one(n) {
        if (!n) return ""
        n = String(n)
        if (n.indexOf("file://") === 0) return n
        if (n.indexOf("://") > 0) return ""
        const f = ic.files[n]
        if (f !== undefined) return f !== "" ? "file://" + f : ""
        if (!ic.asked[n]) { ic.asked[n] = true; ic.pending.push(n); batch.restart() }
        return ""
    }
    Timer { id: batch; interval: 35; onTriggered: ic.next() }
    function next() {
        if (look.running || ic.pending.length === 0) return
        look.names = ic.pending.splice(0, 80)
        look.running = true
    }
    Process {
        id: look
        property var names: []
        command: [Store.backend, "icons"].concat(names)
        stdout: StdioCollector {
            onStreamFinished: {
                const f = ic.files
                text.split("\n").forEach(function(l) {
                    const i = l.indexOf("\t")
                    if (i > 0) f[l.substring(0, i)] = l.substring(i + 1).trim()
                })
                look.names.forEach(function(n) { if (f[n] === undefined) f[n] = "" })
                ic.rev++
                if (ic.pending.length > 0) batch.restart()
            }
        }
    }
}
