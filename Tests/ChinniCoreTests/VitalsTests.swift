import Foundation
import Testing
@testable import ChinniCore

@Suite struct VitalsTests {
    private let gb: Int64 = 1_000_000_000
    private func running(_ pid: pid_t, _ name: String, path: String = "", parent: pid_t = 1, owner: pid_t? = nil, isMine: Bool = true, memory: Int64 = 0) -> Running {
        Running(id: .init(pid: pid, start: Double(pid)), parent: parent, name: name, path: path, owner: owner, isMine: isMine, memory: memory)
    }

    // MARK: What the system says

    @Test func processorLoadSurvivesCounterWrap() {
        // user, system, idle, nice
        let load = ProcessorMeter.load(from: [[UInt32.max - 9, 0, 0, 0], [0, 0, 0, 0]], to: [[20, 10, 60, 0], [0, 0, 100, 0]])
        #expect(abs(load.cores[0] - 0.4) < 0.001 && load.cores[1] == 0)
        #expect(abs(load.user - 0.15) < 0.001 && abs(load.system - 0.05) < 0.001)
    }

    @Test func readsProcessTimesOfOthers() {
        #expect(ProcessTable.seconds("0:07.54") == 7.54)
        #expect(ProcessTable.seconds("321:07.50") == 321 * 60 + 7.5)
        #expect(ProcessTable.seconds("1-02:03:04") == 93_784)
        let rows = ProcessTable.parse("  612   88  321:07.50 180224\n 9001  501    0:01.00   2048\nnonsense\n", except: 501)
        #expect(rows.count == 1 && rows[612]?.memory == 180_224 * 1024)
    }

    @Test func seesItself() throws {
        let me = try #require(ProcessTable().read(withOthers: false).first { $0.pid == getpid() })
        #expect(me.isMine && me.memory > 1_000_000 && me.cpuTime > 0 && me.started < .now)
        #expect(ProcessTable.folder(of: getpid()) != nil && !ProcessTable.words(of: getpid()).isEmpty)
    }

    @Test func averagesOnlyBelievableTemperatures() {
        let r = Sensors.sort([("PMU tdie1", 50), ("PMU tdie2", 60), ("PMU tdie3", 0), ("PMU tdev1", 90), ("gas gauge battery", 34), ("NAND CH0 temp", 40)])
        #expect(r.chip == 55 && r.battery == 34 && r.drive == 40)
        #expect(Sensors.sort([("pACC MTR Temp Sensor1", 48)]).chip == 48)
        #expect(Sensors.sort([]) == SensorReading())
    }

    @Test func readsBatteryHealth() {
        func json(_ s: String) -> Data { Data(#"{"SPPowerDataType":[{"sppower_battery_health_info":{\#(s)}}]}"#.utf8) }
        #expect(BatteryHealth.parse(json(#""sppower_battery_health":"Good","sppower_battery_health_maximum_capacity":"80%""#)) == BatteryHealth(capacity: 80, needsService: false))
        #expect(BatteryHealth.parse(json(#""sppower_battery_health":"Service Recommended""#)) == BatteryHealth(capacity: nil, needsService: true))
        #expect(BatteryHealth.parse(Data("{}".utf8)) == nil)
    }

    @Test func readsDriveWear() {
        var page = [UInt8](repeating: 0, count: 512)
        #expect(DriveHealth.parse(page) == nil)
        page[1] = 0x34; page[2] = 0x01; page[5] = 7; page[48] = 2
        #expect(DriveHealth.parse(page) == DriveHealth(worn: 7, written: 1_024_000, warns: false))
        page[0] = 4
        #expect(DriveHealth.parse(page)?.warns == true)
    }

    @Test func readsWirelessGadgets() {
        let json = #"{"SPBluetoothDataType":[{"device_connected":[{"Quloqçin":{"device_minorType":"Headphones","device_batteryLevelLeft":"31 %","device_batteryLevelRight":"39 %","device_batteryLevelCase":"32 %"}}],"device_not_connected":[{"Siçqonça":{"device_minorType":"Mouse"}}]}]}"#
        let g = Gadget.parse(Data(json.utf8))
        #expect(g.count == 1 && g[0].kind == .headphones && g[0].charge == 31 && g[0].caseCharge == 32)
    }

    /// The way `pmset -g accps -xml` writes: one property list after another.
    private func powerList(_ all: [[String: Any]]) throws -> String {
        try all.map { String(decoding: try PropertyListSerialization.data(fromPropertyList: $0, format: .xml, options: 0), as: UTF8.self) }.joined()
    }

    @Test func readsTheLevelsMacOSKeeps() throws {
        let kind = "Accessory Source"
        let text = try powerList([
            ["Type": "InternalBattery", "Name": "InternalBattery-0", "Current Capacity": 86, "Max Capacity": 100],
            ["Type": kind, "Name": "MX Master 3S", "Current Capacity": 35, "Max Capacity": 100, "Vendor ID": 1133, "Product ID": 45108],
            ["Type": kind, "Name": "Quloqçin", "Part Identifier": "Case", "Current Capacity": 84, "Max Capacity": 100],
            ["Type": kind, "Name": "Klaviatura", "Current Capacity": 50, "Max Capacity": 100, "Is Charging": true],
            ["Type": kind, "Name": "Hali aytmagan", "Current Capacity": 0, "Max Capacity": 100],
            ["Type": kind, "Name": "Daraja yöq"],
        ])
        #expect(GadgetCharge.parse(text) == [GadgetCharge(name: "MX Master 3S", model: "1133:45108", charge: 35, isCharging: false),
                                             GadgetCharge(name: "Klaviatura", charge: 50, isCharging: true)])
        #expect(GadgetCharge.parse("").isEmpty && GadgetCharge.parse("Now drawing from 'AC Power'").isEmpty)
    }

    @Test func givesALevelOnlyToItsOwnDevice() {
        func device(_ id: String, _ name: String, _ model: String? = nil, charge: Int? = nil) -> Gadget {
            var g = Gadget(id: id, name: name, kind: .mouse, charge: charge)
            g.model = model
            return g
        }
        func level(_ name: String, _ model: String? = nil, _ charge: Int) -> GadgetCharge { GadgetCharge(name: name, model: model, charge: charge, isCharging: false) }
        func charges(_ g: [Gadget], _ l: [GadgetCharge]) -> [Int?] { Gadget.fill(g, from: l).map(\.charge) }
        // By name, and by model when the device was renamed on this Mac.
        #expect(charges([device("1", "MX Master 3S", "1133:45108")], [level("MX Master 3S", "1133:45108", 35)]) == [35])
        #expect(charges([device("1", "Mening siçqonçam", "1133:45108")], [level("MX Master 3S", "1133:45108", 35)]) == [35])
        // What the device said itself stays, and a stranger's level is not borrowed.
        #expect(charges([device("1", "Quloqçin", charge: 31)], [level("Quloqçin", nil, 90)]) == [31])
        #expect(charges([device("1", "Klaviatura", "1133:1")], [level("MX Master 3S", "1133:45108", 35)]) == [nil])
        // Two of one kind: nobody can say whose level it is.
        #expect(charges([device("1", "Sichqoncha", "1:1"), device("2", "Sichqoncha", "1:1")], [level("Sichqoncha", "1:1", 35)]) == [nil, nil])
    }

    @Test func saysWhenADeviceIsLow() {
        var g = Gadget(id: "1", name: "Siçqonça", kind: .mouse, charge: 20)
        #expect(g.isLow)
        g.isCharging = true
        #expect(!g.isLow)
        #expect(!Gadget(id: "2", name: "Siçqonça", kind: .mouse, charge: 21).isLow && !Gadget(id: "3", name: "Siçqonça", kind: .mouse).isLow)
    }

    // MARK: Projects

    @Test func findsTheProjectOfAFolder() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "chinni-\(UUID())"), files = FileManager.default
        defer { try? files.removeItem(at: home) }
        let repo = home.appending(path: "Ishlar/sayt"), tree = repo.appending(path: ".claude/worktrees/yangi"), far = home.appending(path: "Ishlar/uzoq")
        for f in [repo.appending(path: ".git"), repo.appending(path: "src/ui"), tree.appending(path: "src"), far, home.appending(path: "Documents/x"), home.appending(path: ".tool/.git")] {
            try files.createDirectory(at: f, withIntermediateDirectories: true)
        }
        for f in [tree, far, home.appending(path: "Documents/x")] { try "gitdir: \(repo.path)/.git/worktrees/a\n".write(to: f.appending(path: ".git"), atomically: true, encoding: .utf8) }
        func place(_ u: URL) -> Workshop.Place? { Workshop.place(u.path, home: home.path) }
        #expect(place(repo.appending(path: "src/ui")) == .init(repository: repo.path, worktree: nil))
        #expect(place(tree.appending(path: "src")) == .init(repository: repo.path, worktree: tree.path))
        #expect(place(far) == .init(repository: repo.path, worktree: far.path))
        // The file inside Documents is not opened, or macOS would ask the person for permission.
        #expect(place(home.appending(path: "Documents/x")) == .init(repository: home.path + "/Documents/x", worktree: nil))
        #expect(place(home.appending(path: "Ishlar")) == nil)
        #expect(Workshop.isWork(repo.path, home: home.path) && !Workshop.isWork(home.path + "/.tool", home: home.path))
        #expect(!Workshop.isWork("/opt/homebrew/var", home: home.path) && !Workshop.isWork(home.path, home: home.path))
    }

    @Test func namesTools() {
        func tool(_ name: String, _ words: [String] = [], path: String = "") -> Tool { Tool.of(name: name, path: path, words: words) }
        #expect(tool("claude") == .claude && tool("node", ["node", "/x/node_modules/.bin/vite"]) == .vite)
        #expect(tool("node", ["node", "/x/node_modules/next/dist/bin/next", "dev"]) == .next && tool("node", ["node", "server.js"]) == .node)
        #expect(tool("java", ["java", "-cp", "/x/gradle-8/lib"]) == .gradle && tool("php84") == .php && tool("mysqld") == .database && tool("Finder") == .other)
        #expect(!Tool.claude.serves && Tool.vite.serves)
    }

    /// Beside a name stands the picture people know it by, or a sign of what it is. Claude Code used to stand there as a terminal.
    @Test func everyProgramHasItsOwnPicture() {
        let code = "/Users/x/Library/Application Support/Claude/claude-code/2.1/ab/claude.app/Contents/MacOS/claude", window = "/Applications/Claude.app/Contents/MacOS/Claude"
        #expect(Tool.of(name: "claude", path: code, words: []) == .claude && Tool.of(name: "Claude", path: window, words: []) == .other)
        let both = [running(21, "claude", path: code), running(22, "Claude", path: window)]
        let all = Program.gather(both, rate: [:], power: [:], roles: [21: .init(tool: .claude)])
        #expect(all.first { $0.tool == .claude }?.picture == PictureSource(bundles: [Program.bundle(of: code)], ids: ["com.anthropic.claudefordesktop"], symbol: "sparkles"))
        #expect(all.first { $0.tool == nil }?.picture.bundles == ["/Applications/Claude.app"])
        // Claude runs Claude Code in its windows, so neither is ever offered to be closed.
        #expect(all.allSatisfy { $0.holdsWork && !$0.canBeAskedToQuit })
        // The same in what was recorded.
        let who = Recorder.who([both[0]], [21: both[0]])
        #expect(who?.key == "claude" && who?.tool == .claude)
        // Opened by the app with windows, it is a part of that app there.
        let opener = running(20, "Claude", path: window)
        #expect(Recorder.who([both[0], opener], [21: both[0], 20: opener])?.bundle == "/Applications/Claude.app")

        // Only a program nobody knows, without a window, looks like a terminal.
        for t in Tool.allCases where t != .shell && t != .other { #expect(Program(id: .init(pid: 1, start: 1), name: "x", tool: t).picture.symbol != "terminal.fill") }
        #expect(Program(id: .init(pid: 1, start: 1), name: "WindowServer", isSystem: true).picture.symbol == "gearshape.fill")
        #expect(Program(id: .init(pid: 1, start: 1), name: "limactl").picture.symbol == "shippingbox.fill")

        #expect(Tool.of(name: "CursorUIViewService", path: "", words: []) == .other && Tool.of(name: "Cursor Helper", path: "", words: []) == .cursor)
        let service = running(23, "CoreDeviceService", path: "/Library/Developer/PrivateFrameworks/CoreDevice.framework/CoreDeviceService")
        #expect(Program.gather([service], rate: [:], power: [:]).first?.picture.symbol == "gearshape.fill")
        #expect(Program.name(running(24, "Chinni", path: "/Applications/Chinni.app/Contents/MacOS/Chinni")) == "Cubeam")

        // Apps that lie in another app, and one whose folder does not say that it is an app.
        let xcode = "/Applications/Xcode.app/Contents/"
        #expect(Program.bundle(of: xcode + "Applications/DeviceHub.app/Contents/MacOS/DeviceHub") == xcode + "Applications/DeviceHub.app")
        #expect(Program.bundle(of: xcode + "Developer/Applications/Simulator.app/Contents/MacOS/Simulator") == xcode + "Developer/Applications/Simulator.app")
        #expect(Program.bundle(of: xcode + "Developer/usr/bin/git") == "" && Program.bundle(of: xcode + "MacOS/Xcode") == "/Applications/Xcode.app")
        #expect(Program.bundle(of: "/Applications/A.app/Contents/Frameworks/B.app/Contents/MacOS/B") == "/Applications/A.app")
        #expect(Program.bundle(of: "/x/Steam.AppBundle/Steam/Contents/MacOS/steam_osx") == "/x/Steam.AppBundle/Steam")
        #expect(Program.bundle(of: "/x/Y.xpc/Contents/MacOS/Y") == "")

        #expect(PictureSource.folder("md.obsidian.ShipIt", home: URL(filePath: "/u")).ids == ["md.obsidian.ShipIt", "md.obsidian"])
        #expect(PictureSource.folder("Steam", home: URL(filePath: "/u")) == PictureSource(bundles: ["/Applications/Steam.app", "/u/Applications/Steam.app"], symbol: "folder"))
    }

    @Test func gathersHelpersUnderTheirApp() {
        let app = running(10, "Brauzer", path: "/Applications/Brauzer.app/Contents/MacOS/Brauzer", memory: 5)
        let helper = running(11, "Helper", path: "/Applications/Brauzer.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper", owner: 10, memory: 7)
        let one = running(12, "mdworker", path: "/System/x/mdworker", isMine: false), two = running(13, "mdworker", path: "/System/x/mdworker", isMine: false)
        let first = running(14, "claude", memory: 1), second = running(15, "claude", memory: 2)
        let roles: [pid_t: Workshop.Role] = [14: .init(tool: .claude, project: "a"), 15: .init(tool: .claude, project: "b")]
        let all = Program.gather([app, helper, one, two, first, second], rate: [helper.id: 0.5], power: [:], roles: roles)
        #expect(all.count == 3)
        #expect(all.first { $0.name == "Brauzer" } == Program(id: app.id, name: "Brauzer", bundle: "/Applications/Brauzer.app", cpu: 0.5, memory: 12, processes: 2))
        #expect(all.first { $0.name == "mdworker" }?.isSystem == true)
        #expect(all.first { $0.tool == .claude }?.memory == 3)
    }

    // MARK: Who keeps the Mac awake

    @Test func blamesWhoeverAskedNotTheTool() {
        let then = Date(timeIntervalSince1970: 1000)
        let app = running(50, "Uygoq", path: "/Applications/Uygoq.app/Contents/MacOS/Uygoq")
        func claim(_ pid: pid_t, _ process: String, _ type: String, name: String = "", behalf: pid_t? = nil) -> Waker.Claim {
            .init(pid: pid, process: process, type: type, name: name, since: then, behalf: behalf)
        }
        let found = Waker.sort([
            claim(1, "powerd", "PreventUserIdleSystemSleep"), claim(2, "WindowServer", "UserIsActive"), claim(3, "sharingd", "PreventUserIdleSystemSleep", name: "Handoff"),
            claim(60, "caffeinate", "PreventUserIdleSystemSleep", behalf: 50), claim(60, "caffeinate", "PreventUserIdleDisplaySleep", behalf: 50),
        ], running: [app])
        #expect(found == [Waker(pid: 50, name: "Uygoq", since: then, keepsScreen: true)])
    }

    // MARK: The one sentence

    private func signs(_ change: (inout Diagnosis.Signs) -> Void) -> Diagnosis {
        var s = Diagnosis.Signs()
        s.memory = MemoryState(total: 16 * gb)
        s.disk = DiskSpace(total: 1000 * gb, free: 300 * gb)
        change(&s)
        return .of(s)
    }
    private var chat: Program { Program(id: .init(pid: 5, start: 1), name: "Chat", bundle: "/Applications/Chat.app", cpu: 3, memory: 4_000_000_000) }
    private var claude: Program { Program(id: .init(pid: 6, start: 1), name: "claude", cpu: 6, memory: 9_000_000_000, tool: .claude) }
    private var bench: Bench { Bench(folder: "/p", name: "p", cpu: 5, memory: 8 * gb, sessions: 2, worktrees: 0, tools: []) }

    @Test func staysQuietWhenAllIsWell() {
        #expect(signs { $0.load = 0.4; $0.programs = [chat] } == Diagnosis(cause: .fine))
        // Pressure for a moment, with nothing moved out, is not worth a word.
        #expect(signs { $0.memory.pressure = .tight }.cause == .fine)
        #expect(signs { $0.lowPower = true }.cause == .lowPower)
    }

    @Test func namesTheWorstFirst() {
        #expect(signs { $0.memory.pressure = .critical; $0.disk?.free = 1; $0.load = 1; $0.programs = [chat] } == Diagnosis(cause: .memory, step: .close(chat), culprit: chat))
        #expect(signs { $0.disk?.free = 1; $0.load = 1 } == Diagnosis(cause: .disk, step: .clean))
        #expect(signs { $0.thermal = .serious; $0.load = 1; $0.programs = [chat] }.cause == .heat)
        #expect(signs { $0.load = 0.9; $0.programs = [chat] } == Diagnosis(cause: .processor, step: .close(chat), culprit: chat))
        #expect(signs { $0.memory.swap = 9 * gb; $0.programs = [chat] }.cause == .memory)
    }

    @Test func neverOffersToCloseWorkOrTheSystem() {
        #expect(signs { $0.load = 0.9; $0.programs = [chat, claude]; $0.benches = [bench] }.step == .look(bench))
        #expect(signs { $0.memory.pressure = .critical; $0.programs = [chat, claude]; $0.benches = [bench] }.step == .look(bench))
        let screen = Program(id: .init(pid: 7, start: 1), name: "WindowServer", cpu: 9, isSystem: true), spotlight = Program(id: .init(pid: 8, start: 1), name: "mds_stores", cpu: 9, isSystem: true)
        #expect(signs { $0.load = 0.9; $0.programs = [chat, screen] }.step == .wait)
        #expect(signs { $0.load = 0.9; $0.programs = [chat, spotlight] } == Diagnosis(cause: .housekeeping(.spotlight), step: .wait, culprit: spotlight))
    }

    @Test func aToolWithoutAProjectIsNotOfferedForClosing() {
        #expect(signs { $0.load = 0.9; $0.programs = [claude] }.step == .none)
    }

    // MARK: Forgotten servers

    private func server(_ port: Int, days: Double, memory: Int64 = 1_000_000_000, tool: Tool = .vite, isUsed: Bool = false, keeper: Listener.Keeper = .nobody, site: String? = nil) -> Listener {
        var l = Listener(port: port, process: .init(pid: pid_t(port), start: 1), tool: tool, name: "x", project: nil, started: Date(timeIntervalSinceNow: -days * 86_400), memory: memory, isUsed: isUsed, isLocal: true)
        l.keeper = keeper; l.site = site
        return l
    }

    @Test func offersToStopOnlyWhatNobodyWillMiss() {
        let idle = server(5173, days: 3)
        #expect(Diagnosis.forgotten([idle, server(3000, days: 0.5), server(3001, days: 3, isUsed: true), server(3306, days: 9, tool: .database)]) == [idle])
        // Set up on purpose: started by macOS at login, or behind a local address.
        #expect(Diagnosis.forgotten([server(3000, days: 3, keeper: .macOS), server(3001, days: 3, keeper: .another), server(3002, days: 3, site: "sayt.test")]).isEmpty)
        // Two ports of one process are one server.
        var second = idle; second.port = 5174
        #expect(Diagnosis.forgotten([idle, second]).count == 1)
        #expect(signs { $0.memory.pressure = .critical; $0.programs = [chat]; $0.listeners = [idle] }.step == .stop([idle]))
        #expect(signs { $0.memory.pressure = .critical; $0.programs = [chat]; $0.listeners = [server(5173, days: 3, memory: 9_000_000)] }.step == .close(chat))
    }

    @Test func knowsWhatStartsByItself() {
        let list = "PID\tStatus\tLabel\n612\t0\tuz.sayt.front\n-\t0\tuz.sayt.backup\n700\t0\tapplication.com.apple.Safari.1\n701\t0\tcom.apple.Finder\n"
        #expect(Keepers.services(in: list) == [612: "uz.sayt.front"])
        #expect(Keepers.ports(in: "location / {\n  proxy_pass http://127.0.0.1:3000;\n}\nproxy_pass https://localhost:5173/;\nproxy_pass http://example.com:80;") == [3000, 5173])
    }

    @Test func readsTheSpeedTest() {
        #expect(SpeedTest.parse(Data(#"{"base_rtt":28.5,"dl_throughput":251640432}"#.utf8), .down) == .init(bits: 251_640_432, delay: 28.5))
        #expect(SpeedTest.parse(Data(#"{"base_rtt":28.5,"ul_throughput":156556384}"#.utf8), .up) == .init(bits: 156_556_384, delay: 28.5))
        #expect(SpeedTest.parse(Data(#"{"error_code":-1009}"#.utf8), .down) == nil)
    }
    /// Olimjon could not tell which direction was being measured: both were, at once.
    @Test func measuresOneDirectionAtATime() {
        let now = Date.now
        var run = SpeedTest.Run(since: now)
        #expect([run.step(.down), run.step(.up)] == [.now, .next])
        run.goUp(after: 214e6, at: now.addingTimeInterval(11))
        #expect([run.step(.down), run.step(.up)] == [.done(214e6), .now])
        #expect(run.left(at: now.addingTimeInterval(13)) == 9)
        #expect(run.left(at: now.addingTimeInterval(40)) == nil)
        #expect(SpeedTest.arguments(.down, system: 27) == ["-c", "-u", "-M", "10"])
        #expect(SpeedTest.arguments(.up, system: 27) == ["-c", "-d", "-M", "10"])
        // macOS 15 does not know the limit and would not measure anything.
        #expect(SpeedTest.arguments(.down, system: 15) == ["-c", "-u"])
    }
    @Test func theRunningNumberIsThatOfTheLastSecond() {
        var flow = Flow(links: [])
        #expect(flow.add(10, 0, 0) == (0, 0))
        #expect(flow.add(10.5, 1000, 100) == (2000, 200))
        #expect(flow.add(11, 2000, 100) == (2000, 100))
        #expect(flow.add(11.5, 12_000, 100) == (11_000, 0))
        // Wi‑Fi was switched off and took its count with it.
        #expect(flow.add(12, 0, 0) == (0, 0))
    }

    // MARK: When the disk fills

    @Test func foretellsFromOrdinaryDays() {
        let total = 1000 * gb
        var h = DiskHistory()
        #expect(h.forecast(total: total) == .learning(days: 5))
        for d in 0..<4 { h.note((100 - Int64(d) * 2) * gb, on: 100 + d) }
        #expect(h.forecast(total: total) == .learning(days: 2))
        for d in 4..<10 { h.note((100 - Int64(d) * 2) * gb, on: 100 + d) }
        #expect(h.forecast(total: total) == .fills(inDays: 41, perDay: 2 * gb))
        // A big clean-up does not make the disk look as if it emptied by itself.
        h.note(182 * gb, on: 110)
        h.note(180 * gb, on: 111)
        #expect(h.forecast(total: total) == .fills(inDays: 90, perDay: 2 * gb))
    }

    @Test func aSteadyDiskGetsNoDate() {
        #expect(DiskHistory((0..<12).map { .init(day: $0, free: 500 * gb + Int64($0 % 2)) }).forecast(total: 1000 * gb) == .steady)
        #expect(DiskHistory((0..<12).map { .init(day: $0, free: 500 * gb - Int64($0) * gb / 10) }).forecast(total: 1000 * gb) == .steady)
    }

    @Test func keepsOneFigureADay() {
        var h = DiskHistory([.init(day: 5, free: 9), .init(day: 900, free: 1)])
        h.note(7, on: 6); h.note(6, on: 6)
        #expect(h.days == [.init(day: 5, free: 9), .init(day: 6, free: 6)])
        for d in 10..<200 { h.note(1, on: d) }
        #expect(h.days.count == 90)
    }

    // MARK: Stopping

    /// One that does not listen when asked goes only when forced, and only if it is the very one that was meant.
    @Test func forcesOnlyWhatDidNotListen() async throws {
        let p = Foundation.Process(), out = Pipe()
        p.executableURL = URL(filePath: "/usr/bin/perl")
        p.arguments = ["-e", "$SIG{TERM} = 'IGNORE'; $| = 1; print 'ready'; sleep 60"]
        p.standardOutput = out
        try p.run()
        defer { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
        _ = out.fileHandleForReading.availableData
        let it = try #require(ProcessTable().read(withOthers: false).first { $0.pid == p.processIdentifier })
        guard Stopper.ask(it.id) == .asked else { return }
        try await Task.sleep(for: .milliseconds(200))
        #expect(Stopper.left([it.id]) == [it.id])
        Stopper.force([.init(pid: it.pid, start: it.id.start - 1)])
        try await Task.sleep(for: .milliseconds(200))
        #expect(p.isRunning)
        Stopper.force([it.id])
        p.waitUntilExit()
        #expect(Stopper.left([it.id]).isEmpty)
    }

    /// Stopping the speed test ends the tool as well, whether it has begun or not.
    @Test func aToolNobodyWaitsForEnds() async {
        let leash = Leash(), began = Date.now
        Task.detached { try? await Task.sleep(for: .milliseconds(200)); leash.pull() }
        #expect(await Task.detached { Shell.run("/bin/sleep", ["30"], limit: 60, leash: leash) }.value == nil)
        #expect(await Task.detached { Shell.run("/bin/sleep", ["30"], limit: 60, leash: leash) }.value == nil)
        #expect(-began.timeIntervalSinceNow < 10)
    }

    @Test func memoryIsCalledShortOnlyWhenItIsFelt() {
        let gb: Int64 = 1_000_000_000
        #expect(MemoryState(total: 16 * gb, swap: gb, pressure: .tight).strain == .calm)
        #expect(MemoryState(total: 16 * gb, swap: 3 * gb, pressure: .tight).strain == .tight)
        #expect(MemoryState(total: 16 * gb, swap: 9 * gb).strain == .tight)
        #expect(MemoryState(total: 16 * gb, pressure: .critical).strain == .critical)
        #expect(MemoryState().strain == .calm)
    }

    @Test func stopsOnlyTheVeryProcessThatWasMeant() throws {
        let p = Foundation.Process()
        p.executableURL = URL(filePath: "/bin/sleep")
        p.arguments = ["60"]
        try p.run()
        defer { if p.isRunning { p.terminate() } }
        let it = try #require(ProcessTable().read(withOthers: false).first { $0.pid == p.processIdentifier })
        #expect(Stopper.ask(.init(pid: it.pid, start: it.id.start - 1)) == .gone)
        #expect(Stopper.ask(.init(pid: 1, start: 0)) != .asked && p.isRunning)
        let answer = Stopper.ask(it.id)
        #expect(answer == .asked)
        p.waitUntilExit()
        #expect(p.terminationReason == .uncaughtSignal)
    }
}
