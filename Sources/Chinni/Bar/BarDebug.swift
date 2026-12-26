#if DEBUG
import AppKit
import ChinniCore
import Darwin
import SwiftUI

/// Where the recording's own pointer is. Behind other windows SwiftUI takes no notice of a pointer, so what can be pointed at asks here as well.
@MainActor @Observable final class BarHand {
    static let shared = BarHand()
    fileprivate(set) var at: CGPoint?
}
struct PointedByHand: ViewModifier {
    let move: (CGPoint?) -> Void
    func body(content: Content) -> some View {
        content.background {
            if BarDebug.isPosing {
                GeometryReader { geo in
                    Color.clear.onChange(of: BarHand.shared.at) { _, p in
                        let f = geo.frame(in: .global)
                        move(p.flatMap { f.contains($0) ? CGPoint(x: $0.x - f.minX, y: $0.y - f.minY) : nil })
                    }
                }
            }
        }
    }
}

enum BarDebug {
    // MARK: Pictures

    /// `--bar CHINNI_BAR=mac|disk|disk+|…` shows only the panel, behind other windows and without a menu bar item.
    /// `CHINNI_BAR_DEMO=calm|idle|many|login|busy|full|filling|frozen|low` fills it with a made-up Mac instead of this one.
    static var isPosing: Bool { ProcessInfo.processInfo.environment["CHINNI_BAR"] != nil }

    @MainActor private static var stage: NSWindow?
    @MainActor static func pose(_ app: BarApp) {
        let env = ProcessInfo.processInfo.environment, model = app.model
        if let look = env["CHINNI_LOOK"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        let panel = BarPanel(model: model)
        panel.level = .normal
        // All but its last point beyond the edge of the screens: nobody has to look at it, and `screencapture -l` still takes the whole of it.
        panel.setFrameOrigin(NSPoint(x: (NSScreen.screens.map(\.frame.minX).min() ?? 0) - BarFrame.size.width + 1, y: 200))
        // The real pointer may be resting there and would light up a row in the picture.
        panel.ignoresMouseEvents = env["CHINNI_BAR_PLAY"] == nil
        panel.pretended = NSPoint(x: -100, y: -100)
        panel.orderBack(nil)
        stage = panel
        CubeSurface.drawsWhenCovered = true
        if let demo = env["CHINNI_BAR_DEMO"] { model.pretend(demo) } else { model.open(); model.rest() }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            // `CHINNI_BAR="home/light disk/dark"` shows them one after another, so that pictures need one start and not one each.
            let tour = (env["CHINNI_BAR"] ?? "").split(separator: " ").map { $0.split(separator: "/").map(String.init) }
            for (i, stop) in tour.enumerated() {
                if i > 0 { try? await Task.sleep(for: .seconds(4)) }
                if stop.count > 1 { NSApp.appearance = NSAppearance(named: stop[1] == "dark" ? .darkAqua : .aqua) }
                // A plus shows everything on that page.
                let isAll = stop[0].hasSuffix("+"), page = BarModel.Page(rawValue: isAll ? String(stop[0].dropLast()) : stop[0])
                model.go(page, all: isAll ? true : nil)
                if stop.count > 2, stop[2] == "week" { model.stretch = .week }
                if tour.count > 1 { FileHandle.standardError.write(Data("tour \(stop.joined(separator: "-"))\n".utf8)) }
            }
            if let film = env["CHINNI_BAR_PLAY"] { await Hand(panel: panel, model: model).play(film) }
        }
    }

    /// `CHINNI_BAR_TRY="click; wait 5; esc"` presses the real icon and keys, and writes down whether the panel is open.
    /// One that macOS opened gets no environment, so it takes the same words once from the setting `bar.try`.
    @MainActor static func tryOut(_ app: BarApp, _ item: NSStatusItem) {
        let left = UserDefaults(suiteName: BarControl.mainID)
        guard let play = ProcessInfo.processInfo.environment["CHINNI_BAR_TRY"] ?? left?.string(forKey: "bar.try") else { return }
        left?.removeObject(forKey: "bar.try")
        Task {
            try? await Task.sleep(for: .seconds(1))
            for step in play.split(separator: ";") {
                let w = step.split(separator: " ")
                switch w.first {
                case "click": item.button?.performClick(nil)
                case "wait": try? await Task.sleep(for: .seconds(Double(w[1]) ?? 1))
                case "login": app.model.setLogin(w[1] == "on")
                case "remove": BarControl.remove()
                case "tape": try? app.model.seconds(3600).map { "\($0.at.timeIntervalSince1970) \($0.span) \(Int($0.load * 100)) \($0.isFrozen)" }.joined(separator: "\n").write(toFile: String(w[1]), atomically: true, encoding: .utf8)
                case "esc":
                    guard let p = app.panel, let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: p.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53) else { break }
                    NSApp.sendEvent(e)
                default: break
                }
                try? await Task.sleep(for: .milliseconds(100))
                FileHandle.standardError.write(Data("\(step): panel \(app.panel == nil ? "closed" : "open, key \(app.panel!.isKeyWindow)")\n".utf8))
            }
        }
    }

    /// A hand that is not there: it sends the panel the same events a mouse and a keyboard would, without touching the real ones.
    /// `CHINNI_BAR_PLAY="move 96 260; wait 1; click; key down; pic"`, points from the top left corner of the panel.
    @MainActor final class Hand {
        private final class Arrow: NSImageView { override func hitTest(_ point: NSPoint) -> NSView? { nil } }
        private let panel: BarPanel, model: BarModel
        private var at = CGPoint(x: 300, y: 560)
        private let arrow = Arrow(image: NSCursor.arrow.image)
        init(panel: BarPanel, model: BarModel) {
            self.panel = panel; self.model = model
            arrow.frame.size = NSCursor.arrow.image.size
            arrow.wantsLayer = true
            panel.contentView?.addSubview(arrow)
            show()
        }
        private func show() {
            let spot = NSCursor.arrow.hotSpot
            // The hosting view counts from the top.
            arrow.setFrameOrigin(NSPoint(x: at.x - spot.x, y: at.y - spot.y))
            panel.pretended = NSPoint(x: at.x, y: BarFrame.size.height - at.y)
            BarHand.shared.at = at
        }
        private func send(_ type: NSEvent.EventType) {
            let place = NSPoint(x: at.x, y: BarFrame.size.height - at.y)
            guard let e = NSEvent.mouseEvent(with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0) else { return }
            if type == .mouseMoved { panel.contentView?.mouseMoved(with: e) } else { panel.sendEvent(e) }
        }
        private func glide(to end: CGPoint, over seconds: Double) async {
            let start = at, steps = max(1, Int(seconds * 60))
            for i in 1...steps {
                let x = Double(i) / Double(steps), eased = x * x * (3 - 2 * x)
                at = CGPoint(x: start.x + (end.x - start.x) * eased, y: start.y + (end.y - start.y) * eased)
                show(); send(.mouseMoved)
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
        func play(_ film: String) async {
            for step in film.split(separator: ";") {
                let w = step.split(separator: " ").map(String.init)
                func n(_ i: Int) -> Double { w.count > i ? Double(w[i]) ?? 0 : 0 }
                switch w[0] {
                case "wait": try? await Task.sleep(for: .seconds(n(1)))
                case "move": await glide(to: CGPoint(x: n(1), y: n(2)), over: n(3) > 0 ? n(3) : 0.55)
                case "press": send(.leftMouseDown)
                case "lift": send(.leftMouseUp)
                case "click": send(.leftMouseDown); try? await Task.sleep(for: .milliseconds(70)); send(.leftMouseUp)
                case "drag":
                    let start = at
                    send(.leftMouseDown)
                    for i in 1...40 { at = CGPoint(x: start.x, y: start.y + (n(1) - start.y) * Double(i) / 40); show(); send(.leftMouseDragged); try? await Task.sleep(for: .milliseconds(16)) }
                    try? await Task.sleep(for: .milliseconds(200))
                    send(.leftMouseUp)
                case "key":
                    let keys: [String: BarModel.Key] = ["up": .up, "down": .down, "left": .left, "right": .right, "enter": .enter, "space": .enter]
                    if let k = keys[w[1]] { model.key(k) }
                case "hide": arrow.isHidden = true
                // Whoever takes the pictures reads this and has a second for it.
                case "pic":
                    FileHandle.standardError.write(Data("pic\n".utf8))
                    try? await Task.sleep(for: .seconds(0.7))
                default: break
                }
            }
        }
    }

    /// `--glyphs <file>` puts the menu bar icon on one sheet: together and apart, large and as big as in a menu bar with a fine screen.
    @MainActor static func drawGlyphs(to file: URL) {
        let side = 160
        guard let c = CGContext(data: nil, width: side * 4, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        c.setFillColor(gray: 1, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: side * 4, height: side))
        c.translateBy(x: 0, y: CGFloat(side))
        c.scaleBy(x: 1, y: -1)
        for (i, isApart) in [false, true].enumerated() {
            BarGlyph.draw(in: c, CGRect(x: i * side * 2 + 16, y: 16, width: 128, height: 128), isApart: isApart)
            BarGlyph.draw(in: c, CGRect(x: i * side * 2 + side + 40, y: 62, width: 36, height: 36), isApart: isApart)
        }
        guard let art = c.makeImage(), let out = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(out, art, nil)
        CGImageDestinationFinalize(out)
    }

    // MARK: Figures

    /// `--record <seconds>` lets the recorder run and prints what it wrote down, then what that cost.
    static func record(_ seconds: Int) async {
        func usage() -> rusage_info_v6 {
            var r = rusage_info_v6()
            _ = withUnsafeMutablePointer(to: &r) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0) } }
            return r
        }
        func say(_ s: String) { FileHandle.standardOutput.write(Data((s + "\n").utf8)) }
        let r = Recorder()
        r.start()
        // Getting to know everybody costs a little once and is not part of the daily bill.
        try? await Task.sleep(for: .seconds(4))
        let a = usage(), from = Date.now
        var shown = 0
        let isQuiet = ProcessInfo.processInfo.environment["CHINNI_QUIET"] != nil
        for i in 1...max(1, seconds / 10) {
            try? await Task.sleep(for: .seconds(10))
            if isQuiet { continue }
            for s in r.series(last: 10) {
                guard let m = r.moment(at: s.at.addingTimeInterval(-0.2)) else { continue }
                func top(_ w: (Program) -> Double, _ f: (Program) -> String) -> String { m.busiest(by: w).prefix(3).map { "\($0.name)\($0.inside.isEmpty ? "" : "(" + $0.inside.joined(separator: ",") + ")") \(f($0))" }.joined(separator: ", ") }
                say("\(s.at.formatted(.dateTime.hour().minute().second())) \(s.isFrozen ? "FROZEN \(s.span) " : "")load \(Int(s.load * 100)) mem \(Format.size(s.memory)) swap \(Int(s.swapped / 1e6)) disk \(Int(s.disk / 1e6)) net \(Int(s.network / 1e3))K \(s.watts.map { Int($0) } ?? -1) W \(m.strain) | \(top({ $0.cpu }) { String(format: "%.2f", $0.cpu) }) | \(top({ $0.disk }) { "\(Int($0.disk / 1e6))" }) | \(top({ $0.network }) { "\(Int($0.network / 1e3))K" }) | \(top({ Double($0.memory) }) { Format.size($0.memory) + ($0.grown > 0 ? "+\($0.grown / 1_000_000)" : "") })")
                shown += 1
            }
            _ = i
        }
        let b = usage(), all = r.series(last: -from.timeIntervalSinceNow)
        var t = mach_timebase_info(); mach_timebase_info(&t)
        let k = Double(t.numer) / Double(t.denom) / 1e6, spent = Double(b.ri_user_time + b.ri_system_time - a.ri_user_time - a.ri_system_time) * k
        say("cost: \(all.count) seconds, processor \(spent / Double(all.count)) ms a second, \(Double(b.ri_energy_nj - a.ri_energy_nj) / 1e6 / Double(all.count)) mJ a second, wakes \(Double(b.ri_interrupt_wkups - a.ri_interrupt_wkups) / Double(all.count)), memory \(b.ri_phys_footprint / 1000) KB (before \(a.ri_phys_footprint / 1000))")
        for f in r.freezes(last: 3600) { say("freeze \(f.began) \(f.length) \(f.moment.strain) \(f.moment.culprit?.name ?? "-")") }
    }

    /// `--vitals` prints what the menu bar would know, and what knowing it costs.
    static func print() async {
        func say(_ s: String) { Swift.print(s) }
        func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); func t(_ v: timeval) -> Double { Double(v.tv_sec) + Double(v.tv_usec) / 1e6 }; return t(r.ru_utime) + t(r.ru_stime) }
        let m = Monitor()
        m.begin()
        var v = await m.look()
        for i in 0..<8 {
            try? await Task.sleep(for: .seconds(1))
            let c = cpu(), t = ContinuousClock.now
            v = await m.look()
            say("look \(i): \(ContinuousClock.now - t), cpu \(((cpu() - c) * 1000).rounded()) ms")
        }
        say("load \(v.load.total) \(v.load.cores.map { Int($0 * 100) })")
        say("memory \(v.memory)")
        say("sensors \(v.sensors)")
        say("battery \(v.battery.map { "\($0)" } ?? "-")")
        say("network \(v.network)")
        say("disk \(v.disk.map { "\($0)" } ?? "-") thermal \(v.thermal.rawValue)")
        for p in v.programs.prefix(10) { say("  mem \(Format.size(p.memory)) cpu \(Int(p.cpu * 100)) W \(p.power) n \(p.processes) sys \(p.isSystem) \(p.name)") }
        for p in v.programs.sorted(by: { $0.cpu > $1.cpu }).prefix(10) { say("  cpu \(Int(p.cpu * 100)) mem \(Format.size(p.memory)) n \(p.processes) sys \(p.isSystem) \(p.name)") }
        for b in v.benches { say("bench \(b.name) \(Format.size(b.memory)) cpu \(Int(b.cpu * 100)) sessions \(b.sessions) wt \(b.worktrees) \(b.tools.map { "\($0.tool.rawValue)×\($0.count)" })") }
        for l in v.listeners { say("port \(l.port) \(l.tool.rawValue) \(l.name) \(l.project ?? "-") used \(l.isUsed) local \(l.isLocal) \(Int(-l.started.timeIntervalSinceNow / 3600)) h \(Format.size(l.memory))") }
        for w in v.wakers { say("waker \(w)") }
        say("diagnosis \(v.diagnosis)")
        let t = ContinuousClock.now
        let s = await m.slow()
        say("slow in \(ContinuousClock.now - t): \(s.health as Any) \(s.drive as Any) \(s.firewall as Any) gadgets \(s.gadgets.map { "\($0.kind) \($0.charge as Any) \($0.caseCharge as Any)" })")
    }
}

extension BarModel {
    /// A Mac that does not exist, for pictures that may be shown to others.
    func pretend(_ mood: String) {
        asksAboutLogin = mood == "login"
        let busy = mood == "busy", gb: Int64 = 1_000_000_000, v = BarDebug.vitals(mood)
        var slow = Slow()
        slow.health = BatteryHealth(capacity: 91, needsService: false)
        slow.drive = DriveHealth(worn: 4, written: 38_400 * gb, warns: false)
        slow.gadgets = [Gadget(id: "1", name: "AirPods Pro", kind: .headphones, charge: 64, caseCharge: 80), Gadget(id: "2", name: "Magic Mouse", kind: .mouse, charge: mood == "low" ? 12 : 41),
                        Gadget(id: "3", name: BarDebug.word("Zaxira disk", "Резервный диск", "Backup disk"), kind: .disk, space: DiskSpace(total: 2000 * gb, free: 640 * gb), volume: URL(filePath: "/Volumes/zaxira"))]
        slow.firewall = true
        let today = DiskHistory.day(), free = v.disk?.free ?? 0
        let days = (0..<24).map { (i: Int) -> DiskHistory.Day in
            let before = Int64(23 - i) * 41 * gb / 10, wobble = Int64(i * 7 % 5) * gb
            return DiskHistory.Day(day: today - 23 + i, free: free + before + wobble)
        }
        let growers = [(DiskOwner.program("Xcode"), 14.2), (.worktrees, 6.1), (.place("~/Movies"), 4.4), (.program("Docker"), 2.3)].map { DiskSum(owner: $0, added: Int64($1 * 1e9), removed: 0, peak: today - 3, place: nil) }
        let seconds = BarDebug.hour(busy: busy, frozen: mood == "frozen")
        pose(v, slow: slow, history: DiskHistory(days), trash: 12 * gb, junk: JunkNote(at: .now, bytes: 16_400_000_000), idle: BarDebug.idle(mood), seconds: seconds, moment: { BarDebug.moment($0, of: v) }, growers: growers)
    }
}

extension BarDebug {
    /// An hour that never was. `frozen` has the Mac stand still twenty seconds ago.
    static func hour(busy: Bool, frozen: Bool) -> [Second] {
        (0..<3600).compactMap { i -> Second? in
            let ago = Double(3599 - i), x = Double(i)
            var s = Second()
            s.at = Date(timeIntervalSinceNow: -ago)
            let rough = 0.030 * sin(x * 1.7) + 0.022 * sin(x * 0.61) + 0.015 * sin(x * 2.9), slow = 0.05 * sin(x / 47) + 0.04 * sin(x / 171)
            func hill(_ at: Double, _ wide: Double, _ high: Double) -> Double { high * exp(-pow((ago - at) / wide, 2)) }
            s.load = 0.13 + slow + rough + hill(168, 9, 0.44) + hill(905, 40, 0.5) + hill(2350, 70, 0.35) + (busy ? 0.55 : 0)
            var memory = (busy ? 14.6e9 : 8.4e9) + 2.4e8 * sin(x / 80) + 1.6e9 * max(0, min(1, (900 - ago) / 300))
            s.read = max(0, 4e6 + 3e6 * sin(x / 3.1)) + hill(168, 7, 2.4e8); s.written = max(0, 2e6 * sin(x / 5.3)) + hill(420, 12, 1.2e8)
            s.down = max(0, 1.6e6 + 1.3e6 * sin(x / 6) + 8e5 * sin(x / 1.9)) + hill(95, 12, 2.1e7); s.up = 1.4e5
            if frozen {
                // The look that should have come in between never did.
                if ago > 20, ago < 23 { return nil }
                if ago >= 20, ago < 34 { s.load = 0.97 - 0.02 * abs(sin(x)); memory += 2.6e9; s.read += 3.1e8 }
                if ago < 20 { memory += 2.4e9 * exp(-(20 - ago) / 9); s.load += 0.5 * exp(-(20 - ago) / 3) }
                if ago == 20 { s.isFrozen = true; s.span = 3; s.swapped = 0 }
            }
            s.tools = max(0.02, 0.05 + rough / 3 + hill(168, 11, 0.3) + hill(52, 8, 0.16) + (busy ? 0.4 : 0) + (frozen && ago >= 20 && ago < 34 ? 0.62 : 0))
            s.load = min(1, max(0.02, s.load, s.tools)); s.memory = Int64(memory); s.watts = 5 + 34 * s.load
            return s
        }
    }
    static func moment(_ s: Second, of v: Vitals) -> Moment {
        func program(_ pid: pid_t, _ name: String, _ bundle: String, _ cpu: Double, _ memory: Double, disk: Double = 0, net: Double = 0, inside: [String] = [], grown: Double = 0, tool: Tool? = nil, isSystem: Bool = false) -> Program {
            var p = Program(id: .init(pid: pid, start: 1), name: name, bundle: bundle, cpu: cpu * s.load * 10, memory: Int64(memory * 1e9), isSystem: isSystem, tool: tool)
            p.disk = s.disk * disk; p.network = s.network * net; p.inside = inside; p.grown = Int64(grown * 1e9)
            return p
        }
        let hard = s.load > 0.5
        let all = [program(14, "Xcode", "/Applications/Xcode.app", hard ? 0.71 : 0.12, hard ? 4.0 : 1.4, disk: 0.78, inside: hard ? ["swift"] : [], grown: hard ? 2.6 : 0),
                   program(12, "Safari", "/Applications/Safari.app", hard ? 0.09 : 0.34, 2.6, disk: 0.05, net: 0.86), program(16, "WindowServer", "", hard ? 0.06 : 0.18, 0.4, isSystem: true),
                   program(11, "claude", "", 0.05, 1.9, disk: 0.04, net: 0.10, tool: .claude), program(1, "kernel_task", "", 0.05, 0.6, disk: 0.09, isSystem: true),
                   program(15, "Music", "/System/Applications/Music.app", 0.02, 0.4, net: 0.04), program(99, "Preview", "/System/Applications/Preview.app", 0.01, 0.3)]
        return Moment(second: s, strain: s.load > 0.85 ? .processor : .none, programs: all)
    }
}

extension BarDebug {
    /// Names on the made-up Mac are not texts of the app, so they stay out of `Translations`.
    static func word(_ uz: String, _ ru: String, _ en: String) -> String { switch Language.current { case .uz: uz; case .ru: ru; case .en: en } }

    /// Open since the morning and looked at by nobody.
    static func idle(_ mood: String) -> [Idler] {
        guard ["calm", "idle", "many"].contains(mood) else { return [] }
        func app(_ pid: pid_t, _ name: String, _ memory: Double) -> Idler { .app(Program(id: .init(pid: pid, start: 1), name: name, bundle: "/System/Applications/\(name).app", cpu: 0, memory: Int64(memory * 1e9), isSystem: false)) }
        let few = [app(21, "Photos", 1.1), app(22, "Maps", 0.7), app(23, "Notes", 0.5)]
        return mood == "calm" ? [] : mood == "idle" ? few : few + [app(24, "Books", 0.4), app(25, "Preview", 0.3), app(26, "Podcasts", 0.2)]
    }

    static func vitals(_ mood: String) -> Vitals {
        var v = Vitals()
        let shop = word("dokon-sayti", "shop-site", "shop-site"), phone = word("mobil-ilova", "mobile-app", "mobile-app")
        let gb: Int64 = 1_000_000_000
        func program(_ pid: pid_t, _ name: String, _ bundle: String, _ cpu: Double, _ memory: Double, _ power: Double, tool: Tool? = nil, project: String? = nil, isSystem: Bool = false) -> Program {
            Program(id: .init(pid: pid, start: 1), name: name, bundle: bundle, cpu: cpu, memory: Int64(memory * 1e9), power: power, isSystem: isSystem, tool: tool, project: project)
        }
        let busy = mood == "busy"
        v.load = ProcessorLoad(user: busy ? 0.78 : 0.09, system: busy ? 0.14 : 0.04, cores: busy ? [0.99, 0.96, 0.93, 0.9, 0.99, 0.96, 0.93, 0.9, 0.99, 0.96] : [0.3, 0.26, 0.12, 0.2, 0.08, 0.05, 0.16, 0.03, 0.02, 0.06])
        v.memory = MemoryState(total: 17_179_869_184, apps: (busy ? 8 : 5) * gb, wired: 26 * gb / 10, compressed: (busy ? 4 : 1) * gb, cached: (busy ? 2 : 5) * gb, swap: busy ? 93 * gb / 10 : 0, pressure: busy ? .tight : .calm)
        v.sensors = SensorReading(chip: busy ? 78 : 44, battery: 33, drive: 37, fans: busy ? [3120, 3340] : [0, 0], watts: busy ? 41 : 9.4)
        v.battery = BatteryState(charge: 73, isPluggedIn: false, isCharging: false, minutes: 312, cycles: 184, watts: -9.4)
        v.network = NetworkState(link: .wifi, security: .good, securityName: "WPA3", signal: 0.8, rate: 866, address: "192.168.1.24", down: 2.4e6, up: 1.8e5)
        v.network.router = "192.168.1.1"; v.network.names = ["1.1.1.1"]
        v.disk = DiskSpace(total: 994 * gb, free: mood == "full" ? 3 * gb : mood == "filling" ? 38 * gb : busy ? 78 * gb : 412 * gb)
        v.booted = Date(timeIntervalSinceNow: -4 * 86_400)
        v.programs = [
            program(11, "claude", "", busy ? 4.1 : 0.2, 4.2, busy ? 12 : 0.6, tool: .claude), program(12, "Safari", "/Applications/Safari.app", 0.3, 2.6, 0.9),
            program(13, "node", "", 0.2, 1.9, 0.2, tool: .next, project: shop), program(14, "Xcode", "/Applications/Xcode.app", 0.1, 1.4, 0.3),
            program(15, "Music", "/System/Applications/Music.app", 0.05, 0.4, 0.2), program(16, "WindowServer", "", 0.25, 0.3, 0, isSystem: true),
        ]
        v.benches = [
            Bench(folder: "/p/\(shop)", name: shop, cpu: busy ? 3.6 : 0.2, memory: 31 * gb / 10, sessions: 2, worktrees: 2, tools: [.init(tool: .next, count: 2, memory: 19 * gb / 10, cpu: 0.2), .init(tool: .claude, count: 2, memory: gb, cpu: 3)]),
            Bench(folder: "/p/\(phone)", name: phone, cpu: 0.4, memory: 22 * gb / 10, sessions: 1, worktrees: 0, tools: [.init(tool: .swift, count: 3, memory: gb, cpu: 0.4)]),
            Bench(folder: Bench.containers, name: "containers", cpu: 0.1, memory: 18 * gb / 10, sessions: 0, worktrees: 0, tools: []),
        ]
        func listener(_ port: Int, _ tool: Tool, _ project: String?, hours: Double, _ memory: Int64, isUsed: Bool) -> Listener {
            Listener(port: port, process: .init(pid: pid_t(port), start: 1), tool: tool, name: tool.title, project: project, started: Date(timeIntervalSinceNow: -hours * 3600), memory: memory, isUsed: isUsed, isLocal: true)
        }
        v.listeners = [listener(3000, .next, shop, hours: 3, 19 * gb / 10, isUsed: true), listener(3306, .database, nil, hours: 98, gb / 2, isUsed: false),
                       listener(5173, .vite, word("eski-loyiha", "old-project", "old-project"), hours: 74, gb / 4, isUsed: false)]
        v.wakers = [Waker(pid: 15, name: "Music", since: Date(timeIntervalSinceNow: -5400), keepsScreen: false)]
        var s = Diagnosis.Signs()
        s.load = v.load.total; s.cores = 10; s.memory = v.memory; s.disk = v.disk; s.programs = v.programs; s.benches = v.benches; s.listeners = v.listeners
        if busy { s.memory.pressure = .calm }
        v.signs = s
        v.diagnosis = .of(s)
        return v
    }
}
#endif
