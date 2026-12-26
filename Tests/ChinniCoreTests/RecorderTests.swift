import Foundation
import Testing
@testable import ChinniCore

@Suite struct RecorderTests {
    private func frame(_ at: Double, load: Float = 0.1, span: Float = 1, swapped: Float = 0, disk: Float = 0, frozen: Bool = false, _ shares: [Tape.Share]? = nil) -> Tape.Frame {
        Tape.Frame(at: at, span: span, load: load, memory: 8e9, read: disk, written: 0, down: 0, up: 0, swapped: swapped, watts: -1, isFrozen: frozen, shares: shares)
    }
    private func who(_ name: String, pid: pid_t = 1) -> Tape.Who { .init(key: name, name: name, bundle: "/Applications/\(name).app", head: .init(pid: pid, start: 1), isSystem: false, tool: nil) }

    @Test func findsTheSecondThatWasMeant() {
        var t = Tape()
        for i in 1...20 { t.add(frame(Double(i))) }
        #expect(t.nearest(to: 7.4) == 7 && t.frames[7].at == 8)
        #expect(t.nearest(to: 999) == 19 && t.nearest(to: -5) == 0)
        // A freeze is one long second, and every moment inside it leads there.
        t.add(frame(24, span: 4, frozen: true))
        #expect(t.nearest(to: 20.3) == 20 && t.nearest(to: 23.9) == 20)
        // The Mac slept for a thousand seconds: the nearer side answers.
        t.add(frame(1024))
        #expect(t.nearest(to: 100) == 20 && t.nearest(to: 1000) == 21)
        #expect(Tape().nearest(to: 1) == nil)
    }

    @Test func keepsOnlyTheLastHour() {
        var t = Tape(room: 100)
        for i in 1...500 { t.add(frame(Double(i))) }
        #expect(t.frames.count <= 111 && t.frames.count >= 100 && t.frames.last?.at == 500)
        #expect(t.tail(10, now: 500).count == 11)
    }

    @Test func whoeverWorkedDidSoWhenTheMacWasBusy() {
        var t = Tape()
        let xcode = t.number(of: who("Xcode"))
        t.add(frame(1, load: 0.1, []))
        // Four calm seconds and one busy one, asked about together: two cores on average.
        for i in 2...5 { t.add(frame(Double(i), load: 0.05)) }
        t.add(frame(6, load: 0.8, [.init(who: xcode, cpu: 2)]))
        let calm = t.shares(at: 2)[0].cpu, busy = t.shares(at: 5)[0].cpu
        #expect(abs(busy - 8) < 0.01 && abs(calm - 0.5) < 0.01)
        // The newest seconds have not been asked about yet.
        t.add(frame(7))
        #expect(t.shares(at: 6)[0].who == xcode)
    }

    @Test func countsWhatTheToolsTook() {
        var t = Tape()
        let claude = t.number(of: .init(key: "claude", name: "claude", bundle: "", head: .init(pid: 7, start: 1), isSystem: false, tool: .claude)), terminal = t.number(of: who("Terminal")), safari = t.number(of: who("Safari"))
        #expect(t.tools(from: 0).isEmpty)
        t.add(frame(1, load: 0.1, [.init(who: safari, cpu: 3)]))
        // Two calm seconds and a busy one share an answer: one core on average, taken when the Mac was busy.
        t.add(frame(2, load: 0.1)); t.add(frame(3, load: 0.1))
        t.add(frame(4, load: 0.4, [.init(who: claude, cpu: 0.5), .init(who: terminal, cpu: 0.5, inside: ["swift"]), .init(who: safari, cpu: 2)]))
        // A terminal with nothing at work in it is an app like any other.
        t.add(frame(5, load: 0.2, [.init(who: terminal, cpu: 0.5)]))
        t.add(frame(6, load: 0.2))
        let all = t.tools(from: 0)
        #expect(all.count == 6 && zip(all, [0, 0.5, 0.5, 2, 0, 0]).allSatisfy { abs($0 - $1) < 0.001 })
        // Beginning in the middle of an answer changes nothing.
        #expect(zip(t.tools(from: 2), all.dropFirst(2)).allSatisfy { abs($0 - $1) < 0.001 } && t.tools(from: 2).count == 4 && t.tools(from: 6).isEmpty)
    }

    @Test func blamesWhoeverHasGrown() {
        var t = Tape()
        let docker = t.number(of: who("Docker")), chrome = t.number(of: who("Chrome"))
        for i in 1...100 {
            t.add(frame(Double(i), swapped: i == 100 ? 4e8 : 0, [.init(who: docker, cpu: 0.1, memory: 6e9), .init(who: chrome, cpu: 0.1, memory: i > 80 ? 5e9 : 2e9)]))
        }
        let m = Moment(second: Second(), strain: Tape.strain(t.frames[99]), programs: t.programs(at: 99))
        #expect(m.strain == .memory && m.culprit?.name == "Chrome" && m.culprit?.grown == 3_000_000_000)
        // With nobody growing, the biggest one is named.
        #expect(Moment(second: Second(), strain: .memory, programs: t.programs(at: 70)).culprit?.name == "Docker")
    }

    @Test func namesTheReasonOfAFreeze() {
        #expect(Tape.strain(frame(1, load: 0.97)) == .processor)
        #expect(Tape.strain(frame(1, load: 0.6)) == .none && Tape.strain(frame(1, load: 0.6, frozen: true)) == .processor)
        #expect(Tape.strain(frame(1, load: 0.99, swapped: 4e8)) == .memory)
        #expect(Tape.strain(frame(1, disk: 9e8, frozen: true)) == .disk && Tape.strain(frame(1, disk: 9e8)) == .none)
        #expect(Moment(second: Second(), strain: .none, programs: [Program(id: .init(pid: 1, start: 1), name: "a", cpu: 1)]).culprit == nil)
    }

    @Test func anAppOpenedAgainKeepsItsPlace() {
        var t = Tape()
        let first = t.number(of: who("Safari", pid: 10)), again = t.number(of: who("Safari", pid: 90))
        #expect(first == again && t.people.count == 1 && t.people[0].head.pid == 90)
    }

    @Test func writesDownOnlyWhoMatters() {
        let all = (0..<50).map { ("p\($0)", Tape.Share(who: 0, cpu: Float($0) / 100, memory: 1e6)) } + [("disk", Tape.Share(who: 0, disk: 5e6)), ("net", Tape.Share(who: 0, network: 5e5)), ("big", Tape.Share(who: 0, memory: 5e9))]
        let worth = Recorder.worth(all.map { (key: $0.0, share: $0.1) })
        #expect(worth == ["p49", "p48", "p47", "p46", "p45", "p44", "disk", "net", "big"])
    }

    @Test func theAppAnswersForItsHelpers() {
        func p(_ pid: pid_t, _ path: String, owner: pid_t) -> Running { Running(id: .init(pid: pid, start: Double(pid)), name: (path as NSString).lastPathComponent, path: path, owner: owner) }
        let list = [p(5, "/bin/zsh", owner: 9), p(9, "/Applications/Terminal.app/Contents/MacOS/Terminal", owner: 9), p(12, "/opt/homebrew/bin/node", owner: 9)]
        let byPid = Dictionary(uniqueKeysWithValues: list.map { ($0.pid, $0) })
        #expect(Recorder.who(list, byPid)?.name == "Terminal" && Recorder.who([list[2]], byPid)?.head.pid == 9)
        #expect(Recorder.who([], byPid) == nil)
    }

    // MARK: This very Mac

    @Test func readsTheAccountsOfTheSystemToo() throws {
        let ledger = try #require(Ledger()), all = ledger.all()
        let mine = try #require(Ledger.coalition(of: getpid())), launchd = try #require(Ledger.coalition(of: 1))
        #expect(all.count > 50 && all.contains { $0.id == mine && $0.isAlive } && all.contains { $0.id == launchd })
        let before = try #require(ledger.account(mine)).cpu
        var x = 1.0
        let end = Clock.awake + 0.3
        while Clock.awake < end { x = sin(x) + 1 }
        let spent = try #require(ledger.account(mine)).cpu - before
        #expect(spent > 0.05 && x > 0)
        #expect(try #require(ledger.account(launchd)).cpu > 0 && ledger.account(.max) == nil)
    }

    @Test func recordsByItself() async throws {
        let r = Recorder()
        r.start()
        // Work of our own, so that somebody is to be found.
        let work = Task.detached { var x = 1.0; while !Task.isCancelled { x = sin(x) + 1 }; return x }
        try await Task.sleep(for: .seconds(4.2))
        work.cancel()
        r.stop()
        let all = r.series(last: 60)
        #expect((3...5).contains(all.count) && all.allSatisfy { $0.load > 0 && $0.memory > 1_000_000_000 && abs($0.span - 1) < 0.5 })
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.at < $1.at })
        // The same seconds, whenever they are asked about.
        try await Task.sleep(for: .milliseconds(30))
        #expect(r.series(last: 60).prefix(all.count) == all[...])
        #expect(try #require(r.moment(of: all[1])).second.at == all[1].at)
        let m = try #require(r.moment(at: .now)), me = try #require(Ledger.coalition(of: getpid()))
        #expect(m.programs.contains { $0.cpu > 0.3 } && me > 0)
    }

    // MARK: The chart

    private func second(_ at: Double, _ load: Double, span: Double = 1, frozen: Bool = false) -> Second {
        var s = Second()
        s.at = Date(timeIntervalSinceReferenceDate: at); s.load = load; s.span = span; s.isFrozen = frozen
        return s
    }

    @Test func aChartLosesNoPeakAndShowsWhereTheMacSlept() {
        let now = Date(timeIntervalSinceReferenceDate: 1000)
        // Nothing between 960 and 980.
        let all = (900...1000).filter { !(960..<980).contains($0) }.map { second(Double($0) + 0.5, $0 == 991 ? 0.9 : 0.1) }
        let c = Second.columns(all, width: 10, count: 10, now: now, by: \.load)
        #expect(c.count == 10)
        #expect(c[8]?.load == 0.9)
        #expect(c[6] == nil)
        #expect(c[0]?.load == 0.1)
        // A second later the peak is still one column of the same height.
        let later = Second.columns(all, width: 10, count: 10, now: now.addingTimeInterval(9), by: \.load)
        #expect(later == c)
    }

    @Test func aFreezeFillsAllItsColumns() {
        let c = Second.columns([second(989, 0.2), second(997.5, 0.6, span: 6, frozen: true), second(998.5, 1)], width: 2, count: 10, now: Date(timeIntervalSinceReferenceDate: 1000), by: \.load)
        #expect(c.map { $0?.isFrozen ?? false } == [false, false, false, false, true, true, true, true, false, false])
    }

    @Test func aPressNearAPeakMeansThePeak() {
        var c: [Second?] = (0..<40).map { second(Double($0), $0 == 20 ? 0.9 : 0.3) }
        #expect(c.meant(at: 17, within: 5, by: \.load) == 20)
        #expect(c.meant(at: 10, within: 5, by: \.load) == 10)
        c[23] = second(23, 0.5, frozen: true)
        #expect(c.meant(at: 19, within: 5, by: \.load) == 23)
        for i in 0..<30 { c[i] = nil }
        #expect(c.meant(at: 3, within: 5, by: \.load) == 30)
        #expect([Second?](repeating: nil, count: 5).meant(at: 2, within: 5, by: \.load) == nil)
    }
}
