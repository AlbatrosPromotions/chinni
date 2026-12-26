// Vaqtincha: solishtirish uchun eng oddiy menyu qatori belgisi. Bosilsa yozadi.
import AppKit
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let item = NSStatusBar.system.statusItem(withLength: 60)
final class Hand: NSObject { @objc func hit() { let f = FileHandle(forWritingAtPath: CommandLine.arguments[1])!; f.seekToEndOfFile(); f.write(Data("x".utf8)) } }
let hand = Hand()
item.button?.title = "TEST"; item.button?.target = hand; item.button?.action = #selector(Hand.hit); item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
app.run()
