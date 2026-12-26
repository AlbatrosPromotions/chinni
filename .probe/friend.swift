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
    if scene == "large", words == ["В Корзину"], let last = all.last(where: { $0.role == "AXButton" && $0.on }) { return last }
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
func open(_ p: String) -> String { let fd = Darwin.open(p, O_RDONLY | O_NONBLOCK); defer { if fd >= 0 { close(fd) } }; return fd >= 0 ? "open" : String(cString: strerror(errno)) }
func facts(_ title: String) {
    if ["closed", "shut"].contains(scene) { say("guards: " + [home + "/Library/Application Support/com.apple.TCC/TCC.db", "/Library/Application Support/com.apple.TCC/TCC.db", home + "/.Trash"].map(open).joined(separator: " | ")) }
    say("FILES \(title): " + files.map { "\(FileManager.default.fileExists(atPath: home + "/" + $0) ? "+" : "-")\($0)" }.joined(separator: "  "))
    say("free: \(sh("df -k / | tail -1 | awk '{print $4}'")) KB, trash: \(sh("sudo ls -A ~/.Trash 2>&1 | tr '\\n' ';'"))")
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
    // The corrected app, built here from the branch, in place of the released one.
    if FileManager.default.fileExists(atPath: "dist/Cubeam.app") { sh("rm -rf \(app); ditto dist/Cubeam.app \(app)"); say("the corrected build is in place") }
}
// GitHub's Macs run without SIP, so macOS guards nothing there. File permissions stand in for a Mac where the access was not given:
// the Trash cannot be listed, but what lies in it by name can be moved.
if ["closed", "shut"].contains(scene) {
    // The TCC folder of the person goes to root, or the person's own tccd opens it again; the Trash is only closed for listing.
    say("closing: " + sh("mkdir -p ~/.Trash; chmod +a 'user:runner deny list' ~/.Trash; T=~/Library/'Application Support'/com.apple.TCC; sudo chown root:wheel $T; sudo chmod 700 $T; sudo chmod 700 /Library/'Application Support'/com.apple.TCC; ls ~/.Trash $T/ /Library/'Application Support'/com.apple.TCC/ 2>&1 | head -5"))
    if scene == "shut" { say(sh("chmod 000 ~/Documents ~/Desktop ~/Downloads; ls ~/Documents 2>&1")) }
}
sh("open '\(app)' > /dev/null 2>&1 &"); say("opened \(app)")
_ = settle(30) { mainPid != 0 && !things(mainPid).isEmpty }
nap(3); say("main app: \(mainPid) \(sh("ps -o command= -p \(mainPid)"))"); shot("salom"); dump("welcome")
facts("before")
if scene == "later" { press(t("later")) ; nap(2); shot("keyinroq"); dump("home before any check"); press(lang == "ru" ? "Проверить" : "Scan") } else { press(t("first")) }
nap(1.5); shot("tekshiruv"); dump("checking")
say("checked: \(settle(120) { there(t("clean"), t("again")) && !there(t("stop")) })"); nap(1.5); prompts(); shot("natija"); dump("result"); say("asked by macOS so far: \(asked)")

if ["allow", "deny", "later", "closed", "shut"].contains(scene) {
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
func page(_ code: Int, _ name: String) { key(CGKeyCode(code), .maskCommand); nap(2.5); prompts(); _ = settle(40) { !there(t("stop")) }; nap(1); shot(name); dump(name) }
func step(_ w: String, _ name: String, _ wait: Double = 1.5, exact: Bool = true) { press(w, wait: 5, exact: exact); nap(wait); prompts(); shot(name); dump(name) }
func thing(_ w: String) -> String { sh("sudo ls -d \(w) 2>&1") }
switch scene {
case "panel": break
case "apps":
    page(21, "ilovalar"); step("Всё", "ilovalar-royxat"); step("Sinov", "ilova-tanlandi", exact: false); step("В Корзину", "ilova-tasdiq", exact: false); step("В Корзину", "ilova-savatda", 5)
    say(thing("/Applications/Sinov.app ~/Library/Preferences/com.example.sinov.plist ~/Library/'Application Support'/com.example.sinov")); step("Вернуть", "ilova-qaytdi", 4)
    say(thing("/Applications/Sinov.app ~/Library/Preferences/com.example.sinov.plist ~/Library/'Application Support'/com.example.sinov"))
    key(53); nap(1); dump("after escape")
case "large":
    page(20, "katta"); step("Давно не открывали", "katta-royxat"); step("Otpusk", "katta-tanlandi", exact: false); step("В Корзину", "katta-tasdiq", exact: false); step("В Корзину", "katta-savatda", 4); facts("large moved"); step("Вернуть", "katta-qaytdi", 4); facts("large back")
    key(20, .maskCommand); nap(2); step("Найти и дубликаты", "nusxa-qidiruv", 6); step("Дубликаты", "nusxa-royxat", 2, exact: false)
case "disk":
    page(23, "disk"); press("Проверить", wait: 5); nap(1); shot("disk-olchov"); dump("measuring"); _ = settle(40) { !there(t("stop")) }; nap(2); shot("disk-natija"); dump("disk measured"); step("История", "disk-tarix", 2)
    key(3, .maskCommand); nap(1.5); step("что можно удалить", "qidiruv-natija", 4); step("старые видео больше 1 ГБ", "qidiruv-yoq", 3)
    key(18, .maskCommand); nap(1.5); step("Оставить отзыв", "fikr", 2); key(53); nap(1)
default:
    for (code, name) in [(19, "keraksiz"), (20, "katta"), (21, "ilovalar"), (23, "disk")] { page(code, name) }
}
if ["apps", "large"].contains(scene) == false { key(43, .maskCommand); nap(2); shot("sozlamalar"); dump("settings"); key(13, .maskCommand); nap(1) }
// The panel in the menu bar.
let menu = NSRunningApplication.runningApplications(withBundleIdentifier: "uz.chinni.app.menu").first?.processIdentifier ?? 0
say("menu bar app: \(menu)")
if menu != 0, let extra = get(AXUIElementCreateApplication(menu), "AXExtrasMenuBar"), let item = (get(extra as! AXUIElement, "AXChildren") as? [AXUIElement])?.first {
    let f = frame(item); say("item at \(f)")
    func seen() -> String { ((CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []).filter { $0[kCGWindowOwnerPID as String] as? pid_t == menu }.map { "\($0[kCGWindowBounds as String] ?? "")" }.joined(separator: " ").replacingOccurrences(of: "\n", with: "") }
    func watch(_ name: String, _ how: () -> Void) {
        let before = Date(); var last = "?"
        DispatchQueue.global().async { while Date().timeIntervalSince(before) < 2.5 { let now = seen(); if now != last { say(String(format: "  %.2f %@", Date().timeIntervalSince(before), now.isEmpty ? "no panel" : now)); last = now }; usleep(20_000) } }
        say("panel by \(name)"); how(); nap(2.8); shot("panel-" + name)
    }
    let at = CGPoint(x: f.midX, y: f.midY)
    func real(_ hold: useconds_t) {
        let src = CGEventSource(stateID: .hidSystemState)
        for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: at, mouseButton: .left); e?.setIntegerValueField(.mouseEventClickState, value: 1); e?.post(tap: .cghidEventTap); usleep(t == .mouseMoved ? 400_000 : hold) }
    }
    // A bare icon of our own beside it, pressed the same way: does the click get lost there as well?
    if scene == "panel" {
        FileManager.default.createFile(atPath: out + "/hits.txt", contents: nil)
        let other = Process(); other.executableURL = URL(filePath: FileManager.default.currentDirectoryPath + "/in/control"); other.arguments = [out + "/hits.txt"]; try? other.run(); nap(3)
        func place(_ pid: pid_t) -> CGPoint { guard let bar = get(AXUIElementCreateApplication(pid), "AXExtrasMenuBar"), let i = (get(bar as! AXUIElement, "AXChildren") as? [AXUIElement])?.first else { return .zero }; let f = frame(i); return CGPoint(x: f.midX, y: f.midY) }
        func good(_ p: CGPoint) {
            let src = CGEventSource(stateID: .hidSystemState)
            for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left); e?.setIntegerValueField(.mouseEventClickState, value: 1); e?.post(tap: .cghidEventTap); usleep(t == .mouseMoved ? 400_000 : 90_000) }
        }
        func hits() -> Int { (try? Data(contentsOf: URL(filePath: out + "/hits.txt")).count) ?? -1 }
        func open() -> Bool { !things(menu).isEmpty }
        func round(_ name: String) {
            for i in 1...2 {
                let was = hits(), p = place(other.processIdentifier); good(p); nap(1); say("\(name) \(i): bare icon at \(Int(p.x)): \(hits() - was) hits")
                let q = place(menu); good(q); nap(1.2); say("\(name) \(i): Cubeam at \(Int(q.x)): panel \(open())"); if open() { shot("round-\(name)-\(i)"); key(53); nap(1); if open() { key(53); nap(1) } }
            }
        }
        say("in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "")"); round("first")
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate(); nap(1.5)
        say("in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "")"); round("finder")
        good(CGPoint(x: 860, y: 14)); nap(1.5); shot("switches"); key(53); nap(1); round("after-switches")
        other.terminate()
    }
    if things(menu).isEmpty { watch("counted") { real(90_000) } }
    if things(menu).isEmpty { watch("quick") { real(15_000) } }
    if things(menu).isEmpty { watch("held") { real(500_000) } }
    if things(menu).isEmpty { say("press: \(AXUIElementPerformAction(item, "AXPress" as CFString).rawValue)"); nap(0.6); say("after the press: \(seen())"); shot("panel-3"); nap(2); shot("panel-4") }
    dump("panel", menu)
    if find(["Память"], menu, exact: false) != nil { press("Память", pid: menu, wait: 3, exact: false); nap(2); shot("panel-xotira"); dump("panel memory", menu) }
    key(53); nap(1)
}
say("asked by macOS in all: \(asked)"); say("crashes: \(sh("ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i chinni"))")
facts("end")
