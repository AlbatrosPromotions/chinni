// Vaqtincha: GitHub'ning toza Mac'ida chiqqan Cubeam'ni oddiy odamdek yurgizadi. Birlashtirishdan oldin olib tashlanadi.
import AppKit
import ApplicationServices

let env = ProcessInfo.processInfo.environment, lang = env["L"] ?? "ru", scene = env["SCENE"] ?? "allow"
let home = NSHomeDirectory(), out = FileManager.default.currentDirectoryPath + "/out"
let log = { () -> FileHandle in FileManager.default.createFile(atPath: out + "/log.txt", contents: nil); return FileHandle(forWritingAtPath: out + "/log.txt")! }()
let began = Date()
func say(_ s: String) { let l = String(format: "[%5.1f] ", Date().timeIntervalSince(began)) + s + "\n"; log.write(Data(l.utf8)); print(l, terminator: "") }
@discardableResult func sh(_ c: String, _ limit: Double = 40) -> String {
    let p = Process(), pipe = Pipe(); p.executableURL = URL(filePath: "/bin/zsh"); p.arguments = ["-c", c]; p.standardOutput = pipe; p.standardError = pipe
    try? p.run(); DispatchQueue.global().asyncAfter(deadline: .now() + limit) { if p.isRunning { p.terminate() } }
    let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}
func nap(_ s: Double) { RunLoop.current.run(until: Date() + s) }
var shots = 0
func shot(_ n: String) { shots += 1; sh("screencapture -x \(out)/\(String(format: "%02d", shots))-\(n).png"); say("SHOT \(shots) \(n)") }

// MARK: Accessibility
struct Thing { let e: AXUIElement, role: String, words: [String], frame: CGRect, on: Bool }
func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
func frame(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = get(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = get(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
func walk(_ e: AXUIElement, _ depth: Int = 0, into all: inout [Thing]) {
    guard depth < 40, all.count < 1500 else { return }
    let role = get(e, "AXRole") as? String ?? "?"
    if role == "AXMenuBar", depth > 0 { return }
    let words = ["AXTitle", "AXDescription", "AXValue", "AXHelp"].compactMap { get(e, $0) as? String }.filter { !$0.isEmpty }
    all.append(Thing(e: e, role: role, words: words, frame: frame(e), on: get(e, "AXEnabled") as? Bool ?? true))
    for c in get(e, "AXChildren") as? [AXUIElement] ?? [] { walk(c, depth + 1, into: &all) }
}
func pids(_ name: String) -> [pid_t] { sh("pgrep -f '\(name)'").split(separator: "\n").compactMap { pid_t($0) } }
func things(_ pid: pid_t) -> [Thing] {
    let app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 4)
    var all: [Thing] = []
    for w in get(app, "AXWindows") as? [AXUIElement] ?? [] { walk(w, 0, into: &all) }
    return all
}
var mainPid: pid_t { NSRunningApplication.runningApplications(withBundleIdentifier: "uz.chinni.app").first?.processIdentifier ?? 0 }
func dump(_ title: String, _ pid: pid_t? = nil) {
    let all = things(pid ?? mainPid)
    say("--- \(title): \(all.count) things")
    for t in all where !t.words.isEmpty { log.write(Data("      \(t.role)\(t.on ? "" : " (off)") \(t.words.joined(separator: " | ")) @\(Int(t.frame.midX)),\(Int(t.frame.midY)) \(Int(t.frame.width))x\(Int(t.frame.height))\n".utf8)) }
}
func click(_ p: CGPoint) {
    for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80_000) }
}
func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) { for d in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: d); e?.flags = flags; e?.post(tap: .cghidEventTap); usleep(50_000) } }
func find(_ words: [String], _ pid: pid_t, exact: Bool = true) -> Thing? {
    let all = things(pid).filter { t in t.words.contains { w in words.contains { exact ? w == $0 : w.contains($0) } } }
    return all.first { ["AXButton", "AXMenuItem", "AXCheckBox", "AXMenuButton"].contains($0.role) && $0.on } ?? all.first { $0.frame.width > 0 }
}
@discardableResult func press(_ words: String..., pid: pid_t? = nil, wait: Double = 12, exact: Bool = true) -> Bool {
    let end = Date() + wait
    repeat {
        if let t = find(words, pid ?? mainPid, exact: exact) {
            let c = CGPoint(x: t.frame.midX, y: t.frame.midY)
            say("PRESS \(words[0]) (\(t.role)) at \(Int(c.x)),\(Int(c.y))"); click(c); nap(0.6); return true
        }
        prompts(); nap(0.4)
    } while Date() < end
    say("MISSING \(words)"); return false
}

// MARK: What macOS itself asks
var asked = 0
let yes = ["Allow", "Разрешить", "OK", "ОК", "Open", "Открыть"], no = ["Don’t Allow", "Don't Allow", "Запретить", "Не разрешать"]
func prompts() {
    for name in ["UserNotificationCenter", "CoreServicesUIAgent", "SecurityAgent", "universalAccessAuthWarn"] {
        for pid in pids(name) {
            let all = things(pid); guard !all.isEmpty else { continue }
            let texts = all.filter { $0.role == "AXStaticText" }.flatMap(\.words), buttons = all.filter { $0.role == "AXButton" }
            guard !buttons.isEmpty else { continue }
            asked += 1
            say("QUESTION \(asked) from \(name): \(texts) buttons \(buttons.flatMap(\.words))"); shot("savol-\(asked)")
            let want = name == "UserNotificationCenter" && scene == "deny" ? no : yes
            if let b = buttons.first(where: { b in b.words.contains { want.contains($0) } }) { click(CGPoint(x: b.frame.midX, y: b.frame.midY)); say("answered \(b.words)") } else { say("no known button") }
            nap(0.7)
        }
    }
}
func settle(_ limit: Double, _ done: () -> Bool) -> Bool { let end = Date() + limit; while Date() < end { if done() { return true }; prompts(); nap(0.5) }; return false }
func there(_ words: String...) -> Bool { find(words, mainPid, exact: false) != nil }
let T: [String: [String]] = [ // ru, en
    "first": ["Первая проверка", "First check"], "later": ["Позже", "Later"], "clean": ["Очистить", "Clean up"], "toTrash": ["В Корзину", "Move to Trash"], "back": ["Вернуть", "Bring back"],
    "free": ["Освободить место", "Free the space"], "yes": ["Да, удалить", "Yes, delete"], "stop": ["Остановить", "Stop"], "done": ["Готово", "Done"], "again": ["Проверить снова", "Scan again"], "cancel": ["Отмена", "Cancel"], "close": ["Закрыть", "Close"]]
func t(_ k: String) -> String { T[k]![lang == "ru" ? 0 : 1] }
let files = ["Library/Caches/com.spotify.client", "Library/Caches/com.tinyspeck.slackmacgap", "Library/Logs/OldApp", "Movies/Otpusk 2024.mov", "Downloads/Film.mkv", "Pictures/IMG_2041.jpg", "Downloads/IMG_2041 (1).jpg"]
func facts(_ title: String) {
    say("FILES \(title): " + files.map { "\(FileManager.default.fileExists(atPath: home + "/" + $0) ? "+" : "-")\($0)" }.joined(separator: "  "))
    say("free: \(sh("df -k / | tail -1 | awk '{print $4}'")) KB, trash: \(sh("ls -A ~/.Trash 2>&1 | tr '\\n' ';'"))")
}

// MARK: The way of a friend
let app: String
if scene == "dmg" { app = "/Volumes/Cubeam/Cubeam.app" } else {
    let from = CGPoint(x: 514, y: 226), to = CGPoint(x: 854, y: 226)
    func send(_ t: CGEventType, _ p: CGPoint) { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(30_000) }
    send(.mouseMoved, from); usleep(300_000); send(.leftMouseDown, from); usleep(400_000)
    for i in 1...40 { let k = CGFloat(i) / 40; send(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * k, y: from.y)) }
    usleep(900_000); send(.leftMouseUp, to)
    app = "/Applications/Cubeam.app"
    let landed = settle(25) { FileManager.default.fileExists(atPath: app + "/Contents/MacOS/Chinni") }; nap(3)
    say("dragged: \(landed)"); shot("ornatildi")
    if !landed { sh("ditto /Volumes/Cubeam/Cubeam.app \(app)"); say("copied by hand instead") }
}
sh("open '\(app)' > /dev/null 2>&1 &"); say("opened \(app)")
_ = settle(30) { mainPid != 0 && !things(mainPid).isEmpty }
nap(3); say("main app: \(mainPid) \(sh("ps -o command= -p \(mainPid)"))"); shot("salom"); dump("welcome")
facts("before")
if scene == "later" { press(t("later")) ; nap(2); shot("keyinroq"); dump("home before any check"); press(lang == "ru" ? "Проверить" : "Scan") } else { press(t("first")) }
nap(1.5); shot("tekshiruv"); dump("checking")
say("checked: \(settle(120) { there(t("clean"), t("again")) && !there(t("stop")) })"); nap(1.5); prompts(); shot("natija"); dump("result"); say("asked by macOS so far: \(asked)")

if scene != "dmg" {
    press(t("clean")); nap(1.2); shot("tasdiq"); dump("confirm")
    press(t("toTrash")); nap(1); shot("kochmoqda")
    _ = settle(60) { there(t("free"), t("done")) }; nap(2); shot("savatda"); dump("in the Trash"); facts("moved")
    press(t("back")); nap(4); prompts(); shot("qaytdi"); dump("after bring back"); facts("brought back")
    if !there(t("clean")) { dump("no clean button") }
    press(t("clean")); nap(1.2); press(t("toTrash")); _ = settle(60) { there(t("free"), t("done")) }; nap(2); facts("moved again")
    press(t("free")); nap(1.5); shot("butunlay"); dump("for good?")
    press(t("yes")); nap(1); shot("ochirilmoqda"); _ = settle(60) { there(t("done")) && !there(t("stop")) }; nap(2); shot("boshadi"); dump("erased"); facts("erased")
    press(t("done")); nap(2); shot("bosh-sahifa"); dump("home after")
}
// Every page, by the numbers of the menu.
for (n, code, name) in [(2, 19, "keraksiz"), (3, 20, "katta"), (4, 21, "ilovalar"), (5, 23, "disk")] {
    key(CGKeyCode(code), .maskCommand); nap(3); prompts(); _ = settle(45) { !there(t("stop")) }; nap(1.5); shot("sahifa-\(n)-\(name)"); dump(name)
}
key(3, .maskCommand); nap(2); shot("qidiruv"); dump("search")
key(40, .maskCommand); nap(2); shot("yordamchi"); dump("assistant")
key(43, .maskCommand); nap(2.5); shot("sozlamalar"); dump("settings"); key(13, .maskCommand); nap(1)
// The panel in the menu bar.
let menu = NSRunningApplication.runningApplications(withBundleIdentifier: "uz.chinni.app.menu").first?.processIdentifier ?? 0
say("menu bar app: \(menu)")
if menu != 0, let extra = get(AXUIElementCreateApplication(menu), "AXExtrasMenuBar"), let item = (get(extra as! AXUIElement, "AXChildren") as? [AXUIElement])?.first {
    let f = frame(item); say("item at \(f)"); click(CGPoint(x: f.midX, y: f.midY)); nap(3); shot("panel"); dump("panel", menu); key(53); nap(1)
}
say("asked by macOS in all: \(asked)"); say("crashes: \(sh("ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i chinni"))")
facts("end")
