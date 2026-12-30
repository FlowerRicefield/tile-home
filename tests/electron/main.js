// A text box that reports every key and paste it gets (used by tests/typing_electron.sh).
const { app, BrowserWindow } = require("electron")
app.whenReady().then(() => {
  const w = new BrowserWindow({ width: 1400, height: 800 })
  w.webContents.on("console-message", e => console.log(e.message))
  w.loadURL("data:text/html;charset=utf-8," + encodeURIComponent(`<body><div id=c contenteditable style="height:600px;font-size:30px;border:1px solid"></div><script>
    c.focus()
    addEventListener("keydown", e => console.log("KEY " + (e.ctrlKey ? "ctrl+" : "") + (e.altKey ? "alt+" : "") + (e.shiftKey ? "shift+" : "") + e.key))
    addEventListener("paste", e => { e.preventDefault(); const t = [...e.clipboardData.types].join(); console.log("PASTE " + t); document.execCommand("insertText", false, t.includes("Files") ? "<image>" : e.clipboardData.getData("text/plain")) })
    addEventListener("input", () => console.log("TEXT " + JSON.stringify(c.innerText)))
  </script>`))
})
