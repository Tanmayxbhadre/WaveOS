import Cocoa
import WebKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:600),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
window.title = "WaveOS • Watch Simulator"
window.minSize = NSSize(width:430,height:540)
window.center()
let view = WKWebView(frame:window.contentView!.bounds)
window.contentView = view
let url = Bundle.main.url(forResource:"WaveOS",withExtension:"html")!
view.loadFileURL(url,allowingReadAccessTo:url)
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps:true)
NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:window,queue:.main){_ in NSApp.terminate(nil)}
app.run()
