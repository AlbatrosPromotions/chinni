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

// MARK: Opened from the install window
let volume = "/Volumes/Cubeam/Cubeam.app", installed = "/Applications/Cubeam.app"
let W: [String: [String]] = [
    "move": ["Перенесите Cubeam", "Move Cubeam to Applications"], "window": ["Открыть окно установки", "Open the install window"],
    "have": ["Cubeam уже установлен", "Cubeam is already installed"], "open": ["Открыть установленный", "Open the installed one"], "update": ["Обновить", "Update"]]
func w(_ k: String) -> String { W[k]![lang == "ru" ? 0 : 1] }
var menuPid: pid_t { NSRunningApplication.runningApplications(withBundleIdentifier: "uz.chinni.app.menu").first?.processIdentifier ?? 0 }
func path(_ pid: pid_t) -> String { pid == 0 ? "-" : sh("ps -o command= -p \(pid)") }
func start(_ app: String, _ name: String) {
    sh("open '\(app)' > /dev/null 2>&1 &")
    _ = settle(30) { mainPid != 0 && !things(mainPid).isEmpty }; nap(5); state(name)
}
func state(_ name: String) {
    say("== \(name): move \(there(w("move"))), already installed \(there(w("have"))), menu bar app \(menuPid != 0), runs \(path(mainPid)), menu \(path(menuPid))"); shot(name); dump(name)
}
func leave() { NSRunningApplication.runningApplications(withBundleIdentifier: "uz.chinni.app").forEach { $0.terminate() }; _ = settle(10) { mainPid == 0 }; sh("pkill -f ChinniMenu"); nap(1) }
func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }
func drag() {
    sh("open /Volumes/Cubeam"); nap(3)
    let finder = pids("Finder.app/Contents/MacOS/Finder").first ?? 0
    let at = things(finder).first { $0.role == "AXWindow" }?.frame ?? .zero; say("install window at \(at)")
    let from = CGPoint(x: at.minX + 170, y: at.minY + 28 + 138), to = CGPoint(x: at.minX + 510, y: from.y)
    func send(_ t: CGEventType, _ p: CGPoint) { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(30_000) }
    send(.mouseMoved, from); usleep(300_000); send(.leftMouseDown, from); usleep(400_000)
    for i in 1...40 { send(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * CGFloat(i) / 40, y: from.y)) }
    usleep(900_000); send(.leftMouseUp, to)
    let landed = settle(20) { FileManager.default.fileExists(atPath: installed + "/Contents/MacOS/Chinni") }; nap(3); say("dragged: \(landed)"); shot("sudraldi")
    if !landed { sh("ditto \(volume) \(installed)"); say("copied by hand instead") }
}

if scene == "update" {
    sh("ditto \(volume) \(installed)")
    start(installed, "eski-versiya")
    press(t("later")); nap(3); shot("bosh-sahifa"); dump("home with the update note")
    press("0.11.4", wait: 30, exact: false); nap(2); shot("yangilanish"); press(w("update"))
    let was = mainPid
    say("updated: \(settle(90) { mainPid != 0 && mainPid != was && !things(mainPid).isEmpty })"); nap(5)
    say("version: \(sh("defaults read \(installed)/Contents/Info CFBundleShortVersionString")), image still there: \(FileManager.default.fileExists(atPath: volume)), xattr: \(sh("xattr -l \(installed)"))")
    state("yangilandi"); leave(); start(installed, "yangilangandan-keyin-yana")
} else {
    start(volume, "oynadan")
    press(w("window")); nap(3); say("left: \(mainPid == 0), in front: \(front())"); shot("oynaga-qaytdi")
    drag(); start(installed, "applicationsdan"); leave()
    start(volume, "oynadan-yana")
    press(w("open")); nap(1); _ = settle(20) { mainPid != 0 && !things(mainPid).isEmpty }; nap(5); state("ornatilgani-ochildi"); leave()
    // As it comes from the site: marked as downloaded, so macOS runs it from a hidden copy. "Approved" (0040) stands in for Apple's check of a released build.
    sh("rm -rf \(installed); hdiutil detach -force /Volumes/Cubeam; xattr -w com.apple.quarantine '00c3;\(String(Int(Date().timeIntervalSince1970), radix: 16));Safari;\(UUID().uuidString)' in/Cubeam.dmg; hdiutil attach in/Cubeam.dmg"); nap(2)
    say("marks: \(sh("xattr -l \(volume)"))")
    start(volume, "yuklangan-oynadan"); say(sh("mount | grep -i transloc"))
    if mainPid == 0 || !path(mainPid).contains("AppTranslocation") { say("no hidden copy this way: \(sh("in/place \(volume) keep"))"); leave(); start(sh("in/place \(volume) keep | sed -n 's/^hidden //p'"), "yashirin-nusxa") }
    press(t("later")); nap(2); state("keyinroq-bosildi")
    press(lang == "ru" ? "Проверить" : "Scan"); say("checked: \(settle(120) { there(t("clean"), t("again")) && !there(t("stop")) })"); nap(1); shot("tekshirildi"); leave()
    // The same hidden copy, but of the one in Applications: nothing to say there.
    sh("ditto \(volume) \(installed)"); say("marks: \(sh("xattr -l \(installed)"))"); start(installed, "applicationsdan-belgili")
}
say("crashes: \(sh("ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i chinni"))")
