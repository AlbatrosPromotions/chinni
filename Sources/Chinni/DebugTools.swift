#if DEBUG
import AppKit
import ChinniCore
import MetalKit
import SwiftUI

/// Only in debug builds: icon drawing and a scripted walk for screenshots.
@MainActor enum DebugTools {
    static func runIfAsked() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--bar-art"), args.count > i + 1 { BarDebug.paint(to: URL(filePath: args[i + 1])); exit(0) }
        if args.contains("--copies") { countCopies() }
        if args.contains("--agents") { countAgents() }
        if let i = args.firstIndex(where: { $0 == "--muzlat" || $0 == "--erit" }), args.count > i + 1 { freeze(args[i + 1], back: args[i] == "--erit") }
        if args.contains("--history") { readHistory() }
        if let i = args.firstIndex(of: "--naqsh"), args.count > i + 1 { drawPlates(to: URL(filePath: args[i + 1])); exit(0) }
        if let i = args.firstIndex(of: "--ayoz"), args.count > i + 1 { drawFrost(to: URL(filePath: args[i + 1])); exit(0) }
        if let i = args.firstIndex(of: "--glyphs"), args.count > i + 1 { BarDebug.drawGlyphs(to: URL(filePath: args[i + 1])); exit(0) }
        if let i = args.firstIndex(of: "--card"), args.count > i + 1 { drawCard(to: URL(filePath: args[i + 1])) }
        if args.contains("--inside") { measureInside() }
        guard let i = args.firstIndex(of: "--icon"), args.count > i + 1 else { return }
        drawIcon(to: URL(filePath: args[i + 1]))
        exit(0)
    }

    /// Is an opened piece the same on the left and on the right, and does every name fit, whatever was found and however large the window? Nothing is shown.
    private static func measureInside() -> Never {
        var wrong: [String] = [], count = 0
        let sizes = [CGSize(width: 980, height: 660), CGSize(width: 1120, height: 740), CGSize(width: 1440, height: 900), CGSize(width: 1800, height: 1130)]
        let weights: [[Float]] = [[15.1, 8.1, 2.9, 0.3], [0.2, 0.1, 0.05, 0.02], [180, 0.4, 0.3, 0.01], [60, 58, 55, 50], [9, 0, 0, 0]]
        var all: [(String, InsideFacts)] = []
        for w in weights { for n in 0...4 { for hasRest in [true, false] { for hasIce in n % 2 == 1 || n > 2 ? [false] : [false, true] {
            var f = InsideFacts(from: hasIce ? .ice : .agents)
            f.parts = w.prefix(n).map { .init(sign: .check, gb: $0) }
            (f.hasRest, f.hasIce, f.isWhole) = (hasRest && n + (hasIce ? 1 : 0) > 0, hasIce, w.prefix(n).allSatisfy { $0 == 0 })
            all.append(("\(n) of \(w)\(hasRest ? " and the rest" : "")\(hasIce ? " beside ice" : "")", f))
        } } } }
        for n in 1...8 { for skew in [0, 0.5, 2.0] {
            let raw = (1...n).map { pow(Float($0), -Float(skew)) } + [0.2], sum = raw.reduce(0, +)
            var f = InsideFacts(from: .disk)
            f.layers = raw.enumerated().map { .init(id: $0, share: $1 / sum, isFree: $0 == n) }
            all.append(("\(n) layers, \(skew)", f))
        } }
        for size in sizes { for (name, facts) in all {
            count += 1
            func check(_ isRight: Bool, _ word: String) { if !isRight { wrong.append("\(Int(size.width))x\(Int(size.height)), \(name): \(word)") } }
            let body = InsideBody.rest(facts, size: size), camera = CubeCamera(size: size), at = CubeLayout(size), middle = size.width / 2
            let reaches = body.stands.map { body.reach($0, in: camera) }, whole = reaches.reduce(CGRect.null) { $0.union($1) }
            check(body.isResting, "is not at rest")
            check(abs(whole.midX - middle) < 0.7, "the cube stands \(whole.midX - middle) from the middle")
            // What stands left and right of the front edge has one outline.
            func pillar(_ left: Bool) -> CGRect { zip(body.stands, reaches).reduce(CGRect.null) { $1.0.seat.x != $1.0.seat.z && ($1.0.seat.x < $1.0.seat.z) == left ? $0.union($1.1) : $0 } }
            let l = pillar(true), r = pillar(false)
            if !l.isNull || !r.isNull { check(abs(l.minY - r.minY) < 0.7 && abs(l.maxY - r.maxY) < 0.7 && abs(l.width - r.width) < 0.7, "the sides differ: \(l) \(r)") }
            let labels = InsideBody.labels(facts, size: size), left = labels.filter { $0.side == .left }, right = labels.filter { $0.side == .right }
            for a in left where facts.layers.isEmpty && facts.parts.count != 1 {
                check(right.contains { abs($0.at.y - a.at.y) < 0.7 && abs((middle - a.at.x) - ($0.at.x - middle)) < 0.7 }, "a name at the left has none across from it")
            }
            for side in [left, right] {
                let ys = side.map(\.at.y).sorted()
                for (a, b) in zip(ys, ys.dropFirst()) { check(b - a >= (facts.layers.isEmpty ? 44 : 26.9), "names \(b - a) apart") }
            }
            for n in labels {
                let half: CGFloat = facts.layers.isEmpty ? 20 : 12, top = n.side == .above ? n.at.y - 2 * half : n.side == .below ? n.at.y : n.at.y - half, low = n.side == .above ? n.at.y : n.side == .below ? n.at.y + 2 * half : n.at.y + half
                check(top > at.title + 40 && low < at.line - 8, "a name from \(top) to \(low) meets the words above or below")
                // The longest name in three languages, with its tick.
                check(n.side == .left ? n.at.x > 210 : n.side == .right ? size.width - n.at.x > 210 : true, "no room for a long name beside the cube")
            }
        } }
        // The first page and the page of the disk say one and the same free room, however long ago the disk was read.
        let map = MapModel()
        map.show(MapDemo.make())
        map.free = 78_000_000_000
        if map.layers.first(where: \.isFree)?.size != 78_000_000_000 { wrong.append("the disk says another free room than the first page") }
        print(wrong.isEmpty ? "even: \(count) cubes" : wrong.prefix(40).joined(separator: "\n") + "\n\(wrong.count) wrong")
        exit(wrong.isEmpty ? 0 : 1)
    }

    /// Reads the real disk and prints what the first page of the diary would say. Nothing is written, so the diary the person uses stays as it is.
    private static func readHistory() -> Never {
        TreeWalker.forbidCloudDownloads()
        Task.detached {
            let began = Date(), w = Workspace.live
            guard let disk = DiskSpace.current(at: w.home) else { exit(1) }
            let full = AppModel.hasFullAccess()
            do {
                let found = try await DiskMapScanner(w, fullAccess: full).read(since: DiskDiary().since(), disk: disk, isQuiet: false) { _ in }
                var diary = DiskDiary()
                diary.note(found.reading, arrivals: found.arrivals)
                print("full access \(full), \(found.reading.roots.count) roots, \(found.arrivals.count) arrivals, \(Date().timeIntervalSince(began)) s")
                print(diary.answer())
                for s in DiskDiary.sums(diary.pages(last: 30)).prefix(20) { print("  \(HistoryText.name(s.owner)): \(HistoryText.added(s.added)), \(s.place ?? "")") }
                for p in diary.pages(last: 30) { print("  \(HistoryText.name(p.day)): \(Format.size(p.added))  " + p.changes.prefix(3).map { "\(HistoryText.name($0.owner)) \(Format.size($0.bytes))" }.joined(separator: ", ")) }
            } catch { print(error) }
            exit(0)
        }
        dispatchMain()
    }

    /// Reads the real home folder for equal files and prints only how many and how long it took. Nothing is named, nothing is moved.
    private static func countCopies() -> Never {
        TreeWalker.forbidCloudDownloads()
        Task.detached {
            let began = Date(), items = (try? await CopyScanner(.live).scan { _ in }) ?? [], sets = CopySet.make(items, keeping: [:])
            for g in CopyScanner.order { let own = sets.filter { $0.kept.group == g }; print(g.text, own.count, Format.size(own.reduce(0) { $0 + $1.size })) }
            let home = Workspace.live.home.path.count + 1
            let places = Dictionary(grouping: sets.flatMap(\.extras)) { String($0.url.path.dropFirst(home)).split(separator: "/").first.map(String.init) ?? "" }
            for (p, i) in places.sorted(by: { $0.value.count > $1.value.count }).prefix(8) {
                let kinds = Dictionary(grouping: i, by: \.url.pathExtension).mapValues(\.count).sorted { $0.value > $1.value }.prefix(4).map { "\($0.key) \($0.value)" }
                print("  \(p): \(i.count), depth \(i.map { $0.url.pathComponents.count }.reduce(0, +) / i.count), \(kinds)")
            }
            print("sets \(sets.count), files \(items.count), \(Date().timeIntervalSince(began)) s")
            exit(0)
        }
        dispatchMain()
    }

    /// The freezer's plate at several stages of freezing, on both rooms.
    private static func drawFrost(to folder: URL) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm) else { return }
        for dark in [false, true] {
            r.dark = dark
            for (i, frost) in [0, 0.15, 0.35, 0.6, 0.85, 1].enumerated() {
                var t = PlateTarget()
                t.style = .freezer; t.center = CGPoint(x: 0.5, y: 0.5); t.radius = 210; t.dust = 0; t.frost = frost
                guard let image = r.still(t, size: CGSize(width: 470, height: 470), scale: 2) else { return }
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appending(path: "ayoz-\(dark ? "tun" : "kun")-\(i).png"))
            }
        }
    }

    /// `--muzlat Projects/dokon` and `--erit dokon` without a window, to be killed at any moment. Only inside a sandbox.
    private static func freeze(_ name: String, back: Bool) -> Never {
        guard let path = ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] else { fatalError("CHINNI_SANDBOX") }
        let space = Workspace.sandbox(URL(filePath: path).resolvingSymlinksInPath())
        Task.detached {
            let freezer = Freezer(space), remover = Remover(space, git: nil, runningApps: { [] })
            freezer.tidy()
            do {
                if back {
                    guard let f = freezer.list().first(where: { $0.name == name }) else { print("?"); exit(2) }
                    print(try await freezer.thaw(f, remover: remover).url.path)
                } else {
                    guard let p = try await ProjectScanner(space).scan(progress: { _ in }).first(where: { $0.url.path.hasSuffix("/" + name) }) else { print("?"); exit(2) }
                    print(try await freezer.freeze(p, remover: remover).0.archive.path)
                }
                exit(0)
            } catch { print(error); exit(1) }
        }
        dispatchMain()
    }

    /// Reads what agents left in the real home folder and prints the rows. Nothing is moved.
    private static func countAgents() -> Never {
        Task.detached {
            let began = Date(), items = (try? await AgentScanner(.live, runningApps: AppModel.runningApps()).scan { _ in }) ?? []
            for (group, rows) in Dictionary(grouping: items, by: \.group).sorted(by: { $0.key.text < $1.key.text }) {
                print("\(group.text): \(rows.count), \(Format.size(rows.reduce(0) { $0 + $1.size })), ticked \(Format.size(rows.filter(\.preselected).reduce(0) { $0 + $1.size }))")
                for i in rows.prefix(9) { print("   \(i.preselected ? "x" : i.verdict == .review ? "?" : "-") \(Format.size(i.size))  \(i.name)  |  \(i.note.text)") }
            }
            print("\(Date().timeIntervalSince(began)) s")
            exit(0)
        }
        dispatchMain()
    }

    /// `CHINNI_TIMES=150` makes a pretend Mac's small files look like a real one's.
    private static func grow(_ model: AppModel, _ times: Double) {
        func grown(_ i: CleanItem) -> CleanItem {
            CleanItem(url: i.url, kind: i.kind, name: i.name, group: i.group, note: i.note, size: Int64(Double(i.size) * times), lastUsed: i.lastUsed, verdict: i.verdict, preselected: i.preselected)
        }
        for part in Set(model.parts + [.copies]) where model[part].phase == .results {
            var apps = model[part].apps
            for n in apps.indices {
                apps[n].app = grown(apps[n].app); apps[n].leftovers = apps[n].leftovers.map(grown)
                // Spotlight knows nothing about a pretend Mac.
                apps[n].opened = Date(timeIntervalSinceNow: [240, 45, 3][n % 3] * -86_400)
            }
            model[part].show(apps.isEmpty ? model[part].items.map(grown) : apps.flatMap { [$0.app] + $0.leftovers }, apps: apps)
        }
        model.freezer.grow(times)
    }

    /// `CHINNI_LIST=all|rest|ice|chats…` opens a list of the page.
    private static func openList(_ model: AppModel, _ env: [String: String]) {
        guard let word = env["CHINNI_LIST"] else { return }
        model.inside.show(word == "all" ? .all : word == "rest" ? .rest : word == "ice" ? .ice : Reason(rawValue: word).map(InsideModel.List.reason))
        if let way = env["CHINNI_WAY"] { model.inside.way = way == "kind" ? .kind : way == "age" ? .age : .reason }
        if let query = env["CHINNI_QUERY"] { model.inside.query = query }
    }

    /// `CHINNI_WALK=agents:scan` stops after that phase. Removal is allowed only inside a sandbox.
    private static func printMenus() {
        func show(_ menu: NSMenu, _ depth: Int) {
            for i in menu.items {
                print(String(repeating: "    ", count: depth) + (i.isSeparatorItem ? "---" : "\(i.title)  [\(i.action.map(NSStringFromSelector) ?? "-")] \(i.keyEquivalent)\(i.isHidden ? " hidden" : "")\(i.isAlternate ? " alternate" : "")"))
                if let sub = i.submenu { show(sub, depth + 1) }
            }
        }
        if let main = NSApp.mainMenu { show(main, 0) }
        fflush(stdout)
    }

    private static var hasDriven = false

    static func drive(_ model: AppModel) async {
        // The window can come back after it was closed.
        guard !hasDriven else { return }
        hasDriven = true
        // `CHINNI_MENU=1` prints the menus, switches the language, prints them again and presses the settings item.
        if ProcessInfo.processInfo.environment["CHINNI_MENU"] != nil {
            try? await Task.sleep(for: .seconds(3))
            // Items macOS adds only to an open menu, under its own words.
            let kit = Bundle(for: NSWindow.self)
            for key in ["Fill", "Center", "Move & Resize", "Left & Right", "Quarters_Header", "Full Screen Tile", "Enter Full Screen"] {
                NSApp.windowsMenu?.addItem(withTitle: kit.localizedString(forKey: key, value: nil, table: "MenuCommands"), action: nil, keyEquivalent: "")
            }
            try? await Task.sleep(for: .seconds(1))
            printMenus()
            model.speak(model.language == .uz ? .ru : .uz)
            try? await Task.sleep(for: .seconds(1))
            // SwiftUI rewords its own items only when the menu is about to open.
            for menu in NSApp.mainMenu?.items.compactMap(\.submenu) ?? [] {
                menu.delegate?.menuNeedsUpdate?(menu); menu.delegate?.menuWillOpen?(menu); menu.update()
            }
            try? await Task.sleep(for: .seconds(1))
            printMenus()
            if let first = NSApp.mainMenu?.items.first?.submenu, let i = first.items.firstIndex(where: { $0.keyEquivalent == "," }) {
                first.performActionForItem(at: i)
                try? await Task.sleep(for: .seconds(1))
                print("windows:", NSApp.windows.filter(\.isVisible).map(\.title)); fflush(stdout)
            }
        }
        let env = ProcessInfo.processInfo.environment
        guard let walk = env["CHINNI_WALK"]?.split(separator: ":"), let section = walk.first.flatMap({ $0 == "welcome" ? .home : Section(rawValue: String($0)) }) else { return }
        if let look = env["CHINNI_LOOK"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        PlateRenderer.drawsWhenCovered = true
        // Stays behind the person's own windows while pictures are taken.
        let window = NSApp.windows.first { $0.canBecomeMain }
        window?.orderBack(nil)
        if let size = env["CHINNI_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 { window?.setContentSize(NSSize(width: size[0], height: size[1])) }
        // A picture without anything lit up under the person's own pointer.
        if let window, window.frame.contains(NSEvent.mouseLocation) { window.setFrameOrigin(NSPoint(x: NSEvent.mouseLocation.x + 24, y: window.frame.minY)) }
        let step = walk.count > 1 ? walk[1] : "intro"
        try? await Task.sleep(for: .seconds(0.5))
        model.current = section
        if let keys = env["CHINNI_KEYS"] { Task { await press(keys) } }
        if walk.first == "welcome" { model.showWelcome(); return }
        if section == .search {
            await driveSearch(model, step: String(step), sentence: env["CHINNI_QUERY"] ?? "")
            return
        }
        if section == .assistant {
            await driveAssistant(model, step: String(step), env)
            return
        }
        if section == .map, step != "intro" {
            await driveMap(model, step: String(step), env)
            return
        }
        if section == .history, ["demo", "first", "day", "lit", "steady"].contains(step) {
            driveHistory(model, step: String(step))
            return
        }
        if section == .home, ["plate", "share", "film"].contains(step) || step.hasPrefix("ring") {
            model.showPlate()
            if step == "share" || step == "film" { try? await Task.sleep(for: .seconds(1)); model.isSharingPlate = true }
            if step.hasPrefix("ring") { try? await Task.sleep(for: .seconds(4)); model.plateRing = step.last?.wholeNumberValue.flatMap(PlateRing.init) }
            return
        }
        if section == .freezer, step != "intro" {
            await driveFreezer(model, step: String(step), env)
            return
        }
        guard step != "intro" else { return }
        // Reading a pretend Mac takes no time at all, so `:look` only looks as if.
        if step == "look" {
            model[section].progress = ScanProgress(path: model.workspace.home.path + "/Library/Caches/com.spotify.client", bytesFound: 3_400_000_000, itemsFound: 120)
            model[section].phase = .scanning
            return
        }
        model.scan(section)
        guard step != "scan" else { return }
        while model[section].phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        // The page of the large files has two lists.
        if section == .large, step != "alone" {
            model.scan(.copies)
            while model[.copies].phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        }
        if let times = env["CHINNI_TIMES"].flatMap(Double.init), env["CHINNI_SANDBOX"] != nil {
            grow(model, times)
            model.disk = DiskSpace(total: 994_000_000_000, free: 78_000_000_000)
        }
        if section == .copies, ["ticked", "swap", "clean"].contains(step) {
            let m = model[.copies]
            m.selection = Set(m.groups.flatMap(\.quick).map(\.id))
            // Another copy stays instead, and the one kept so far goes with the rest.
            if step == "swap", let set = m.groups.flatMap(\.sets).first(where: \.canSwap) { m.keep(set.extras[0], in: set) }
        }
        openList(model, env)
        guard ["clean", "done", "erase", "halt", "emptied"].contains(step), env["CHINNI_SANDBOX"] != nil else { return }
        // Nothing is ticked by itself in these two.
        if step == "clean", section == .large || section == .apps { model[section].selection = Set(model[section].items.filter { $0.verdict != .blocked }.map(\.id)) }
        try? await Task.sleep(for: .seconds(1))
        model.clean(section)
        // `:erase` presses "Savatdan ham öçiriş" twice, `:halt` stops it, `:emptied` empties the pretend Trash behind its back.
        guard ["erase", "halt", "emptied"].contains(step) else { return }
        let m = model[section]
        while m.phase != .done { try? await Task.sleep(for: .milliseconds(50)) }
        let there = m.outcome.trashed.compactMap(\.trashed)
        try? await Task.sleep(for: .seconds(2))
        if step == "emptied" {
            for url in there { try? FileManager.default.removeItem(at: url) }
            model.refresh()
        } else {
            model.eraseTrashed(section); model.eraseTrashed(section)
            print("erasing:", m.isErasing); fflush(stdout)
            // `:halt` presses "Töxtatiş" after two seconds.
            if step == "halt" { try? await Task.sleep(for: .seconds(2)); m.meter?.stop() }
            while m.isErasing { try? await Task.sleep(for: .milliseconds(20)) }
        }
        print("items:", there.count, "erased:", m.outcome.erased, "notice:", m.notice?.text ?? "-", "left:", there.filter { FileManager.default.fileExists(atPath: $0.path) }.count); fflush(stdout)
    }

    /// `CHINNI_KEYS=down,down,space` presses keys in the window once the walk had time to end.
    private static func press(_ keys: String) async {
        let codes: [String: (UInt16, Int)] = ["down": (125, NSDownArrowFunctionKey), "up": (126, NSUpArrowFunctionKey), "right": (124, NSRightArrowFunctionKey), "left": (123, NSLeftArrowFunctionKey), "space": (49, 32), "return": (36, 13)]
        try? await Task.sleep(for: .seconds(4))
        guard let window = NSApp.windows.first(where: { $0.canBecomeMain }) else { return }
        for word in keys.split(separator: ",") {
            guard let (code, letter) = codes[String(word)], let text = UnicodeScalar(letter).map(String.init) else { continue }
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let arrow = code > 100
                if let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: arrow ? [.function, .numericPad] : [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) { window.sendEvent(event) }
            }
            try? await Task.sleep(for: .milliseconds(120))
        }
    }

    /// `CHINNI_FEEDBACK=open|typed|bare|long|send` with `CHINNI_FEEDBACK_URL` and `bot/pretend.mjs`, after `CHINNI_WALK` has brought a section up. `CHINNI_SAYS` is the text.
    static func driveFeedback(_ model: AppModel) async {
        let env = ProcessInfo.processInfo.environment, f = model.feedback
        guard let step = env["CHINNI_FEEDBACK"] else { return }
        model.showFeedback()
        guard step != "open" else { return }
        f.text = env["CHINNI_SAYS"] ?? "Disk xaritasida papkani bosdim, lekin içi oçilmadi. Ikkinçi marta bosganimda oçildi."
        if step == "bare" { f.hasFacts = false; f.kind = .idea }
        if step == "long" { f.text = String(repeating: f.text + " ", count: 30) }
        if step == "send" { try? await Task.sleep(for: .seconds(1)); f.send() }
    }

    /// `freezer:results` finds old projects, `:ticked` ticks the oldest, `:freeze` stops in the middle of freezing, `:done` ends it, `:erased` erases the originals too,
    /// `:ice` goes back to the shelf, `:melt` stops in the middle of thawing, `:back` ends it, `:thaw` only thaws what an earlier run has frozen. All but the first need a sandbox.
    private static func driveFreezer(_ model: AppModel, step: String, _ env: [String: String]) async {
        let f = model.freezer, m = model[.freezer]
        func wait(_ limit: Double = 60, _ done: () -> Bool) async { let end = Date() + limit; while !done(), Date() < end { try? await Task.sleep(for: .milliseconds(30)) } }
        guard step != "open" else { return }
        // Thaws what an earlier run has frozen.
        if step == "thaw", env["CHINNI_SANDBOX"] != nil, let first = f.frozen.first {
            model.thaw(first)
            await wait(5) { f.isBusy }
            await wait { !f.isBusy }
            print("thawed:", f.fates[first.id].map { "\($0)" } ?? "stopped"); fflush(stdout)
            return
        }
        model.scan(.freezer)
        guard step != "scan" else { return }
        await wait { m.phase != .scanning }
        if let times = env["CHINNI_TIMES"].flatMap(Double.init), env["CHINNI_SANDBOX"] != nil { grow(model, times) }
        defer { openList(model, env) }
        guard step != "results", env["CHINNI_SANDBOX"] != nil else { return }
        f.selection = Set((f.projects ?? []).filter { $0.blocked == nil && $0.age == .halfYear }.map(\.id))
        guard step != "ticked" else { return }
        try? await Task.sleep(for: .seconds(1))
        model.freezePicked()
        guard step != "freeze" else { return }
        await wait { m.phase == .done }
        for r in m.outcome.removed { print("in the Trash:", r.trashed?.path ?? "-", "exists:", r.trashed.map { FileManager.default.fileExists(atPath: $0.path) } ?? false) }
        for r in m.outcome.failures { print("failed:", r.item.name, r.reason) }
        fflush(stdout)
        guard step != "done" else { return }
        try? await Task.sleep(for: .seconds(0.6))
        if step == "erased" {
            let there = m.outcome.trashed.compactMap(\.trashed)
            model.eraseOriginals()
            await wait { f.isErasing }
            await wait { !f.isErasing }
            print("erased:", m.outcome.erased, "left in the Trash:", there.filter { FileManager.default.fileExists(atPath: $0.path) }.map(\.path)); fflush(stdout)
            return
        }
        model.finish(.freezer)
        guard step != "ice" else { return }
        try? await Task.sleep(for: .seconds(3))
        if let first = f.frozen.first { model.thaw(first) }
    }

    /// `map:demo` shows a made-up disk, `map:results` reads the real or pretend one. `CHINNI_OPEN=Projects/dokon` walks into folders,
    private static func driveMap(_ model: AppModel, step: String, _ env: [String: String]) async {
        if step == "demo" {
            model.map.show(MapDemo.make())
            model[.map].phase = .results
        } else {
            model.scan(.map)
            guard step != "scan" else { return }
            while model[.map].phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        }
        if step == "demo" || env["CHINNI_TIMES"] != nil { model.disk = DiskSpace(total: 994_000_000_000, free: 78_000_000_000) }
        for name in (env["CHINNI_OPEN"] ?? "").split(separator: "/") {
            try? await Task.sleep(for: .seconds(1.4))
            guard let next = model.map.things.first(where: { MapText.name($0) == name }) else { break }
            model.map.open(next)
        }
        openList(model, env)
    }

    /// `history:demo` shows a made-up month, `:first` the very first look, `:steady` a disk that does not fill,
    /// `:day` picks the biggest day and `:lit` puts the pointer on the biggest owner's row.
    private static func driveHistory(_ model: AppModel, step: String) {
        let gb = Int64(1_000_000_000), today = DiskHistory.day()
        let xcode = DiskOwner.program("Xcode"), docker = DiskOwner.program("Docker"), claude = DiskOwner.program("Claude"), figma = DiskOwner.program("Figma")
        let films = DiskOwner.place("~/Movies"), loads = DiskOwner.place("~/Downloads")
        let places: [DiskOwner: String] = [xcode: "~/Library/Developer/Xcode/DerivedData", docker: "~/Library/Containers/com.docker.docker", claude: "~/.claude/projects", figma: "~/Library/Application Support/Figma",
                                           films: "~/Movies/Sayohat 2026", loads: "~/Downloads", .worktrees: "~/Projects/dokon/.claude/worktrees", .photos: "~/Pictures/Photos Library.photoslibrary"]
        // Days back from today, in tenths of a GB; below zero is what went.
        let story: [(Int, [(DiskOwner, Int)])] = [
            (29, [(.system, 6)]), (28, [(docker, 12), (.small, 3)]), (26, [(.photos, 38), (docker, 9)]), (24, [(xcode, 21), (.photos, 10)]), (22, [(.worktrees, 52), (docker, 14), (.system, 6)]),
            (21, [(docker, 8)]), (20, [(films, 26), (.small, 4)]), (18, [(xcode, 69), (.worktrees, 16), (.system, 5)]), (16, [(.photos, 14)]), (15, [(loads, 31), (docker, 11)]),
            (13, [(docker, 22), (.worktrees, 12)]), (12, [(xcode, 11), (.worktrees, -56), (docker, -20)]), (10, [(films, 44), (.photos, 19), (docker, 8)]), (9, [(figma, 7)]), (8, [(docker, 10), (.worktrees, 6)]),
            (6, [(.photos, 24), (claude, 6)]), (5, [(films, -41), (.small, 4)]), (4, [(.worktrees, 33), (xcode, 18)]), (3, [(xcode, 142), (docker, 13), (.system, 7)]), (2, [(loads, 20), (.photos, 12), (xcode, -10)]),
            (1, [(films, 61), (.worktrees, 10), (.system, 5)]), (0, [(docker, 9), (.small, 2)])]
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        let began = step == "first" ? 0 : 14, total = 494 * gb
        var sizes: [DiskOwner: Int64] = [:], free = 24 * gb, diary = DiskDiary(), levels = DiskHistory(), traces: [Arrival] = []
        for owner in places.keys { sizes[owner] = 30 * gb }
        let spent = story.reduce(Int64(0)) { $0 + $1.1.reduce(0) { $0 + Int64($1.1) * gb / 10 } }
        free += spent
        for back in (0...29).reversed() {
            let changes = story.first { $0.0 == back }?.1 ?? [], day = today - back, at = noon.addingTimeInterval(-Double(back) * 86_400)
            var arrivals: [Arrival] = []
            for (owner, tenths) in changes {
                let bytes = Int64(tenths) * gb / 10
                free -= bytes
                if ![.system, .small].contains(owner) { sizes[owner, default: 0] += bytes }
                if bytes > 0 { arrivals.append(Arrival(owner: owner, day: day, bytes: bytes, place: places[owner])) }
            }
            if step != "steady", step != "first" || back == 0 { levels.note(free, on: day) }
            if step == "steady" { levels.note(200 * gb, on: day) }
            if back >= began { traces += arrivals }
            guard back <= began else { continue }
            var roots = Dictionary(uniqueKeysWithValues: sizes.map { ("~/" + $0.key.word, DiskReading.Root(owner: $0.key, size: $0.value)) })
            roots["~/crumbs"] = .init(owner: .small, size: gb)
            diary.note(DiskReading(at: at, total: total, free: free, roots: roots), arrivals: back == began ? traces : arrivals, levels: levels)
        }
        model.disk = DiskSpace(total: total, free: free)
        model.history.show(diary, levels: levels, total: total)
        model[.history].phase = .results
        if step == "day" { model.history.picked = today - 3 }
        if step == "lit" { model.history.lit = xcode }
    }

    /// `search:typed` only types, `search:results` also reads, `search:ticked` ticks every hit, `search:done` cleans them.
    private static func driveSearch(_ model: AppModel, step: String, sentence: String) async {
        guard step != "intro" else { return }
        try? await Task.sleep(for: .seconds(0.6))
        if step == "keys" { await typeKeys(model, sentence); return }
        model.ask(sentence)
        guard step != "typed" else { return }
        model.readForSearch()
        guard step != "scan" else { return }
        while model.isReading { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .seconds(0.4))
        guard step != "results" else { return }
        let found = model[.search]
        let ids = Set(found.items.map(\.id))
        found.selection = Set(found.items.filter { $0.verdict != .blocked && $0.parentID.map(ids.contains) != true }.map(\.id))
        guard step == "done", ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] != nil else { return }
        try? await Task.sleep(for: .seconds(1))
        model.clean(.search)
    }

    /// `assistant:connect`, `:ask`, `:typed`, `:review`, `:send`, `:plan`, `:picked`, `:done`, `:keys`, with `scripts/pretend-ai.py` answering.
    private static func driveAssistant(_ model: AppModel, step: String, _ env: [String: String]) async {
        let a = model.assistant, section = model[.assistant]
        func wait(_ stage: AssistantModel.Stage) async { for _ in 0..<600 where a.stage != stage { try? await Task.sleep(for: .milliseconds(50)) } }
        if step == "connect" { a.addKey(); a.pasted = env["CHINNI_PASTE"] ?? ""; if env["CHINNI_PRESS"] != nil { a.connect() }; return }
        guard step != "ask" else { return }
        if let times = env["CHINNI_TIMES"].flatMap(Double.init), env["CHINNI_SANDBOX"] != nil {
            await model.readRest(for: .assistant)
            section.phase = .intro
            grow(model, times)
            model.disk = DiskSpace(total: 494_000_000_000, free: 21_400_000_000)
        }
        if step == "keys" { await typeQuestion(model); return }
        let question = (env["CHINNI_QUERY"] ?? "Videoga 50 GB joy kerak").replacing("_", with: " ")
        a.question = question
        guard step != "typed" else { return }
        a.start()
        await wait(.review)
        guard step != "review" else { return }
        try? await Task.sleep(for: .seconds(env["CHINNI_SLOWLY"] == nil ? 0.5 : 2.5))
        a.send()
        guard step != "send" else { return }
        await wait(.plan)
        guard step != "plan" else { return }
        try? await Task.sleep(for: .seconds(1.6))
        // One by one, the way a hand would do it.
        for i in section.items where i.verdict == .review && !section.selection.contains(i.id) && i.parentID == nil {
            if case .leftover = i.kind { continue }
            if let app = section.apps.first(where: { $0.app.id == i.id }) { section.toggle(app) } else { section.toggle(i) }
            try? await Task.sleep(for: .seconds(0.9))
        }
        for case .quit(let all) in a.plan?.steps.map(\.kind) ?? [] where env["CHINNI_VITALS"] != nil { all.forEach(a.quit) }
        guard step == "done", env["CHINNI_SANDBOX"] != nil else { return }
        try? await Task.sleep(for: .seconds(1))
        model.clean(.assistant)
    }

    /// Sends real key events to this app's own window: ⌘F from another section, the sentence, Return, then Escape.
    private static func typeKeys(_ model: AppModel, _ sentence: String) async {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeKey }) else { return }
        func key(_ s: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                             characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!
        }
        func say(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
        model.current = .junk
        try? await Task.sleep(for: .seconds(1))
        say("cmd-f handled: \(NSApp.mainMenu?.performKeyEquivalent(with: key("f", code: 3, .command)) ?? false)")
        try? await Task.sleep(for: .seconds(1))
        say("section: \(model.current.rawValue), keyboard: \(window.firstResponder.map { String(describing: type(of: $0)) } ?? "none")")
        for c in sentence { window.sendEvent(key(String(c))); try? await Task.sleep(for: .milliseconds(30)) }
        try? await Task.sleep(for: .seconds(0.8))
        say("typed: \(model.search.text), parts: \(model.search.parts.map(\.label)), keyboard kept: \(window.firstResponder is NSText)")
        window.sendEvent(key("\r", code: 36))
        try? await Task.sleep(for: .seconds(0.2))
        say("return starts reading: \(model.isReading)")
        while model.isReading { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .seconds(0.5))
        say("found: \(model.search.count), ticked: \(model[.search].selection.count)")
        window.sendEvent(key("\u{1b}", code: 53))
        try? await Task.sleep(for: .seconds(0.5))
        say("after escape: '\(model.search.text)', phase \(model[.search].phase)")
    }

    /// The same for the assistant: ⌘K, a question, Return, Escape, and the question is still there.
    private static func typeQuestion(_ model: AppModel) async {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeKey }) else { return }
        func key(_ s: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                             characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!
        }
        func press(_ e: NSEvent) { if !window.performKeyEquivalent(with: e) { window.sendEvent(e) } }
        func say(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
        let a = model.assistant
        model.current = .junk
        try? await Task.sleep(for: .seconds(1))
        say("cmd-k handled: \(NSApp.mainMenu?.performKeyEquivalent(with: key("k", code: 40, .command)) ?? false)")
        try? await Task.sleep(for: .seconds(1))
        say("section: \(model.current.rawValue), keyboard: \(window.firstResponder.map { String(describing: type(of: $0)) } ?? "none")")
        for c in "Mac sekin" { window.sendEvent(key(String(c))); try? await Task.sleep(for: .milliseconds(30)) }
        say("typed: \(a.question), stage \(a.stage), keyboard kept: \(window.firstResponder is NSText)")
        press(key("\r", code: 36))
        for _ in 0..<200 where a.stage != .review { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .seconds(0.6))
        say("after return: \(a.stage), asked: \(a.asked)")
        press(key("\u{1b}", code: 53))
        try? await Task.sleep(for: .seconds(0.6))
        say("after escape: \(a.stage), question kept: \(a.question)")
        a.start()
        for _ in 0..<200 where a.stage != .review { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .seconds(0.6))
        press(key("\r", code: 36))
        try? await Task.sleep(for: .seconds(0.6))
        say("return sends: \(a.stage)")
        press(key("\u{1b}", code: 53))
        try? await Task.sleep(for: .seconds(0.6))
        say("escape hangs up: \(a.stage), question kept: \(a.question)")
    }

    /// A believable disk with nobody's real folders on it.
    private enum MapDemo {
        private indirect enum Item { case dir(String, [Item]), file(String, Double), many(String, Double, Int) }
        static func make() -> DiskMap {
            var next = 0
            func build(_ item: Item, in folder: String, kind: DiskNode.Kind = .folder) -> DiskNode {
                next += 1
                let id = next
                switch item {
                case .file(let name, let gb): return DiskNode(id: id, kind: .file, name: name, path: folder + "/" + name, size: Int64(gb * 1e9), count: 1)
                case .many(let name, let gb, let count):
                    // A folder of ever smaller things, like most real ones.
                    let path = folder + "/" + name, sizes = (0..<count).map { pow(0.72, Double($0)) }, sum = sizes.reduce(0, +)
                    let kids = sizes.enumerated().map { build(.file("\(name.lowercased())-\($0 + 1)", $1 / sum * gb), in: path) }
                    return DiskNode(id: id, kind: kind, name: name, path: path, size: kids.reduce(0) { $0 + $1.size }, count: count * 211, children: kids)
                case .dir(let name, let items):
                    let path = folder + "/" + name, kids = items.map { build($0, in: path) }.sorted { $0.size > $1.size }
                    return DiskNode(id: id, kind: kind, name: name, path: path, size: kids.reduce(0) { $0 + $1.size }, count: kids.reduce(0) { $0 + $1.count }, children: kids)
                }
            }
            let home = build(.dir("home", [
                .dir("Library", [
                    .dir("Developer", [.many("Xcode", 38, 9), .many("CoreSimulator", 21, 6)]),
                    .dir("Containers", [.many("Docker", 31, 3), .many("Pochta", 4.2, 5)]),
                    .many("Application Support", 26, 16), .many("Caches", 17, 14), .many("Mail", 6, 5)]),
                .dir("Projects", [
                    .dir("dokon", [.many("worktrees", 34, 12), .many("node_modules", 2.1, 20), .many("media", 3.4, 7)]),
                    .many("bozor", 22, 10), .many("taqvim", 11, 8), .many("oyin", 8.5, 9), .many("sayt", 3.1, 9)]),
                .dir("Movies", [.many("Sayohat 2025", 41, 8), .many("Töy", 27, 5), .file("ekran-yozuvi.mov", 9.4)]),
                .dir("Pictures", [.file("Photos Library.photoslibrary", 46), .many("Skanerlar", 3, 7)]),
                .many("Downloads", 29, 18), .many("Documents", 13, 15), .many("Music", 5.5, 9), .many("Desktop", 2.2, 9),
            ]), in: "/Users", kind: .home)
            let apps = build(.many("Applications", 48, 24), in: ""), library = build(.many("Library", 14, 8), in: "")
            let system = DiskNode(id: 900_001, kind: .system, size: 61_000_000_000), free = DiskNode(id: 900_002, kind: .free, size: 118_000_000_000)
            let top = [home, apps, library, system, free]
            return DiskMap(root: DiskNode(id: 0, kind: .disk, size: top.reduce(0) { $0 + $1.size }, count: home.count, children: top), closed: 0)
        }
    }

    /// `--card folder` writes the picture and the film a friend would get. `CHINNI_PLATE`, `CHINNI_NAQSH` and `CHINNI_LANG` choose whose.
    private static func drawCard(to folder: URL) -> Never {
        Task {
            let began = Date()
            guard let card = PlateCard(.shared, dark: ProcessInfo.processInfo.environment["DARK"] != nil), let picture = card.picture(),
                  let out = CGImageDestinationCreateWithURL(folder.appending(path: "card.png") as CFURL, "public.png" as CFString, 1, nil) else { exit(1) }
            CGImageDestinationAddImage(out, picture, nil)
            CGImageDestinationFinalize(out)
            print("picture", Date().timeIntervalSince(began))
            if ProcessInfo.processInfo.environment["FILM"] != nil {
                do { try await card.film(to: folder.appending(path: "card.mp4")) { _ in } } catch { print(error); exit(1) }
                print("film", Date().timeIntervalSince(began))
            }
            exit(0)
        }
        NSApplication.shared.run()
        exit(0)
    }

    /// `--naqsh sheet.png` draws many plates side by side. `FROM=24 COLUMNS=6 ROWS=4 TILE=300 BLOOM=0.5 DUST=0 DARK=1` choose which and how.
    /// `BLOOMS=0,0.3,1` puts the same plate in each row at those stages.
    private static func drawPlates(to file: URL) {
        let env = ProcessInfo.processInfo.environment
        func n(_ k: String, _ d: Double) -> Double { env[k].flatMap(Double.init) ?? d }
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm) else { return }
        r.dark = n("DARK", 0) > 0
        let blooms = env["BLOOMS"]?.split(separator: ",").compactMap { Double($0) }
        let columns = blooms?.count ?? Int(n("COLUMNS", 6)), rows = Int(n("ROWS", 4)), tile = n("TILE", 300), scale = n("SCALE", 1)
        let side = Int(tile * scale)
        guard let c = CGContext(data: nil, width: columns * side, height: rows * side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        for i in 0..<columns * rows {
            let at = blooms == nil ? i : i / columns, seed = Int(n("FROM", 0)) + at
            var naqsh = env["OWN"] != nil ? Naqsh.ofThisMac : Naqsh(seed: Data("\(seed)".utf8))
            // `RIM=0,1,2` goes through the motifs one by one.
            func forced<T>(_ key: String, _ all: [T]) -> T? { (env[key]?.split(separator: ",").compactMap { Int($0) }).map { all[$0[at % $0.count] % all.count] } }
            forced("RIM", Naqsh.Rim.allCases).map { naqsh.rim = $0 }
            forced("WALL", Naqsh.Wall.allCases).map { naqsh.wall = $0 }
            forced("WELL", Naqsh.Well.allCases).map { naqsh.well = $0 }
            forced("HEART", Naqsh.Heart.allCases).map { naqsh.heart = $0 }
            forced("GROUND", Naqsh.Ground.allCases).map { naqsh.ground = $0 }
            forced("EDGE", Naqsh.Edge.allCases).map { naqsh.edge = $0 }
            forced("BETWEEN", Naqsh.Between.allCases).map { naqsh.between = $0 }
            forced("SCHOOL", Naqsh.School.allCases).map { naqsh.school = $0 }
            forced("MIX", [false, true]).map { naqsh.isSecondMix = $0 }
            forced("FOLD", [7, 8, 9, 10, 11, 12]).map { naqsh.fold = $0 }
            let began = Date()
            let t = PlateTarget(center: CGPoint(x: 0.5, y: 0.5), radius: tile * 0.46, dust: n("DUST", 0), style: PlateStyle(naqsh), bloom: blooms?[i % columns] ?? n("BLOOM", 1))
            guard let art = r.still(t, size: CGSize(width: tile, height: tile), scale: scale) else { continue }
            c.draw(art, in: CGRect(x: (i % columns) * side, y: (rows - 1 - i / columns) * side, width: side, height: side))
            print(seed, naqsh.name.text, naqsh.fold, naqsh.wall, naqsh.well, naqsh.heart, naqsh.ground, naqsh.edge, naqsh.between, naqsh.lobes, Int(-began.timeIntervalSinceNow * 1000), "ms")
        }
        guard let whole = c.makeImage(), let out = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(out, whole, nil)
        CGImageDestinationFinalize(out)
    }

    /// The plate on the icon: pomegranates of Rishton round an eight-pointed star, with a painted wall so the rings stay apart at 16 points.
    private static var iconPlate: Naqsh {
        var n = Naqsh(seed: Data("icon".utf8))
        (n.school, n.isSecondMix, n.rim, n.wall, n.well, n.heart) = (.rishton, false, .anor, .islimi, .yulduz, .round)
        (n.ground, n.edge, n.between, n.fold, n.lobes) = (.wall, .line, .drop, 8, 32)
        return n
    }

    private static func drawIcon(to file: URL) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm) else { return }
        r.dark = true
        let side: CGFloat = 1024, body: CGFloat = 824
        guard let art = r.still(PlateTarget(center: CGPoint(x: 0.5, y: 0.487), radius: 345, dust: 0, style: PlateStyle(iconPlate), bloom: 1), size: CGSize(width: body, height: body), scale: 2),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        context.cgContext.interpolationQuality = .high
        let rect = CGRect(x: 100, y: 100, width: body, height: body)
        context.cgContext.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
        context.cgContext.clip()
        context.cgContext.draw(art, in: rect)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
}
#endif
